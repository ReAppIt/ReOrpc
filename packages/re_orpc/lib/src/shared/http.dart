/// Encodes a URI component without throwing; lone surrogates become U+FFFD.
String safeEncodeURIComponent(String value) {
  return Uri.encodeComponent(value);
}

/// Decodes a percent-encoded URI component, returning [value] unchanged if malformed.
String safeDecodeURIComponent(String value) {
  if (!value.contains('%')) {
    return value;
  }

  try {
    return Uri.decodeComponent(value);
  } on ArgumentError {
    return value;
  } on FormatException {
    return value;
  }
}

/// Converts procedure [path] segments into a leading-slash HTTP path with each
/// segment percent-encoded.
String pathToHttpPath(List<String> path) {
  return '/${path.map(safeEncodeURIComponent).join('/')}';
}

/// Joins two leading-slash HTTP paths, stripping at most one trailing slash from [a].
String mergeHttpPath(String a, String b) {
  final prefix = a.endsWith('/') ? a.substring(0, a.length - 1) : a;
  return '$prefix$b';
}
