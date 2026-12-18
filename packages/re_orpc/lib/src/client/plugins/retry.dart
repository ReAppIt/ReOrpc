import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';

/// Resolves the maximum retry count for a single call.
typedef RetryCountResolver =
    FutureOr<num> Function(StandardLinkInterceptorOptions options);

/// Resolves the wait duration before a retry attempt.
typedef RetryDelayResolver =
    FutureOr<Duration> Function(RetryLinkPluginAttemptOptions options);

/// Resolves whether a failed attempt should be retried.
typedef ShouldRetryResolver =
    FutureOr<bool> Function(RetryLinkPluginAttemptOptions options);

/// Cleanup callback returned from [OnRetryCallback] once the retry settles.
typedef RetryCleanup = void Function(bool isSuccess);

/// Hook invoked before each retry; may return a [RetryCleanup] callback.
typedef OnRetryCallback =
    RetryCleanup? Function(RetryLinkPluginAttemptOptions options);

/// Context passed to retry callbacks when deciding or observing a retry attempt.
final class RetryLinkPluginAttemptOptions {
  /// Creates attempt options for a retry decision.
  const RetryLinkPluginAttemptOptions({
    required this.path,
    required this.input,
    required this.attempt,
    required this.error,
    this.signal,
    this.lastEventId,
    this.lastEventRetry,
    this.context = const ClientContext(),
  });

  /// Procedure path segments.
  final List<String> path;

  /// Procedure input value.
  final Object? input;

  /// Optional cancellation token for aborting the call.
  final CancelToken? signal;

  /// Latest event identifier to forward as `last-event-id`.
  final String? lastEventId;

  /// Per-call context values.
  final ClientContext context;

  /// Latest reconnection delay advertised by the server via event metadata.
  final Duration? lastEventRetry;

  /// Attempts made so far, including the first call (`1` after the first failure).
  final int attempt;

  /// Error thrown by the latest attempt.
  final Object error;

  /// Extracts the [ClientOptions] for this attempt.
  ClientOptions get clientOptions =>
      ClientOptions(signal: signal, lastEventId: lastEventId, context: context);
}

/// Per-call or default retry configuration read from `options.context.get<RetryContext>()`.
final class RetryContext {
  /// Creates retry options; omit fields to inherit plugin or upstream defaults.
  ///
  /// Use [double.infinity] for [retry] to allow unlimited retries.
  const RetryContext({
    this.retry,
    this.resolveRetry,
    this.retryDelay,
    this.resolveRetryDelay,
    this.shouldRetry,
    this.resolveShouldRetry,
    this.onRetry,
  }) : assert(
         retry == null || resolveRetry == null,
         'Provide either retry or resolveRetry, not both.',
       ),
       assert(
         retryDelay == null || resolveRetryDelay == null,
         'Provide either retryDelay or resolveRetryDelay, not both.',
       ),
       assert(
         shouldRetry == null || resolveShouldRetry == null,
         'Provide either shouldRetry or resolveShouldRetry, not both.',
       );

  /// Maximum retries after the first call (`0` disables retries; [double.infinity] is unlimited).
  final num? retry;

  /// Dynamic resolver for [retry].
  final RetryCountResolver? resolveRetry;

  /// Delay before retrying; defaults to `lastEventRetry` or 2 seconds.
  final Duration? retryDelay;

  /// Dynamic resolver for [retryDelay].
  final RetryDelayResolver? resolveRetryDelay;

  /// Static override for whether a failed attempt should be retried.
  final bool? shouldRetry;

  /// Dynamic resolver for [shouldRetry]; defaults to [isRetryableError].
  final ShouldRetryResolver? resolveShouldRetry;

  /// Hook invoked before each retry; may return a cleanup callback.
  final OnRetryCallback? onRetry;
}

/// Default `shouldRetry` check of [RetryLinkPlugin].
///
/// Returns `false` only for errors from a 4xx response other than `408` and `429`.
bool isRetryableError(Object? error) {
  final responseError = error is ORPCError ? error.cause : error;

  if (responseError is! ResponseError) {
    return true;
  }

  final status = responseError.response.status;

  return status < 400 ||
      status >= 500 ||
      status == commonErrorStatuses['TIMEOUT'] ||
      status == commonErrorStatuses['TOO_MANY_REQUESTS'];
}

/// Link plugin that retries failed calls and resumes broken event streams.
class RetryLinkPlugin extends StandardLinkPlugin {
  /// Creates a retry plugin with optional default [RetryContext] options.
  const RetryLinkPlugin({RetryContext defaults = const RetryContext()})
    : _defaults = defaults;

  final RetryContext _defaults;

  @override
  String get name => '~retry';

  @override
  StandardLinkOptions init(StandardLinkOptions options) {
    Future<Object?> interceptor(
      StandardLinkInterceptorOptions callOptions,
      Future<Object?> Function([StandardLinkInterceptorOptions? options]) next,
    ) async {
      final callRetry = callOptions.context.get<RetryContext>();
      final maxRetries = await _resolveMaxRetries(callRetry, callOptions);

      if (maxRetries.isNaN || maxRetries <= 0) {
        return next(callOptions);
      }

      final onRetry = callRetry?.onRetry ?? _defaults.onRetry;

      var lastEventId = callOptions.lastEventId;
      Duration? lastEventRetry;
      RetryCleanup? callback;
      var attempt = 1;
      var isIteratorAborted = false;
      void Function()? cancelActiveSleep;
      CancelToken? iteratorCancelToken;

      Future<Object?> callNext({
        _CapturedError? initialError,
        bool reconnect = false,
      }) async {
        var currentError = initialError;

        while (true) {
          final updatedCallOptions = callOptions.copyWith(
            lastEventId: lastEventId,
          );
          var retryDelayDuration = Duration.zero;

          if (currentError != null) {
            if (isIteratorAborted ||
                (updatedCallOptions.signal?.isCancelled ?? false) ||
                attempt > maxRetries) {
              Error.throwWithStackTrace(
                currentError.error,
                currentError.stackTrace,
              );
            }

            final attemptOptions = RetryLinkPluginAttemptOptions(
              path: updatedCallOptions.path,
              input: updatedCallOptions.input,
              signal: updatedCallOptions.signal,
              lastEventId: updatedCallOptions.lastEventId,
              context: updatedCallOptions.context,
              lastEventRetry: lastEventRetry,
              attempt: attempt,
              error: currentError.error,
            );

            final shouldRetryBool = await _resolveShouldRetry(
              callRetry,
              attemptOptions,
            );

            if (!shouldRetryBool) {
              Error.throwWithStackTrace(
                currentError.error,
                currentError.stackTrace,
              );
            }

            retryDelayDuration = await _resolveRetryDelay(
              callRetry,
              attemptOptions,
            );
            callback = onRetry?.call(attemptOptions);
          }

          try {
            if (currentError != null) {
              if (isIteratorAborted) {
                Error.throwWithStackTrace(
                  currentError.error,
                  currentError.stackTrace,
                );
              }

              await _sleep(
                retryDelayDuration,
                signal: updatedCallOptions.signal,
                registerCancel: (cancel) => cancelActiveSleep = cancel,
              );
              cancelActiveSleep = null;

              if (isIteratorAborted) {
                Error.throwWithStackTrace(
                  currentError.error,
                  currentError.stackTrace,
                );
              }

              attempt++;
            }

            currentError = null;
            final nextOptions = reconnect && iteratorCancelToken != null
                ? updatedCallOptions.copyWith(
                    signal: _combineSignals(
                      updatedCallOptions.signal,
                      iteratorCancelToken,
                    ),
                  )
                : updatedCallOptions;
            return await next(nextOptions);
          } on Object catch (error, stackTrace) {
            currentError = _CapturedError(error, stackTrace);

            if (isIteratorAborted ||
                (updatedCallOptions.signal?.isCancelled ?? false)) {
              rethrow;
            }
          } finally {
            cancelActiveSleep = null;
            callback?.call(currentError == null);
            callback = null;
          }
        }
      }

      final output = await callNext();

      if (output is! AsyncIteratorObject<Object?, Object?>) {
        return output;
      }

      var current = output;
      iteratorCancelToken = CancelToken();

      return AsyncIteratorClass<Object?, Object?>(
        () async {
          while (true) {
            try {
              final item = await current.next();
              final Object? itemValue = switch (item) {
                IteratorYield(:final value) => value,
                IteratorDone(:final value) => value,
              };
              final meta = getEventMeta(itemValue);

              lastEventId = meta?.id ?? lastEventId;
              if (meta?.retry != null) {
                lastEventRetry = Duration(milliseconds: meta!.retry!);
              }

              return item;
            } on Object catch (error, stackTrace) {
              final meta = getEventMeta(error);

              lastEventId = meta?.id ?? lastEventId;
              if (meta?.retry != null) {
                lastEventRetry = Duration(milliseconds: meta!.retry!);
              }

              final nextOutput = await callNext(
                initialError: _CapturedError(error, stackTrace),
                reconnect: true,
              );
              if (nextOutput is! AsyncIteratorObject<Object?, Object?>) {
                throw FormatException(
                  'RetryLinkPlugin: Expected an AsyncIteratorObject, got a different type.',
                  nextOutput,
                );
              }

              current = nextOutput;

              if (isIteratorAborted) {
                await current.cancel();
                Error.throwWithStackTrace(error, stackTrace);
              }
            }
          }
        },
        (state) async {
          isIteratorAborted = true;
          cancelActiveSleep?.call();
          cancelActiveSleep = null;

          if (state is AsyncCleanupCancelled) {
            if (!iteratorCancelToken!.isCancelled) {
              iteratorCancelToken.cancel('Iterator cancelled');
            }
            await current.cancel();
          }
        },
      );
    }

    return options.copyWith(
      interceptors: [interceptor, ...options.interceptors],
    );
  }

  FutureOr<num> _resolveMaxRetries(
    RetryContext? callRetry,
    StandardLinkInterceptorOptions options,
  ) {
    if (callRetry != null) {
      if (callRetry.resolveRetry != null) {
        return callRetry.resolveRetry!(options);
      }
      if (callRetry.retry != null) {
        return callRetry.retry!;
      }
    }
    if (_defaults.resolveRetry != null) {
      return _defaults.resolveRetry!(options);
    }
    return _defaults.retry ?? 0;
  }

  FutureOr<Duration> _resolveRetryDelay(
    RetryContext? callRetry,
    RetryLinkPluginAttemptOptions options,
  ) {
    if (callRetry != null) {
      if (callRetry.resolveRetryDelay != null) {
        return callRetry.resolveRetryDelay!(options);
      }
      if (callRetry.retryDelay != null) {
        return callRetry.retryDelay!;
      }
    }
    if (_defaults.resolveRetryDelay != null) {
      return _defaults.resolveRetryDelay!(options);
    }
    return _defaults.retryDelay ??
        options.lastEventRetry ??
        const Duration(seconds: 2);
  }

  FutureOr<bool> _resolveShouldRetry(
    RetryContext? callRetry,
    RetryLinkPluginAttemptOptions options,
  ) {
    if (callRetry != null) {
      if (callRetry.resolveShouldRetry != null) {
        return callRetry.resolveShouldRetry!(options);
      }
      if (callRetry.shouldRetry != null) {
        return callRetry.shouldRetry!;
      }
    }
    if (_defaults.resolveShouldRetry != null) {
      return _defaults.resolveShouldRetry!(options);
    }
    return _defaults.shouldRetry ?? isRetryableError(options.error);
  }
}

final class _CapturedError {
  const _CapturedError(this.error, this.stackTrace);

  final Object error;
  final StackTrace stackTrace;
}

CancelToken _combineSignals(CancelToken? callerSignal, CancelToken inner) {
  if (callerSignal == null) {
    return inner;
  }

  final combined = CancelToken();

  void forward(CancelToken source) {
    if (source.isCancelled) {
      if (!combined.isCancelled) {
        combined.cancel(source.cancelError?.error);
      }
      return;
    }

    unawaited(
      source.whenCancel.then((cancelError) {
        if (!combined.isCancelled) {
          combined.cancel(cancelError.error);
        }
      }),
    );
  }

  forward(callerSignal);
  forward(inner);
  return combined;
}

Future<void> _sleep(
  Duration duration, {
  CancelToken? signal,
  void Function(void Function() cancel)? registerCancel,
}) {
  if (signal != null && signal.isCancelled) {
    return Future<void>.error(signal.cancelError!);
  }

  final completer = Completer<void>();
  final timer = Timer(duration.isNegative ? Duration.zero : duration, () {
    if (!completer.isCompleted) {
      completer.complete();
    }
  });

  if (signal != null) {
    unawaited(
      signal.whenCancel.then((cancelError) {
        if (!completer.isCompleted) {
          timer.cancel();
          completer.completeError(cancelError);
        }
      }),
    );
  }

  registerCancel?.call(() {
    if (!completer.isCompleted) {
      timer.cancel();
      completer.complete();
    }
  });

  return completer.future;
}
