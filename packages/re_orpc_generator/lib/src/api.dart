import 'package:re_orpc_generator/src/common.dart';
import 'package:re_orpc_generator/src/dart_type.dart';
import 'package:re_orpc_generator/src/naming.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';
import 'package:re_orpc_generator/src/type_mapper.dart';

final class _Node {
  final Map<String, _Node> children = {};
  final Map<String, ProcedureSpec> procedures = {};
}

const Set<String> _errorWrapperReserved = {
  'cause',
  'code',
  'data',
  'defined',
  'error',
  'hashCode',
  'message',
  'noSuchMethod',
  'runtimeType',
  'toString',
};

/// Generates the root client class, router classes, error wrappers, schema
/// extension types, and eager decoders for [spec].
///
/// Throws a [FormatException] when two members in the same router share a name.
String apiCodegen(OpenApiSpec spec, String apiName) {
  final root = _Node();
  for (final procedure in spec.procedures) {
    var node = root;
    for (final segment in procedure.path.take(procedure.path.length - 1)) {
      node = node.children[segment] ??= _Node();
    }
    node.procedures[procedure.path.last] = procedure;
  }

  // Reserve all router class names before mapping schema types.
  final routerClassNames = <_Node, String>{};
  final usedRouterNames = <String>{};
  void assignClassNames(_Node node, List<String> path) {
    final base = path.isEmpty ? apiName : '$apiName${path.map(pascal).join()}';
    var name = base;
    for (var i = 2; !usedRouterNames.add(name); i++) {
      name = '$base$i';
    }
    routerClassNames[node] = name;
    final keys = node.children.keys.toList()..sort();
    for (final key in keys) {
      assignClassNames(node.children[key]!, [...path, key]);
    }
  }

  assignClassNames(root, const []);

  final types = TypeMapper(
    components: spec.components,
    reservedNames: usedRouterNames,
  );
  final tracker = DecodeTracker();
  final routerClasses = <String>[];
  final errorWrappers = <String>[];
  final procedureDecoders = <String>[];
  final errorComponentDataTypes = <String, DartType>{};
  var usesUndefined = false;

  String decoderFor(DartType type, String baseName, String path) {
    if (type is VoidType) return tracker.useHelper('Void');
    if (type is AnyType) return tracker.useHelper('Any');
    if (type is ObjectType) return tracker.useDecoder(type.decoderName);
    final fnName = types.reserveDecoderName(baseName);
    final expr = type.decodeExpr('value', path, tracker);
    procedureDecoders.add('${type.code} $fnName(Object? value) => $expr;');
    return fnName;
  }

  String emitErrorWrapper(ProcedureSpec procedure, String prefix) {
    final name = types.reserveName('${prefix}Error');
    final usedGetters = {..._errorWrapperReserved};
    final buffer = StringBuffer()
      ..writeln('/// Typed errors for ${inlineCode(procedure.operationId)}.')
      ..writeln(
        'extension type const $name(ORPCError error) implements ORPCError {',
      );

    for (final err in procedure.errors) {
      final codePascal = pascal(err.code);
      final codeCamel = lowerCamel(err.code);
      var isGetter = 'is$codePascal';
      while (!usedGetters.add(isGetter)) {
        isGetter = '\$$isGetter';
      }
      var dataGetter = '${codeCamel}Data';
      while (!usedGetters.add(dataGetter)) {
        dataGetter = '\$$dataGetter';
      }

      final DartType rawDataType;
      if (err.componentName != null) {
        rawDataType = errorComponentDataTypes[err.componentName!] ??= types.map(
          err.data,
          '${pascal(err.componentName!)}Data',
        );
      } else {
        rawDataType = types.map(err.data, '$prefix${codePascal}ErrorData');
      }
      final nullableDataType = rawDataType.asNullable;
      final errorPath = '${procedure.operationId}.${err.code}.data';
      final codeText = inlineCode(err.code);

      buffer
        ..writeln('  /// Whether this error has code $codeText.')
        ..writeln(
          '  bool get $isGetter => error.defined && '
          'error.code == ${stringLiteral(err.code)};',
        )
        ..writeln();

      if (rawDataType is AnyType) {
        buffer
          ..writeln('  /// The $codeText error data, or `null`.')
          ..writeln(
            '  Object? get $dataGetter => $isGetter ? error.data : null;',
          );
      } else if (err.dataOptional || rawDataType.isNullable) {
        final expr = nullableDataType.decodeExpr(
          'error.data',
          errorPath,
          tracker,
        );
        buffer
          ..writeln('  /// The $codeText error data, or `null`.')
          ..writeln(
            '  ${nullableDataType.code} get $dataGetter => '
            '$isGetter ? $expr : null;',
          );
      } else {
        final expr = rawDataType.decodeExpr('error.data', errorPath, tracker);
        buffer
          ..writeln(
            '  /// The $codeText error data, or `null` if this is another '
            'error.',
          )
          ..writeln(
            '  ${nullableDataType.code} get $dataGetter => '
            '$isGetter ? $expr : null;',
          );
      }
      if (err != procedure.errors.last) {
        buffer.writeln();
      }
    }
    buffer.write('}');
    return buffer.toString();
  }

  void emitNode(_Node node, List<String> path) {
    final className = routerClassNames[node]!;
    final classIndex = routerClasses.length;
    routerClasses.add('');

    final members = <String, String>{};
    final buffer = StringBuffer();
    if (path.isEmpty) {
      buffer
        ..writeln('/// The typed oRPC client.')
        ..writeln('final class $className {')
        ..writeln('  /// Creates a client backed by [link].')
        ..writeln('  $className(')
        ..writeln('    ClientLink link, {')
        ..writeln('    List<ORPCClientInterceptor> interceptors = const [],')
        ..writeln(
          '  }) : _client = ORPCClient(link, interceptors: interceptors);',
        )
        ..writeln()
        ..writeln('  /// Creates a client backed by an existing [ORPCClient].')
        ..writeln('  const $className.client(this._client);')
        ..writeln()
        ..writeln('  final ORPCClient _client;');
    } else {
      buffer
        ..writeln('/// The ${inlineCode(path.join('.'))} router.')
        ..writeln('final class $className {')
        ..writeln('  const $className._(this._client);')
        ..writeln()
        ..writeln('  final ORPCClient _client;');
    }

    void addMember(String name, String description, String code) {
      final existing = members[name];
      if (existing != null) {
        throw FormatException(
          '$description and $existing are both generated as '
          '`$name` in `${path.isEmpty ? apiName : path.join('.')}`.',
        );
      }
      members[name] = description;
      buffer
        ..writeln()
        ..write(code);
    }

    final childKeys = node.children.keys.toList()..sort();
    final procKeys = node.procedures.keys.toList()..sort();
    final shadowsUndefined =
        childKeys.any((s) => memberName(s) == 'undefined') ||
        procKeys.any((s) => memberName(s) == 'undefined');
    for (final segment in childKeys) {
      final child = node.children[segment]!;
      final childPath = [...path, segment];
      final childClass = routerClassNames[child]!;
      emitNode(child, childPath);
      final getter = memberName(segment);
      addMember(
        getter,
        'router `${childPath.join('.')}`',
        '  /// The ${inlineCode(childPath.join('.'))} router.\n'
            '  $childClass get $getter => $childClass._(_client);\n',
      );
    }

    for (final key in procKeys) {
      final procedure = node.procedures[key]!;
      final prefix = procedure.path.map(pascal).join();
      final method = memberName(key);
      final pathLiteral =
          'const <String>[${procedure.path.map(stringLiteral).join(', ')}]';

      // Build parameters and wire input expression.
      final String params;
      final String inputExpr;
      final input = procedure.input;
      if (input == null) {
        final defaultInput = shadowsUndefined
            ? 'Undefined.instance'
            : 'undefined';
        params = '{Object? input = $defaultInput, ClientOptions? options}';
        inputExpr = 'input';
      } else {
        final inputType = types.map(input.schema, '${prefix}Input');
        if (input.required) {
          params = '${inputType.code} input, {ClientOptions? options}';
          inputExpr = inputType.encode('input');
        } else if (inputType.isNullable) {
          usesUndefined = true;
          final inner = inputType is NullableType ? inputType.inner : inputType;
          params =
              '{({${inputType.code} value})? input, ClientOptions? options}';
          final valueExpr = inner.needsEncode
              ? 'switch (input.value) '
                    '{ final v? => ${inner.encode('v')}, null => null }'
              : 'input.value';
          inputExpr = 'input == null ? _\$undefined : $valueExpr';
        } else {
          usesUndefined = true;
          params = '{${inputType.code}? input, ClientOptions? options}';
          inputExpr = inputType.needsEncode
              ? 'input == null ? _\$undefined : ${inputType.encode('input')}'
              : r'input ?? _$undefined';
        }
      }

      final doc = procedure.description != null
          ? '${formatDocComment(procedure.description!, indent: '  ')}\n'
          : '  /// Calls ${inlineCode(procedure.operationId)}.\n';

      final String methodCode;
      switch (procedure.output) {
        case VoidOutputSpec():
          final dec = decoderFor(
            const VoidType(),
            '${prefix}Output',
            procedure.operationId,
          );
          methodCode =
              '$doc'
              '  Future<void> $method($params) => callProcedure<void>(\n'
              '    _client,\n'
              '    $pathLiteral,\n'
              '    $inputExpr,\n'
              '    $dec,\n'
              '    options,\n'
              '  );\n';
        case AnyOutputSpec():
          final dec = decoderFor(
            const AnyType(),
            '${prefix}Output',
            procedure.operationId,
          );
          methodCode =
              '$doc'
              '  Future<Object?> $method($params) => callProcedure<Object?>(\n'
              '    _client,\n'
              '    $pathLiteral,\n'
              '    $inputExpr,\n'
              '    $dec,\n'
              '    options,\n'
              '  );\n';
        case ValueOutputSpec(:final schema):
          final outType = types.map(schema, '${prefix}Output');
          final dec = decoderFor(
            outType,
            '${prefix}Output',
            procedure.operationId,
          );
          methodCode =
              '$doc'
              '  Future<${outType.code}> $method($params) => '
              'callProcedure<${outType.code}>(\n'
              '    _client,\n'
              '    $pathLiteral,\n'
              '    $inputExpr,\n'
              '    $dec,\n'
              '    options,\n'
              '  );\n';
        case StreamOutputSpec(
          :final event,
          :final eventOptional,
          :final returnSchema,
          :final returnOptional,
          :final returnVoid,
        ):
          final rawEvent = types.map(event, '${prefix}Event');
          final eventType = eventOptional ? rawEvent.asNullable : rawEvent;
          final DartType retType;
          if (returnVoid) {
            retType = const VoidType();
          } else {
            final rawRet = types.map(returnSchema!, '${prefix}Return');
            retType = returnOptional ? rawRet.asNullable : rawRet;
          }
          final eventDec = decoderFor(
            eventType,
            '${prefix}Event',
            '${procedure.operationId}.event',
          );
          final retDec = decoderFor(
            retType,
            '${prefix}Return',
            '${procedure.operationId}.return',
          );
          methodCode =
              '$doc'
              '  ORPCStream<${eventType.code}, ${retType.code}> '
              '$method($params) => '
              'streamProcedure<${eventType.code}, ${retType.code}>(\n'
              '    _client,\n'
              '    $pathLiteral,\n'
              '    $inputExpr,\n'
              '    $eventDec,\n'
              '    $retDec,\n'
              '    options,\n'
              '  );\n';
      }

      addMember(method, '`${procedure.operationId}`', methodCode);

      if (procedure.errors.isNotEmpty) {
        errorWrappers.add(emitErrorWrapper(procedure, prefix));
      }
    }

    buffer.write('}');
    routerClasses[classIndex] = buffer.toString();
  }

  emitNode(root, const []);

  final typeDecoders = types.emitReferencedDecoders(tracker);
  final helpers = emitDecodeHelpers(tracker);

  return [
    ...routerClasses,
    ...errorWrappers,
    ...types.declarations,
    if (usesUndefined) 'const Object _\$undefined = undefined;',
    ...procedureDecoders,
    ...typeDecoders,
    ...helpers,
  ].join('\n\n');
}
