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
  List<Object?>? parameters,
}) => {
  'operationId': operationId,
  'parameters': ?parameters,
  'requestBody': ?requestBody,
  'responses':
      responses ??
      {
        '200': {'description': 'OK', 'content': <String, Object?>{}},
      },
};

Map<String, Object?> _jsonResp(Object? schema) => {
  '200': {
    'description': 'OK',
    'content': {
      'application/json': {'schema': schema},
    },
  },
};

Map<String, Object?> _jsonString(Object? schema) => {
  'type': 'string',
  'contentMediaType': 'application/json',
  'contentSchema': schema,
};

/// An event stream with one event per entry; a `null` value has no `data`.
Map<String, Object?> _streamResp(Map<String, Object?> dataByEvent) => {
  '200': {
    'description': 'OK',
    'content': {
      'text/event-stream': {
        'itemSchema': {
          'oneOf': [
            for (final MapEntry(key: event, value: data) in dataByEvent.entries)
              {
                'type': 'object',
                'properties': {
                  'event': {'const': event},
                  'data': ?data,
                },
                'required': ['event', if (data != null) 'data'],
              },
          ],
        },
      },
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

    test('matches RPC path from whole URL path or prefixed tail', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/users/get': {
            'post': _op('users.get', responses: _jsonResp({'type': 'string'})),
          },
          '/v1/users/list': {
            'post': _op('users.list', responses: _jsonResp({'type': 'string'})),
          },
          '/api/v2/orders/items/fetch': {
            'post': _op(
              'orders.items.fetch',
              responses: _jsonResp({'type': 'string'}),
            ),
          },
        }),
        onWarning: warnings.add,
      );
      expect(warnings, isEmpty);
      final byId = {for (final p in spec.procedures) p.operationId: p};
      expect(byId['users.get']!.path, ['users', 'get']);
      expect(byId['users.list']!.path, ['users', 'list']);
      expect(byId['orders.items.fetch']!.path, ['orders', 'items', 'fetch']);
    });

    test('preserves dotted path segments from URL path', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/a.b/c': {
            'post': _op('a.b.c', responses: _jsonResp({'type': 'string'})),
          },
          '/v1/x.y/z': {
            'post': _op('x.y.z', responses: _jsonResp({'type': 'string'})),
          },
        }),
        onWarning: warnings.add,
      );
      expect(warnings, isEmpty);
      final byId = {for (final p in spec.procedures) p.operationId: p};
      expect(byId['a.b.c']!.path, ['a.b', 'c']);
      expect(byId['x.y.z']!.path, ['x.y', 'z']);
    });

    test('percent-decodes URL path segments before matching operationId', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/caf%C3%A9/get': {
            'post': _op('café.get', responses: _jsonResp({'type': 'string'})),
          },
          '/v1/a%2Fb/c': {
            'post': _op('a/b.c', responses: _jsonResp({'type': 'string'})),
          },
        }),
        onWarning: warnings.add,
      );
      expect(warnings, isEmpty);
      final byId = {for (final p in spec.procedures) p.operationId: p};
      expect(byId['café.get']!.path, ['café', 'get']);
      expect(byId['a/b.c']!.path, ['a/b', 'c']);
    });

    test('skips operations missing or empty operationId with warning', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/no/id': {
            'post': {
              'responses': {
                '200': {'description': 'OK', 'content': <String, Object?>{}},
              },
            },
          },
          '/empty/id': {
            'post': {
              'operationId': '',
              'responses': {
                '200': {'description': 'OK', 'content': <String, Object?>{}},
              },
            },
          },
          '/items/ok': {'post': _op('items.ok')},
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
      expect(warnings, hasLength(2));
      expect(
        warnings[0],
        allOf(contains('POST /no/id'), contains('operationId')),
      );
      expect(
        warnings[1],
        allOf(contains('POST /empty/id'), contains('operationId')),
      );
    });

    test('skips non-post methods while keeping post on the same path item', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/ok': {
            'get': _op('items.ok'),
            'post': _op('items.ok', responses: _jsonResp({'type': 'string'})),
            'put': _op('items.putOk'),
          },
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
      expect(warnings, hasLength(2));
      expect(warnings[0], allOf(contains('items.ok'), contains('GET')));
      expect(warnings[1], allOf(contains('items.putOk'), contains('PUT')));
    });

    test('skips operations with non-empty operation parameters', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/withQuery': {
            'post': _op(
              'items.withQuery',
              parameters: [
                {'name': 'q', 'in': 'query'},
              ],
            ),
          },
          '/items/emptyParams': {
            'post': _op('items.emptyParams', parameters: const []),
          },
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.emptyParams']);
      expect(warnings, hasLength(1));
      expect(
        warnings.single,
        allOf(contains('items.withQuery'), contains('parameters')),
      );
    });

    test('skips operations under a path item with non-empty parameters', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/withPathParam': {
            'parameters': [
              {'name': 'tenant', 'in': 'header'},
            ],
            'post': _op('items.withPathParam'),
          },
          '/items/ok': {
            'parameters': const <Object?>[],
            'post': _op('items.ok'),
          },
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
      expect(warnings, hasLength(1));
      expect(
        warnings.single,
        allOf(contains('items.withPathParam'), contains('parameters')),
      );
    });

    test(
      'skips operations whose URL path has no tail matching operationId',
      () {
        final warnings = <String>[];
        final spec = parseOpenApiSpec(
          _doc({
            '/custom/route': {'post': _op('items.custom')},
            '/items/trailing/': {'post': _op('items.trailing')},
            '/%ZZ/badPct': {'post': _op('items.badPct')},
            '/%FF/badUtf8': {'post': _op('items.badUtf8')},
            '/items//empty': {'post': _op('items..empty')},
            '/items/ok': {'post': _op('items.ok')},
          }),
          onWarning: warnings.add,
        );
        expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
        expect(warnings, hasLength(5));
        expect(
          warnings[0],
          'Skipping `items.custom`: '
          'path `/custom/route` does not end with `items.custom`.',
        );
        expect(
          warnings[1],
          allOf(contains('items.trailing'), contains('/items/trailing/')),
        );
        expect(
          warnings[2],
          allOf(contains('items.badPct'), contains('/%ZZ/badPct')),
        );
        expect(warnings[3], contains('items.badUtf8'));
        expect(warnings[4], contains('items..empty'));
      },
    );

    test('skips operations with any 2xx status other than 200', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/created': {
            'post': _op(
              'items.created',
              responses: {
                '201': {
                  'description': 'Created',
                  'content': <String, Object?>{},
                },
              },
            ),
          },
          '/items/extra2xx': {
            'post': _op(
              'items.extra2xx',
              responses: {
                '200': {'description': 'OK', 'content': <String, Object?>{}},
                '204': {'description': 'No Content'},
              },
            ),
          },
          '/items/wildcard2xx': {
            'post': _op(
              'items.wildcard2xx',
              responses: {
                '2XX': {'description': 'Success'},
              },
            ),
          },
          '/items/ok': {'post': _op('items.ok')},
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
      expect(warnings, hasLength(3));
      expect(warnings[0], allOf(contains('items.created'), contains('201')));
      expect(warnings[1], allOf(contains('items.extra2xx'), contains('204')));
      expect(
        warnings[2],
        allOf(contains('items.wildcard2xx'), contains('2XX')),
      );
    });

    test('skips operations missing a 200 response', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/errorOnly': {
            'post': _op(
              'items.errorOnly',
              responses: {
                '404': {'description': 'Not Found'},
              },
            ),
          },
          '/items/noResponses': {
            'post': {'operationId': 'items.noResponses'},
          },
          '/items/ok': {'post': _op('items.ok')},
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.ok']);
      expect(warnings, hasLength(2));
      expect(warnings[0], allOf(contains('items.errorOnly'), contains('200')));
      expect(
        warnings[1],
        allOf(contains('items.noResponses'), contains('200')),
      );
    });

    test('skips operations whose 200 response has non-empty headers', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/items/withHeaders': {
            'post': _op(
              'items.withHeaders',
              responses: {
                '200': {
                  'description': 'OK',
                  'headers': {
                    'x-rate-limit': {
                      'schema': {'type': 'integer'},
                    },
                  },
                  'content': <String, Object?>{},
                },
              },
            ),
          },
          '/items/emptyHeaders': {
            'post': _op(
              'items.emptyHeaders',
              responses: {
                '200': {
                  'description': 'OK',
                  'headers': <String, Object?>{},
                  'content': <String, Object?>{},
                },
              },
            ),
          },
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures.map((p) => p.operationId), ['items.emptyHeaders']);
      expect(warnings, hasLength(1));
      expect(
        warnings.single,
        allOf(contains('items.withHeaders'), contains('headers')),
      );
    });

    test(
      'maps empty or missing 200 content to AnyOutputSpec and no body to null input',
      () {
        final spec = parseOpenApiSpec(
          _doc({
            '/ops/emptyContent': {'post': _op('ops.emptyContent')},
            '/ops/missingContent': {
              'post': _op(
                'ops.missingContent',
                responses: {
                  '200': {'description': 'OK'},
                },
              ),
            },
            '/ops/nullableOut': {
              'post': _op(
                'ops.nullableOut',
                responses: _jsonResp({
                  'anyOf': [
                    {'type': 'string'},
                    {'type': 'null'},
                  ],
                }),
              ),
            },
          }),
        );
        final byId = {for (final p in spec.procedures) p.operationId: p};
        expect(byId['ops.emptyContent']!.input, isNull);
        expect(byId['ops.emptyContent']!.output, isA<AnyOutputSpec>());
        expect(byId['ops.missingContent']!.input, isNull);
        expect(byId['ops.missingContent']!.output, isA<AnyOutputSpec>());
        expect(
          byId['ops.nullableOut']!.output,
          isA<ValueOutputSpec>().having(
            (o) => o.schema,
            'schema',
            isA<UnionSchema>(),
          ),
        );
      },
    );

    test('maps null-only and never outputs and stream returns to void', () {
      final spec = parseOpenApiSpec(
        _doc({
          '/ops/nullType': {
            'post': _op('ops.nullType', responses: _jsonResp({'type': 'null'})),
          },
          '/ops/nullConst': {
            'post': _op('ops.nullConst', responses: _jsonResp({'const': null})),
          },
          '/ops/nullUnion': {
            'post': _op(
              'ops.nullUnion',
              responses: _jsonResp({
                'anyOf': [
                  {'type': 'null'},
                ],
              }),
            ),
          },
          '/ops/neverNot': {
            'post': _op(
              'ops.neverNot',
              responses: _jsonResp({'not': <String, Object?>{}}),
            ),
          },
          '/ops/neverFalse': {
            'post': _op('ops.neverFalse', responses: _jsonResp(false)),
          },
          '/ops/nullStream': {
            'post': _op(
              'ops.nullStream',
              responses: _streamResp({
                'message': _jsonString({'type': 'string'}),
                'close': _jsonString({'type': 'null'}),
              }),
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

    test('reads stream payloads from the contentSchema of data', () {
      final spec = parseOpenApiSpec(
        _doc(
          {
            '/ops/stream': {
              'post': _op(
                'ops.stream',
                responses: _streamResp({
                  'message': _jsonString({
                    r'$ref': '#/components/schemas/Tick',
                  }),
                  'close': null,
                  'error': _jsonString({}),
                }),
              ),
            },
          },
          components: {
            'Tick': {
              'type': 'object',
              'properties': {
                'n': {'type': 'integer'},
              },
              'required': ['n'],
            },
          },
        ),
      );
      final output = spec.procedures.single.output as StreamOutputSpec;
      expect(
        output.event,
        isA<RefSchema>().having((s) => s.name, 'name', 'Tick'),
      );
      expect(output.eventOptional, isFalse);
      expect(output.returnSchema, isA<AnySchema>());
      expect(output.returnOptional, isTrue);
      expect(output.returnVoid, isFalse);
    });

    test('skips streams that send files', () {
      final warnings = <String>[];
      final spec = parseOpenApiSpec(
        _doc({
          '/files/stream': {
            'post': _op(
              'files.stream',
              responses: _streamResp({
                'message': _jsonString({
                  'type': 'object',
                  'properties': {
                    'file': {'type': 'string', 'contentMediaType': '*/*'},
                  },
                }),
              }),
            ),
          },
        }),
        onWarning: warnings.add,
      );
      expect(spec.procedures, isEmpty);
      expect(warnings.single, contains('files.stream'));
    });

    test('fails on event streams it cannot read', () {
      Matcher failsWith(String message) => throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('ops.stream'), contains(message)),
        ),
      );
      OpenApiSpec parse(Map<String, Object?> responses) => parseOpenApiSpec(
        _doc({
          '/ops/stream': {'post': _op('ops.stream', responses: responses)},
        }),
      );

      expect(
        () => parse({
          '200': {
            'description': 'OK',
            'content': {
              'text/event-stream': {
                'schema': {'oneOf': <Object?>[]},
              },
            },
          },
        }),
        failsWith('itemSchema'),
      );
      expect(() => parse(_streamResp({'close': null})), failsWith('`message`'));
      expect(
        () => parse(
          _streamResp({
            'message': {'type': 'string'},
          }),
        ),
        failsWith('output.event'),
      );
    });

    test('merges allOf object schemas including component refs', () {
      final spec = parseOpenApiSpec(
        _doc(
          {
            '/items/merged': {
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
            '/files/upload': {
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
            '/files/download': {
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
            '/files/nestedBinary': {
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
            '/files/jsonFormatBinaryInput': {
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
            '/files/jsonFormatBinaryOutput': {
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
            '/files/jsonEncodingBinary': {
              'post': _op(
                'files.jsonEncodingBinary',
                responses: _jsonResp({
                  'type': 'string',
                  'contentEncoding': 'binary',
                }),
              ),
            },
            '/files/base64Text': {
              'post': _op(
                'files.base64Text',
                responses: _jsonResp({
                  'type': 'string',
                  'contentMediaType': 'image/png',
                  'contentEncoding': 'base64',
                }),
              ),
            },
            '/files/ok': {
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
        final routePath = '/${procedure.replaceAll('.', '/')}';
        expect(
          () => parseOpenApiSpec(
            _doc({
              routePath: {'post': _op(procedure, responses: _jsonResp(schema))},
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
      expectFailure(
        {
          r'$ref': r'#/$defs/Node',
          r'$defs': {
            'Node': {
              'type': 'object',
              'properties': {
                'next': {r'$ref': r'#/$defs/Node'},
              },
            },
          },
        },
        'items.localRecursion',
        r'Recursive `$ref` `#/$defs/Node`',
      );
    });

    test('fails on invalid documents and duplicate kept operationIds', () {
      expect(() => parseOpenApiSpec('{'), throwsFormatException);
      expect(
        () => parseOpenApiSpec('{"nope": 1}'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('OpenAPI document that oRPC writes for the router'),
          ),
        ),
      );
      expect(
        () => parseOpenApiSpec(
          _doc({
            '/v1/dup/op': {'post': _op('dup.op')},
            '/v2/dup/op': {'post': _op('dup.op')},
          }),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('dup.op'),
          ),
        ),
      );
    });
  });
}
