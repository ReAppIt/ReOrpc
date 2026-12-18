import 'dart:async';

import 'package:dio/dio.dart' show Dio;
import 'package:re_orpc/src/client/adapters/dio/transport.dart';
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/client/adapters/standard/rpc_link_codec.dart';
import 'package:re_orpc/src/client/rpc_serializer.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';

/// Client link that speaks the oRPC HTTP protocol over Dio 5.
class RPCLink extends StandardLink {
  /// Creates an RPC link targeting [origin] and base path [url].
  RPCLink({
    required String origin,
    String url = '/',
    Dio? dio,
    FutureOr<Map<String, String>> Function(
      ClientOptions options,
      List<String> path,
      Object? input,
    )?
    headers,
    FutureOr<String> Function(
      ClientOptions options,
      List<String> path,
      Object? input,
    )?
    method,
    String fallbackMethod = 'POST',
    int maxUrlLength = 2083,
    Duration? eventStreamIdleTimeout = const Duration(seconds: 45),
    RPCSerializer? serializer,
    List<StandardLinkInterceptor> interceptors = const [],
    List<StandardLinkTransportInterceptor> transportInterceptors = const [],
    List<StandardLinkPlugin> plugins = const [],
  }) : this._(
         RPCLinkCodec(
           url: url,
           headers: headers == null
               ? null
               : (options, path, input) async =>
                     _toStandardHeaders(await headers(options, path, input)),
           method: method,
           fallbackMethod: fallbackMethod,
           maxUrlLength: maxUrlLength,
           serializer: serializer,
         ),
         DioLinkTransport(
           origin: origin,
           dio: dio,
           eventStreamIdleTimeout: eventStreamIdleTimeout,
         ),
         StandardLinkOptions(
           interceptors: interceptors,
           transportInterceptors: transportInterceptors,
           plugins: plugins,
         ),
       );

  RPCLink._(
    super.codec,
    DioLinkTransport super.transport,
    StandardLinkOptions options,
  ) : super(options: options);

  /// Closes the underlying [Dio] client if this link created it.
  void close({bool force = false}) =>
      (transport as DioLinkTransport).close(force: force);
}

StandardHeaders _toStandardHeaders(Map<String, String> headers) {
  var result = <String, List<String>>{};
  for (final entry in headers.entries) {
    result = mergeStandardHeaders(result, {
      entry.key.toLowerCase(): [entry.value],
    });
  }
  return result;
}
