import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/shared/iterator.dart';

/// Error thrown when an operation exceeds its configured time limit.
final class TimeoutError implements Exception {
  /// Creates a timeout error with an optional [message].
  const TimeoutError([this.message = '']);

  /// Error class name.
  String get name => 'TimeoutError';

  /// Description of the timeout.
  final String message;

  @override
  String toString() => message.isEmpty ? name : '$name: $message';
}

/// Resolves the timeout for a single call, or `null` to disable it.
typedef TimeoutResolver =
    Duration? Function(StandardLinkInterceptorOptions options);

/// Link plugin that aborts calls exceeding a configured timeout with [TimeoutError].
///
/// Runs outside `~retry` so one timeout covers the whole call until it returns.
class TimeoutLinkPlugin extends StandardLinkPlugin {
  /// Creates a timeout plugin with a fixed [timeout] or per-call [resolveTimeout].
  ///
  /// Passing `null` (or returning `null`) disables the timeout for that call.
  const TimeoutLinkPlugin({Duration? timeout, TimeoutResolver? resolveTimeout})
    : assert(
        timeout == null || resolveTimeout == null,
        'Provide either timeout or resolveTimeout, not both.',
      ),
      _timeout = timeout,
      _resolveTimeout = resolveTimeout;

  final Duration? _timeout;
  final TimeoutResolver? _resolveTimeout;

  @override
  String get name => '~timeout';

  @override
  List<String> get after => const ['~retry'];

  @override
  StandardLinkOptions init(StandardLinkOptions options) {
    Future<Object?> interceptor(
      StandardLinkInterceptorOptions interceptorOptions,
      Future<Object?> Function([StandardLinkInterceptorOptions? options]) next,
    ) async {
      final timeout = _resolveTimeout != null
          ? _resolveTimeout(interceptorOptions)
          : _timeout;

      if (timeout == null) {
        return next();
      }

      final callerSignal = interceptorOptions.signal;
      if (callerSignal != null && callerSignal.isCancelled) {
        return next();
      }

      final combinedSignal = CancelToken();
      TimeoutError? timeoutError;

      final timer = Timer(timeout.isNegative ? Duration.zero : timeout, () {
        if (!combinedSignal.isCancelled &&
            !(callerSignal?.isCancelled ?? false)) {
          final error = TimeoutError(
            'Request timed out after ${timeout.inMilliseconds}ms',
          );
          timeoutError = error;
          combinedSignal.cancel(error);
        }
      });

      if (callerSignal != null) {
        unawaited(
          callerSignal.whenCancel.then((cancelError) {
            timer.cancel();
            if (!combinedSignal.isCancelled) {
              combinedSignal.cancel(cancelError.error);
            }
          }),
        );
      }

      try {
        final result = await next(
          interceptorOptions.copyWith(signal: combinedSignal),
        );
        if (timeoutError != null) {
          if (result is AsyncIteratorObject<Object?, Object?>) {
            await result.cancel();
          }
          throw timeoutError!;
        }
        return result;
      } on Object {
        if (timeoutError != null) {
          throw timeoutError!;
        }
        rethrow;
      } finally {
        timer.cancel();
      }
    }

    return options.copyWith(
      interceptors: [interceptor, ...options.interceptors],
    );
  }
}
