import 'dart:typed_data';

import 'package:dio/dio.dart'
    show DioException, RequestOptions, Response, ResponseBody;
import 'package:meta/meta.dart';
import 'package:re_orpc/src/client/adapters/dio/body.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/adapters/dio/headers.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';

/// Wraps a streamed Dio [response] as a [StandardLazyResponse].
///
/// A connection lost while reading the body fails with a [DioException].
StandardLazyResponse toStandardLazyResponse(
  Response<ResponseBody> response, {
  Duration? eventStreamIdleTimeout,
  void Function()? onClose,
  @internal StreamPauseController? pauseController,
}) {
  final headers = toStandardHeaders(response.headers);
  final body = switch (response.data) {
    null => null,
    final data => ResponseBody(
      _withDioErrors(data.stream, response.requestOptions),
      data.statusCode,
    ),
  };

  return StandardLazyResponse(
    status: response.statusCode ?? 0,
    headers: headers,
    resolveBody: ([StandardBodyHint? hint]) async {
      if (body == null) {
        return undefined;
      }
      return toStandardBody(
        body,
        headers,
        hint: hint,
        eventStreamIdleTimeout: eventStreamIdleTimeout,
        onClose: onClose,
        pauseController: pauseController,
      );
    },
  );
}

// Dio itself only wraps errors thrown before the response headers arrive.
Stream<Uint8List> _withDioErrors(
  Stream<Uint8List> stream,
  RequestOptions requestOptions,
) => stream.handleError(
  (Object error, StackTrace stackTrace) => Error.throwWithStackTrace(
    DioException.connectionError(
      requestOptions: requestOptions,
      reason: '$error',
      error: error,
      stackTrace: stackTrace,
    ),
    stackTrace,
  ),
  test: (error) => error is! DioException,
);
