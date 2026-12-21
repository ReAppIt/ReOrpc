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
  /// In-flight fetches are abandoned: whenever they settle, they emit nothing.
  /// Idempotent, and a no-op after [close].
  void pause() {
    if (_closed || _paused) {
      return;
    }
    _paused = true;
    _reconnectAttempt = 0;
    for (final watcher in _watchers) {
      watcher.abandonFetch();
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
      watcher.refetch();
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
        watcher.refetch();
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
    watcher.refetch();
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

  bool _isStale = false;
  bool _isPaused = false;
  bool _isDone = false;
  (T,)? _lastValue;

  // Identifies the fetch whose result counts; null when none is running.
  Object? _currentFetch;

  bool matchesAny(Set<String> namespaces) =>
      _namespaces.any(namespaces.contains);

  /// Fetches now, or once the fetch in flight settles or the watcher resumes.
  void refetch() {
    _isStale = true;
    _fetchIfDue();
  }

  /// Drops the result of the fetch in flight, so the next resume fetches again.
  void abandonFetch() {
    if (_currentFetch != null) {
      _currentFetch = null;
      _isStale = true;
    }
  }

  void close() {
    _isDone = true;
    abandonFetch();
    unawaited(controller.close());
  }

  void _onPause() {
    _isPaused = true;
    abandonFetch();
  }

  void _onResume() {
    _isPaused = false;
    _fetchIfDue();
  }

  void _onCancel() {
    _isDone = true;
    abandonFetch();
    _owner._removeWatcher(this);
  }

  void _fetchIfDue() {
    final isActive = !_isDone && !_isPaused && !_owner._paused;
    if (_isStale && isActive && _currentFetch == null) {
      unawaited(_runFetch());
    }
  }

  Future<void> _runFetch() async {
    final fetch = _currentFetch = Object();
    _isStale = false;

    void Function() emit;
    try {
      final value = await _fetch();
      emit = () => _emitIfChanged(value);
    } on Object catch (error, stackTrace) {
      emit = () => controller.addError(error, stackTrace);
    }
    if (!identical(_currentFetch, fetch)) {
      return;
    }

    _currentFetch = null;
    emit();
    // Let the listener pause or cancel before a queued refetch starts.
    await Future<void>.microtask(() {});
    _fetchIfDue();
  }

  void _emitIfChanged(T value) {
    if (_lastValue case (final last,) when _equality.equals(last, value)) {
      return;
    }
    _lastValue = (value,);
    controller.add(value);
  }
}
