import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:meta/meta.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';

/// Single-subscription event stream opened on listen and closed on cancel.
///
/// Exposes the `event: close` return value through [returnValue].
final class ORPCStream<TYield, TReturn> extends Stream<TYield> {
  /// Creates a stream opened lazily by [open] when listened to.
  ORPCStream({
    required Future<AsyncIteratorObject<Object?, Object?>> Function(
      ClientOptions options,
    )
    open,
    required TYield Function(Object? value) decodeEvent,
    required TReturn Function(Object? value) decodeReturn,
    ClientOptions options = const ClientOptions(),
  }) : _open = open,
       _decodeEvent = decodeEvent,
       _decodeReturn = decodeReturn,
       _options = options {
    // Prevent unhandled async errors when callers never await [returnValue].
    _returnCompleter.future.ignore();
  }

  /// Creates a stream using internal pause coordination for procedure helpers.
  @internal
  ORPCStream.internal({
    required Future<AsyncIteratorObject<Object?, Object?>> Function(
      ClientOptions options,
    )
    open,
    required TYield Function(Object? value) decodeEvent,
    required TReturn Function(Object? value) decodeReturn,
    ClientOptions options = const ClientOptions(),
  }) : this(
         open: open,
         decodeEvent: decodeEvent,
         decodeReturn: decodeReturn,
         options: options,
       );

  final Future<AsyncIteratorObject<Object?, Object?>> Function(
    ClientOptions options,
  )
  _open;
  final TYield Function(Object? value) _decodeEvent;
  final TReturn Function(Object? value) _decodeReturn;
  final ClientOptions _options;

  final Completer<TReturn> _returnCompleter = Completer<TReturn>();
  final StreamPauseController _pauseController = StreamPauseController();
  final CancelToken _openCancelToken = CancelToken();

  AsyncIteratorObject<Object?, Object?>? _iterator;
  Completer<void>? _resumeCompleter;
  bool _cancelled = false;

  late final StreamController<TYield> _controller = StreamController<TYield>(
    onListen: _onListen,
    onPause: _onPause,
    onResume: _onResume,
    onCancel: _onCancel,
  );

  /// Completes with the decoded `event: close` value when the stream finishes.
  ///
  /// Fails if the stream errors or is cancelled before completing.
  Future<TReturn> get returnValue => _returnCompleter.future;

  @override
  StreamSubscription<TYield> listen(
    void Function(TYield event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  void _onListen() {
    unawaited(_run());
  }

  void _onPause() {
    _pauseController.pause();
  }

  void _onResume() {
    _pauseController.resume();
    _wakeResume();
  }

  Future<void> _onCancel() async {
    _cancelled = true;
    _pauseController.resume();
    _wakeResume();
    _failReturnValue(
      StateError('Stream was cancelled before completing'),
      StackTrace.current,
    );

    final iterator = _iterator;
    if (iterator != null) {
      await iterator.cancel();
    }

    if (!_openCancelToken.isCancelled) {
      _openCancelToken.cancel('cancelled');
    }
  }

  Future<void> _run() async {
    final callerSignal = _options.signal;
    if (callerSignal != null) {
      if (callerSignal.isCancelled) {
        _openCancelToken.cancel(callerSignal.cancelError?.error);
      } else {
        unawaited(
          callerSignal.whenCancel.then((cancelError) {
            if (!_openCancelToken.isCancelled) {
              _openCancelToken.cancel(cancelError.error);
            }
          }),
        );
      }
    }

    final callOptions = ClientOptions(
      signal: _openCancelToken,
      lastEventId: _options.lastEventId,
      context: _options.context.withValue(_pauseController),
    );

    final AsyncIteratorObject<Object?, Object?> iterator;
    try {
      iterator = await _open(callOptions);
    } on Object catch (error, stackTrace) {
      if (_cancelled) {
        return;
      }
      _failStream(error, stackTrace);
      return;
    }

    if (_cancelled) {
      await _cancelIteratorSafely(iterator);
      return;
    }

    _iterator = iterator;

    while (!_cancelled) {
      if (_controller.isPaused) {
        await _waitForResume();
        if (_cancelled) {
          return;
        }
      }

      final IteratorResult<Object?, Object?> result;
      try {
        result = await iterator.next();
      } on Object catch (error, stackTrace) {
        if (_cancelled) {
          return;
        }
        _failStream(error, stackTrace);
        return;
      }

      if (_cancelled) {
        return;
      }

      switch (result) {
        case IteratorYield(:final value):
          final TYield decoded;
          try {
            decoded = _decodeWithMeta(_decodeEvent, value);
          } on Object catch (error, stackTrace) {
            await _cancelIteratorSafely(iterator);
            _failStream(error, stackTrace);
            return;
          }

          if (_cancelled) {
            return;
          }

          _controller.add(decoded);
          // Let `onData` run before pulling again so pause/cancel takes effect.
          await Future<void>.microtask(() {});

        case IteratorDone(:final value):
          final TReturn decoded;
          try {
            decoded = _decodeWithMeta(_decodeReturn, value);
          } on Object catch (error, stackTrace) {
            _failStream(error, stackTrace);
            return;
          }

          if (!_returnCompleter.isCompleted) {
            _returnCompleter.complete(decoded);
          }
          unawaited(_controller.close());
          return;
      }
    }
  }

  T _decodeWithMeta<T>(T Function(Object? value) decode, Object? raw) {
    final decoded = decode(raw);
    if (!identical(decoded, raw)) {
      final meta = getEventMeta(raw);
      if (meta != null && isEventMetaTarget(decoded)) {
        withEventMeta<Object>(decoded!, meta);
      }
    }
    return decoded;
  }

  void _failStream(Object error, StackTrace stackTrace) {
    _failReturnValue(error, stackTrace);
    if (!_controller.isClosed) {
      _controller.addError(error, stackTrace);
      unawaited(_controller.close());
    }
  }

  void _failReturnValue(Object error, StackTrace stackTrace) {
    if (!_returnCompleter.isCompleted) {
      _returnCompleter.completeError(error, stackTrace);
    }
  }

  Future<void> _waitForResume() {
    final completer = _resumeCompleter ??= Completer<void>();
    return completer.future;
  }

  void _wakeResume() {
    final completer = _resumeCompleter;
    _resumeCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> _cancelIteratorSafely(
    AsyncIteratorObject<Object?, Object?> iterator,
  ) async {
    try {
      await iterator.cancel();
    } on Object {
      // Ignore cleanup errors when tearing down after cancel or decode error.
    }
  }
}
