import 'package:meta/meta.dart';
import 'package:re_orpc/src/standard_server/types.dart';

/// Default mapping between common oRPC error codes and HTTP status codes.
const Map<String, int> commonErrorStatuses = {
  'BAD_REQUEST': 400,
  'UNAUTHORIZED': 401,
  'PAYMENT_REQUIRED': 402,
  'FORBIDDEN': 403,
  'NOT_FOUND': 404,
  'METHOD_NOT_SUPPORTED': 405,
  'NOT_ACCEPTABLE': 406,
  'TIMEOUT': 408,
  'CONFLICT': 409,
  'GONE': 410,
  'LENGTH_REQUIRED': 411,
  'PRECONDITION_FAILED': 412,
  'PAYLOAD_TOO_LARGE': 413,
  'UNSUPPORTED_MEDIA_TYPE': 415,
  'UNPROCESSABLE_CONTENT': 422,
  'PRECONDITION_REQUIRED': 428,
  'TOO_MANY_REQUESTS': 429,
  'CLIENT_CLOSED_REQUEST': 499,
  'INTERNAL_SERVER_ERROR': 500,
  'NOT_IMPLEMENTED': 501,
  'BAD_GATEWAY': 502,
  'SERVICE_UNAVAILABLE': 503,
  'GATEWAY_TIMEOUT': 504,
};

const _inferredMessageMaxLength = 256;

/// Typed oRPC error carrying a [code], human-readable [message], and optional [data].
class ORPCError implements Exception {
  /// Creates an undefined oRPC error with [code] and optional details.
  ORPCError(this.code, {String? message, this.data, this.cause})
    : defined = false,
      message = message ?? _codeToMessage(code);

  /// Creates an oRPC error with an explicit [defined] flag for JSON decoding.
  @internal
  ORPCError.internal(
    this.code, {
    required this.defined,
    String? message,
    this.data,
    this.cause,
  }) : message = message ?? _codeToMessage(code);

  /// Error class name.
  String get name => 'ORPCError';

  /// Whether this error matches a definition in the procedure's error map.
  final bool defined;

  /// Machine-readable error code (e.g. `'NOT_FOUND'`).
  final String code;

  /// Human-readable error message, defaulting to title-cased [code].
  final String message;

  /// Optional structured error payload.
  final Object? data;

  /// Underlying cause, such as a [ResponseError] for HTTP error responses.
  final Object? cause;

  /// Returns the plain JSON object representation of this error.
  Map<String, Object?> toJson() => {
    'defined': defined,
    'code': code,
    'message': message,
    'data': data,
  };

  @override
  String toString() => '$name ($code): $message';
}

/// Error carrying the resolved [StandardResponse] received by a link.
class ResponseError implements Exception {
  /// Creates a response error, inferring [message] from `response.status` if omitted.
  ResponseError({required this.response, String? message, this.cause})
    : message = message ?? 'Received a ${response.status} response.';

  /// Error class name.
  String get name => 'ResponseError';

  /// The resolved HTTP response.
  final StandardResponse response;

  /// Error description.
  final String message;

  /// Underlying cause, if any.
  final Object? cause;

  @override
  String toString() => '$name: $message';
}

/// Error thrown when a response does not match the expected oRPC wire format.
final class MalformedResponseError extends ResponseError {
  /// Creates a malformed-response error, inferring [message] from [response] if omitted.
  MalformedResponseError({
    required super.response,
    String? message,
    super.cause,
  }) : super(message: message ?? _inferMalformedResponseMessage(response));

  @override
  String get name => 'MalformedResponseError';
}

String _inferMalformedResponseMessage(StandardResponse response) {
  final body = response.body;
  final Object? candidate = body is Map<String, Object?>
      ? body['message']
      : body;

  if (candidate is String &&
      candidate.isNotEmpty &&
      candidate.length <= _inferredMessageMaxLength) {
    return candidate;
  }

  for (final entry in commonErrorStatuses.entries) {
    if (entry.value == response.status) {
      return _codeToMessage(entry.key);
    }
  }

  return 'Malformed oRPC Response';
}

String _codeToMessage(String code) {
  return code
      .split('_')
      .map(
        (word) => word.isEmpty
            ? ''
            : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}
