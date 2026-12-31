import 'dart:convert';
import 'dart:io';

import 'package:dart_style/dart_style.dart';
import 'package:re_orpc_generator/src/emit.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';
import 'package:test/test.dart';

// Match this package's `sdk: ^3.8.0` language version (3.6 + 2 minor = 3.8).
final _formatter = DartFormatter(
  languageVersion:
      DartFormatter.latestShortStyleLanguageVersion.nextMinor.nextMinor,
);

String _renderGolden({
  required String specSource,
  required String specPath,
  required String partOf,
  String apiName = 'Api',
}) {
  final warnings = <String>[];
  final spec = parseOpenApiSpec(specSource, onWarning: warnings.add);
  expect(warnings, isEmpty);
  final body = emitApi(spec: spec, apiName: apiName, specPath: specPath);
  final raw =
      '// GENERATED CODE - DO NOT MODIFY BY HAND\n\n'
      "part of '$partOf';\n\n"
      '$body';
  return _formatter.format(raw);
}

void _checkGolden({
  required String goldenPath,
  required String expected,
  required bool update,
}) {
  final file = File(goldenPath);
  if (update) {
    file.writeAsStringSync(expected);
    return;
  }
  expect(
    file.existsSync(),
    isTrue,
    reason:
        '$goldenPath is missing. Refresh goldens with:\n'
        'UPDATE_GOLDEN=1 dart test test/golden_test.dart',
  );
  final actual = file.readAsStringSync();
  expect(
    actual,
    expected,
    reason:
        '$goldenPath is out of date. Refresh goldens with:\n'
        'UPDATE_GOLDEN=1 dart test test/golden_test.dart',
  );
}

final String _edgeCasesSpec = jsonEncode({
  'openapi': '3.2.0',
  'info': {'title': 'Edge Cases', 'version': '0.0.0'},
  'components': {
    'schemas': {
      'Circle': {
        'type': 'object',
        'properties': {
          'kind': {'type': 'string', 'const': 'circle'},
          'radius': {'type': 'number'},
        },
        'required': ['kind', 'radius'],
      },
      'Square': {
        'type': 'object',
        'properties': {
          'kind': {'type': 'string', 'const': 'square'},
          'side': {'type': 'number'},
        },
        'required': ['kind', 'side'],
      },
      'Shape': {
        'oneOf': [
          {r'$ref': '#/components/schemas/Circle'},
          {r'$ref': '#/components/schemas/Square'},
        ],
      },
    },
  },
  'paths': {
    '/a/circle': {
      'post': {
        'operationId': 'a.circle',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {r'$ref': '#/components/schemas/Circle'},
              },
            },
          },
        },
      },
    },
    '/b/shape': {
      'post': {
        'operationId': 'b.shape',
        'requestBody': {
          'required': true,
          'content': {
            'application/json': {
              'schema': {r'$ref': '#/components/schemas/Shape'},
            },
          },
        },
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {r'$ref': '#/components/schemas/Shape'},
              },
            },
          },
        },
      },
    },
    '/b/trickyUnion': {
      'post': {
        'operationId': 'b.trickyUnion',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'oneOf': [
                    {
                      'type': 'object',
                      'properties': {
                        'kind': {'type': 'string', 'const': 'kind'},
                        'x': {'type': 'string'},
                      },
                      'required': ['kind', 'x'],
                    },
                    {
                      'type': 'object',
                      'properties': {
                        'kind': {'type': 'string', 'const': 'default'},
                        'y': {'type': 'integer'},
                      },
                      'required': ['kind', 'y'],
                    },
                  ],
                },
              },
            },
          },
        },
      },
    },
    '/c/anonCircle': {
      'post': {
        'operationId': 'c.anonCircle',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'kind': {'type': 'string', 'const': 'circle'},
                    'radius': {'type': 'number'},
                  },
                  'required': ['kind', 'radius'],
                },
              },
            },
          },
        },
      },
    },
    '/c/optNullableInput': {
      'post': {
        'operationId': 'c.optNullableInput',
        'requestBody': {
          'content': {
            'application/json': {
              'schema': {
                'type': ['string', 'null'],
              },
            },
          },
        },
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {'type': 'string'},
              },
            },
          },
        },
      },
    },
    '/c/optNullableMapInput': {
      'post': {
        'operationId': 'c.optNullableMapInput',
        'requestBody': {
          'content': {
            'application/json': {
              'schema': {
                'anyOf': [
                  {
                    'type': 'array',
                    'x-native-type': 'map',
                    'items': {
                      'type': 'array',
                      'prefixItems': [
                        {'type': 'string'},
                        {'type': 'string', 'x-native-type': 'date'},
                      ],
                    },
                  },
                  {'type': 'null'},
                ],
              },
            },
          },
        },
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {'not': <String, Object?>{}},
              },
            },
          },
        },
      },
    },
    '/c/alwaysThrows': {
      'post': {
        'operationId': 'c.alwaysThrows',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {'not': <String, Object?>{}},
              },
            },
          },
        },
      },
    },
    '/c/nullReturnStream': {
      'post': {
        'operationId': 'c.nullReturnStream',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'text/event-stream': {
                'itemSchema': {
                  'oneOf': [
                    {
                      'type': 'object',
                      'properties': {
                        'event': {'const': 'message'},
                        'data': {
                          'type': 'string',
                          'contentMediaType': 'application/json',
                          'contentSchema': {
                            'type': 'object',
                            'properties': {
                              'label': {'type': 'string'},
                            },
                            'required': ['label'],
                          },
                        },
                      },
                      'required': ['event', 'data'],
                    },
                    {
                      'type': 'object',
                      'properties': {
                        'event': {'const': 'close'},
                        'data': {
                          'type': 'string',
                          'contentMediaType': 'application/json',
                          'contentSchema': {'type': 'null'},
                        },
                      },
                      'required': ['event', 'data'],
                    },
                  ],
                },
              },
            },
          },
        },
      },
    },
    '/d/firstEnum': {
      'post': {
        'operationId': 'd.firstEnum',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'string',
                  'enum': ['open', 'closed'],
                },
              },
            },
          },
        },
      },
    },
    '/d/secondEnum': {
      'post': {
        'operationId': 'd.secondEnum',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'string',
                  'enum': ['open', 'closed'],
                },
              },
            },
          },
        },
      },
    },
    '/e/collections': {
      'post': {
        'operationId': 'e.collections',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'nestedStrings': {
                      'type': 'array',
                      'items': {
                        'type': 'array',
                        'items': {'type': 'string'},
                      },
                    },
                    'nestedDoubles': {
                      'type': 'array',
                      'items': {
                        'type': 'array',
                        'items': {'type': 'number'},
                      },
                    },
                    'nullableStrings': {
                      'type': 'array',
                      'items': {
                        'type': ['string', 'null'],
                      },
                    },
                    'nullableDoubles': {
                      'type': 'array',
                      'items': {
                        'type': ['number', 'null'],
                      },
                    },
                    'nullableCircles': {
                      'type': 'array',
                      'items': {
                        'anyOf': [
                          {r'$ref': '#/components/schemas/Circle'},
                          {'type': 'null'},
                        ],
                      },
                    },
                    'statuses': {
                      'type': 'array',
                      'items': {
                        'type': 'string',
                        'enum': ['open', 'closed'],
                      },
                    },
                    'doubleSet': {
                      'type': 'array',
                      'x-native-type': 'set',
                      'items': {'type': 'number'},
                    },
                    'circleMap': {
                      'type': 'object',
                      'additionalProperties': {
                        r'$ref': '#/components/schemas/Circle',
                      },
                    },
                    'listMap': {
                      'type': 'object',
                      'additionalProperties': {
                        'type': 'array',
                        'items': {'type': 'string'},
                      },
                    },
                    'doubleRpcMap': {
                      'type': 'array',
                      'x-native-type': 'map',
                      'items': {
                        'type': 'array',
                        'prefixItems': [
                          {'type': 'string', 'x-native-type': 'bigint'},
                          {'type': 'number'},
                        ],
                      },
                    },
                    'anyRpcMap': {
                      'type': 'array',
                      'x-native-type': 'map',
                      'items': {
                        'type': 'array',
                        'prefixItems': [
                          <String, Object?>{},
                          <String, Object?>{},
                        ],
                      },
                    },
                    'nullableList': {
                      'anyOf': [
                        {
                          'type': 'array',
                          'items': {'type': 'string'},
                        },
                        {'type': 'null'},
                      ],
                    },
                    'optNullableList': {
                      'anyOf': [
                        {
                          'type': 'array',
                          'items': {'type': 'string'},
                        },
                        {'type': 'null'},
                      ],
                    },
                    'optNullableMap': {
                      'anyOf': [
                        {
                          'type': 'array',
                          'x-native-type': 'map',
                          'items': {
                            'type': 'array',
                            'prefixItems': [
                              {'type': 'string'},
                              {'type': 'string', 'x-native-type': 'date'},
                            ],
                          },
                        },
                        {'type': 'null'},
                      ],
                    },
                  },
                  'required': [
                    'nestedStrings',
                    'nestedDoubles',
                    'nullableStrings',
                    'nullableDoubles',
                    'nullableCircles',
                    'statuses',
                    'doubleSet',
                    'circleMap',
                    'listMap',
                    'doubleRpcMap',
                    'anyRpcMap',
                    'nullableList',
                  ],
                },
              },
            },
          },
          '400': {
            'description': 'Bad state',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'defined': {'const': true},
                    'code': {'const': 'BAD_STATE'},
                    'message': {'type': 'string'},
                    'data': {
                      'type': 'object',
                      'properties': {
                        'kind': {'type': 'string', 'const': 'circle'},
                        'radius': {'type': 'number'},
                      },
                      'required': ['kind', 'radius'],
                    },
                  },
                  'required': ['defined', 'code', 'message', 'data'],
                },
              },
            },
          },
        },
      },
    },
    '/u/ping': {
      'post': {
        'operationId': 'u.ping',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/u/undefined': {
      'post': {
        'operationId': 'u.undefined',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/a.b/c': {
      'post': {
        'operationId': 'a.b.c',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/x-y/get': {
      'post': {
        'operationId': 'x-y.get',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/caf%C3%A9/get': {
      'post': {
        'operationId': 'café.get',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/caf/get': {
      'post': {
        'operationId': 'caf.get',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    '/2fa/verify': {
      'post': {
        'operationId': '2fa.verify',
        'responses': {
          '200': {'description': 'OK', 'content': <String, Object?>{}},
        },
      },
    },
    // Members named like the types their siblings use, and text with newlines.
    '/names/bool': {
      'post': {
        'operationId': 'names.bool',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {'type': 'boolean'},
              },
            },
          },
        },
      },
    },
    '/names/int': {
      'post': {
        'operationId': 'names.int',
        'responses': {
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'bool': {'type': 'boolean'},
                    'int': {'type': 'integer'},
                    'double': {'type': 'number'},
                    'num': {'type': 'number'},
                    'line\nbreak': {
                      'anyOf': [
                        {
                          'type': 'string',
                          'enum': [',', '\n'],
                        },
                        {'type': 'string', 'const': ','},
                      ],
                    },
                  },
                  'required': ['bool', 'int', 'double', 'num', 'line\nbreak'],
                },
              },
            },
          },
        },
      },
    },
  },
});

void main() {
  final update = Platform.environment['UPDATE_GOLDEN'] == '1';

  test('conformance golden matches generator output', () {
    const specPath = '../../conformance/spec.json';
    final specSource = File(specPath).readAsStringSync();
    final expected = _renderGolden(
      specSource: specSource,
      specPath: specPath,
      partOf: 'api.dart',
    );
    _checkGolden(
      goldenPath: 'test/golden/api.g.dart',
      expected: expected,
      update: update,
    );
  });

  test('edge cases golden matches generator output', () {
    final expected = _renderGolden(
      specSource: _edgeCasesSpec,
      specPath: 'edge_cases.json',
      partOf: 'edge_cases.dart',
      apiName: 'EdgeApi',
    );
    _checkGolden(
      goldenPath: 'test/golden/edge_cases.g.dart',
      expected: expected,
      update: update,
    );
  });
}
