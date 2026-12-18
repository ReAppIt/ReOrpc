import 'dart:async';

import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/body.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/adapters/dio/headers.dart';
import 'package:re_orpc/src/client/adapters/dio/response.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/types.dart';

/// [StandardLinkTransport] that sends HTTP requests over Dio 5 byte streams.
class DioLinkTransport implements StandardLinkTransport {
  /// Creates a Dio transport targeting [origin] with optional [dio].
  ///
  /// A call keeps [dio]'s own timeouts. An `ORPCStream` swaps its receive
  /// timeout for [eventStreamIdleTimeout] (`null` waits forever).
  DioLinkTransport({
    String? origin,
    Dio? dio,
    Duration? eventStreamIdleTimeout = const Duration(seconds: 45),
  }) : _origin = origin,
       _dio = dio ?? Dio(),
       _ownsDio = dio == null,
       _eventStreamIdleTimeout = eventStreamIdleTimeout {
    if (eventStreamIdleTimeout != null && eventStreamIdleTimeout.isNegative) {
      throw ArgumentError.value(
        eventStreamIdleTimeout,
        'eventStreamIdleTimeout',
        'Idle timeout must not be negative.',
      );
    }
  }

  final String? _origin;
  final Dio _dio;
  final bool _ownsDio;
  final Duration? _eventStreamIdleTimeout;

  @override
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  ) async {
    var origin = _origin ?? '';
    if (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }

    final url = '$origin${request.url}';
    final (body, standardHeaders) = toDioBody(request.body, request.headers);
    final dioHeaders = toDioHeaders(standardHeaders);

    // Internal token lets stream cancellation abort Dio's underlying socket.
    final requestCancelToken = CancelToken();
    final callerSignal = request.signal ?? options.signal;
    if (callerSignal != null) {
      if (callerSignal.isCancelled) {
        requestCancelToken.cancel(callerSignal.cancelError?.error);
      } else {
        unawaited(
          callerSignal.whenCancel.then((cancelError) {
            if (!requestCancelToken.isCancelled) {
              requestCancelToken.cancel(cancelError.error);
            }
          }),
        );
      }
    }

    final pauseController = options.context.get<StreamPauseController>();
    final idleTimeout = _eventStreamIdleTimeout;

    var pending = _dio.request<ResponseBody>(
      url,
      data: body,
      cancelToken: requestCancelToken,
      options: Options(
        method: request.method,
        headers: dioHeaders,
        responseType: ResponseType.stream,
        validateStatus: (_) => true,
        // Dio's receive timer keeps running under a paused listener.
        receiveTimeout: pauseController != null ? Duration.zero : null,
      ),
    );
    if (pauseController != null && idleTimeout != null) {
      pending = pending.timeout(
        idleTimeout,
        onTimeout: () {
          requestCancelToken.cancel('idle timeout');
          throw const EventStreamDecoderError('Event Stream idle timeout');
        },
      );
    }
    final response = await pending;

    return toStandardLazyResponse(
      response,
      eventStreamIdleTimeout: _eventStreamIdleTimeout,
      onClose: () {
        if (!requestCancelToken.isCancelled) {
          requestCancelToken.cancel('closed');
        }
      },
      pauseController: pauseController,
    );
  }

  /// Closes the underlying [Dio] client if this transport created it.
  void close({bool force = false}) {
    if (_ownsDio) {
      _dio.close(force: force);
    }
  }
}
