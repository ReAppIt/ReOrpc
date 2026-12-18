import 'dart:convert';
import 'dart:io';

import 'package:re_orpc_generator/src/openapi_spec.dart';
import 'package:test/test.dart';

String _doc(
  Map<String, Object?> paths, {
  Map<String, Object?> components = const {},
}) => jsonEncode({
  'openapi': '3.2.0',
  'info': {'title': 'Test', 'version': '0.0.0'},
  if (components.isNotEmpty) 'components': {'schemas': components},
  'paths': paths,
});

Map<String, Object?> _op(
  String operationId, {
  Map<String, Object?>? requestBody,
  Map<String, Object?>? responses,
  Map<String, Object?>? xReOrpc,
}) => {
  'operationId': operationId,
  'requestBody': ?requestBody,
  'responses':
      responses ??
      {
        '200': {'description': 'OK', 'content': <String, Object?>{}},
      },
  'x-re-orpc': ?xReOrpc,
};

Map<String, Object?> _jsonResp(Object? schema) => {
  '200': {
    'description': 'OK',
    'content': {
      'application/json': {'schema': schema},
    },
  },
};

void main() {
  group('parseOpenApiSpec', () {
    test('parses sample_spec.json without warnings', () {
      final fixture = File('test/fixtures/sample_spec.json').readAsStringSync();
      final warnings = <String>[];
      final spec = parseOpenApiSpec(fixture, onWarning: warnings.add);

      expect(warnings, isEmpty);
      expect(spec.procedures, hasLength(42));
      expect(spec.components.keys, containsAll(['User', 'Task', 'Money']));

      final usersGet = spec.procedures.singleWhere(
        (p) => p.operationId == 'users.get',
      );
      expect(usersGet.path, ['users', 'get']);
      expect(usersGet.input?.required, isTrue);
      expect(usersGet.output, isA<ValueOutputSpec>());
      expect(usersGet.errors.map((e) => e.code), ['FORBIDDEN', 'NOT_FOUND']);

      final changes = spec.procedures.singleWhere(
        (p) => p.operationId == 'live.changes',
      );
      expect(
        changes.output,
        isA<StreamOutputSpec>().having((s) => s.returnVoid, 'returnVoid', true),
      );
    });

    test('uses operationId and ignores OpenAPI URL path and HTTP method', () {
      final spec = parseOpenApiSpec(
        _doc({
          '/completely/different/{id}': {
            'get': _op(
              'orders.items.fetch',
              responses: _jsonResp({'type': 'string'}),
            ),
          },
        }),
      );
      expect(spec.procedures, hasLength(1));
      expect(spec.procedures.single.path, ['orders', 'items', 'fetch']);
    });

    test('reads x-re-orpc input and output marks', () {
      final spec = parseOpenApiSpec(
        _doc({
          '/a': {
            'post': _op('ops.voidOp', xReOrpc: {'output': 'void'}),
          },
          '/b': {
            'post': _op('ops.anyOp', xReOrpc: {'output': 'any'}),
          },
          '/c': {
            'post': _op(
              'ops.optOp',
              responses: _jsonResp({'type': 'string'}),
              xReOrpc: {'output': 'optional'},
            ),
          },
          '/d': {'post': _op('ops.unmarked')},
          '/e': {
            'post': _op(
              'ops.echoAny',
              xReOrpc: {'input': 'any', 'output': 'any'},
            ),
          },
          '/f': {
            'post': _op(
              'ops.anyInVoidOut',
              xReOrpc: {'input': 'any', 'output': 'void'},
            ),
          },
        }),
      );
      final byId = {for (final p in spec.procedures) p.operationId: p};
      expect(byId['ops.voidOp']!.output, isA<VoidOutputSpec>());
      expect(byId['ops.anyOp']!.output, isA<AnyOutputSpec>());
      expect(
        byId['ops.optOp']!.output,
        isA<ValueOutputSpec>().having((o) => o.optional, 'optional', true),
      );
      expect(byId['ops.unmarked']!.output, isA<AnyOutputSpec>());
      expect(byId['ops.echoAny']!.input?.required, isTrue);
      expect(byId['ops.echoAny']!.input?.schema, isA<AnySchema>());
      expect(byId['ops.echoAny']!.output, isA<AnyOutputSpec>());
      expect(byId['ops.anyInVoidOut']!.input?.required, isTrue);
      expect(byId['ops.anyInVoidOut']!.input?.schema, isA<AnySchema>());
      expect(byId['ops.anyInVoidOut']!.output, isA<VoidOutputSpec>());
    });

    test('maps null-only and never outputs and stream returns to void', () {
      final spec = parseOpenApiSpec(
        _doc({
          '/nullType': {
            'post': _op('ops.nullType', responses: _jsonResp({'type': 'null'})),
          },
          '/nullConst': {
            'post': _op('ops.nullConst', responses: _jsonResp({'const': null})),
          },
          '/nullUnion': {
            'post': _op(
              'ops.nullUnion',
              responses: _jsonResp({
                'anyOf': [
                  {'type': 'null'},
                ],
              }),
            ),
          },
          '/neverNot': {
            'post': _op(
              'ops.neverNot',
              responses: _jsonResp({'not': <String, Object?>{}}),
            ),
          },
          '/neverFalse': {
            'post': _op('ops.neverFalse', responses: _jsonResp(false)),
          },
          '/nullStream': {
            'post': _op(
              'ops.nullStream',
              responses: {
                '200': {
                  'description': 'OK',
                  'content': {
                    'text/event-stream': {
                      'schema': {
                        'oneOf': [
                          {
                            'type': 'object',
                            'properties': {
                              'event': {'const': 'message'},
                              'data': {'type': 'string'},
                            },
                            'required': ['event', 'data'],
                          },
                          {
                            'type': 'object',
                            'properties': {
                              'event': {'const': 'close'},
                              'data': {'type': 'null'},
                            },
                            'required': ['event', 'data'],
                          },
                        ],
                      },
                    },
                  },
                },
              },
            ),
          },
        }),
      );
      final byId = {for (final p in spec.procedures) p.operationId: p};
      expect(byId['ops.nullType']!.output, isA<VoidOutputSpec>());
      expect(byId['ops.nullConst']!.output, isA<VoidOutputSpec>());
      expect(byId['ops.nullUnion']!.output, isA<VoidOutputSpec>());
      expect(byId['ops.neverNot']!.output, isA<VoidOutputSpec>());
      expect(byId['ops.neverFalse']!.output, isA<VoidOutputSpec>());
      expect(
        byId['ops.nullStream']!.output,
        isA<StreamOutputSpec>().having((s) => s.returnVoid, 'returnVoid', true),
      );
    });

    test('merges allOf object schemas including component refs', () {
      final spec = parseOpenApiSpec(
        _doc(
          {
            '/merged': {
              'post': _op(
                'items.merged',
                responses: _jsonResp({
                  'allOf': [
                    {r'$ref': '#/components/schemas/Base'},
                    {
                      'type': 'object',
                      'properties': {
                        'count': {'type': 'integer'},
                      },
                      'required': ['count'],
                    },
                  ],
                }),
              ),
            },
          },
          components: {
            'Base': {
              'type': 'object',
              'properties': {
                'id': {'type': 'string'},
              },
              'required': ['id'],
            },
          },
        ),
      );
      final output = spec.procedures.single.output as ValueOutputSpec;
      final obj = output.schema as ObjectSchema;
      expect(obj.fields.keys, ['id', 'count']);
    });

    test('skips file and binary procedures with warnings naming them', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc(
          {
            '/upload': {
              'post': _op(
                'files.upload',
                requestBody: {
                  'required': true,
                  'content': {
                    'multipart/form-data': {
                      'schema': {
                        'type': 'object',
                        'properties': {
                          'file': {'type': 'string', 'contentMediaType': '*/*'},
                        },
                      },
                    },
                  },
                },
              ),
            },
            '/download': {
              'post': _op(
                'files.download',
                responses: {
                  '200': {
                    'description': 'OK',
                    'content': {
                      'application/octet-stream': {
                        'schema': {'type': 'string', 'format': 'binary'},
                      },
                    },
                  },
                },
              ),
            },
            '/nestedBinary': {
              'post': _op(
                'files.nestedBinary',
                responses: _jsonResp({
                  'type': 'object',
                  'properties': {
                    'blob': {r'$ref': '#/components/schemas/Blob'},
                  },
                }),
              ),
            },
            '/jsonFormatBinaryInput': {
              'post': _op(
                'files.jsonFormatBinaryInput',
                requestBody: {
                  'required': true,
                  'content': {
                    'application/json': {
                      'schema': {'type': 'string', 'format': 'binary'},
                    },
                  },
                },
              ),
            },
            '/jsonFormatBinaryOutput': {
              'post': _op(
                'files.jsonFormatBinaryOutput',
                responses: _jsonResp({
                  'type': 'object',
                  'properties': {
                    'bytes': {
                      'type': ['string', 'null'],
                      'format': 'binary',
                    },
                  },
                }),
              ),
            },
            '/jsonEncodingBinary': {
              'post': _op(
                'files.jsonEncodingBinary',
                responses: _jsonResp({
                  'type': 'string',
                  'contentEncoding': 'binary',
                }),
              ),
            },
            '/base64Text': {
              'post': _op(
                'files.base64Text',
                responses: _jsonResp({
                  'type': 'string',
                  'contentMediaType': 'image/png',
                  'contentEncoding': 'base64',
                }),
              ),
            },
            '/ok': {
              'post': _op('files.ok', responses: _jsonResp({'type': 'string'})),
            },
          },
          components: {
            'Blob': {'type': 'string', 'contentMediaType': 'application/pdf'},
          },
        ),
        onWarning: warnings.add,
      );

      expect(spec.procedures.map((p) => p.operationId), [
        'files.base64Text',
        'files.ok',
      ]);
      expect(warnings, hasLength(6));
      expect(warnings[0], contains('files.upload'));
      expect(warnings[1], contains('files.download'));
      expect(warnings[2], contains('files.nestedBinary'));
      expect(warnings[3], contains('files.jsonFormatBinaryInput'));
      expect(warnings[4], contains('files.jsonFormatBinaryOutput'));
      expect(warnings[5], contains('files.jsonEncodingBinary'));
    });

    test('fails on unknown schemas with procedure and path in message', () {
      void expectFailure(
        Map<String, Object?> schema,
        String procedure,
        String expectedPath,
      ) {
        expect(
          () => parseOpenApiSpec(
            _doc({
              '/x': {'post': _op(procedure, responses: _jsonResp(schema))},
            }),
          ),
          throwsA(
            isA<FormatException>()
                .having((e) => e.message, 'procedure', contains(procedure))
                .having((e) => e.message, 'path', contains(expectedPath)),
          ),
        );
      }

      expectFailure(
        {
          'type': 'object',
          'properties': {
            'weird': {'type': 'symbol'},
          },
        },
        'items.get',
        'output.properties.weird',
      );
      expectFailure(
        {'type': 'string', 'x-native-type': 'regexp'},
        'items.regex',
        'output',
      );
      expectFailure(
        {
          'type': 'array',
          'items': {r'$ref': '#/components/schemas/Missing'},
        },
        'items.list',
        'output.items',
      );
      expectFailure(
        {
          'type': 'object',
          'properties': {
            'bad': {
              'not': {'type': 'string'},
            },
          },
        },
        'items.notOp',
        'output.properties.bad',
      );
      expectFailure({'unknownKeyword': 123}, 'items.unknownKw', 'output');
      expectFailure(
        {
          'type': 'object',
          'patternProperties': {
            '^x-': {'type': 'string'},
          },
        },
        'items.pattern',
        'output',
      );
    });

    test('fails on invalid documents and operationIds', () {
      expect(() => parseOpenApiSpec('{'), throwsFormatException);
      expect(() => parseOpenApiSpec('{"nope": 1}'), throwsFormatException);
      expect(
        () => parseOpenApiSpec(
          _doc({
            '/a': {'post': _op('dup.op')},
            '/b': {'post': _op('dup.op')},
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => parseOpenApiSpec(
          _doc({
            '/a': {'post': _op('bad..path')},
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => parseOpenApiSpec(
          _doc({
            '/a': {
              'post': _op('ops.badMark', xReOrpc: {'output': 'bogus'}),
            },
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => parseOpenApiSpec(
          _doc({
            '/a': {
              'post': _op('ops.badInputMark', xReOrpc: {'input': 'bogus'}),
            },
          }),
        ),
        throwsA(
          isA<FormatException>()
              .having(
                (e) => e.message,
                'procedure',
                contains('ops.badInputMark'),
              )
              .having((e) => e.message, 'path', contains('x-re-orpc.input')),
        ),
      );
    });
  });
}
