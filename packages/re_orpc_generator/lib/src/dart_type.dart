import 'package:re_orpc_generator/src/naming.dart';

final RegExp _simpleIdent = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');

/// Tracks which private decode helpers and type decoders are referenced by the
/// emitted code so unused helpers are omitted.
final class DecodeTracker {
  /// Names of referenced `_$as*` primitive helpers, such as `'String'`.
  final Set<String> helpers = {};

  /// Names of referenced `_$decode*` functions, in first-use order.
  final List<String> decoderQueue = [];

  final Set<String> _seenDecoders = {};

  /// Marks helper `_$as[name]` as needed and returns its identifier.
  String useHelper(String name) {
    helpers.add(name);
    return '_\$as$name';
  }

  /// Marks type decoder [decoderName] as needed and returns it.
  String useDecoder(String decoderName) {
    if (_seenDecoders.add(decoderName)) {
      decoderQueue.add(decoderName);
    }
    return decoderName;
  }
}

/// A Dart type for an OpenAPI schema, with eager validation and `RPCMap`
/// input encoding.
sealed class DartType {
  const DartType();

  /// The Dart type syntax, such as `List<User>` or `String?`.
  String get code;

  /// Whether `null` is a value of this type.
  bool get isNullable;

  /// Whether sending a value of this type requires wrapping `Map`s in `RPCMap`.
  bool get needsEncode => false;

  /// Whether elements of this type need conversion instead of a `cast` view.
  bool get needsReadConversion => false;

  /// This type, accepting `null`.
  DartType get asNullable => isNullable ? this : NullableType(this);

  /// Turns a typed Dart [expr] into a wire-ready value for `RPCJsonSerializer`.
  String encode(String expr, [int depth = 0]) => expr;

  /// Reads a pre-validated raw value [raw] from an extension type's map.
  String readField(String raw, [int depth = 0]);

  /// Eagerly validates and converts `Object?` expression [raw] to this type,
  /// throwing `FormatException` on mismatch.
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]);

  /// Emits statements validating [raw] inside an object decoder; empty when
  /// every value is valid (`Object?`).
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) => '$indent${decodeExpr(raw, path, tracker, depth)};';
}

/// Unconstrained `Object?` (`{}` or `any`).
final class AnyType extends DartType {
  /// Creates the type.
  const AnyType();

  @override
  String get code => 'Object?';

  @override
  bool get isNullable => true;

  @override
  String readField(String raw, [int depth = 0]) => raw;

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => raw;

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) => '';
}

/// Procedure / stream return `void`.
final class VoidType extends DartType {
  /// Creates the type.
  const VoidType();

  @override
  String get code => 'void';

  @override
  bool get isNullable => true;

  @override
  String readField(String raw, [int depth = 0]) => raw;

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => '${tracker.useHelper('Void')}($raw)';

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) => '';
}

/// JSON `null` (`Null`).
final class NullType extends DartType {
  /// Creates the type.
  const NullType();

  @override
  String get code => 'Null';

  @override
  bool get isNullable => true;

  @override
  String readField(String raw, [int depth = 0]) => '$raw as Null';

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => '${tracker.useHelper('Null')}($raw, ${stringLiteral(path)})';
}

/// A native wire type checked by `is T`: `String`, `bool`, `int`, `DateTime`,
/// `BigInt`, `Uri`, or `Object`.
final class PrimitiveType extends DartType {
  /// Creates the type.
  const PrimitiveType(this.name, this.helperName);

  /// `String`.
  static const string = PrimitiveType('String', 'String');

  /// `bool`.
  static const boolean = PrimitiveType('bool', 'Bool');

  /// `int`.
  static const integer = PrimitiveType('int', 'Int');

  /// `DateTime`.
  static const dateTime = PrimitiveType('DateTime', 'DateTime');

  /// `BigInt`.
  static const bigInt = PrimitiveType('BigInt', 'BigInt');

  /// `Uri`.
  static const uri = PrimitiveType('Uri', 'Uri');

  /// Non-null `Object`.
  static const object = PrimitiveType('Object', 'Object');

  /// The Dart type name.
  final String name;

  /// Suffix of the `_$as<helperName>` validation helper.
  final String helperName;

  @override
  String get code => name;

  @override
  bool get isNullable => false;

  @override
  String readField(String raw, [int depth = 0]) => '$raw as $name';

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => '${tracker.useHelper(helperName)}($raw, ${stringLiteral(path)})';
}

/// JSON `number`, decoded from `int` or `double` via `(x as num).toDouble()`.
final class DoubleType extends DartType {
  /// Creates the type.
  const DoubleType();

  @override
  String get code => 'double';

  @override
  bool get isNullable => false;

  @override
  bool get needsReadConversion => true;

  @override
  String readField(String raw, [int depth = 0]) => '($raw as num).toDouble()';

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => '${tracker.useHelper('Double')}($raw, ${stringLiteral(path)})';
}

/// An open string enum extension type (`extension type const Foo._(String)`).
final class EnumType extends DartType {
  /// Creates the type; [declaredName] is the underlying declaration when [name]
  /// is a `typedef`.
  const EnumType(this.name, {String? declaredName})
    : declaredName = declaredName ?? name;

  /// The emitted Dart type name (declared type or `typedef` alias).
  final String name;

  /// The underlying extension type declaration name.
  final String declaredName;

  @override
  String get code => name;

  @override
  bool get isNullable => false;

  @override
  String readField(String raw, [int depth = 0]) => '$raw as $name';

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) =>
      '$declaredName._(${tracker.useHelper('String')}($raw, ${stringLiteral(path)}))';

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) => '$indent${tracker.useHelper('String')}($raw, ${stringLiteral(path)});';
}

/// A generated object or discriminated-union extension type over
/// `Map<String, Object?>`.
final class ObjectType extends DartType {
  /// Creates the type; [declaredName] is the underlying declaration when [name]
  /// is a `typedef`.
  const ObjectType(this.name, this.decoderName, {String? declaredName})
    : declaredName = declaredName ?? name;

  /// The emitted Dart type name (declared type or `typedef` alias).
  final String name;

  /// The underlying extension type declaration name.
  final String declaredName;

  /// The private eager decoder function name, such as `_$decodeUser`.
  final String decoderName;

  @override
  String get code => name;

  @override
  bool get isNullable => false;

  @override
  String readField(String raw, [int depth = 0]) =>
      '$name.fromValue($raw as Map<String, Object?>)';

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) => '${tracker.useDecoder(decoderName)}($raw)';
}

/// [inner], accepting `null`.
final class NullableType extends DartType {
  /// Creates the type.
  const NullableType(this.inner);

  /// The underlying non-nullable type.
  final DartType inner;

  @override
  String get code => '${inner.code}?';

  @override
  bool get isNullable => true;

  @override
  bool get needsEncode => inner.needsEncode;

  @override
  bool get needsReadConversion => inner.needsReadConversion;

  @override
  String encode(String expr, [int depth = 0]) {
    if (!inner.needsEncode) return expr;
    if (_simpleIdent.hasMatch(expr)) {
      return '$expr == null ? null : ${inner.encode(expr, depth)}';
    }
    final v = 'n$depth';
    return 'switch ($expr) { final $v? => ${inner.encode(v, depth + 1)}, '
        'null => null }';
  }

  @override
  String readField(String raw, [int depth = 0]) {
    if (inner is DoubleType) {
      return '($raw as num?)?.toDouble()';
    }
    if (inner is PrimitiveType || inner is EnumType) {
      return '$raw as $code';
    }
    if (inner is ObjectType) {
      return '$raw as $code';
    }
    if (_simpleIdent.hasMatch(raw)) {
      return '$raw == null ? null : ${inner.readField(raw, depth)}';
    }
    final v = 'n$depth';
    return 'switch ($raw) { final $v? => ${inner.readField(v, depth + 1)}, '
        'null => null }';
  }

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) {
    if (_simpleIdent.hasMatch(raw)) {
      return '$raw == null ? null : '
          '${inner.decodeExpr(raw, path, tracker, depth)}';
    }
    final v = 'n$depth';
    return 'switch ($raw) { '
        'final $v? => ${inner.decodeExpr(v, path, tracker, depth + 1)}, '
        'null => null }';
  }

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) {
    if (_simpleIdent.hasMatch(raw)) {
      final body = inner.validateStmt(
        raw,
        path,
        tracker,
        indent: '$indent  ',
        depth: depth,
      );
      if (body.isEmpty) return '';
      return '${indent}if ($raw != null) {\n$body\n$indent}';
    }
    final v = 'n$depth';
    final body = inner.validateStmt(
      v,
      path,
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    if (body.isEmpty) return '';
    return '${indent}if ($raw case final $v?) {\n$body\n$indent}';
  }
}

/// A homogeneous JSON array (`List<T>`).
final class ListType extends DartType {
  /// Creates the type.
  const ListType(this.element);

  /// The element type.
  final DartType element;

  @override
  String get code => 'List<${element.code}>';

  @override
  bool get isNullable => false;

  @override
  bool get needsEncode => element.needsEncode;

  @override
  bool get needsReadConversion => element is! AnyType;

  @override
  String encode(String expr, [int depth = 0]) {
    if (!element.needsEncode) return expr;
    final e = 'e$depth';
    return '<Object?>[for (final $e in $expr) '
        '${element.encode(e, depth + 1)}]';
  }

  @override
  String readField(String raw, [int depth = 0]) {
    if (element is AnyType) return '$raw as List<Object?>';
    if (!element.needsReadConversion) {
      return '($raw as List<Object?>).cast<${element.code}>()';
    }
    final e = 'e$depth';
    return '<${element.code}>[for (final $e in $raw as List<Object?>) '
        '${element.readField(e, depth + 1)}]';
  }

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) {
    final listExpr =
        '${tracker.useHelper('List')}($raw, ${stringLiteral(path)})';
    if (element is AnyType) return listExpr;
    final e = 'e$depth';
    return '<${element.code}>[for (final $e in $listExpr) '
        '${element.decodeExpr(e, '$path[]', tracker, depth + 1)}]';
  }

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) {
    final listExpr =
        '${tracker.useHelper('List')}($raw, ${stringLiteral(path)})';
    if (element is AnyType) return '$indent$listExpr;';
    final e = 'e$depth';
    final body = element.validateStmt(
      e,
      '$path[]',
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    if (body.isEmpty) return '$indent$listExpr;';
    return '${indent}for (final $e in $listExpr) {\n$body\n$indent}';
  }
}

/// `x-native-type: "set"` (`Set<T>`).
final class SetType extends DartType {
  /// Creates the type.
  const SetType(this.element);

  /// The element type.
  final DartType element;

  @override
  String get code => 'Set<${element.code}>';

  @override
  bool get isNullable => false;

  @override
  bool get needsEncode => element.needsEncode;

  @override
  bool get needsReadConversion => element is! AnyType;

  @override
  String encode(String expr, [int depth = 0]) {
    if (!element.needsEncode) return expr;
    final e = 'e$depth';
    return '<Object?>{for (final $e in $expr) '
        '${element.encode(e, depth + 1)}}';
  }

  @override
  String readField(String raw, [int depth = 0]) {
    if (element is AnyType) return '$raw as Set<Object?>';
    if (!element.needsReadConversion) {
      return '($raw as Set<Object?>).cast<${element.code}>()';
    }
    final e = 'e$depth';
    return '<${element.code}>{for (final $e in $raw as Set<Object?>) '
        '${element.readField(e, depth + 1)}}';
  }

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) {
    final setExpr = '${tracker.useHelper('Set')}($raw, ${stringLiteral(path)})';
    if (element is AnyType) return setExpr;
    final e = 'e$depth';
    return '<${element.code}>{for (final $e in $setExpr) '
        '${element.decodeExpr(e, '$path[]', tracker, depth + 1)}}';
  }

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) {
    final setExpr = '${tracker.useHelper('Set')}($raw, ${stringLiteral(path)})';
    if (element is AnyType) return '$indent$setExpr;';
    final e = 'e$depth';
    final body = element.validateStmt(
      e,
      '$path[]',
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    if (body.isEmpty) return '$indent$setExpr;';
    return '${indent}for (final $e in $setExpr) {\n$body\n$indent}';
  }
}

/// An object record (`additionalProperties`, `Map<String, V>`).
final class RecordMapType extends DartType {
  /// Creates the type.
  const RecordMapType(this.value);

  /// The value type.
  final DartType value;

  @override
  String get code => 'Map<String, ${value.code}>';

  @override
  bool get isNullable => false;

  @override
  bool get needsEncode => value.needsEncode;

  @override
  bool get needsReadConversion => value is! AnyType;

  @override
  String encode(String expr, [int depth = 0]) {
    if (!value.needsEncode) return expr;
    final k = 'k$depth';
    final v = 'v$depth';
    return '<String, Object?>{for (final MapEntry(key: $k, value: $v) '
        'in $expr.entries) $k: ${value.encode(v, depth + 1)}}';
  }

  @override
  String readField(String raw, [int depth = 0]) {
    if (value is AnyType) return '$raw as Map<String, Object?>';
    if (!value.needsReadConversion) {
      return '($raw as Map<String, Object?>).cast<String, ${value.code}>()';
    }
    final k = 'k$depth';
    final v = 'v$depth';
    return '<String, ${value.code}>{for (final MapEntry(key: $k, value: $v) '
        'in ($raw as Map<String, Object?>).entries) '
        '$k: ${value.readField(v, depth + 1)}}';
  }

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) {
    final mapExpr = '${tracker.useHelper('Map')}($raw, ${stringLiteral(path)})';
    if (value is AnyType) return mapExpr;
    final k = 'k$depth';
    final v = 'v$depth';
    return '<String, ${value.code}>{for (final MapEntry(key: $k, value: $v) '
        'in $mapExpr.entries) '
        '$k: ${value.decodeExpr(v, '$path.*', tracker, depth + 1)}}';
  }

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) {
    final mapExpr = '${tracker.useHelper('Map')}($raw, ${stringLiteral(path)})';
    if (value is AnyType) return '$indent$mapExpr;';
    final v = 'v$depth';
    final body = value.validateStmt(
      v,
      '$path.*',
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    if (body.isEmpty) return '$indent$mapExpr;';
    return '${indent}for (final MapEntry(value: $v) in $mapExpr.entries) {\n'
        '$body\n$indent}';
  }
}

/// `x-native-type: "map"` (`Map<K, V>` in Dart, wrapped as `RPCMap` on wire).
final class RpcMapType extends DartType {
  /// Creates the type.
  const RpcMapType(this.key, this.value);

  /// The key type.
  final DartType key;

  /// The value type.
  final DartType value;

  @override
  String get code => 'Map<${key.code}, ${value.code}>';

  @override
  bool get isNullable => false;

  @override
  bool get needsEncode => true;

  @override
  bool get needsReadConversion => key is! AnyType || value is! AnyType;

  @override
  String encode(String expr, [int depth = 0]) {
    if (!key.needsEncode && !value.needsEncode) {
      return 'RPCMap($expr)';
    }
    final k = 'k$depth';
    final v = 'v$depth';
    return 'RPCMap(<Object?, Object?>{for (final MapEntry(key: $k, value: $v) '
        'in $expr.entries) ${key.encode(k, depth + 1)}: '
        '${value.encode(v, depth + 1)}})';
  }

  @override
  String readField(String raw, [int depth = 0]) {
    if (!key.needsReadConversion && !value.needsReadConversion) {
      return '($raw as RPCMap<Object?, Object?>).cast<${key.code}, ${value.code}>()';
    }
    final k = 'k$depth';
    final v = 'v$depth';
    return '<${key.code}, ${value.code}>{'
        'for (final MapEntry(key: $k, value: $v) '
        'in ($raw as RPCMap<Object?, Object?>).entries) '
        '${key.readField(k, depth + 1)}: ${value.readField(v, depth + 1)}}';
  }

  @override
  String decodeExpr(
    String raw,
    String path,
    DecodeTracker tracker, [
    int depth = 0,
  ]) {
    final mapExpr =
        '${tracker.useHelper('RpcMap')}($raw, ${stringLiteral(path)})';
    if (key is AnyType && value is AnyType) {
      return 'Map<Object?, Object?>.of($mapExpr)';
    }
    final k = 'k$depth';
    final v = 'v$depth';
    return '<${key.code}, ${value.code}>{'
        'for (final MapEntry(key: $k, value: $v) in $mapExpr.entries) '
        '${key.decodeExpr(k, '$path.key', tracker, depth + 1)}: '
        '${value.decodeExpr(v, '$path.value', tracker, depth + 1)}}';
  }

  @override
  String validateStmt(
    String raw,
    String path,
    DecodeTracker tracker, {
    String indent = '  ',
    int depth = 0,
  }) {
    final mapExpr =
        '${tracker.useHelper('RpcMap')}($raw, ${stringLiteral(path)})';
    final k = 'k$depth';
    final v = 'v$depth';
    final keyStmt = key.validateStmt(
      k,
      '$path.key',
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    final valueStmt = value.validateStmt(
      v,
      '$path.value',
      tracker,
      indent: '$indent  ',
      depth: depth + 1,
    );
    if (keyStmt.isEmpty && valueStmt.isEmpty) return '$indent$mapExpr;';
    final pattern = [
      if (keyStmt.isNotEmpty) 'key: $k',
      if (valueStmt.isNotEmpty) 'value: $v',
    ].join(', ');
    final body = [
      if (keyStmt.isNotEmpty) keyStmt,
      if (valueStmt.isNotEmpty) valueStmt,
    ].join('\n');
    return '${indent}for (final MapEntry($pattern) in $mapExpr.entries) {\n'
        '$body\n$indent}';
  }
}

/// Emits only the `_$as*` helper functions recorded in [tracker].
List<String> emitDecodeHelpers(DecodeTracker tracker) {
  final out = <String>[];
  const definitions = <String, String>{
    'Any': 'Object? _\$asAny(Object? value) => value;',
    'Void': 'void _\$asVoid(Object? _) {}',
    'Null':
        'Null _\$asNull(Object? value, String path) => value == null '
        "? null : throw FormatException('Expected null at \$path');",
    'String':
        'String _\$asString(Object? value, String path) => value is String '
        "? value : throw FormatException('Expected String at \$path');",
    'Bool':
        'bool _\$asBool(Object? value, String path) => value is bool '
        "? value : throw FormatException('Expected bool at \$path');",
    'Int':
        'int _\$asInt(Object? value, String path) => value is int '
        "? value : throw FormatException('Expected int at \$path');",
    'Double':
        'double _\$asDouble(Object? value, String path) => value is num '
        "? value.toDouble() : throw FormatException('Expected double at \$path');",
    'DateTime':
        'DateTime _\$asDateTime(Object? value, String path) => '
        'value is DateTime ? value : '
        "throw FormatException('Expected DateTime at \$path');",
    'BigInt':
        'BigInt _\$asBigInt(Object? value, String path) => value is BigInt '
        "? value : throw FormatException('Expected BigInt at \$path');",
    'Uri':
        'Uri _\$asUri(Object? value, String path) => value is Uri '
        "? value : throw FormatException('Expected Uri at \$path');",
    'Object':
        'Object _\$asObject(Object? value, String path) => value != null '
        "? value : throw FormatException('Expected Object at \$path');",
    'List':
        'List<Object?> _\$asList(Object? value, String path) => '
        'value is List<Object?> ? value : '
        "throw FormatException('Expected List at \$path');",
    'Set':
        'Set<Object?> _\$asSet(Object? value, String path) => '
        'value is Set<Object?> ? value : '
        "throw FormatException('Expected Set at \$path');",
    'Map':
        'Map<String, Object?> _\$asMap(Object? value, String path) => '
        'value is Map<String, Object?> ? value : '
        "throw FormatException('Expected Map at \$path');",
    'RpcMap':
        'RPCMap<Object?, Object?> _\$asRpcMap(Object? value, String path) => '
        'value is RPCMap<Object?, Object?> ? value : '
        "throw FormatException('Expected RPCMap at \$path');",
  };
  for (final MapEntry(:key, :value) in definitions.entries) {
    if (tracker.helpers.contains(key)) {
      out.add(value);
    }
  }
  return out;
}
