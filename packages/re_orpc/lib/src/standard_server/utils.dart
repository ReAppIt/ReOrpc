import 'package:re_orpc/src/shared/http.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';

final _fallbackFilenameUnsafeCharRegex = RegExp(r'[^\x20-\x7E]|[;=]');
final _quotedStringSpecialCharRegex = RegExp(r'[\\"]');
final _quotedPairRegex = RegExp(r'\\(.)');
final _extValueReservedCharRegex = RegExp(r"['()*]");
final _extValueAllowedEscapeRegex = RegExp(r'%(7C|60|5E)');
final _extValueRegex = RegExp(r"^([^']*)'[^']*'(.*)$");
final _extValueSupportedCharsetRegex = RegExp(
  r'^(?:utf-8|us-ascii)$',
  caseSensitive: false,
);
final _contentDispositionParamRegex = RegExp(
  r'[\s;]*([^;=]*)(?:=\s*(?:"((?:\\.|[^"\\])*)"[^;]*|"[\s\S]*|([^;]*)))?',
);

final Map<String, StandardBodyHint> _bodyHintByValue = {
  for (final hint in StandardBodyHint.values) hint.headerValue: hint,
};

/// Builds a `Content-Disposition` header with ASCII fallback and RFC 8187 UTF-8 filename.
String generateContentDisposition(String filename, [String type = 'inline']) {
  final encodedFilename = filename
      .replaceAll(_fallbackFilenameUnsafeCharRegex, '_')
      .replaceAllMapped(_quotedStringSpecialCharRegex, (m) => '\\${m[0]}');

  final encodedFilenameStar = safeEncodeURIComponent(filename)
      .replaceAllMapped(
        _extValueReservedCharRegex,
        (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
      )
      .replaceAllMapped(
        _extValueAllowedEscapeRegex,
        (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)),
      );

  return '$type; filename="$encodedFilename"; filename*=utf-8\'\'$encodedFilenameStar';
}

String? _getContentDispositionParam(String contentDisposition, String name) {
  var index = 0;

  while (index < contentDisposition.length) {
    final match = _contentDispositionParamRegex.matchAsPrefix(
      contentDisposition,
      index,
    );
    if (match == null || match.end == index) {
      break;
    }

    index = match.end;
    final paramName = match.group(1) ?? '';
    final quoted = match.group(2);
    final token = match.group(3);

    if (paramName.trimRight().toLowerCase() == name) {
      if (quoted != null) {
        return quoted.replaceAllMapped(_quotedPairRegex, (m) => m.group(1)!);
      }

      final trimmed = token?.trim();
      return trimmed != null && trimmed.isNotEmpty ? trimmed : null;
    }
  }

  return null;
}

/// Extracts the filename from a `Content-Disposition` header, preferring `filename*`.
String? getFilenameFromContentDisposition(String contentDisposition) {
  final extValue = _getContentDispositionParam(contentDisposition, 'filename*');

  if (extValue != null) {
    final extValueMatch = _extValueRegex.firstMatch(extValue);
    if (extValueMatch != null) {
      final charset = extValueMatch.group(1) ?? '';
      final encodedFilename = extValueMatch.group(2) ?? '';
      if (_extValueSupportedCharsetRegex.hasMatch(charset)) {
        return safeDecodeURIComponent(encodedFilename);
      }
    } else if (extValue.isNotEmpty) {
      return safeDecodeURIComponent(extValue);
    }
  }

  return _getContentDispositionParam(contentDisposition, 'filename');
}

/// Joins a multi-value [header] with `', '`, or returns `null` when absent or empty.
String? flattenStandardHeader(List<String>? header) {
  if (header == null || header.isEmpty) {
    return null;
  }

  return header.join(', ');
}

/// Resolves how a receiver parses a body from standard [headers] alone.
StandardBodyHint resolveStandardBodyHint(StandardHeaders headers) {
  final hintValue = flattenStandardHeader(headers['standard-server']);
  if (hintValue != null) {
    final hint = _bodyHintByValue[hintValue];
    if (hint != null) {
      return hint;
    }
  }

  final rawContentType = flattenStandardHeader(headers['content-type']);
  final mimeType = rawContentType?.split(';').first.trim().toLowerCase();
  final contentLength = flattenStandardHeader(headers['content-length']);

  if (mimeType == null && (contentLength == null || contentLength == '0')) {
    return StandardBodyHint.none;
  }

  if (mimeType == 'application/json') {
    return StandardBodyHint.json;
  }

  if (mimeType == 'multipart/form-data') {
    return StandardBodyHint.formData;
  }

  if (mimeType == 'application/x-www-form-urlencoded') {
    return StandardBodyHint.urlSearchParams;
  }

  if (mimeType == 'text/event-stream') {
    return StandardBodyHint.eventStream;
  }

  if (contentLength != null) {
    return StandardBodyHint.file;
  }

  final contentDisposition = flattenStandardHeader(
    headers['content-disposition'],
  );
  if (contentDisposition != null &&
      getFilenameFromContentDisposition(contentDisposition) != null) {
    return StandardBodyHint.file;
  }

  return StandardBodyHint.octetStream;
}

/// Returns [hint] when [headers] alone would resolve to another body type, else `null`.
///
/// Any existing `standard-server` header in [headers] is ignored.
StandardBodyHint? getRequiredStandardBodyHint(
  StandardBodyHint hint,
  StandardHeaders headers,
) {
  final resolved = resolveStandardBodyHint({
    'content-type': ?headers['content-type'],
    'content-length': ?headers['content-length'],
    'content-disposition': ?headers['content-disposition'],
  });

  return resolved == hint ? null : hint;
}

/// Cancels an unconsumed [AsyncIteratorObject] body; leaves other bodies unchanged.
Future<void> cancelStandardBody(Object? body) async {
  if (body is AsyncIteratorObject<Object?, Object?>) {
    await body.cancel();
  }
}

/// Lower-cases the names in [headers], joining the values of names that differ
/// only by case.
StandardHeaders normalizeStandardHeaders(Map<String, List<String>> headers) {
  final normalized = <String, List<String>>{};
  for (final MapEntry(:key, :value) in headers.entries) {
    (normalized[key.toLowerCase()] ??= []).addAll(value);
  }
  return normalized;
}

/// Merges two [StandardHeaders] maps, concatenating non-empty value lists for shared keys.
///
/// Keys of [a] stay in order, followed by keys present only in [b].
StandardHeaders mergeStandardHeaders(StandardHeaders a, StandardHeaders b) {
  final merged = <String, List<String>>{
    for (final entry in a.entries) entry.key: List<String>.of(entry.value),
  };

  for (final entry in b.entries) {
    final key = entry.key;
    final bValue = entry.value;

    if (!merged.containsKey(key)) {
      merged[key] = List<String>.of(bValue);
      continue;
    }

    final aValue = merged[key]!;
    if (aValue.isEmpty) {
      merged[key] = List<String>.of(bValue);
    } else if (bValue.isNotEmpty) {
      merged[key] = [...aValue, ...bValue];
    }
  }

  return merged;
}

/// Splits a relative [url] into `(pathname, search, hash)`.
(String pathname, String? search, String? hash) parseStandardUrl(String url) {
  final hashStart = url.indexOf('#');
  final searchStart = url.indexOf('?');

  final hasSearchBeforeHash =
      searchStart != -1 && (hashStart == -1 || searchStart < hashStart);
  final pathnameEnd = hasSearchBeforeHash
      ? searchStart
      : hashStart != -1
      ? hashStart
      : url.length;
  final searchEnd = hashStart != -1 ? hashStart : url.length;

  final pathname = url.substring(0, pathnameEnd);
  final search = hasSearchBeforeHash
      ? url.substring(searchStart, searchEnd)
      : null;
  final hash = hashStart != -1 ? url.substring(hashStart) : null;

  return (pathname, search, hash);
}
