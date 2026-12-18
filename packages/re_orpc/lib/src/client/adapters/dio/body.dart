import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show ResponseBody;
import 'package:meta/meta.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';
import 'package:re_orpc/src/undefined.dart';

final _bodyUsed = Expando<bool>('reOrpcDioBodyUsed');

/// Converts a standard request [body] and [headers] into a Dio body and updated headers.
///
/// Drops `content-type` when [body] is [undefined], otherwise JSON-encodes [body].
(Object? body, StandardHeaders headers) toDioBody(
  Object? body,
  StandardHeaders headers,
) {
  final nextHeaders = <String, List<String>>{
    for (final entry in headers.entries)
      entry.key.toLowerCase(): List<String>.of(entry.value),
  };

  nextHeaders.remove('standard-server');
  nextHeaders.remove('content-length');

  if (body == undefined) {
    nextHeaders.remove('content-type');
    return (null, nextHeaders);
  }

  nextHeaders.putIfAbsent('content-type', () => ['application/json']);
  final requiredHint = getRequiredStandardBodyHint(
    StandardBodyHint.json,
    nextHeaders,
  );
  if (requiredHint != null) {
    nextHeaders['standard-server'] = [requiredHint.headerValue];
  }

  return (jsonEncode(body), nextHeaders);
}

/// Decodes a Dio [responseBody] into a standard body using [headers] or [hint].
///
/// Throws [StateError] if called more than once for a non-empty body hint.
Future<Object?> toStandardBody(
  ResponseBody responseBody,
  StandardHeaders headers, {
  StandardBodyHint? hint,
  Duration? eventStreamIdleTimeout,
  void Function()? onClose,
  @internal StreamPauseController? pauseController,
}) async {
  final effectiveHint = hint ?? resolveStandardBodyHint(headers);

  if (effectiveHint == StandardBodyHint.none) {
    return undefined;
  }

  if (_bodyUsed[responseBody] == true) {
    throw StateError('Failed to read body: body stream already read');
  }
  _bodyUsed[responseBody] = true;

  switch (effectiveHint) {
    case StandardBodyHint.none:
      return undefined;

    case StandardBodyHint.json:
      final text = await _readUtf8(responseBody.stream);
      return parseEmptyableJson(text);

    case StandardBodyHint.eventStream:
      return toAsyncIteratorObject(
        responseBody.stream,
        idleTimeout: eventStreamIdleTimeout,
        onClose: onClose,
        pauseController: pauseController,
      );

    case StandardBodyHint.urlSearchParams:
      return _readUtf8(responseBody.stream, allowMalformed: true);

    case StandardBodyHint.formData:
    case StandardBodyHint.file:
    case StandardBodyHint.octetStream:
      final rawContentType = flattenStandardHeader(headers['content-type']);
      final mimeType = rawContentType?.split(';').first.trim().toLowerCase();
      if (mimeType != null && mimeType.startsWith('text/')) {
        return _readUtf8(responseBody.stream, allowMalformed: true);
      }
      return _readBytes(responseBody.stream);
  }
}

Future<String> _readUtf8(
  Stream<Uint8List> stream, {
  bool allowMalformed = false,
}) async {
  final decoder = allowMalformed
      ? const Utf8Decoder(allowMalformed: true)
      : utf8.decoder;
  final buffer = StringBuffer();
  await for (final chunk in decoder.bind(stream)) {
    buffer.write(chunk);
  }
  final text = buffer.toString();
  return text.startsWith('\uFEFF') ? text.substring(1) : text;
}

Future<Uint8List> _readBytes(Stream<Uint8List> stream) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}
