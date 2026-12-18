import 'package:re_orpc_generator/src/common.dart';
import 'package:re_orpc_generator/src/dart_type.dart';
import 'package:re_orpc_generator/src/naming.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';

/// Type names the generated code cannot redeclare.
const Set<String> _takenTypeNames = {
  'BigInt',
  'ClientContext',
  'ClientLink',
  'ClientOptions',
  'DateTime',
  'Duration',
  'Error',
  'Exception',
  'FormatException',
  'Function',
  'Future',
  'Iterable',
  'List',
  'Map',
  'MapEntry',
  'Never',
  'Null',
  'ORPCApi',
  'ORPCClient',
  'ORPCClientInterceptor',
  'ORPCError',
  'ORPCStream',
  'Object',
  'RPCMap',
  'RegExp',
  'Set',
  'Stream',
  'String',
  'Symbol',
  'Type',
  'Undefined',
  'Uri',
  'bool',
  'double',
  'dynamic',
  'int',
  'num',
  'void',
};

final class _Field {
  _Field({
    required this.key,
    required this.getter,
    required this.type,
    required this.optional,
    this.literal,
  });

  final String key;
  final String getter;
  final DartType type;
  final bool optional;
  // Value of a required string `const` field, set by constructors.
  final String? literal;
}

final class _DiscriminatedVariant {
  const _DiscriminatedVariant({
    required this.tag,
    required this.object,
    this.componentName,
  });

  final String tag;
  final ObjectSchema object;
  final String? componentName;
}

/// Maps [SchemaNode]s to [DartType]s and collects generated declarations and
/// lazy eager-validation decoders.
class TypeMapper {
  /// Creates a mapper with the parsed component schemas and any already
  /// reserved top-level names (such as the root API and router classes).
  TypeMapper({
    required Map<String, SchemaNode> components,
    Iterable<String> reservedNames = const [],
  }) : _components = components {
    _usedNames.addAll(reservedNames);
    _preferComponentNames();
  }

  final Map<String, SchemaNode> _components;

  /// Generated extension type and `typedef` declarations, in declaration order.
  final List<String> declarations = [];

  final Set<String> _usedNames = {..._takenTypeNames};
  final Set<String> _usedDecoderNames = {};
  final Map<String, DartType> _componentTypes = {};
  final Set<String> _resolvingAlias = {};
  final Map<String, ObjectType> _objectsByKey = {};
  final Map<String, EnumType> _enumsByKey = {};
  final Map<String, ObjectType> _unionsByKey = {};
  final Map<String, String> _preferredObjectComponent = {};
  final Map<String, String> _preferredEnumComponent = {};
  final Map<String, String> _preferredUnionComponent = {};
  final Map<String, String Function(DecodeTracker)> _decoderBuilders = {};

  void _preferComponentNames() {
    final names = _components.keys.toList()..sort();
    // Prefer non-nullable component definitions over nullable wrappers.
    for (final name in names) {
      final schema = _components[name]!;
      if (schema is ObjectSchema) {
        _preferredObjectComponent.putIfAbsent(schema.key, () => name);
      } else if (schema is StringEnumSchema) {
        _preferredEnumComponent.putIfAbsent(schema.key, () => name);
      } else if (schema is UnionSchema) {
        final flat = _flattenUnion(schema.members);
        if (flat.any((m) => m is NullSchema)) continue;
        if (flat.length > 1) {
          if (_stringLiterals(flat) case final values?) {
            _preferredEnumComponent.putIfAbsent(_enumKey(values), () => name);
          } else if (_discriminatedVariants(flat) != null) {
            _preferredUnionComponent.putIfAbsent(
              UnionSchema(flat).key,
              () => name,
            );
          }
        }
      }
    }
    for (final name in names) {
      final schema = _components[name]!;
      if (schema is! UnionSchema) continue;
      final nonNull = _flattenUnion(
        schema.members,
      ).where((m) => m is! NullSchema).toList();
      if (nonNull.length == 1) {
        final single = nonNull.single;
        if (single is ObjectSchema) {
          _preferredObjectComponent.putIfAbsent(single.key, () => name);
        } else if (single is StringEnumSchema) {
          _preferredEnumComponent.putIfAbsent(single.key, () => name);
        }
      } else if (nonNull.length > 1) {
        if (_stringLiterals(nonNull) case final values?) {
          _preferredEnumComponent.putIfAbsent(_enumKey(values), () => name);
        } else if (_discriminatedVariants(nonNull) != null) {
          _preferredUnionComponent.putIfAbsent(
            UnionSchema(nonNull).key,
            () => name,
          );
        }
      }
    }
  }

  /// Reserves a unique top-level type name based on [candidate].
  String reserveName(String candidate) {
    final base = candidate.isEmpty ? r'$Type' : candidate;
    var name = base;
    for (var i = 2; _usedNames.contains(name); i++) {
      name = '$base$i';
    }
    _usedNames.add(name);
    return name;
  }

  /// Reserves a unique private decoder function name for [base].
  String reserveDecoderName(String base) {
    final root = '_\$decode$base';
    var name = root;
    for (var i = 2; !_usedDecoderNames.add(name); i++) {
      name = '$root$i';
    }
    return name;
  }

  /// Emits every object/union decoder function transitively referenced by
  /// [tracker].
  List<String> emitReferencedDecoders(DecodeTracker tracker) {
    final emitted = <String>[];
    for (var i = 0; i < tracker.decoderQueue.length; i++) {
      final decoderName = tracker.decoderQueue[i];
      final builder = _decoderBuilders[decoderName];
      if (builder != null) {
        emitted.add(builder(tracker));
      }
    }
    return emitted;
  }

  /// Maps [schema] to a [DartType]; [context] names any anonymous type it
  /// declares.
  DartType map(SchemaNode schema, String context) => switch (schema) {
    AnySchema() => const AnyType(),
    NullSchema() => const NullType(),
    StringSchema() => PrimitiveType.string,
    BoolSchema() => PrimitiveType.boolean,
    IntSchema() => PrimitiveType.integer,
    NumberSchema() => const DoubleType(),
    DateSchema() => PrimitiveType.dateTime,
    BigIntSchema() => PrimitiveType.bigInt,
    UriSchema() => PrimitiveType.uri,
    LiteralSchema(:final value, :final isNumber) => _literalType(
      value,
      isNumber: isNumber,
    ),
    StringEnumSchema(:final values) => _enumType(values, context),
    ArraySchema(:final items) => ListType(map(items, '${context}Item')),
    TupleSchema() => const ListType(AnyType()),
    SetSchema(:final items) => SetType(map(items, '${context}Item')),
    RpcMapSchema(:final keySchema, :final valueSchema) => RpcMapType(
      map(keySchema, '${context}Key'),
      map(valueSchema, '${context}Value'),
    ),
    RecordSchema(:final values) => RecordMapType(
      map(values, '${context}Value'),
    ),
    final ObjectSchema object => _objectType(object, context),
    final UnionSchema union => _unionType(union, context),
    RefSchema(:final name) => _refType(name),
  };

  static DartType _literalType(Object value, {required bool isNumber}) =>
      switch (value) {
        String() => PrimitiveType.string,
        int() => isNumber ? const DoubleType() : PrimitiveType.integer,
        double() => const DoubleType(),
        bool() => PrimitiveType.boolean,
        _ => PrimitiveType.object,
      };

  static DartType _unwrapNullable(DartType type) =>
      type is NullableType ? type.inner : type;

  ObjectType _aliasObject(ObjectType target, String context) {
    if (context == target.name) return target;
    final alias = reserveName(context);
    declarations.add(
      '/// Alias for [${target.name}].\ntypedef $alias = ${target.name};',
    );
    return ObjectType(
      alias,
      target.decoderName,
      declaredName: target.declaredName,
    );
  }

  EnumType _aliasEnum(EnumType target, String context) {
    if (context == target.name) return target;
    final alias = reserveName(context);
    declarations.add(
      '/// Alias for [${target.name}].\ntypedef $alias = ${target.name};',
    );
    return EnumType(alias, declaredName: target.declaredName);
  }

  DartType _refType(String componentName) {
    final existing = _componentTypes[componentName];
    if (existing != null) return existing;

    final target = _components[componentName];
    if (target == null) return const AnyType();

    final preferred = pascal(componentName);
    if (target is ObjectSchema) {
      final byKey = _objectsByKey[target.key];
      if (byKey != null) {
        final aliased = _aliasObject(byKey, preferred);
        _componentTypes[componentName] = aliased;
        return aliased;
      }
      return _declareObject(
        target,
        reserveName(preferred),
        componentName: componentName,
      );
    }

    if (target is StringEnumSchema) {
      final byKey = _enumsByKey[target.key];
      final enumType = byKey != null
          ? _aliasEnum(byKey, preferred)
          : _declareEnum(target.values, reserveName(preferred));
      _componentTypes[componentName] = enumType;
      return enumType;
    }

    if (target is UnionSchema) {
      final flat = _flattenUnion(target.members);
      final nonNull = flat.where((m) => m is! NullSchema).toList();
      final hasNull = nonNull.length != flat.length;
      DartType wrap(DartType t) => hasNull ? t.asNullable : t;

      if (nonNull.length == 1) {
        final single = nonNull.single;
        if (single is ObjectSchema) {
          final byKey = _objectsByKey[single.key];
          final base = byKey != null
              ? _aliasObject(byKey, preferred)
              : _declareObject(
                  single,
                  reserveName(preferred),
                  componentName: componentName,
                  nullableComponent: hasNull,
                );
          final result = wrap(base);
          _componentTypes[componentName] = result;
          return result;
        }
        if (single is StringEnumSchema) {
          final byKey = _enumsByKey[single.key];
          final base = byKey != null
              ? _aliasEnum(byKey, preferred)
              : _declareEnum(single.values, reserveName(preferred));
          final result = wrap(base);
          _componentTypes[componentName] = result;
          return result;
        }
      } else if (nonNull.length > 1) {
        if (_stringLiterals(nonNull) case final values?) {
          final key = _enumKey(values);
          final byKey = _enumsByKey[key];
          final base = byKey != null
              ? _aliasEnum(byKey, preferred)
              : _declareEnum(values, reserveName(preferred));
          final result = wrap(base);
          _componentTypes[componentName] = result;
          return result;
        }
        if (_discriminatedVariants(nonNull) case final union?) {
          final key = UnionSchema(nonNull).key;
          final byKey = _unionsByKey[key];
          final base = byKey != null
              ? _aliasObject(byKey, preferred)
              : _declareDiscriminatedUnion(
                  union,
                  nonNull,
                  reserveName(preferred),
                  componentName: componentName,
                  nullableComponent: hasNull,
                );
          final result = wrap(base);
          _componentTypes[componentName] = result;
          return result;
        }
      }
    }

    if (!_resolvingAlias.add(componentName)) {
      return const AnyType();
    }
    try {
      final mapped = map(target, preferred);
      _componentTypes[componentName] = mapped;
      return mapped;
    } finally {
      _resolvingAlias.remove(componentName);
    }
  }

  ObjectType _objectType(ObjectSchema object, String context) {
    final existing = _objectsByKey[object.key];
    if (existing != null) return _aliasObject(existing, context);
    final preferredComponent = _preferredObjectComponent[object.key];
    if (preferredComponent != null) {
      final resolved = _unwrapNullable(_refType(preferredComponent));
      if (resolved is ObjectType) return _aliasObject(resolved, context);
    }
    return _declareObject(object, reserveName(context));
  }

  ObjectType _declareObject(
    ObjectSchema object,
    String name, {
    String? implementsName,
    String? componentName,
    bool nullableComponent = false,
  }) {
    final decoderName = reserveDecoderName(name);
    final type = ObjectType(name, decoderName);
    // Register before mapping fields so recursive $ref cycles terminate.
    if (componentName != null) {
      _componentTypes[componentName] = nullableComponent
          ? type.asNullable
          : type;
    }
    _objectsByKey.putIfAbsent(object.key, () => type);

    final fields = <_Field>[];
    final usedGetters = <String>{};
    for (final MapEntry(:key, value: field) in object.fields.entries) {
      var getter = fieldName(key);
      while (!usedGetters.add(getter)) {
        getter = '\$$getter';
      }
      final fieldType = map(field.schema, '$name${pascal(key)}');
      final literal =
          field.required &&
              field.schema is LiteralSchema &&
              (field.schema as LiteralSchema).value is String
          ? (field.schema as LiteralSchema).value as String
          : null;
      fields.add(
        _Field(
          key: key,
          getter: getter,
          type: fieldType,
          optional: !field.required,
          literal: literal,
        ),
      );
    }

    declarations.add(
      _emitObject(
        name,
        fields,
        implementsName: implementsName,
        description: object.description,
      ),
    );
    _decoderBuilders[decoderName] = (tracker) =>
        _emitObjectDecoder(name, decoderName, fields, tracker);
    return type;
  }

  static String _emitObject(
    String name,
    List<_Field> fields, {
    String? implementsName,
    String? description,
  }) {
    final buffer = StringBuffer();
    if (description != null && description.trim().isNotEmpty) {
      buffer.writeln(formatDocComment(description));
    } else {
      buffer.writeln('/// `$name` payload.');
    }
    buffer
      ..write('extension type $name.fromValue(Map<String, Object?> json)')
      ..writeln(
        implementsName == null ? ' {' : ' implements $implementsName {',
      );

    final params = <String>[];
    final entries = <String>[];
    for (final field in fields) {
      final key = stringLiteral(field.key);
      final literal = field.literal;
      if (literal != null) {
        entries.add('$key: ${stringLiteral(literal)}');
      } else if (field.optional && field.type.isNullable) {
        final inner = field.type is NullableType
            ? (field.type as NullableType).inner
            : field.type;
        params.add('({${field.type.code} value})? ${field.getter}');
        final valueExpr = inner.needsEncode
            ? 'switch (${field.getter}.value) '
                  '{ final v? => ${inner.encode('v')}, null => null }'
            : '${field.getter}.value';
        entries.add('if (${field.getter} != null) $key: $valueExpr');
      } else if (field.optional) {
        params.add('${field.type.code}? ${field.getter}');
        if (field.type.needsEncode) {
          entries.add(
            'if (${field.getter} != null) '
            '$key: ${field.type.encode(field.getter)}',
          );
        } else {
          entries.add('$key: ?${field.getter}');
        }
      } else {
        params.add('required ${field.type.code} ${field.getter}');
        entries.add('$key: ${field.type.encode(field.getter)}');
      }
    }

    buffer.writeln('  /// Creates a [$name].');
    if (params.isEmpty) {
      buffer.writeln(
        '  const $name() : json = const <String, Object?>{${entries.join(', ')}};',
      );
    } else {
      buffer.writeln(
        '  $name({${params.join(', ')}}) : '
        'json = <String, Object?>{${entries.join(', ')}};',
      );
    }

    for (final field in fields) {
      final keyLit = stringLiteral(field.key);
      final raw = 'json[$keyLit]';
      buffer
        ..writeln()
        ..writeln('  /// The `${field.key}` field.');
      if (field.optional && field.type.isNullable) {
        buffer.writeln(
          '  ({${field.type.code} value})? get ${field.getter} => '
          'json.containsKey($keyLit) '
          '? (value: ${field.type.asNullable.readField(raw)}) : null;',
        );
      } else if (field.optional) {
        final type = field.type.asNullable;
        buffer.writeln(
          '  ${type.code} get ${field.getter} => ${type.readField(raw)};',
        );
      } else {
        buffer.writeln(
          '  ${field.type.code} get ${field.getter} => '
          '${field.type.readField(raw)};',
        );
      }
    }

    buffer
      ..writeln()
      ..writeln('  /// Any field of the raw object.')
      ..writeln('  Object? operator [](String key) => json[key];')
      ..write('}');
    return buffer.toString();
  }

  static String _emitObjectDecoder(
    String name,
    String decoderName,
    List<_Field> fields,
    DecodeTracker tracker,
  ) {
    final mapHelper = tracker.useHelper('Map');
    final buffer = StringBuffer()
      ..writeln('$name $decoderName(Object? value) {')
      ..writeln('  final map = $mapHelper(value, ${stringLiteral(name)});');
    for (final field in fields) {
      final keyLit = stringLiteral(field.key);
      final raw = 'map[$keyLit]';
      final fieldPath = '$name.${field.key}';
      final literal = field.literal;
      if (literal != null) {
        final strHelper = tracker.useHelper('String');
        buffer
          ..writeln(
            '  if ($strHelper($raw, ${stringLiteral(fieldPath)}) != '
            '${stringLiteral(literal)}) {',
          )
          ..writeln(
            '    throw const FormatException('
            '${stringLiteral('Expected ${stringLiteral(literal)} at $fieldPath')});',
          )
          ..writeln('  }');
        continue;
      }
      final effective = field.optional ? field.type.asNullable : field.type;
      final stmt = effective.validateStmt(raw, fieldPath, tracker);
      if (stmt.isNotEmpty) {
        buffer.writeln(stmt);
      }
    }
    buffer
      ..writeln('  return $name.fromValue(map);')
      ..write('}');
    return buffer.toString();
  }

  List<SchemaNode> _flattenUnion(List<SchemaNode> members) => [
    for (final m in members)
      if (m is UnionSchema) ..._flattenUnion(m.members) else m,
  ];

  static String _enumKey(List<String> values) => StringEnumSchema(values).key;

  static List<String>? _stringLiterals(List<SchemaNode> members) {
    final out = <String>[];
    for (final m in members) {
      if (m is LiteralSchema && m.value is String) {
        out.add(m.value as String);
      } else if (m is StringEnumSchema) {
        out.addAll(m.values);
      } else {
        return null;
      }
    }
    return out.isEmpty ? null : out;
  }

  EnumType _enumType(List<String> values, String context) {
    final key = _enumKey(values);
    final existing = _enumsByKey[key];
    if (existing != null) return _aliasEnum(existing, context);
    final preferredComponent = _preferredEnumComponent[key];
    if (preferredComponent != null) {
      final resolved = _unwrapNullable(_refType(preferredComponent));
      if (resolved is EnumType) return _aliasEnum(resolved, context);
    }
    return _declareEnum(values, reserveName(context));
  }

  EnumType _declareEnum(List<String> values, String name) {
    final key = _enumKey(values);
    final type = EnumType(name);
    _enumsByKey.putIfAbsent(key, () => type);

    final constants = <String>{};
    final buffer = StringBuffer()
      ..writeln('/// Open string enum `$name`.')
      ..writeln(
        'extension type const $name._(String value) implements String {',
      );
    for (final value in values) {
      var constant = enumConstantName(value);
      while (!constants.add(constant)) {
        constant = '\$$constant';
      }
      buffer
        ..writeln('  /// The `$value` value.')
        ..writeln(
          '  static const $constant = $name._(${stringLiteral(value)});',
        );
    }
    buffer
      ..writeln()
      ..writeln('  /// The values this version of the API knows.')
      ..writeln('  static const values = <$name>[${constants.join(', ')}];')
      ..write('}');
    declarations.add(buffer.toString());
    return type;
  }

  DartType _unionType(UnionSchema union, String context) {
    final flat = _flattenUnion(union.members);
    final nonNull = flat.where((m) => m is! NullSchema).toList();
    final hasNull = nonNull.length != flat.length;
    DartType nullable(DartType type) => hasNull ? type.asNullable : type;

    if (nonNull.isEmpty) return const NullType();
    if (nonNull.length == 1) return nullable(map(nonNull.single, context));

    if (_stringLiterals(nonNull) case final values?) {
      return nullable(_enumType(values, context));
    }

    final variants = _discriminatedVariants(nonNull);
    if (variants != null) {
      final key = UnionSchema(nonNull).key;
      final existing = _unionsByKey[key];
      if (existing != null) return nullable(_aliasObject(existing, context));
      final preferredComponent = _preferredUnionComponent[key];
      if (preferredComponent != null) {
        final resolved = _unwrapNullable(_refType(preferredComponent));
        if (resolved is ObjectType) {
          return nullable(_aliasObject(resolved, context));
        }
      }
      return nullable(
        _declareDiscriminatedUnion(variants, nonNull, reserveName(context)),
      );
    }

    return nullable(_commonUnionType(nonNull));
  }

  DartType _commonUnionType(List<SchemaNode> members) {
    final kinds = <DartType>[];
    for (final m in members) {
      final simple = _simpleMemberType(m);
      if (simple == null) return PrimitiveType.object;
      kinds.add(simple);
    }
    final codes = {for (final k in kinds) k.code};
    if (codes.length == 1) return kinds.first;
    if (codes.every((c) => c == 'int' || c == 'double')) {
      return const DoubleType();
    }
    if (kinds.every((k) => k == PrimitiveType.string || k is EnumType)) {
      return PrimitiveType.string;
    }
    return PrimitiveType.object;
  }

  DartType? _simpleMemberType(SchemaNode node) => switch (node) {
    StringSchema() || StringEnumSchema() => PrimitiveType.string,
    BoolSchema() => PrimitiveType.boolean,
    IntSchema() => PrimitiveType.integer,
    NumberSchema() => const DoubleType(),
    DateSchema() => PrimitiveType.dateTime,
    BigIntSchema() => PrimitiveType.bigInt,
    UriSchema() => PrimitiveType.uri,
    LiteralSchema(:final value, :final isNumber) => _literalType(
      value,
      isNumber: isNumber,
    ),
    RefSchema(:final name) =>
      _components[name] != null ? _simpleMemberType(_components[name]!) : null,
    _ => null,
  };

  ({String field, List<_DiscriminatedVariant> variants})?
  _discriminatedVariants(List<SchemaNode> members) {
    final resolved = <({ObjectSchema object, String? componentName})>[];
    for (final m in members) {
      if (m is ObjectSchema) {
        resolved.add((object: m, componentName: null));
      } else if (m is RefSchema) {
        final target = _components[m.name];
        if (target is! ObjectSchema) return null;
        resolved.add((object: target, componentName: m.name));
      } else {
        return null;
      }
    }
    if (resolved.length < 2) return null;

    for (final candidate in resolved.first.object.fields.keys) {
      final tags = <String>{};
      final variants = <_DiscriminatedVariant>[];
      var valid = true;
      for (final entry in resolved) {
        final field = entry.object.fields[candidate];
        final schema = field?.schema;
        if (field == null ||
            !field.required ||
            schema is! LiteralSchema ||
            schema.value is! String) {
          valid = false;
          break;
        }
        final tag = schema.value as String;
        if (!tags.add(tag)) {
          valid = false;
          break;
        }
        variants.add(
          _DiscriminatedVariant(
            tag: tag,
            object: entry.object,
            componentName: entry.componentName,
          ),
        );
      }
      if (valid && variants.length == resolved.length) {
        return (field: candidate, variants: variants);
      }
    }
    return null;
  }

  ObjectType _declareDiscriminatedUnion(
    ({String field, List<_DiscriminatedVariant> variants}) union,
    List<SchemaNode> nonNullMembers,
    String name, {
    String? componentName,
    bool nullableComponent = false,
  }) {
    final decoderName = reserveDecoderName(name);
    final type = ObjectType(name, decoderName);
    if (componentName != null) {
      _componentTypes[componentName] = nullableComponent
          ? type.asNullable
          : type;
    }
    _unionsByKey.putIfAbsent(UnionSchema(nonNullMembers).key, () => type);

    final fieldLit = stringLiteral(union.field);
    final discriminatorGetter = fieldName(union.field);
    final usedMembers = <String>{discriminatorGetter};

    final declarationIndex = declarations.length;
    final variantEntries =
        <({String tag, ObjectType type, String ctorName, String asGetter})>[];

    for (final variant in union.variants) {
      final ObjectType variantType;
      if (variant.componentName != null) {
        final comp = variant.componentName!;
        final existing = _componentTypes[comp];
        if (existing is ObjectType) {
          variantType = existing;
        } else {
          final existingShape = _objectsByKey[variant.object.key];
          if (existingShape != null) {
            variantType = _aliasObject(existingShape, pascal(comp));
            _componentTypes[comp] = variantType;
          } else {
            variantType = _declareObject(
              variant.object,
              reserveName(pascal(comp)),
              implementsName: name,
              componentName: comp,
            );
          }
        }
      } else {
        final variantContext = '$name${pascal(variant.tag)}';
        final existingShape = _objectsByKey[variant.object.key];
        if (existingShape != null) {
          variantType = _aliasObject(existingShape, variantContext);
        } else {
          final preferredComp = _preferredObjectComponent[variant.object.key];
          if (preferredComp != null) {
            final hasNull = _components[preferredComp] is UnionSchema;
            final declared = _declareObject(
              variant.object,
              reserveName(pascal(preferredComp)),
              implementsName: name,
              componentName: preferredComp,
              nullableComponent: hasNull,
            );
            variantType = _aliasObject(declared, variantContext);
          } else {
            variantType = _declareObject(
              variant.object,
              reserveName(variantContext),
              implementsName: name,
            );
          }
        }
      }

      var ctorName = lowerCamel(variant.tag);
      while (!usedMembers.add(ctorName)) {
        ctorName = '\$$ctorName';
      }
      var asGetter = 'as${pascal(variant.tag)}';
      while (!usedMembers.add(asGetter)) {
        asGetter = '\$$asGetter';
      }
      variantEntries.add((
        tag: variant.tag,
        type: variantType,
        ctorName: ctorName,
        asGetter: asGetter,
      ));
    }

    final buffer = StringBuffer()
      ..writeln('/// Discriminated union `$name`, tagged by `${union.field}`.')
      ..writeln('extension type $name.fromValue(Map<String, Object?> json) {');

    for (final entry in variantEntries) {
      buffer
        ..writeln('  /// Creates a `${entry.tag}` [$name].')
        ..writeln(
          '  $name.${entry.ctorName}(${entry.type.code} value) : '
          'json = value.json;',
        )
        ..writeln();
    }

    buffer
      ..writeln('  /// The `${union.field}` tag that tells the variants apart.')
      ..writeln(
        '  String get $discriminatorGetter => json[$fieldLit] as String;',
      );

    for (final entry in variantEntries) {
      buffer
        ..writeln()
        ..writeln('  /// This value as a `${entry.tag}` variant, or `null`.')
        ..writeln(
          '  ${entry.type.code}? get ${entry.asGetter} => '
          'json[$fieldLit] == ${stringLiteral(entry.tag)} '
          '? ${entry.type.code}.fromValue(json) : null;',
        );
    }

    buffer
      ..writeln()
      ..writeln('  /// Any field of the raw object.')
      ..writeln('  Object? operator [](String key) => json[key];')
      ..write('}');

    // Declare the union before any inline variants that implement it.
    declarations.insert(declarationIndex, buffer.toString());
    _decoderBuilders[decoderName] = (tracker) {
      final mapHelper = tracker.useHelper('Map');
      final strHelper = tracker.useHelper('String');
      final tagPath = '$name.${union.field}';
      final dec = StringBuffer()
        ..writeln('$name $decoderName(Object? value) {')
        ..writeln('  final map = $mapHelper(value, ${stringLiteral(name)});')
        ..writeln(
          '  final tag = $strHelper(map[$fieldLit], ${stringLiteral(tagPath)});',
        )
        ..writeln('  switch (tag) {');
      for (final entry in variantEntries) {
        dec
          ..writeln('    case ${stringLiteral(entry.tag)}:')
          ..writeln(
            '      ${tracker.useDecoder(entry.type.decoderName)}(map);',
          );
      }
      final safeTagPath = tagPath
          .replaceAll(r'\', r'\\')
          .replaceAll("'", r"\'")
          .replaceAll(r'$', r'\$');
      dec
        ..writeln('    default:')
        ..writeln(
          '      throw FormatException('
          "'Unexpected $safeTagPath: \$tag');",
        )
        ..writeln('  }')
        ..writeln('  return $name.fromValue(map);')
        ..write('}');
      return dec.toString();
    };
    return type;
  }
}
