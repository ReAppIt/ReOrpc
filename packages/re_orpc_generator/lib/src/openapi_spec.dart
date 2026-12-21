import 'dart:convert';

const Set<String> _httpMethods = {
  'get',
  'post',
  'put',
  'patch',
  'delete',
  'head',
  'options',
  'trace',
};

const Set<String> _validTypes = {
  'string',
  'number',
  'integer',
  'boolean',
  'array',
  'object',
  'null',
};

const Set<String> _unsupportedKeywords = {
  'not',
  'if',
  'then',
  'else',
  r'$dynamicRef',
  'patternProperties',
  'dependentSchemas',
  'unevaluatedProperties',
  'unevaluatedItems',
};

const Set<String> _annotationKeywords = {
  'title',
  'description',
  'default',
  'examples',
  'example',
  'deprecated',
  'readOnly',
  'writeOnly',
  r'$comment',
  r'$id',
  r'$schema',
  r'$defs',
  'externalDocs',
  'discriminator',
  'xml',
};

/// Parsed OpenAPI document that oRPC writes for the router.
final class OpenApiSpec {
  /// Creates the parsed specification.
  const OpenApiSpec({required this.procedures, required this.components});

  /// All supported procedures, sorted by `operationId`.
  final List<ProcedureSpec> procedures;

  /// Parsed component schemas referenced by [procedures].
  final Map<String, SchemaNode> components;
}

/// One oRPC procedure extracted from an OpenAPI operation.
final class ProcedureSpec {
  /// Creates the procedure specification.
  const ProcedureSpec({
    required this.operationId,
    required this.path,
    required this.output,
    this.description,
    this.input,
    this.errors = const [],
  });

  /// The dotted `operationId`, such as `users.get`.
  final String operationId;

  /// The RPC path segments matched from the URL path tail and [operationId].
  final List<String> path;

  /// Optional summary or description from the operation.
  final String? description;

  /// The request input, or `null` when the operation has no request body.
  final InputSpec? input;

  /// The success response or event-stream output.
  final OutputSpec output;

  /// Defined error codes declared on the procedure, sorted by code.
  final List<ProcedureErrorSpec> errors;
}

/// A procedure's input schema and whether callers must pass it.
final class InputSpec {
  /// Creates the input specification.
  const InputSpec({required this.schema, required this.required});

  /// The input schema.
  final SchemaNode schema;

  /// Whether the input is required (`requestBody.required == true`).
  final bool required;
}

/// A procedure's success output shape.
sealed class OutputSpec {
  const OutputSpec();
}

/// Output mapped to Dart `void` (null-only or never).
final class VoidOutputSpec extends OutputSpec {
  /// Creates the void output.
  const VoidOutputSpec();
}

/// Unconstrained output (empty or schema-less `content`).
final class AnyOutputSpec extends OutputSpec {
  /// Creates the unconstrained output.
  const AnyOutputSpec();
}

/// A JSON value output.
final class ValueOutputSpec extends OutputSpec {
  /// Creates the value output.
  const ValueOutputSpec(this.schema);

  /// The decoded output schema.
  final SchemaNode schema;
}

/// A server-sent `text/event-stream` output.
final class StreamOutputSpec extends OutputSpec {
  /// Creates the stream output.
  const StreamOutputSpec({
    required this.event,
    required this.eventOptional,
    required this.returnSchema,
    required this.returnOptional,
    required this.returnVoid,
  });

  /// The yielded `message` event `data` schema.
  final SchemaNode event;

  /// Whether `message` event `data` is optional.
  final bool eventOptional;

  /// The `close` event `data` schema, or `null` when [returnVoid] is true.
  final SchemaNode? returnSchema;

  /// Whether `close` event `data` is optional.
  final bool returnOptional;

  /// Whether the stream's return type is `void` (never or null-only).
  final bool returnVoid;
}

/// One defined error on a procedure.
final class ProcedureErrorSpec {
  /// Creates the error specification.
  const ProcedureErrorSpec({
    required this.code,
    required this.data,
    required this.dataOptional,
    this.componentName,
  });

  /// The error code, such as `NOT_FOUND`.
  final String code;

  /// The component schema name if referenced via `$ref`, such as `NotFound`.
  final String? componentName;

  /// The `data` payload schema.
  final SchemaNode data;

  /// Whether `data` is optional.
  final bool dataOptional;
}

/// One field of an [ObjectSchema].
final class ObjectField {
  /// Creates the object field.
  const ObjectField({required this.schema, required this.required});

  /// The field's value schema.
  final SchemaNode schema;

  /// Whether the property appears in the object's `required` list.
  final bool required;
}

/// Parsed JSON Schema node with a canonical structural [key] for deduplication.
sealed class SchemaNode {
  const SchemaNode();

  /// A canonical structural key independent of property order.
  String get key;
}

/// Empty or unconstrained schema (`Object?`).
final class AnySchema extends SchemaNode {
  /// Creates the schema.
  const AnySchema();

  @override
  String get key => 'any';
}

/// JSON `null` (`Null`).
final class NullSchema extends SchemaNode {
  /// Creates the schema.
  const NullSchema();

  @override
  String get key => 'null';
}

/// JSON string (`String`).
final class StringSchema extends SchemaNode {
  /// Creates the schema.
  const StringSchema();

  @override
  String get key => 'string';
}

/// JSON boolean (`bool`).
final class BoolSchema extends SchemaNode {
  /// Creates the schema.
  const BoolSchema();

  @override
  String get key => 'bool';
}

/// JSON integer (`int`).
final class IntSchema extends SchemaNode {
  /// Creates the schema.
  const IntSchema();

  @override
  String get key => 'int';
}

/// JSON number (`double`).
final class NumberSchema extends SchemaNode {
  /// Creates the schema.
  const NumberSchema();

  @override
  String get key => 'number';
}

/// `x-native-type: "date"` (`DateTime`).
final class DateSchema extends SchemaNode {
  /// Creates the schema.
  const DateSchema();

  @override
  String get key => 'date';
}

/// `x-native-type: "bigint"` (`BigInt`).
final class BigIntSchema extends SchemaNode {
  /// Creates the schema.
  const BigIntSchema();

  @override
  String get key => 'bigint';
}

/// `x-native-type: "url"` (`Uri`).
final class UriSchema extends SchemaNode {
  /// Creates the schema.
  const UriSchema();

  @override
  String get key => 'uri';
}

/// A single non-null `const` literal.
final class LiteralSchema extends SchemaNode {
  /// Creates the schema.
  const LiteralSchema(this.value, {this.isNumber = false});

  /// The literal value (`String`, `int`, `double`, `bool`, or other `Object`).
  final Object value;

  /// Whether the schema declared `"type": "number"`, forcing `double`.
  final bool isNumber;

  @override
  String get key => 'const(${isNumber ? 'num:' : ''}${jsonEncode(value)})';
}

/// An open `enum` of strings.
final class StringEnumSchema extends SchemaNode {
  /// Creates the schema.
  const StringEnumSchema(this.values);

  /// The known string values, in declaration order.
  final List<String> values;

  @override
  String get key {
    final sorted = [...values]..sort();
    return 'enum(${sorted.map(jsonEncode).join(',')})';
  }
}

/// A homogeneous JSON array (`List<T>`).
final class ArraySchema extends SchemaNode {
  /// Creates the schema.
  const ArraySchema(this.items);

  /// The element schema.
  final SchemaNode items;

  @override
  String get key => 'array(${items.key})';
}

/// A positional tuple (`prefixItems`, mapped to `List<Object?>`).
final class TupleSchema extends SchemaNode {
  /// Creates the schema.
  const TupleSchema(this.prefixItems);

  /// The positional item schemas.
  final List<SchemaNode> prefixItems;

  @override
  String get key => 'tuple(${prefixItems.map((e) => e.key).join(',')})';
}

/// `x-native-type: "set"` (`Set<T>`).
final class SetSchema extends SchemaNode {
  /// Creates the schema.
  const SetSchema(this.items);

  /// The element schema.
  final SchemaNode items;

  @override
  String get key => 'set(${items.key})';
}

/// `x-native-type: "map"` (`Map<K, V>`, sent as `RPCMap`).
final class RpcMapSchema extends SchemaNode {
  /// Creates the schema.
  const RpcMapSchema(this.keySchema, this.valueSchema);

  /// The entry key schema.
  final SchemaNode keySchema;

  /// The entry value schema.
  final SchemaNode valueSchema;

  @override
  String get key => 'rpcmap(${keySchema.key},${valueSchema.key})';
}

/// An object with `additionalProperties` and no fixed `properties`
/// (`Map<String, T>`).
final class RecordSchema extends SchemaNode {
  /// Creates the schema.
  const RecordSchema(this.values);

  /// The value schema.
  final SchemaNode values;

  @override
  String get key => 'record(${values.key})';
}

/// An object with named `properties` (an extension type over
/// `Map<String, Object?>`).
final class ObjectSchema extends SchemaNode {
  /// Creates the schema.
  const ObjectSchema(this.fields, {this.description});

  /// Properties in declaration order.
  final Map<String, ObjectField> fields;

  /// Optional schema description for the generated doc comment.
  final String? description;

  @override
  String get key {
    final names = fields.keys.toList()..sort();
    final parts = [
      for (final name in names)
        '${jsonEncode(name)}${fields[name]!.required ? '' : '?'}:'
            '${fields[name]!.schema.key}',
    ];
    return 'object{${parts.join(',')}}';
  }
}

/// A union (`oneOf`, `anyOf`, or multi-type `type: [...]`).
final class UnionSchema extends SchemaNode {
  /// Creates the schema.
  const UnionSchema(this.members);

  /// The union branches.
  final List<SchemaNode> members;

  @override
  String get key {
    final keys = [for (final m in members) m.key]..sort();
    return 'union(${keys.join('|')})';
  }
}

/// A reference to `#/components/schemas/<name>`.
final class RefSchema extends SchemaNode {
  /// Creates the schema.
  const RefSchema(this.name);

  /// The component name in `components.schemas`.
  final String name;

  @override
  String get key => 'ref($name)';
}

/// Parses the OpenAPI document that oRPC writes for the router.
///
/// Non-RPC operations and file or binary bodies are skipped via [onWarning].
/// Unknown or malformed schemas throw a [FormatException].
OpenApiSpec parseOpenApiSpec(
  String source, {
  void Function(String message)? onWarning,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException catch (error) {
    throw FormatException('Invalid OpenAPI JSON: ${error.message}');
  }
  if (decoded is! Map<String, Object?> || decoded['openapi'] is! String) {
    throw const FormatException(
      'Expected the OpenAPI document that oRPC writes for the router.',
    );
  }

  final rawComponents = <String, Object?>{};
  final componentsSection = decoded['components'];
  if (componentsSection is Map<String, Object?>) {
    final schemas = componentsSection['schemas'];
    if (schemas is Map<String, Object?>) {
      rawComponents.addAll(schemas);
    }
  }

  final pathsSection = decoded['paths'];
  if (pathsSection != null && pathsSection is! Map<String, Object?>) {
    throw const FormatException('Expected `paths` to be a JSON object.');
  }

  final parser = _SpecParser(rawComponents);
  final procedures = <ProcedureSpec>[];
  final seenOperationIds = <String>{};

  if (pathsSection is Map<String, Object?>) {
    for (final MapEntry(key: routePath, value: pathItem)
        in pathsSection.entries) {
      if (pathItem is! Map<String, Object?>) continue;
      final pathParams = pathItem['parameters'];
      final pathHasParams =
          pathParams is List<Object?> && pathParams.isNotEmpty;
      for (final MapEntry(key: method, value: operation) in pathItem.entries) {
        if (!_httpMethods.contains(method.toLowerCase())) continue;
        if (operation is! Map<String, Object?>) continue;
        final operationId = operation['operationId'];
        if (operationId is! String || operationId.isEmpty) {
          onWarning?.call(
            'Skipping `${method.toUpperCase()} $routePath`: '
            'missing `operationId`.',
          );
          continue;
        }
        if (method.toLowerCase() != 'post') {
          onWarning?.call(
            'Skipping `$operationId`: '
            'HTTP method `${method.toUpperCase()}` is not `POST`.',
          );
          continue;
        }
        final opParams = operation['parameters'];
        if (pathHasParams ||
            (opParams is List<Object?> && opParams.isNotEmpty)) {
          onWarning?.call(
            'Skipping `$operationId`: '
            'operations with `parameters` are not supported.',
          );
          continue;
        }
        final segments = _matchRpcPath(routePath, operationId);
        if (segments == null) {
          onWarning?.call(
            'Skipping `$operationId`: '
            'path `$routePath` does not end with `$operationId`.',
          );
          continue;
        }
        final responseSkip = _checkSuccessResponses(operation);
        if (responseSkip != null) {
          onWarning?.call('Skipping `$operationId`: $responseSkip');
          continue;
        }
        final bodySkip = parser.findUnsupportedBodyReason(operation);
        if (bodySkip != null) {
          onWarning?.call('Skipping `$operationId`: $bodySkip');
          continue;
        }
        if (!seenOperationIds.add(operationId)) {
          throw FormatException('Duplicate `operationId` `$operationId`.');
        }
        procedures.add(parser.parseOperation(operationId, segments, operation));
      }
    }
  }

  procedures.sort((a, b) => a.operationId.compareTo(b.operationId));
  return OpenApiSpec(
    procedures: procedures,
    components: parser.parsedComponents,
  );
}

// The tail of the URL path whose decoded segments, joined by dots, are the id.
List<String>? _matchRpcPath(String routePath, String operationId) {
  final List<String> segments;
  try {
    segments = routePath.split('/').map(Uri.decodeComponent).toList();
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
  for (var i = 0; i < segments.length; i++) {
    final tail = segments.sublist(i);
    if (!tail.contains('') && tail.join('.') == operationId) return tail;
  }
  return null;
}

String? _checkSuccessResponses(Map<String, Object?> operation) {
  final responses = operation['responses'];
  if (responses is! Map<String, Object?>) {
    return 'missing `200` response.';
  }
  final otherSuccess = <String>[];
  for (final statusKey in responses.keys) {
    if (statusKey == '200') continue;
    final code = int.tryParse(statusKey);
    if ((code != null && code >= 200 && code < 300) ||
        statusKey.toUpperCase() == '2XX') {
      otherSuccess.add(statusKey);
    }
  }
  if (otherSuccess.isNotEmpty) {
    otherSuccess.sort();
    return 'success status `${otherSuccess.join('`, `')}` is not `200`.';
  }
  final ok = responses['200'];
  if (ok is! Map<String, Object?>) {
    return 'missing `200` response.';
  }
  final headers = ok['headers'];
  if (headers is Map<String, Object?> && headers.isNotEmpty) {
    return '`200` response `headers` are not supported.';
  }
  return null;
}

final class _SpecParser {
  _SpecParser(this._rawComponents);

  final Map<String, Object?> _rawComponents;
  final Map<String, SchemaNode> parsedComponents = {};
  final Set<String> _parsingComponents = {};
  final Set<Object?> _parsingDefs = Set.identity();

  ProcedureSpec parseOperation(
    String operationId,
    List<String> path,
    Map<String, Object?> operation,
  ) {
    final input = _parseInput(operationId, operation['requestBody']);
    final output = _parseOutput(operationId, operation);
    final errors = _parseErrors(operationId, operation['responses']);
    final summary = operation['summary'];
    final description = operation['description'];

    return ProcedureSpec(
      operationId: operationId,
      path: path,
      description: summary is String && summary.trim().isNotEmpty
          ? summary
          : description is String && description.trim().isNotEmpty
          ? description
          : null,
      input: input,
      output: output,
      errors: errors,
    );
  }

  String? findUnsupportedBodyReason(Map<String, Object?> operation) {
    final requestBody = operation['requestBody'];
    if (requestBody is Map<String, Object?>) {
      final content = requestBody['content'];
      if (content is Map<String, Object?>) {
        for (final MapEntry(key: mediaType, value: media) in content.entries) {
          if (mediaType == 'text/event-stream') {
            return 'client event streams are not supported.';
          }
          if (mediaType != 'application/json') {
            return 'file or binary request body (`$mediaType`) is not supported.';
          }
          if (media is Map<String, Object?> &&
              _containsFileSchema(media['schema'])) {
            return 'file or binary input schema is not supported.';
          }
        }
      }
    }

    final responses = operation['responses'];
    if (responses is Map<String, Object?>) {
      for (final MapEntry(key: statusKey, value: response)
          in responses.entries) {
        final status = int.tryParse(statusKey);
        if (status == null || response is! Map<String, Object?>) continue;
        final content = response['content'];
        if (content is! Map<String, Object?>) continue;
        final isSuccess = status >= 200 && status < 300;
        for (final MapEntry(key: mediaType, value: media) in content.entries) {
          if (isSuccess && mediaType == 'text/event-stream') {
            if (media is Map<String, Object?> &&
                _containsFileSchema(media['schema'])) {
              return 'file or binary stream payload is not supported.';
            }
            continue;
          }
          if (mediaType != 'application/json') {
            return 'file or binary response body (`$mediaType`) is not supported.';
          }
          if (media is Map<String, Object?> &&
              _containsFileSchema(media['schema'])) {
            return 'file or binary response schema is not supported.';
          }
        }
      }
    }
    return null;
  }

  bool _containsFileSchema(
    Object? raw, {
    Set<Object>? visitedObjects,
    Set<String>? visitedRefs,
    Map<String, Object?>? localDefs,
  }) {
    if (raw == null || raw is bool) return false;
    final objects = visitedObjects ?? <Object>{};
    final refs = visitedRefs ?? <String>{};
    if (!objects.add(raw)) return false;

    if (raw is List<Object?>) {
      return raw.any(
        (item) => _containsFileSchema(
          item,
          visitedObjects: objects,
          visitedRefs: refs,
          localDefs: localDefs,
        ),
      );
    }
    if (raw is! Map<String, Object?>) return false;

    final defs = raw[r'$defs'] is Map<String, Object?>
        ? raw[r'$defs']! as Map<String, Object?>
        : localDefs;

    if (_isFileSchema(raw)) return true;

    final ref = raw[r'$ref'];
    if (ref is String) {
      final target = _resolveRawRef(ref, defs);
      if (target != null && refs.add(ref)) {
        if (_containsFileSchema(
          target,
          visitedObjects: objects,
          visitedRefs: refs,
          localDefs: defs,
        )) {
          return true;
        }
      }
    }

    for (final MapEntry(:key, :value) in raw.entries) {
      if (key == r'$defs' || key == 'const' || key == 'enum') continue;
      if (key == 'properties' && value is Map<String, Object?>) {
        for (final prop in value.values) {
          if (_containsFileSchema(
            prop,
            visitedObjects: objects,
            visitedRefs: refs,
            localDefs: defs,
          )) {
            return true;
          }
        }
        continue;
      }
      if (value is Map<String, Object?> || value is List<Object?>) {
        if (_containsFileSchema(
          value,
          visitedObjects: objects,
          visitedRefs: refs,
          localDefs: defs,
        )) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _isFileSchema(Map<String, Object?> schema) {
    final type = schema['type'];
    final isString =
        type == 'string' || (type is List && type.contains('string'));
    if (!isString) return false;
    if (schema['format'] == 'binary') return true;
    if (schema['contentEncoding'] == 'binary') return true;
    return schema['contentMediaType'] is String &&
        schema['contentEncoding'] == null;
  }

  InputSpec? _parseInput(String operationId, Object? requestBody) {
    if (requestBody == null) return null;
    if (requestBody is! Map<String, Object?>) {
      throw FormatException(
        '$operationId at requestBody: Expected a JSON object.',
      );
    }
    final content = requestBody['content'];
    if (content is! Map<String, Object?> || content.isEmpty) return null;
    final jsonMedia = content['application/json'];
    if (jsonMedia is! Map<String, Object?>) return null;
    if (!jsonMedia.containsKey('schema')) return null;
    final schema = _parseSchema(
      jsonMedia['schema'],
      procedure: operationId,
      path: 'input',
    );
    return InputSpec(schema: schema, required: requestBody['required'] == true);
  }

  OutputSpec _parseOutput(String operationId, Map<String, Object?> operation) {
    final responses = operation['responses']! as Map<String, Object?>;
    final okResponse = responses['200']! as Map<String, Object?>;
    final content = okResponse['content'];
    if (content is Map<String, Object?> &&
        content.containsKey('text/event-stream')) {
      final streamMedia = content['text/event-stream'];
      if (streamMedia is! Map<String, Object?>) {
        throw FormatException(
          '$operationId at responses.200.content.text/event-stream: '
          'Expected a media type object.',
        );
      }
      return _parseStreamOutput(
        operationId,
        streamMedia['schema'],
        'responses.200.content.text/event-stream.schema',
      );
    }

    if (content is! Map<String, Object?> || content.isEmpty) {
      return const AnyOutputSpec();
    }

    final jsonMedia = content['application/json'];
    if (jsonMedia is! Map<String, Object?> ||
        !jsonMedia.containsKey('schema')) {
      return const AnyOutputSpec();
    }

    final rawSchema = jsonMedia['schema'];
    if (_isNeverSchema(_deref(rawSchema))) {
      return const VoidOutputSpec();
    }
    final schema = _parseSchema(
      rawSchema,
      procedure: operationId,
      path: 'output',
    );
    if (_isNullOnlySchema(schema)) {
      return const VoidOutputSpec();
    }
    return ValueOutputSpec(schema);
  }

  StreamOutputSpec _parseStreamOutput(
    String operationId,
    Object? rawSchema,
    String path,
  ) {
    if (rawSchema is! Map<String, Object?>) {
      throw FormatException(
        '$operationId at $path: Expected event-stream schema object.',
      );
    }
    final variants = rawSchema['oneOf'] ?? rawSchema['anyOf'];
    if (variants is! List<Object?>) {
      throw FormatException(
        '$operationId at $path: Expected `oneOf` on event-stream schema.',
      );
    }

    Map<String, Object?>? messageBranch;
    Map<String, Object?>? closeBranch;

    for (final variant in variants) {
      final resolved = _derefShallow(variant);
      if (resolved is! Map<String, Object?>) continue;
      final props = resolved['properties'];
      if (props is! Map<String, Object?>) continue;
      final eventProp = props['event'];
      if (eventProp is! Map<String, Object?>) continue;
      final eventName = eventProp['const'];
      if (eventName == 'message') {
        messageBranch = resolved;
      } else if (eventName == 'close') {
        closeBranch = resolved;
      }
    }

    if (messageBranch == null) {
      throw FormatException(
        '$operationId at $path: Event-stream schema is missing a `message` '
        'variant.',
      );
    }

    final messageProps = messageBranch['properties']! as Map<String, Object?>;
    final messageRequired = _requiredSet(messageBranch['required']);
    final eventSchema = messageProps.containsKey('data')
        ? _parseSchema(
            messageProps['data'],
            procedure: operationId,
            path: 'output.event',
          )
        : const AnySchema();
    final eventOptional = !messageRequired.contains('data');

    if (closeBranch == null) {
      return StreamOutputSpec(
        event: eventSchema,
        eventOptional: eventOptional,
        returnSchema: const AnySchema(),
        returnOptional: true,
        returnVoid: false,
      );
    }

    final closeProps = closeBranch['properties']! as Map<String, Object?>;
    final closeRequired = _requiredSet(closeBranch['required']);
    final rawReturnData = closeProps['data'];
    if (closeProps.containsKey('data') &&
        _isNeverSchema(_deref(rawReturnData))) {
      return StreamOutputSpec(
        event: eventSchema,
        eventOptional: eventOptional,
        returnSchema: null,
        returnOptional: false,
        returnVoid: true,
      );
    }

    final returnSchema = closeProps.containsKey('data')
        ? _parseSchema(
            rawReturnData,
            procedure: operationId,
            path: 'output.return',
          )
        : const AnySchema();
    if (_isNullOnlySchema(returnSchema)) {
      return StreamOutputSpec(
        event: eventSchema,
        eventOptional: eventOptional,
        returnSchema: null,
        returnOptional: false,
        returnVoid: true,
      );
    }
    return StreamOutputSpec(
      event: eventSchema,
      eventOptional: eventOptional,
      returnSchema: returnSchema,
      returnOptional: !closeRequired.contains('data'),
      returnVoid: false,
    );
  }

  static bool _isNeverSchema(Object? raw) {
    if (raw == false) return true;
    if (raw is Map<String, Object?> && raw.containsKey('not')) {
      final onlyAnnotations = raw.keys.every(
        (k) => k == 'not' || _annotationKeywords.contains(k),
      );
      if (!onlyAnnotations) return false;
      final notSchema = raw['not'];
      if (notSchema == true ||
          (notSchema is Map<String, Object?> && notSchema.isEmpty)) {
        return true;
      }
    }
    return false;
  }

  bool _isNullOnlySchema(SchemaNode node, {Set<String>? visited}) =>
      switch (node) {
        NullSchema() => true,
        UnionSchema(:final members) =>
          members.isNotEmpty &&
              members.every((m) => _isNullOnlySchema(m, visited: visited)),
        RefSchema(:final name) =>
          (visited ??= <String>{}).add(name) &&
              parsedComponents[name] != null &&
              _isNullOnlySchema(parsedComponents[name]!, visited: visited),
        _ => false,
      };

  List<ProcedureErrorSpec> _parseErrors(String operationId, Object? responses) {
    if (responses is! Map<String, Object?>) return const [];
    final errorsByCode = <String, ProcedureErrorSpec>{};
    final statusKeys = responses.keys.where((k) {
      final code = int.tryParse(k);
      return code != null && code >= 400 && code < 600;
    }).toList()..sort();

    for (final statusKey in statusKeys) {
      final response = responses[statusKey];
      if (response is! Map<String, Object?>) continue;
      final content = response['content'];
      if (content is! Map<String, Object?>) continue;
      final jsonMedia = content['application/json'];
      if (jsonMedia is! Map<String, Object?>) continue;
      final rawSchema = jsonMedia['schema'];
      if (rawSchema == null) continue;

      for (final member in _flattenRawUnion(rawSchema)) {
        String? componentName;
        Object? resolved = member;
        if (member is Map<String, Object?> && member[r'$ref'] is String) {
          final ref = member[r'$ref']! as String;
          componentName = _componentNameFromRef(ref);
          resolved = _resolveRawRef(ref, null);
        }
        if (resolved is! Map<String, Object?>) continue;
        final props = resolved['properties'];
        if (props is! Map<String, Object?>) continue;
        final definedProp = props['defined'];
        if (definedProp is! Map<String, Object?> ||
            definedProp['const'] != true) {
          continue;
        }
        final codeProp = props['code'];
        if (codeProp is! Map<String, Object?> || codeProp['const'] is! String) {
          continue;
        }
        final errorCode = codeProp['const']! as String;
        final required = _requiredSet(resolved['required']);
        final dataOptional = !required.contains('data');
        final dataSchema = props.containsKey('data')
            ? _parseSchema(
                props['data'],
                procedure: operationId,
                path: 'errors.$errorCode.data',
              )
            : const AnySchema();
        errorsByCode[errorCode] ??= ProcedureErrorSpec(
          code: errorCode,
          componentName: componentName,
          data: dataSchema,
          dataOptional: dataOptional,
        );
      }
    }

    final sortedCodes = errorsByCode.keys.toList()..sort();
    return [for (final code in sortedCodes) errorsByCode[code]!];
  }

  List<Object?> _flattenRawUnion(Object? raw) {
    if (raw is Map<String, Object?>) {
      final branches = raw['oneOf'] ?? raw['anyOf'];
      if (branches is List<Object?>) {
        return [for (final b in branches) ..._flattenRawUnion(b)];
      }
    }
    return [raw];
  }

  Object? _deref(Object? raw) {
    var current = raw;
    final visited = <String>{};
    while (current is Map<String, Object?> && current[r'$ref'] is String) {
      final ref = current[r'$ref']! as String;
      if (!visited.add(ref)) break;
      final resolved = _resolveRawRef(ref, null);
      if (resolved == null) break;
      current = resolved;
    }
    return current;
  }

  Object? _derefShallow(Object? raw) {
    if (raw is Map<String, Object?> && raw[r'$ref'] is String) {
      return _resolveRawRef(raw[r'$ref']! as String, null);
    }
    return raw;
  }

  Object? _resolveRawRef(String ref, Map<String, Object?>? localDefs) {
    final component = _componentNameFromRef(ref);
    if (component != null) return _rawComponents[component];
    if (localDefs != null && ref.startsWith(r'#/$defs/')) {
      final defName = _unescapePointerSegment(
        ref.substring(r'#/$defs/'.length),
      );
      return localDefs[defName];
    }
    return null;
  }

  static String? _componentNameFromRef(String ref) {
    const prefix = '#/components/schemas/';
    if (!ref.startsWith(prefix)) return null;
    final segment = ref.substring(prefix.length);
    if (segment.isEmpty || segment.contains('/')) return null;
    return _unescapePointerSegment(segment);
  }

  static String _unescapePointerSegment(String segment) =>
      Uri.decodeComponent(segment).replaceAll('~1', '/').replaceAll('~0', '~');

  static Set<String> _requiredSet(Object? raw) {
    if (raw is! List<Object?>) return const {};
    return {
      for (final item in raw)
        if (item is String) item,
    };
  }

  SchemaNode _parseSchema(
    Object? raw, {
    required String procedure,
    required String path,
    Map<String, Object?>? localDefs,
  }) {
    if (raw == true) return const AnySchema();
    if (raw == false) {
      throw FormatException(
        '$procedure at $path: Unsupported `false` (never) schema.',
      );
    }
    if (raw is! Map<String, Object?>) {
      throw FormatException('$procedure at $path: Expected a schema object.');
    }

    final defs = raw[r'$defs'] is Map<String, Object?>
        ? raw[r'$defs']! as Map<String, Object?>
        : localDefs;

    // Reject unsupported JSON Schema logic keywords anywhere in the node.
    for (final key in raw.keys) {
      if (_unsupportedKeywords.contains(key)) {
        throw FormatException(
          '$procedure at $path: Unsupported schema keyword `$key`.',
        );
      }
    }

    final rawType = raw['type'];
    final nullable =
        raw['nullable'] == true ||
        (rawType is List && rawType.contains('null'));
    SchemaNode wrapNullable(SchemaNode node) =>
        nullable ? UnionSchema([node, const NullSchema()]) : node;

    // 1. $ref
    final ref = raw[r'$ref'];
    if (ref != null) {
      if (ref is! String) {
        throw FormatException('$procedure at $path: Expected string `\$ref`.');
      }
      final componentName = _componentNameFromRef(ref);
      if (componentName != null) {
        if (!_rawComponents.containsKey(componentName)) {
          throw FormatException(
            '$procedure at $path: Unresolved `\$ref` `$ref`.',
          );
        }
        _ensureComponentParsed(componentName, procedure, path);
        return wrapNullable(RefSchema(componentName));
      }
      if (defs != null && ref.startsWith(r'#/$defs/')) {
        final defName = _unescapePointerSegment(
          ref.substring(r'#/$defs/'.length),
        );
        if (!defs.containsKey(defName)) {
          throw FormatException(
            '$procedure at $path: Unresolved `\$ref` `$ref`.',
          );
        }
        final target = defs[defName];
        if (target is Map && !_parsingDefs.add(target)) {
          throw FormatException(
            '$procedure at $path: Recursive `\$ref` `$ref` is only supported '
            'in `components.schemas`.',
          );
        }
        try {
          return wrapNullable(
            _parseSchema(
              target,
              procedure: procedure,
              path: '$path.\$defs.$defName',
              localDefs: defs,
            ),
          );
        } finally {
          _parsingDefs.remove(target);
        }
      }
      throw FormatException(
        '$procedure at $path: Unsupported or unresolved `\$ref` `$ref`.',
      );
    }

    // 2. x-native-type
    final nativeType = raw['x-native-type'];
    if (nativeType != null) {
      if (nativeType is! String) {
        throw FormatException(
          '$procedure at $path: Expected string `x-native-type`.',
        );
      }
      final nativeNode = _parseNativeType(
        nativeType,
        raw,
        procedure: procedure,
        path: path,
        localDefs: defs,
      );
      return wrapNullable(nativeNode);
    }

    // 3. Composition: oneOf / anyOf / allOf
    final oneOf = raw['oneOf'];
    final anyOf = raw['anyOf'];
    if (oneOf != null || anyOf != null) {
      final keyword = oneOf != null ? 'oneOf' : 'anyOf';
      final branches = oneOf ?? anyOf;
      if (branches is! List<Object?> || branches.isEmpty) {
        throw FormatException(
          '$procedure at $path.$keyword: Expected a non-empty list.',
        );
      }
      final members = [
        for (var i = 0; i < branches.length; i++)
          _parseSchema(
            branches[i],
            procedure: procedure,
            path: '$path.$keyword[$i]',
            localDefs: defs,
          ),
      ];
      return wrapNullable(UnionSchema(members));
    }

    final allOf = raw['allOf'];
    if (allOf != null) {
      if (allOf is! List<Object?> || allOf.isEmpty) {
        throw FormatException(
          '$procedure at $path.allOf: Expected a non-empty list.',
        );
      }
      return wrapNullable(
        _parseAllOf(allOf, procedure: procedure, path: path, localDefs: defs),
      );
    }

    // 4. const
    if (raw.containsKey('const')) {
      final value = raw['const'];
      if (value == null) return const NullSchema();
      final isNumber = raw['type'] == 'number';
      return wrapNullable(LiteralSchema(value, isNumber: isNumber));
    }

    // 5. enum
    if (raw.containsKey('enum')) {
      return wrapNullable(_parseEnum(raw, procedure: procedure, path: path));
    }

    // 6. type (string or list of strings)
    if (rawType is List<Object?>) {
      return _parseTypeList(
        rawType,
        raw,
        nullable: raw['nullable'] == true,
        procedure: procedure,
        path: path,
        localDefs: defs,
      );
    }
    if (rawType is String) {
      if (!_validTypes.contains(rawType)) {
        throw FormatException(
          '$procedure at $path: Unknown schema type `$rawType`.',
        );
      }
      return wrapNullable(
        _parseTyped(
          rawType,
          raw,
          procedure: procedure,
          path: path,
          localDefs: defs,
        ),
      );
    }
    if (rawType != null) {
      throw FormatException(
        '$procedure at $path: Invalid `type` value `$rawType`.',
      );
    }

    // 7. Implicit object / array without explicit `type`
    if (raw.containsKey('properties') ||
        raw.containsKey('additionalProperties')) {
      return wrapNullable(
        _parseObject(raw, procedure: procedure, path: path, localDefs: defs),
      );
    }
    if (raw.containsKey('items') || raw.containsKey('prefixItems')) {
      return wrapNullable(
        _parseArray(raw, procedure: procedure, path: path, localDefs: defs),
      );
    }

    // 8. Empty / annotation-only schema vs unknown keywords
    for (final key in raw.keys) {
      if (!_annotationKeywords.contains(key)) {
        throw FormatException(
          '$procedure at $path: Unknown schema keyword `$key`.',
        );
      }
    }
    return const AnySchema();
  }

  void _ensureComponentParsed(String name, String procedure, String path) {
    if (parsedComponents.containsKey(name) ||
        _parsingComponents.contains(name)) {
      return;
    }
    _parsingComponents.add(name);
    try {
      parsedComponents[name] = _parseSchema(
        _rawComponents[name],
        procedure: procedure,
        path: '$path.\$ref($name)',
      );
    } finally {
      _parsingComponents.remove(name);
    }
  }

  SchemaNode _parseNativeType(
    String nativeType,
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) => switch (nativeType) {
    'date' => const DateSchema(),
    'bigint' => const BigIntSchema(),
    'url' => const UriSchema(),
    'set' => SetSchema(
      raw.containsKey('items')
          ? _parseSchema(
              raw['items'],
              procedure: procedure,
              path: '$path.items',
              localDefs: localDefs,
            )
          : const AnySchema(),
    ),
    'map' => _parseNativeMap(
      raw,
      procedure: procedure,
      path: path,
      localDefs: localDefs,
    ),
    _ => throw FormatException(
      '$procedure at $path: Unknown `x-native-type` `$nativeType`.',
    ),
  };

  SchemaNode _parseNativeMap(
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) {
    final items = raw['items'];
    if (items is! Map<String, Object?>) {
      throw FormatException(
        '$procedure at $path: `x-native-type: "map"` expects `items` entry '
        'tuple schema.',
      );
    }
    final prefixItems = items['prefixItems'];
    if (prefixItems is! List<Object?> || prefixItems.length != 2) {
      throw FormatException(
        '$procedure at $path.items: `x-native-type: "map"` expects 2 '
        '`prefixItems` for key and value.',
      );
    }
    return RpcMapSchema(
      _parseSchema(
        prefixItems[0],
        procedure: procedure,
        path: '$path.key',
        localDefs: localDefs,
      ),
      _parseSchema(
        prefixItems[1],
        procedure: procedure,
        path: '$path.value',
        localDefs: localDefs,
      ),
    );
  }

  SchemaNode _parseEnum(
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
  }) {
    final values = raw['enum'];
    if (values is! List<Object?> || values.isEmpty) {
      throw FormatException(
        '$procedure at $path.enum: Expected a non-empty list.',
      );
    }
    final hasNull = values.any((v) => v == null);
    final nonNull = values.whereType<Object>().toList();
    if (nonNull.isEmpty) return const NullSchema();

    final SchemaNode base;
    if (nonNull.every((v) => v is String)) {
      base = StringEnumSchema(nonNull.cast<String>());
    } else if (nonNull.every((v) => v is num)) {
      final rawType = raw['type'];
      final isInt =
          rawType == 'integer' ||
          (rawType != 'number' && nonNull.every((v) => v is int));
      base = isInt ? const IntSchema() : const NumberSchema();
    } else if (nonNull.every((v) => v is bool)) {
      base = const BoolSchema();
    } else {
      base = UnionSchema([
        for (final v in nonNull)
          LiteralSchema(v, isNumber: raw['type'] == 'number'),
      ]);
    }
    return hasNull ? UnionSchema([base, const NullSchema()]) : base;
  }

  SchemaNode _parseTypeList(
    List<Object?> types,
    Map<String, Object?> raw, {
    required bool nullable,
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) {
    if (types.isEmpty) {
      throw FormatException('$procedure at $path.type: Empty type list.');
    }
    final typeNames = <String>[];
    for (final item in types) {
      if (item is! String || !_validTypes.contains(item)) {
        throw FormatException(
          '$procedure at $path.type: Unknown schema type `$item`.',
        );
      }
      typeNames.add(item);
    }
    final hasNull = nullable || typeNames.contains('null');
    final nonNull = typeNames.where((t) => t != 'null').toList();
    if (nonNull.isEmpty) return const NullSchema();
    if (nonNull.length == 1) {
      final inner = _parseTyped(
        nonNull.single,
        raw,
        procedure: procedure,
        path: path,
        localDefs: localDefs,
      );
      return hasNull ? UnionSchema([inner, const NullSchema()]) : inner;
    }
    final members = <SchemaNode>[
      for (final typeName in nonNull)
        _parseTyped(
          typeName,
          raw,
          procedure: procedure,
          path: path,
          localDefs: localDefs,
        ),
      if (hasNull) const NullSchema(),
    ];
    return UnionSchema(members);
  }

  SchemaNode _parseTyped(
    String typeName,
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) => switch (typeName) {
    'string' => const StringSchema(),
    'boolean' => const BoolSchema(),
    'integer' => const IntSchema(),
    'number' => const NumberSchema(),
    'null' => const NullSchema(),
    'array' => _parseArray(
      raw,
      procedure: procedure,
      path: path,
      localDefs: localDefs,
    ),
    'object' => _parseObject(
      raw,
      procedure: procedure,
      path: path,
      localDefs: localDefs,
    ),
    _ => throw FormatException(
      '$procedure at $path: Unknown schema type `$typeName`.',
    ),
  };

  SchemaNode _parseArray(
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) {
    final prefixItems = raw['prefixItems'];
    if (prefixItems != null) {
      if (prefixItems is! List<Object?>) {
        throw FormatException(
          '$procedure at $path.prefixItems: Expected a list of schemas.',
        );
      }
      final parsed = [
        for (var i = 0; i < prefixItems.length; i++)
          _parseSchema(
            prefixItems[i],
            procedure: procedure,
            path: '$path.prefixItems[$i]',
            localDefs: localDefs,
          ),
      ];
      return TupleSchema(parsed);
    }

    final items = raw['items'];
    if (items == null || items == true) {
      return const ArraySchema(AnySchema());
    }
    if (items == false) {
      return const TupleSchema([]);
    }
    return ArraySchema(
      _parseSchema(
        items,
        procedure: procedure,
        path: '$path.items',
        localDefs: localDefs,
      ),
    );
  }

  SchemaNode _parseObject(
    Map<String, Object?> raw, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) {
    final rawProps = raw['properties'];
    final hasProperties =
        rawProps is Map<String, Object?> && rawProps.isNotEmpty;
    final additional = raw['additionalProperties'];

    if (!hasProperties) {
      if (additional is Map<String, Object?>) {
        return RecordSchema(
          _parseSchema(
            additional,
            procedure: procedure,
            path: '$path.additionalProperties',
            localDefs: localDefs,
          ),
        );
      }
      if (additional == true || rawProps == null) {
        return const RecordSchema(AnySchema());
      }
      // Explicit empty `properties: {}` with `additionalProperties: false`.
      final desc = raw['description'];
      return ObjectSchema(const {}, description: desc is String ? desc : null);
    }

    final required = _requiredSet(raw['required']);
    final fields = <String, ObjectField>{};
    for (final MapEntry(key: propName, value: propSchema) in rawProps.entries) {
      fields[propName] = ObjectField(
        schema: _parseSchema(
          propSchema,
          procedure: procedure,
          path: '$path.properties.$propName',
          localDefs: localDefs,
        ),
        required: required.contains(propName),
      );
    }
    final desc = raw['description'];
    return ObjectSchema(fields, description: desc is String ? desc : null);
  }

  SchemaNode _parseAllOf(
    List<Object?> branches, {
    required String procedure,
    required String path,
    required Map<String, Object?>? localDefs,
  }) {
    final parsed = [
      for (var i = 0; i < branches.length; i++)
        _parseSchema(
          branches[i],
          procedure: procedure,
          path: '$path.allOf[$i]',
          localDefs: localDefs,
        ),
    ];
    if (parsed.length == 1) return parsed.single;

    final mergedFields = <String, ObjectField>{};
    for (var i = 0; i < parsed.length; i++) {
      final resolved = _resolveToObject(parsed[i]);
      if (resolved == null) {
        throw FormatException(
          '$procedure at $path.allOf[$i]: Unsupported non-object member in '
          '`allOf`.',
        );
      }
      for (final MapEntry(:key, :value) in resolved.fields.entries) {
        final existing = mergedFields[key];
        mergedFields[key] = existing == null
            ? value
            : ObjectField(
                schema: value.schema,
                required: existing.required || value.required,
              );
      }
    }
    return ObjectSchema(mergedFields);
  }

  ObjectSchema? _resolveToObject(SchemaNode node) {
    if (node is ObjectSchema) return node;
    if (node is RefSchema) {
      final target = parsedComponents[node.name];
      if (target is ObjectSchema) return target;
    }
    return null;
  }
}
