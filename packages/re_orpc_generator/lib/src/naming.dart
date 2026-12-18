/// Names a generated member can't take: Dart's reserved words, the members
/// every object has, and the extension types' own members.
const Set<String> _reserved = {
  'assert',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'default',
  'do',
  'else',
  'enum',
  'extends',
  'false',
  'final',
  'finally',
  'for',
  'if',
  'in',
  'is',
  'new',
  'null',
  'rethrow',
  'return',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'var',
  'void',
  'while',
  'with',
  'fromValue',
  'hashCode',
  'json',
  'noSuchMethod',
  'runtimeType',
  'toString',
};

/// Names an enum constant can't take because the extension type implements
/// `String` and exposes `value` and `values`.
const Set<String> _enumReserved = {
  'allMatches',
  'codeUnitAt',
  'codeUnits',
  'compareTo',
  'contains',
  'endsWith',
  'indexOf',
  'isEmpty',
  'isNotEmpty',
  'lastIndexOf',
  'length',
  'matchAsPrefix',
  'padLeft',
  'padRight',
  'replaceAll',
  'replaceAllMapped',
  'replaceFirst',
  'replaceFirstMapped',
  'replaceRange',
  'runes',
  'split',
  'splitMapJoin',
  'startsWith',
  'substring',
  'toLowerCase',
  'toUpperCase',
  'trim',
  'trimLeft',
  'trimRight',
  'value',
  'values',
};

/// Names a procedure method on a router class can't take without shadowing
/// runtime helpers or `Object` members.
const Set<String> _methodReserved = {'callProcedure', 'streamProcedure'};

final RegExp _nonAlnum = RegExp('[^A-Za-z0-9]+');
final RegExp _nonAscii = RegExp(r'[^\x00-\x7f]', unicode: true);
final RegExp _leadingDigit = RegExp('^[0-9]');
final RegExp _leadingUnderscores = RegExp('^_+');

// A non-ASCII character becomes its own `uXXXX` word.
List<String> _words(String s) => s
    .replaceAllMapped(
      _nonAscii,
      (m) => ' u${m[0]!.runes.first.toRadixString(16).padLeft(4, '0')} ',
    )
    .split(_nonAlnum)
    .where((w) => w.isNotEmpty)
    .toList();

// Lowercases the tail of an all-caps word like `NOT` -> `Not`, keeping
// mixed-case words like `getUser` intact.
String _normalizeTail(String rest) =>
    rest == rest.toUpperCase() ? rest.toLowerCase() : rest;

String _capitalize(String w) =>
    w[0].toUpperCase() + _normalizeTail(w.substring(1));

String _escape(String identifier, {Set<String> extraReserved = const {}}) {
  if (identifier.isEmpty) return r'$';
  if (_leadingDigit.hasMatch(identifier)) return '\$$identifier';
  if (_reserved.contains(identifier) || extraReserved.contains(identifier)) {
    return '${identifier}_';
  }
  return identifier;
}

/// [s] as a lowerCamelCase member name, like `user_settings` ->
/// `userSettings`; reserved words get a `_` suffix.
String lowerCamel(String s, {Set<String> extraReserved = const {}}) {
  final words = _words(s);
  if (words.isEmpty) return r'$';
  final first = words.first;
  final head = first[0].toLowerCase() + _normalizeTail(first.substring(1));
  return _escape(
    head + words.skip(1).map(_capitalize).join(),
    extraReserved: extraReserved,
  );
}

/// [s] as an UpperCamelCase type name part, like `user_settings` ->
/// `UserSettings` and `NOT_FOUND` -> `NotFound`.
String pascal(String s) {
  final words = _words(s);
  if (words.isEmpty) return r'$';
  final name = words.map(_capitalize).join();
  return _leadingDigit.hasMatch(name) ? '\$$name' : name;
}

/// The getter name of an object field; leading underscores are dropped so the
/// member stays public.
String fieldName(String key) =>
    lowerCamel(key.replaceFirst(_leadingUnderscores, ''));

/// The method name of a procedure or getter name of a router segment.
String memberName(String segment) =>
    lowerCamel(segment, extraReserved: _methodReserved);

/// The static constant name of a string enum value.
String enumConstantName(String value) =>
    lowerCamel(value, extraReserved: _enumReserved);

/// A Dart string literal for [value] in generated code.
String stringLiteral(String value) {
  final buffer = StringBuffer("'");
  for (var i = 0; i < value.length; i++) {
    final cu = value.codeUnitAt(i);
    switch (cu) {
      case 0x5c: // \
        buffer.write(r'\\');
      case 0x27: // '
        buffer.write(r"\'");
      case 0x24: // $
        buffer.write(r'\$');
      case 0x0a: // \n
        buffer.write(r'\n');
      case 0x0d: // \r
        buffer.write(r'\r');
      case 0x09: // \t
        buffer.write(r'\t');
      default:
        if (cu < 0x20 || cu == 0x7f) {
          buffer.write(r'\x');
          buffer.write(cu.toRadixString(16).padLeft(2, '0'));
        } else {
          buffer.writeCharCode(cu);
        }
    }
  }
  buffer.write("'");
  return buffer.toString();
}
