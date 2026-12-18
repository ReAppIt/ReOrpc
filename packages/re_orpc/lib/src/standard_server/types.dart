import 'package:dio/dio.dart' show CancelToken;

/// HTTP headers keyed by lower-case header name.
typedef StandardHeaders = Map<String, List<String>>;

/// Hint indicating how a standard request or response body should be parsed.
enum StandardBodyHint {
  /// JSON body (`application/json`).
  json('json'),

  /// Multipart form data (`multipart/form-data`).
  formData('form-data'),

  /// URL-encoded form body (`application/x-www-form-urlencoded`).
  urlSearchParams('url-search-params'),

  /// Server-Sent Events stream (`text/event-stream`).
  eventStream('event-stream'),

  /// Generic binary stream.
  octetStream('octet-stream'),

  /// Binary file or blob with known length or filename.
  file('file'),

  /// Empty body.
  none('none');

  const StandardBodyHint(this.headerValue);

  /// Wire value carried in the `standard-server` HTTP header.
  final String headerValue;
}

const _keep = Object();

/// Normalized HTTP request passed through link codecs and transports.
final class StandardRequest {
  /// Creates a standard HTTP request.
  const StandardRequest({
    required this.method,
    required this.url,
    required this.headers,
    this.body,
    this.signal,
  });

  /// HTTP method (e.g. `'GET'`, `'POST'`).
  final String method;

  /// Request path with optional query and fragment (e.g. `'/rpc/users/get'`).
  final String url;

  /// Lower-cased request headers.
  final StandardHeaders headers;

  /// Serialized request body, or `null`/`undefined` when empty.
  final Object? body;

  /// Optional cancellation token for aborting the request.
  final CancelToken? signal;

  /// Returns a copy with the specified fields replaced.
  StandardRequest copyWith({
    String? method,
    String? url,
    StandardHeaders? headers,
    Object? body = _keep,
    CancelToken? signal,
  }) {
    return StandardRequest(
      method: method ?? this.method,
      url: url ?? this.url,
      headers: headers ?? this.headers,
      body: identical(body, _keep) ? this.body : body,
      signal: signal ?? this.signal,
    );
  }
}

/// Normalized HTTP response with a resolved [body].
final class StandardResponse {
  /// Creates a standard HTTP response.
  const StandardResponse({
    required this.status,
    required this.headers,
    this.body,
  });

  /// HTTP status code (e.g. `200`, `404`, `500`).
  final int status;

  /// Lower-cased response headers.
  final StandardHeaders headers;

  /// Parsed response body, or `null` when empty.
  final Object? body;
}

/// Normalized HTTP response whose body is parsed lazily via [resolveBody].
final class StandardLazyResponse {
  /// Creates a lazy HTTP response.
  const StandardLazyResponse({
    required this.status,
    required this.headers,
    required this.resolveBody,
  });

  /// HTTP status code (e.g. `200`, `404`, `500`).
  final int status;

  /// Lower-cased response headers.
  final StandardHeaders headers;

  /// Lazily parses the response body using the headers or an explicit hint.
  final Future<Object?> Function([StandardBodyHint? hint]) resolveBody;
}
