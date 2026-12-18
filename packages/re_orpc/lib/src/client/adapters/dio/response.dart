import 'package:dio/dio.dart' show Response, ResponseBody;
import 'package:meta/meta.dart';
import 'package:re_orpc/src/client/adapters/dio/body.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/adapters/dio/headers.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';

/// Wraps a streamed Dio [response] as a [StandardLazyResponse].
StandardLazyResponse toStandardLazyResponse(
  Response<ResponseBody> response, {
  Duration? eventStreamIdleTimeout,
  void Function()? onClose,
  @internal StreamPauseController? pauseController,
}) {
  final headers = toStandardHeaders(response.headers);
  final body = response.data;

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
