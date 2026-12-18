import 'package:dio/dio.dart' show Headers;
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';

/// Converts Dio response [headers] into lower-cased [StandardHeaders].
StandardHeaders toStandardHeaders(Headers headers) {
  var result = <String, List<String>>{};
  for (final entry in headers.map.entries) {
    result = mergeStandardHeaders(result, {
      entry.key.toLowerCase(): entry.value,
    });
  }
  return result;
}

/// Converts [standardHeaders] into a map accepted by Dio `Options.headers`.
///
/// HTTP/2 pseudo-headers (`:method`, `:path`, ...) and empty value lists are skipped.
Map<String, Object> toDioHeaders(StandardHeaders standardHeaders) {
  final result = <String, Object>{};

  for (final entry in standardHeaders.entries) {
    final key = entry.key;
    if (key.startsWith(':')) {
      continue;
    }

    final values = entry.value;
    if (values.isEmpty) {
      continue;
    }

    // Dio casts `headers['content-type']` to `String?` inside `Options.compose`.
    if (key == Headers.contentTypeHeader) {
      result[key] = values.join(', ');
    } else if (values.length == 1) {
      result[key] = values.first;
    } else {
      result[key] = List<String>.of(values);
    }
  }

  return result;
}
