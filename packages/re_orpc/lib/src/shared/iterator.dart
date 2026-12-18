import 'dart:async';

import 'package:meta/meta.dart';

/// Result of a single [AsyncIteratorObject.next] pull.
sealed class IteratorResult<TYield, TReturn> {
  const IteratorResult();
}

/// A yielded item from an [AsyncIteratorObject].
final class IteratorYield<TYield, TReturn>
    extends IteratorResult<TYield, TReturn> {
  /// Creates a yielded result carrying [value].
  const IteratorYield(this.value);

  /// The yielded item.
  final TYield value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IteratorYield<TYield, TReturn> && value == other.value;

  @override
  int get hashCode => Object.hash(IteratorYield, value);

  @override
  String toString() => 'IteratorYield($value)';
}

/// Terminal result of an [AsyncIteratorObject].
final class IteratorDone<TYield, TReturn>
    extends IteratorResult<TYield, TReturn> {
  /// Creates a terminal result with an optional return [value].
  const IteratorDone([this.value]);

  /// The return value, or `null` when already finished or cancelled.
  final TReturn? value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IteratorDone<TYield, TReturn> && value == other.value;

  @override
  int get hashCode => Object.hash(IteratorDone, value);

  @override
  String toString() => 'IteratorDone($value)';
}

/// A pull iterator: one [next] at a time; [cancel] is JavaScript's `return`.
abstract interface class AsyncIteratorObject<TYield, TReturn> {
  /// Pulls the next item or terminal result from the iterator.
  Future<IteratorResult<TYield, TReturn>> next();

  /// Stops iteration early and runs any underlying cleanup.
  Future<void> cancel();
}

/// Reason passed to an [AsyncIteratorClass] cleanup callback.
sealed class AsyncCleanupState {
  const AsyncCleanupState();
}

/// Cleanup after the iterator yielded an [IteratorDone] result.
final class AsyncCleanupSuccess extends AsyncCleanupState {
  /// Creates a success cleanup state.
  const AsyncCleanupSuccess();

  @override
  bool operator ==(Object other) => other is AsyncCleanupSuccess;

  @override
  int get hashCode => (AsyncCleanupSuccess).hashCode;

  @override
  String toString() => 'AsyncCleanupSuccess()';
}

/// Cleanup after the underlying `next` callback threw [error].
final class AsyncCleanupError extends AsyncCleanupState {
  /// Creates an error cleanup state carrying [error].
  const AsyncCleanupError(this.error);

  /// The error thrown while pulling the next item.
  final Object error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AsyncCleanupError && error == other.error;

  @override
  int get hashCode => Object.hash(AsyncCleanupError, error);

  @override
  String toString() => 'AsyncCleanupError($error)';
}

/// Cleanup after [AsyncIteratorObject.cancel] stopped the iterator early.
final class AsyncCleanupCancelled extends AsyncCleanupState {
  /// Creates a cancelled cleanup state with an optional [error] reason.
  const AsyncCleanupCancelled([this.error]);

  /// Optional cancellation reason.
  final Object? error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AsyncCleanupCancelled && error == other.error;

  @override
  int get hashCode => Object.hash(AsyncCleanupCancelled, error);

  @override
  String toString() => 'AsyncCleanupCancelled($error)';
}

/// Pull iterator that serializes [next] calls and runs cleanup exactly once.
final class AsyncIteratorClass<TYield, TReturn>
    implements AsyncIteratorObject<TYield, TReturn> {
  /// Creates an iterator driven by [_next] and finalized once by [_cleanup].
  AsyncIteratorClass(this._next, this._cleanup);

  final Future<IteratorResult<TYield, TReturn>> Function() _next;
  final FutureOr<void> Function(AsyncCleanupState state) _cleanup;

  bool _isDone = false;
  bool _isCleanupComplete = false;
  Future<void> _queue = Future<void>.value();

  @override
  Future<IteratorResult<TYield, TReturn>> next() {
    final result = _queue.then((_) => _runNext());
    // Swallow errors on the internal chain so callers own error handling.
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<IteratorResult<TYield, TReturn>> _runNext() async {
    if (_isDone) {
      return IteratorDone<TYield, TReturn>();
    }

    Object? caughtError;
    var hasError = false;

    try {
      final result = await _next();

      // Consumer cancelled while the pull was waiting.
      if (_isDone) {
        return IteratorDone<TYield, TReturn>();
      }

      if (result is IteratorDone<TYield, TReturn>) {
        _isDone = true;
      }

      return result;
    } on Object catch (error) {
      // Consumer cancelled while the pull was waiting.
      if (_isDone) {
        return IteratorDone<TYield, TReturn>();
      }

      caughtError = error;
      hasError = true;
      _isDone = true;
      rethrow;
    } finally {
      if (_isDone && !_isCleanupComplete) {
        _isCleanupComplete = true;
        await _cleanup(
          hasError
              ? AsyncCleanupError(caughtError!)
              : const AsyncCleanupSuccess(),
        );
      }
    }
  }

  @override
  Future<void> cancel() async {
    _isDone = true;
    if (!_isCleanupComplete) {
      _isCleanupComplete = true;
      await _cleanup(const AsyncCleanupCancelled());
    }
  }

  /// Wraps this iterator with an error hook while preserving its type arguments.
  @internal
  AsyncIteratorClass<TYield, TReturn> wrapOnError(
    FutureOr<void> Function(Object error) onError,
  ) => wrapAsyncIterator<TYield, TReturn, TYield, TReturn>(
    this,
    onError: onError,
  );
}

/// Wraps [iterator] with context, mapping, error, and completion hooks.
///
/// Cancels [iterator] on cleanup only if it has not already finished or failed.
AsyncIteratorClass<TMappedYield, TMappedReturn>
wrapAsyncIterator<TYield, TReturn, TMappedYield, TMappedReturn>(
  AsyncIteratorObject<TYield, TReturn> iterator, {
  FutureOr<T> Function<T>(Future<T> Function() run)? runWith,
  FutureOr<IteratorResult<TMappedYield, TMappedReturn>> Function(
    IteratorResult<TYield, TReturn> result,
  )?
  mapResult,
  FutureOr<Object> Function(Object error)? mapError,
  FutureOr<void> Function(Object error)? onError,
  FutureOr<void> Function()? onFinish,
}) {
  FutureOr<T> run<T>(Future<T> Function() fn) =>
      runWith != null ? runWith(fn) : fn();

  var isDone = false;

  return AsyncIteratorClass<TMappedYield, TMappedReturn>(
    () async {
      try {
        final IteratorResult<TYield, TReturn> result;
        try {
          result = await run(iterator.next);
          isDone = result is IteratorDone<TYield, TReturn>;
        } on Object {
          isDone = true;
          rethrow;
        }

        if (mapResult != null) {
          return await mapResult(result);
        }

        return result as IteratorResult<TMappedYield, TMappedReturn>;
      } on Object catch (error, stackTrace) {
        if (onError != null) {
          await onError(error);
        }
        if (mapError != null) {
          Error.throwWithStackTrace(await mapError(error), stackTrace);
        }
        rethrow;
      }
    },
    (_) async {
      try {
        if (!isDone) {
          try {
            await run(iterator.cancel);
          } on Object catch (error) {
            if (onError != null) {
              await onError(error);
            }
            rethrow;
          }
        }
      } finally {
        if (onFinish != null) {
          await onFinish();
        }
      }
    },
  );
}
