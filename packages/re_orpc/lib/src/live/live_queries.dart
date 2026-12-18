import 'dart:async';
import 'dart:math';

import 'package:collection/collection.dart';

const _equality = DeepCollectionEquality();

Duration _defaultReconnectDelay(int attempt) =>
    Duration(seconds: min(1 << min(attempt - 1, 5), 30));

/// Coordinates watched queries over a shared namespace invalidation stream.
///
/// Re-fetches matching watchers on change events and deduplicates values with
/// [DeepCollectionEquality].
final class LiveQueries {
  /// Creates a live query coordinator backed by [changes].
  ///
  /// An event naming [allNamespaces] refetches every watcher. [reconnectDelay]
  /// receives the 1-based reconnect attempt and defaults to 1 s doubling up to
  /// a 30 s cap.
  LiveQueries({
    required Stream<Iterable<String>> Function() changes,
    String allNamespaces = '*',
    Duration Function(int attempt)? reconnectDelay,
  }) : _changes = changes,
       _allNamespaces = allNamespaces,
       _reconnectDelay = reconnectDelay ?? _defaultReconnectDelay;

  final Stream<Iterable<String>> Function() _changes;
  final String _allNamespaces;
  final Duration Function(int attempt) _reconnectDelay;

  final Set<_Watcher<Object?>> _watchers = {};

  StreamSubscription<Iterable<String>>? _changesSub;
  Timer? _reconnectTimer;
  int _connectionId = 0;
  int _reconnectAttempt = 0;
  bool _connectionHadEvent = false;
  bool _paused = false;
  bool _closed = false;

  /// Returns a single-subscription stream that fetches on listen and after
  /// matching changes, emitting only when the value differs from the last one.
  ///
  /// Listening after [close] throws a [StateError].
  Stream<T> watch<T>(Iterable<String> namespaces, Future<T> Function() fetch) {
    return _LiveWatchStream<T>(this, Set<String>.of(namespaces), fetch);
  }

  /// Closes the changes stream, cancels any reconnect timer, and stops fetching.
  ///
  /// In-flight fetches are ignored when they settle and emit nothing.
  /// Idempotent, and a no-op after [close].
  void pause() {
    if (_closed || _paused) {
      return;
    }
    _paused = true;
    _reconnectAttempt = 0;
    for (final watcher in _watchers) {
      watcher.discardFetch();
    }
    _disconnect();
  }

  /// Reopens the changes stream and refetches every active watcher.
  ///
  /// Idempotent, and a no-op after [close].
  void resume() {
    if (_closed || !_paused) {
      return;
    }
    _paused = false;
    for (final watcher in _watchers.toList()) {
      watcher.requestRefetch();
    }
    _ensureConnected();
  }

  /// Ends every watcher's stream, closes the changes stream, and cancels timers.
  ///
  /// Idempotent; listening to any watched stream afterwards throws [StateError].
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    _disconnect();
    final watchers = _watchers.toList();
    _watchers.clear();
    for (final watcher in watchers) {
      watcher.close();
    }
  }

  void _removeWatcher(_Watcher<Object?> watcher) {
    if (_watchers.remove(watcher) && _watchers.isEmpty) {
      _reconnectAttempt = 0;
      _disconnect();
    }
  }

  void _ensureConnected() {
    if (_changesSub == null && _reconnectTimer == null) {
      _openChangesStream();
    }
  }

  void _openChangesStream() {
    if (_closed || _paused || _watchers.isEmpty) {
      return;
    }
    final connectionId = ++_connectionId;
    _connectionHadEvent = false;

    void onLost() {
      if (_connectionId != connectionId) {
        return;
      }
      _changesSub = null;
      _reconnectTimer = Timer(_reconnectDelay(++_reconnectAttempt), () {
        _reconnectTimer = null;
        _openChangesStream();
      });
    }

    try {
      final sub = _changes().listen(
        (namespaces) {
          if (_connectionId == connectionId) {
            _onChangesEvent(namespaces);
          }
        },
        onError: (Object _, StackTrace _) => onLost(),
        onDone: onLost,
        cancelOnError: true,
      );
      if (_connectionId == connectionId) {
        _changesSub = sub;
      } else {
        sub.cancel().ignore();
      }
    } on Object {
      onLost();
    }
  }

  void _onChangesEvent(Iterable<String> namespaces) {
    final isFirstEvent = !_connectionHadEvent;
    _connectionHadEvent = true;
    _reconnectAttempt = 0;

    final changed = namespaces.toSet();
    final matchAll = isFirstEvent || changed.contains(_allNamespaces);
    for (final watcher in _watchers.toList()) {
      if (matchAll || watcher.matchesAny(changed)) {
        watcher.requestRefetch();
      }
    }
  }

  void _disconnect() {
    _connectionId++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _changesSub?.cancel().ignore();
    _changesSub = null;
  }
}

final class _LiveWatchStream<T> extends Stream<T> {
  _LiveWatchStream(this._owner, this._namespaces, this._fetch);

  final LiveQueries _owner;
  final Set<String> _namespaces;
  final Future<T> Function() _fetch;
  bool _listened = false;

  @override
  StreamSubscription<T> listen(
    void Function(T event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    if (_listened) {
      throw StateError('Stream has already been listened to.');
    }
    if (_owner._closed) {
      throw StateError('LiveQueries is closed.');
    }
    _listened = true;
    final watcher = _Watcher<T>(_owner, _namespaces, _fetch);
    final subscription = watcher.controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
    _owner._watchers.add(watcher);
    watcher.requestRefetch();
    _owner._ensureConnected();
    return subscription;
  }
}

final class _Watcher<T> {
  _Watcher(this._owner, this._namespaces, this._fetch);

  final LiveQueries _owner;
  final Set<String> _namespaces;
  final Future<T> Function() _fetch;

  late final StreamController<T> controller = StreamController<T>(
    onPause: _onPause,
    onResume: _onResume,
    onCancel: _onCancel,
  );

  bool _fetching = false;
  bool _inFlightFetch = false;
  bool _discardCurrentFetch = false;
  bool _pendingRefetch = false;
  bool _locallyPaused = false;
  bool _cancelled = false;
  bool _hasLastValue = false;
  T? _lastValue;

  bool get _canRunFetch => !_cancelled && !_owner._paused && !_locallyPaused;

  bool matchesAny(Set<String> namespaces) =>
      _namespaces.any(namespaces.contains);

  void requestRefetch() {
    _pendingRefetch = true;
    if (!_fetching && _canRunFetch) {
      unawaited(_runFetch());
    }
  }

  void discardFetch() {
    if (_inFlightFetch) {
      _discardCurrentFetch = true;
    }
  }

  void close() {
    _cancelled = true;
    unawaited(controller.close());
  }

  void _onPause() {
    _locallyPaused = true;
    if (_inFlightFetch) {
      _discardCurrentFetch = true;
      _pendingRefetch = true;
    }
  }

  void _onResume() {
    _locallyPaused = false;
    if (!_fetching && _canRunFetch) {
      unawaited(_runFetch());
    }
  }

  void _onCancel() {
    _cancelled = true;
    _owner._removeWatcher(this);
  }

  Future<void> _runFetch() async {
    _fetching = true;
    try {
      while (_pendingRefetch && _canRunFetch) {
        _pendingRefetch = false;
        _inFlightFetch = true;
        _discardCurrentFetch = false;

        final T value;
        try {
          value = await _fetch();
        } on Object catch (error, stackTrace) {
          _inFlightFetch = false;
          if (_discardCurrentFetch || !_canRunFetch) {
            continue;
          }
          controller.addError(error, stackTrace);
          // Let onError or cancelOnError run before starting a queued refetch.
          await Future<void>.microtask(() {});
          continue;
        }

        _inFlightFetch = false;
        if (_discardCurrentFetch || !_canRunFetch) {
          continue;
        }

        final changed = !_hasLastValue || !_equality.equals(_lastValue, value);
        if (changed) {
          _hasLastValue = true;
          _lastValue = value;
          controller.add(value);
          // Let onData run so pause or cancel takes effect before refetching.
          await Future<void>.microtask(() {});
        }
      }
    } finally {
      _fetching = false;
    }
  }
}
