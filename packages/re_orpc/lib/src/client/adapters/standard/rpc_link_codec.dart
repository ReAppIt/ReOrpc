import 'dart:async';
import 'dart:convert';

import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/error_utils.dart';
import 'package:re_orpc/src/client/rpc_serializer.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/http.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';
import 'package:re_orpc/src/undefined.dart';

/// Callback resolving a per-call value for [RPCLinkCodec].
typedef RPCLinkCodecResolver<T> =
    FutureOr<T> Function(
      ClientOptions options,
      List<String> path,
      Object? input,
    );

/// Encodes and decodes oRPC requests and responses for a standard link.
class RPCLinkCodec implements StandardLinkCodec {
  /// Creates an RPC codec with base [url], HTTP method selection, and [serializer].
  ///
  /// Throws [ArgumentError] if [fallbackMethod] is `'GET'`.
  RPCLinkCodec({
    String url = '/',
    RPCLinkCodecResolver<String>? resolveUrl,
    int maxUrlLength = 2083,
    RPCLinkCodecResolver<int>? resolveMaxUrlLength,
    String fallbackMethod = 'POST',
    RPCLinkCodecResolver<String>? method,
    RPCLinkCodecResolver<StandardHeaders>? headers,
    RPCSerializer? serializer,
  }) : _url = url,
       _resolveUrl = resolveUrl,
       _maxUrlLength = maxUrlLength,
       _resolveMaxUrlLength = resolveMaxUrlLength,
       _fallbackMethod = fallbackMethod.toUpperCase(),
       _method = method,
       _headers = headers,
       _serializer = serializer ?? RPCSerializer() {
    if (_fallbackMethod == 'GET') {
      throw ArgumentError.value(
        fallbackMethod,
        'fallbackMethod',
        'GET cannot be used as fallbackMethod.',
      );
    }
  }

  final String _url;
  final RPCLinkCodecResolver<String>? _resolveUrl;
  final int _maxUrlLength;
  final RPCLinkCodecResolver<int>? _resolveMaxUrlLength;
  final String _fallbackMethod;
  final RPCLinkCodecResolver<String>? _method;
  final RPCLinkCodecResolver<StandardHeaders>? _headers;
  final RPCSerializer _serializer;

  @override
  Future<StandardRequest> encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  ) async {
    var headers = _headers == null
        ? <String, List<String>>{}
        : _normalizeHeaders(await _headers(options, path, input));

    if (options.lastEventId != null) {
      headers = mergeStandardHeaders(headers, {
        'last-event-id': [options.lastEventId!],
      });
    }

    final expectedMethod = _method == null
        ? _fallbackMethod
        : (await _method(options, path, input)).toUpperCase();
    final baseUrl = _resolveUrl == null
        ? _url
        : await _resolveUrl(options, path, input);

    final (pathname, search, hash) = parseStandardUrl(baseUrl);
    final newPathname = mergeHttpPath(pathname, pathToHttpPath(path));
    final serialized = _serializer.serialize(input);

    if (expectedMethod == 'GET' &&
        serialized is! AsyncIteratorObject<Object?, Object?>) {
      final maxUrlLength = _resolveMaxUrlLength == null
          ? _maxUrlLength
          : await _resolveMaxUrlLength(options, path, input);
      final dataParam = serialized == undefined ? '' : jsonEncode(serialized);
      final mergedSearch = _appendFormQueryParam(search, 'data', dataParam);
      final url = '$newPathname?$mergedSearch${hash ?? ''}';

      if (url.length <= maxUrlLength) {
        return StandardRequest(
          method: expectedMethod,
          url: url,
          headers: headers,
          body: undefined,
          signal: options.signal,
        );
      }
    }

    final url = '$newPathname${search ?? ''}${hash ?? ''}';

    return StandardRequest(
      method: expectedMethod == 'GET' ? _fallbackMethod : expectedMethod,
      url: url,
      headers: headers,
      body: serialized,
      signal: options.signal,
    );
  }

  @override
  Future<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  ) async {
    final status = response.status;
    final isRedirect = status >= 300 && status < 400;
    final isOk = status < 300;

    final Object? body;
    try {
      body = await response.resolveBody();
    } on FormatException catch (cause) {
      throw MalformedResponseError(
        message: isOk ? 'Invalid RPC response format.' : null,
        response: StandardResponse(
          status: status,
          headers: response.headers,
          body: undefined,
        ),
        cause: cause,
      );
    }

    if (isRedirect) {
      await cancelStandardBody(body);
      throw MalformedResponseError(
        message: 'Unexpected redirect response ($status).',
        response: StandardResponse(
          status: status,
          headers: response.headers,
          body: body,
        ),
      );
    }

    final Object? deserialized;
    try {
      deserialized = _serializer.deserialize(body);
    } on Object catch (cause) {
      await cancelStandardBody(body);
      throw MalformedResponseError(
        message: isOk ? 'Invalid RPC response format.' : null,
        response: StandardResponse(
          status: status,
          headers: response.headers,
          body: body,
        ),
        cause: cause,
      );
    }

    if (!isOk) {
      if (isORPCErrorJson(deserialized)) {
        return StandardLinkCodecError(
          createORPCErrorFromJson(
            deserialized! as Map<String, Object?>,
            cause: ResponseError(
              response: StandardResponse(
                status: status,
                headers: response.headers,
                body: body,
              ),
            ),
          ),
        );
      }

      await cancelStandardBody(deserialized);
      throw MalformedResponseError(
        response: StandardResponse(
          status: status,
          headers: response.headers,
          body: body,
        ),
      );
    }

    return StandardLinkCodecOutput(deserialized);
  }
}

StandardHeaders _normalizeHeaders(StandardHeaders headers) {
  var normalized = <String, List<String>>{};
  for (final entry in headers.entries) {
    normalized = mergeStandardHeaders(normalized, {
      entry.key.toLowerCase(): entry.value,
    });
  }
  return normalized;
}

// Matches WHATWG URLSearchParams (application/x-www-form-urlencoded).
String _appendFormQueryParam(String? search, String name, String value) {
  final pairs = <(String, String)>[];
  if (search != null && search.isNotEmpty) {
    final raw = search.startsWith('?') ? search.substring(1) : search;
    if (raw.isNotEmpty) {
      for (final part in raw.split('&')) {
        if (part.isEmpty) {
          continue;
        }
        final eq = part.indexOf('=');
        final rawKey = eq == -1 ? part : part.substring(0, eq);
        final rawVal = eq == -1 ? '' : part.substring(eq + 1);
        pairs.add((
          _decodeFormUrlComponent(rawKey),
          _decodeFormUrlComponent(rawVal),
        ));
      }
    }
  }
  pairs.add((name, value));
  return pairs
      .map(
        (pair) =>
            '${_encodeFormUrlComponent(pair.$1)}=${_encodeFormUrlComponent(pair.$2)}',
      )
      .join('&');
}

String _decodeFormUrlComponent(String value) =>
    safeDecodeURIComponent(value.replaceAll('+', ' '));

String _encodeFormUrlComponent(String value) => Uri.encodeQueryComponent(
  value,
).replaceAll('~', '%7E').replaceAll('%2A', '*');
