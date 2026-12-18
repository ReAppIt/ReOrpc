import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:http_parser/http_parser.dart' show parseHttpDate;
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';

/// Resolves a per-response setting for [RetryAfterLinkPlugin].
typedef RetryAfterResolver<T> =
    T Function(
      StandardLazyResponse response,
      StandardLinkTransportInterceptorOptions options,
    );

/// Link plugin that retries responses honouring the server `retry-after` header.
///
/// Requests carrying a [Stream] or [AsyncIteratorObject] body are never retried.
class RetryAfterLinkPlugin extends StandardLinkPlugin {
  /// Creates a retry-after plugin with optional limits and retry predicate.
  ///
  /// Defaults to retrying HTTP 429 and 503, up to 3 total attempts, within 5 minutes.
  const RetryAfterLinkPlugin({
    bool? shouldRetry,
    RetryAfterResolver<bool>? resolveShouldRetry,
    num maxAttempts = 3,
    RetryAfterResolver<num>? resolveMaxAttempts,
    Duration timeout = const Duration(minutes: 5),
    RetryAfterResolver<Duration>? resolveTimeout,
  }) : assert(
         shouldRetry == null || resolveShouldRetry == null,
         'Provide either shouldRetry or resolveShouldRetry, not both.',
       ),
       _shouldRetry = shouldRetry,
       _resolveShouldRetry = resolveShouldRetry,
       _maxAttempts = maxAttempts,
       _resolveMaxAttempts = resolveMaxAttempts,
       _timeout = timeout,
       _resolveTimeout = resolveTimeout;

  final bool? _shouldRetry;
  final RetryAfterResolver<bool>? _resolveShouldRetry;
  final num _maxAttempts;
  final RetryAfterResolver<num>? _resolveMaxAttempts;
  final Duration _timeout;
  final RetryAfterResolver<Duration>? _resolveTimeout;

  @override
  String get name => '~retry-after';

  @override
  StandardLinkOptions init(StandardLinkOptions options) {
    Future<StandardLazyResponse> interceptor(
      StandardLinkTransportInterceptorOptions interceptorOptions,
      Future<StandardLazyResponse> Function([
        StandardLinkTransportInterceptorOptions? options,
      ])
      next,
    ) async {
      final body = interceptorOptions.request.body;

      // A stream or iterator body is consumed on the first attempt and cannot be resent.
      if (body is Stream<Object?> ||
          body is AsyncIteratorObject<Object?, Object?>) {
        return next();
      }

      final startTime = clock.now();
      var attemptCount = 0;

      while (true) {
        attemptCount++;

        final response = await next();

        if (!_checkShouldRetry(response, interceptorOptions)) {
          return response;
        }

        final retryAfterHeader = flattenStandardHeader(
          response.headers['retry-after'],
        );
        final retryAfter = _parseRetryAfterHeader(retryAfterHeader);
        if (retryAfter == null) {
          return response;
        }

        final maxAttempts = _resolveMaxAttempts != null
            ? _resolveMaxAttempts(response, interceptorOptions)
            : _maxAttempts;
        if (maxAttempts.isNaN || attemptCount >= maxAttempts) {
          return response;
        }

        final timeout = _resolveTimeout != null
            ? _resolveTimeout(response, interceptorOptions)
            : _timeout;
        final elapsedTime = clock.now().difference(startTime);
        if (elapsedTime + retryAfter > timeout) {
          return response;
        }

        try {
          await _sleep(retryAfter, signal: interceptorOptions.signal);
        } on Object {
          // Signal was cancelled while waiting.
        }

        if (interceptorOptions.signal?.isCancelled ?? false) {
          return response;
        }
      }
    }

    return options.copyWith(
      transportInterceptors: [interceptor, ...options.transportInterceptors],
    );
  }

  bool _checkShouldRetry(
    StandardLazyResponse response,
    StandardLinkTransportInterceptorOptions options,
  ) {
    if (_resolveShouldRetry != null) {
      return _resolveShouldRetry(response, options);
    }
    if (_shouldRetry != null) {
      return _shouldRetry;
    }
    return response.status == commonErrorStatuses['TOO_MANY_REQUESTS'] ||
        response.status == commonErrorStatuses['SERVICE_UNAVAILABLE'];
  }
}

const _maxDurationMilliseconds = 8640000000000;

Duration? _parseRetryAfterHeader(String? rawValue) {
  final value = rawValue?.trim();
  if (value == null || value.isEmpty) {
    return null;
  }

  final seconds = double.tryParse(value);
  if (seconds != null && seconds.isFinite) {
    if (seconds <= 0) {
      return Duration.zero;
    }
    final ms = seconds * 1000;
    if (ms >= _maxDurationMilliseconds) {
      return const Duration(milliseconds: _maxDurationMilliseconds);
    }
    return Duration(milliseconds: ms.round());
  }

  final now = clock.now();
  final retryDate = _tryParseHttpDate(value) ?? DateTime.tryParse(value);
  if (retryDate != null) {
    final delay = retryDate.difference(now);
    return delay.isNegative ? Duration.zero : delay;
  }

  return null;
}

DateTime? _tryParseHttpDate(String value) {
  try {
    return parseHttpDate(value);
  } on FormatException {
    return null;
  }
}

Future<void> _sleep(Duration duration, {CancelToken? signal}) {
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

  return completer.future;
}
