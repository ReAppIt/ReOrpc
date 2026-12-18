import 'package:re_orpc/src/client/error.dart';

const _validOrpcErrorJsonKeys = {'defined', 'code', 'message', 'data'};

/// Returns `true` when [error] is an [ORPCError] whose [ORPCError.defined] is `true`.
bool isDefinedError(Object? error) => error is ORPCError && error.defined;

/// Returns [error] unchanged if it is an [ORPCError], or wraps it in an
/// `INTERNAL_SERVER_ERROR` with [error] as its cause.
ORPCError toORPCError(Object? error) => error is ORPCError
    ? error
    : ORPCError('INTERNAL_SERVER_ERROR', cause: error);

/// Returns `true` when [json] matches the wire shape of a serialized [ORPCError].
bool isORPCErrorJson(Object? json) {
  if (json is! Map<String, Object?>) {
    return false;
  }

  for (final key in json.keys) {
    if (!_validOrpcErrorJsonKeys.contains(key)) {
      return false;
    }
  }

  return json['defined'] is bool &&
      json['code'] is String &&
      json['message'] is String;
}

/// Decodes a validated [json] map into an [ORPCError], preserving `defined` and [cause].
ORPCError createORPCErrorFromJson(Map<String, Object?> json, {Object? cause}) {
  return ORPCError.internal(
    json['code'] as String,
    defined: json['defined'] as bool,
    message: json['message'] as String?,
    data: json['data'],
    cause: cause,
  );
}
