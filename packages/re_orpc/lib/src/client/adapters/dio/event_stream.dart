import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/decoder.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/undefined.dart';

/// Coordinates stream listener pause state with the event-stream idle timer.
@internal
final class StreamPauseController {
  bool _isPaused = false;
  final List<void Function(bool isPaused)> _listeners = [];

  /// Whether the downstream listener is currently paused.
  bool get isPaused => _isPaused;

  /// Marks the listener paused and notifies registered callbacks.
  void pause() {
    if (_isPaused) {
      return;
    }
    _isPaused = true;
    for (final listener in List<void Function(bool)>.of(_listeners)) {
      listener(true);
    }
  }

  /// Marks the listener resumed and notifies registered callbacks.
  void resume() {
    if (!_isPaused) {
      return;
    }
    _isPaused = false;
    for (final listener in List<void Function(bool)>.of(_listeners)) {
      listener(false);
    }
  }

  /// Registers [listener] and returns a callback to remove it.
  void Function() addListener(void Function(bool isPaused) listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }
}

/// Decodes JSON [text], returning [undefined] when [text] is `null` or empty.
Object? parseEmptyableJson(String? text) {
  if (text == null || text.isEmpty) {
    return undefined;
  }
  return jsonDecode(text);
}

/// Converts a Server-Sent Events byte [stream] into a pull [AsyncIteratorClass].
/// Fails with [EventStreamDecoderError] on missing `close`/`error` or [idleTimeout].
AsyncIteratorClass<Object?, Object?> toAsyncIteratorObject(
  Stream<Uint8List>? stream, {
  Duration? idleTimeout,
  void Function()? onClose,
  @internal StreamPauseController? pauseController,
}) {
  if (idleTimeout != null && idleTimeout.isNegative) {
    throw ArgumentError.value(
      idleTimeout,
      'idleTimeout',
      'Idle timeout must not be negative.',
    );
  }

  if (stream == null) {
    return AsyncIteratorClass<Object?, Object?>(
      () async => throw const EventStreamDecoderError(
        'Event Stream ended before complete',
      ),
      (_) {
        onClose?.call();
      },
    );
  }

  final reader = _EventStreamReader(
    stream,
    idleTimeout: idleTimeout,
    onClose: onClose,
    pauseController: pauseController,
  );
  return AsyncIteratorClass<Object?, Object?>(reader.next, reader.cleanup);
}

final class _EventStreamReader {
  _EventStreamReader(
    this._stream, {
    required this.idleTimeout,
    required this.onClose,
    required this.pauseController,
  }) {
    _decoder = EventStreamDecoder(_messages.addLast);
    final stringSink = StringConversionSink.fromStringSink(
      _CallbackStringSink(_onDecodedText),
    );
    _byteSink = utf8.decoder.startChunkedConversion(stringSink);

    if (pauseController != null) {
      _removePauseListener = pauseController!.addListener(_onPauseChanged);
    }
  }

  final Stream<Uint8List> _stream;
  final Duration? idleTimeout;
  final void Function()? onClose;
  final StreamPauseController? pauseController;

  final Queue<EventStreamMessage> _messages = Queue<EventStreamMessage>();
  late final EventStreamDecoder _decoder;
  late final ByteConversionSink _byteSink;

  var _isFirstChunk = true;
  var _streamDone = false;
  var _closed = false;
  Object? _streamError;
  StackTrace? _streamErrorStack;
  StreamSubscription<Uint8List>? _subscription;
  Completer<void>? _waiter;
  Timer? _idleTimer;
  void Function()? _removePauseListener;

  void _onDecodedText(String text) {
    if (text.isEmpty) {
      return;
    }
    var chunk = text;
    if (_isFirstChunk) {
      _isFirstChunk = false;
      if (chunk.startsWith('\uFEFF')) {
        chunk = chunk.substring(1);
        if (chunk.isEmpty) {
          return;
        }
      }
    }
    _decoder.feed(chunk);
  }

  void _onPauseChanged(bool isPaused) {
    if (_closed || _streamDone) {
      return;
    }
    if (isPaused) {
      _cancelIdleTimer();
      if (_subscription != null && !_subscription!.isPaused) {
        _subscription!.pause();
      }
    } else if (_waiter != null) {
      if (_subscription != null && _subscription!.isPaused) {
        _subscription!.resume();
      }
      _startIdleTimer();
    }
  }

  void _cancelIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  void _wakeWaiter() {
    final current = _waiter;
    _waiter = null;
    if (current != null && !current.isCompleted) {
      current.complete();
    }
  }

  void _startIdleTimer() {
    _cancelIdleTimer();
    if (idleTimeout == null ||
        _closed ||
        _streamDone ||
        _waiter == null ||
        (pauseController?.isPaused ?? false)) {
      return;
    }

    _idleTimer = Timer(idleTimeout!, () {
      _idleTimer = null;
      if (_closed || _streamDone || _waiter == null) {
        return;
      }
      _streamError = const EventStreamDecoderError('Event Stream idle timeout');
      _streamErrorStack = StackTrace.current;
      _streamDone = true;
      _closed = true;
      _removePauseListener?.call();
      _removePauseListener = null;
      final sub = _subscription;
      _subscription = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
      onClose?.call();
      _wakeWaiter();
    });
  }

  void _ensureSubscribed() {
    if (_subscription != null || _streamDone || _closed) {
      return;
    }

    _subscription = _stream.listen(
      (chunk) {
        if (_closed) {
          return;
        }
        if (chunk.isNotEmpty) {
          _startIdleTimer();
          try {
            _byteSink.add(chunk);
          } on Object catch (error, stackTrace) {
            _cancelIdleTimer();
            _streamError = error;
            _streamErrorStack = stackTrace;
            _streamDone = true;
            final sub = _subscription;
            _subscription = null;
            if (sub != null) {
              unawaited(sub.cancel());
            }
            onClose?.call();
            _wakeWaiter();
            return;
          }
        }
        if (_messages.isNotEmpty) {
          _wakeWaiter();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_closed) {
          return;
        }
        _cancelIdleTimer();
        _streamError = error;
        _streamErrorStack = stackTrace;
        _streamDone = true;
        _subscription = null;
        _wakeWaiter();
      },
      onDone: () {
        if (_closed) {
          return;
        }
        _cancelIdleTimer();
        _streamDone = true;
        _subscription = null;
        try {
          _byteSink.close();
          _decoder.end();
        } on Object catch (error, stackTrace) {
          _streamError ??= error;
          _streamErrorStack ??= stackTrace;
        }
        _wakeWaiter();
      },
      cancelOnError: true,
    );
  }

  Future<IteratorResult<Object?, Object?>> next() async {
    while (true) {
      while (_messages.isEmpty) {
        if (_closed) {
          if (_streamError != null) {
            Error.throwWithStackTrace(
              _streamError!,
              _streamErrorStack ?? StackTrace.current,
            );
          }
          return const IteratorDone<Object?, Object?>();
        }

        if (_streamDone) {
          if (_streamError != null) {
            Error.throwWithStackTrace(
              _streamError!,
              _streamErrorStack ?? StackTrace.current,
            );
          }
          throw const EventStreamDecoderError(
            'Event Stream ended before complete',
          );
        }

        final currentWaiter = Completer<void>();
        _waiter = currentWaiter;
        _ensureSubscribed();

        if (!currentWaiter.isCompleted) {
          final isPaused = pauseController?.isPaused ?? false;
          if (!isPaused) {
            if (_subscription != null && _subscription!.isPaused) {
              _subscription!.resume();
            }
            _startIdleTimer();
          } else if (_subscription != null && !_subscription!.isPaused) {
            _subscription!.pause();
          }
        }

        await currentWaiter.future;
        _cancelIdleTimer();
      }

      final message = _messages.removeFirst();

      switch (message.event) {
        case 'message':
          if (_subscription != null && !_subscription!.isPaused) {
            _subscription!.pause();
          }
          final payload = parseEmptyableJson(message.data);
          if (payload != undefined && isEventMetaTarget(payload)) {
            withEventMeta(payload!, _messageMeta(message));
          }
          return IteratorYield<Object?, Object?>(payload);

        case 'error':
          final error = EventStreamErrorEvent(parseEmptyableJson(message.data));
          withEventMeta(error, _messageMeta(message));
          throw error;

        case 'close':
          final payload = parseEmptyableJson(message.data);
          if (payload != undefined && isEventMetaTarget(payload)) {
            withEventMeta(payload!, _messageMeta(message));
          }
          return IteratorDone<Object?, Object?>(payload);
      }
    }
  }

  void cleanup(AsyncCleanupState state) {
    _closed = true;
    _cancelIdleTimer();
    _removePauseListener?.call();
    _removePauseListener = null;
    _wakeWaiter();
    final cancelFuture = _subscription?.cancel();
    _subscription = null;
    cancelFuture?.ignore();
    if (!_streamDone) {
      onClose?.call();
    }
  }
}

EventMeta _messageMeta(EventStreamMessage message) =>
    EventMeta(id: message.id, retry: message.retry, comments: message.comments);

final class _CallbackStringSink implements StringSink {
  _CallbackStringSink(this._onWrite);

  final void Function(String text) _onWrite;

  @override
  void write(Object? object) {
    _onWrite(object.toString());
  }

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) {
    final buffer = StringBuffer()..writeAll(objects, separator);
    _onWrite(buffer.toString());
  }

  @override
  void writeCharCode(int charCode) {
    _onWrite(String.fromCharCode(charCode));
  }

  @override
  void writeln([Object? object = '']) {
    _onWrite('$object\n');
  }
}
