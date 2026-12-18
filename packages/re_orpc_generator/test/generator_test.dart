import 'dart:convert';
import 'dart:io';

import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:re_orpc_generator/re_orpc_generator.dart';
import 'package:test/test.dart';

// Stands in for package:re_orpc, which the generator locates by name.
const _reOrpcStub = '''
class ORPCApi {
  const ORPCApi(this.spec, {this.name = 'Api'});
  final String spec;
  final String name;
}
''';

String _library({String annotation = "@ORPCApi('orpc/spec.json')"}) =>
    '''
$annotation
library;

import 'package:re_orpc/re_orpc.dart';

part 'api.g.dart';
''';

Future<TestBuilderResult> _build(
  String spec, {
  String? library,
  bool withSpec = true,
  List<String>? warnings,
}) => testBuilder(
  orpcApiBuilder(BuilderOptions.empty),
  {
    're_orpc|lib/re_orpc.dart': _reOrpcStub,
    if (withSpec) 'a|orpc/spec.json': spec,
    'a|lib/api.dart': library ?? _library(),
  },
  rootPackage: 'a',
  flattenOutput: true,
  onLog: (record) {
    if (warnings != null && record.level.name == 'WARNING') {
      warnings.add(record.message);
    }
  },
);

Future<String> _generate(
  String spec, {
  String? library,
  List<String>? warnings,
}) async {
  final result = await _build(spec, library: library, warnings: warnings);
  expect(result.succeeded, isTrue, reason: result.errors.join('\n'));
  return result.readerWriter.testing.readString(
    AssetId('a', 'lib/api.re_orpc.g.part'),
  );
}

Future<String> _failure(String spec, {bool withSpec = true}) async {
  final result = await _build(spec, withSpec: withSpec);
  expect(result.succeeded, isFalse);
  return result.errors.join('\n');
}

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
  final fixture = File('test/fixtures/sample_spec.json').readAsStringSync();

  group('ORPCApiGenerator', () {
    test('generates typed client, routers, types, streams, and errors from '
        'sample_spec.json', () async {
      final warnings = <String>[];
      final out = await _generate(fixture, warnings: warnings);

      expect(warnings, isEmpty);
      expect(out, contains('// ignore_for_file: type=lint'));
      expect(out, contains('// generated_from: orpc/spec.json'));
      expect(out, contains('final class Api {'));
      expect(
        out,
        contains('List<ORPCClientInterceptor> interceptors = const []'),
      );
      expect(out, contains('ApiUsers get users => ApiUsers._(_client);'));
      expect(out, contains('ApiLive get live => ApiLive._(_client);'));

      // Required, optional, primitive, list, and no-input procedures.
      expect(
        out,
        contains(
          'Future<User> get(UsersGetInput input, {ClientOptions? options})',
        ),
      );
      expect(out, contains("const <String>['users', 'get']"));
      expect(out, contains('Future<Object?> ping({ClientOptions? options})'));
      expect(
        out,
        contains(
          'Future<int> optional({InputOptionalInput? input, ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'Future<SchemaOptionalOutput?> optional({ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'Future<SchemaNullableOutput?> nullable({ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'Future<bool> primitive(String input, {ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'Future<int> list(List<DateTime> input, {ClientOptions? options})',
        ),
      );

      // Reserved words and `undefined` shadowing protection.
      expect(out, contains('Future<void> void_({ClientOptions? options})'));
      expect(out, contains('Future<void> null_({ClientOptions? options})'));
      expect(out, contains('Future<void> undefined({ClientOptions? options})'));
      expect(out, contains(r'const Object _$undefined = undefined;'));

      // Component types, native types, and cast-view getters.
      expect(out, contains('extension type User.fromValue('));
      expect(out, contains('extension type Task.fromValue('));
      expect(out, contains('extension type Money.fromValue('));
      expect(out, contains('DateTime get createdAt =>'));
      expect(out, contains('BigInt get score =>'));
      expect(
        out,
        contains(
          "Set<String> get tags => (json['tags'] as Set<Object?>).cast<String>();",
        ),
      );
      expect(out, contains('({String? value})? get nick =>'));
      expect(
        out,
        contains('double get lat => (json[\'lat\'] as num).toDouble();'),
      );
      expect(out, contains('int get age =>'));
      expect(out, contains('Uri get url =>'));
      expect(out, contains("'map': RPCMap(map)"));
      expect(out, contains('List<Object?> get pair =>'));

      // Discriminated unions (with constructors) and open enums.
      expect(out, contains('extension type const UserRole._(String value)'));
      expect(out, contains("static const aB = SchemaFieldsOutputE._('a-b');"));
      expect(
        out,
        contains('InferredShapeOutput.circle(InferredShapeOutputCircle value)'),
      );
      expect(out, contains('InferredShapeOutputCircle? get asCircle =>'));
      expect(out, contains('InferredShapeOutputSquare? get asSquare =>'));

      // Streams.
      expect(
        out,
        contains(
          'ORPCStream<LiveTicksEvent, LiveTicksReturn> ticks({\n'
          '    LiveTicksInput? input,\n'
          '    ClientOptions? options,\n'
          '  })',
        ),
      );
      expect(
        out,
        contains(
          'ORPCStream<LiveEndlessEvent, Object?> endless({ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'ORPCStream<Task, LiveInferredReturn> inferred({ClientOptions? options})',
        ),
      );
      expect(
        out,
        contains(
          'ORPCStream<LiveChangesEvent, void> changes({ClientOptions? options})',
        ),
      );

      // Procedure error wrappers check `error.defined`.
      expect(
        out,
        contains(
          'extension type const UsersGetError(ORPCError error) '
          'implements ORPCError {',
        ),
      );
      expect(
        out,
        contains(
          "bool get isNotFound => error.defined && error.code == 'NOT_FOUND';",
        ),
      );
      expect(out, contains('NotFoundData? get notFoundData =>'));
      expect(
        out,
        contains(
          "bool get isForbidden => error.defined && error.code == 'FORBIDDEN';",
        ),
      );
      expect(out, contains('Object? get forbiddenData =>'));
      expect(out, contains('extension type const InferredTypedErrorError('));
      expect(
        out,
        contains("bool get isGone => error.defined && error.code == 'GONE';"),
      );
      expect(out, contains('GoneData? get goneData =>'));

      // Equal shapes share one declaration and emit per-use typedefs.
      expect(out, isNot(contains('extension type SchemaOptionalOutput')));
      expect(out, isNot(contains('extension type SchemaNullableOutput')));
      expect(out, isNot(contains('extension type LiveTicksReturn')));
      expect(
        out,
        contains('typedef SchemaOptionalOutput = InputOptionalInput;'),
      );
      expect(
        out,
        contains('typedef SchemaNullableOutput = InputOptionalInput;'),
      );
      expect(out, contains('typedef LiveTicksReturn = LiveInferredReturn;'));
    });

    test('honors custom root class name', () async {
      final out = await _generate(
        _doc({
          '/ping': {'post': _op('ping')},
        }),
        library: _library(
          annotation: "@ORPCApi('orpc/spec.json', name: 'Backend')",
        ),
      );
      expect(out, contains('final class Backend {'));
      expect(out, contains('Backend('));
      expect(out, contains('const Backend.client(this._client);'));
    });

    test('ignores libraries without @ORPCApi', () async {
      final result = await _build(
        fixture,
        library: "library;\n\nimport 'package:re_orpc/re_orpc.dart';\n",
      );
      expect(result.succeeded, isTrue);
      expect(
        result.readerWriter.testing.exists(
          AssetId('a', 'lib/api.re_orpc.g.part'),
        ),
        isFalse,
      );
    });

    test(
      'emits positional Object? input and Future<void> for x-re-orpc, null, and never',
      () async {
        final out = await _generate(
          _doc({
            '/v': {
              'post': _op('ops.doVoid', xReOrpc: {'output': 'void'}),
            },
            '/a': {
              'post': _op('ops.doAny', xReOrpc: {'output': 'any'}),
            },
            '/e': {
              'post': _op(
                'ops.echo',
                xReOrpc: {'input': 'any', 'output': 'any'},
              ),
            },
            '/o': {
              'post': _op(
                'ops.doOpt',
                responses: _jsonResp({
                  'type': 'object',
                  'properties': {
                    'id': {'type': 'string'},
                  },
                  'required': ['id'],
                }),
                xReOrpc: {'output': 'optional'},
              ),
            },
            '/u': {'post': _op('ops.unmarked')},
            '/n': {
              'post': _op(
                'ops.nullOnly',
                responses: _jsonResp({'type': 'null'}),
              ),
            },
            '/t': {
              'post': _op(
                'ops.alwaysThrows',
                responses: _jsonResp({'not': <String, Object?>{}}),
              ),
            },
          }),
        );
        expect(out, contains('Future<void> doVoid({ClientOptions? options})'));
        expect(out, contains(r'_$asVoid,'));
        expect(
          out,
          contains('Future<Object?> doAny({ClientOptions? options})'),
        );
        expect(
          out,
          contains(
            'Future<Object?> echo(Object? input, {ClientOptions? options})',
          ),
        );
        expect(
          out,
          contains('Future<OpsDoOptOutput?> doOpt({ClientOptions? options})'),
        );
        expect(
          out,
          contains('Future<Object?> unmarked({ClientOptions? options})'),
        );
        expect(
          out,
          contains('Future<void> nullOnly({ClientOptions? options})'),
        );
        expect(
          out,
          contains('Future<void> alwaysThrows({ClientOptions? options})'),
        );

        final badInput = await _failure(
          _doc({
            '/bad': {
              'post': _op('ops.badInput', xReOrpc: {'input': 'unknown'}),
            },
          }),
        );
        expect(badInput, contains('ops.badInput'));
        expect(badInput, contains('x-re-orpc.input'));
      },
    );

    test('handles recursive component refs and tricky identifiers', () async {
      final out = await _generate(
        _doc(
          {
            '/tree': {
              'post': _op(
                'a-b.void',
                responses: _jsonResp({r'$ref': '#/components/schemas/Tree'}),
              ),
            },
            '/null': {
              'post': _op(
                'a-b.null',
                requestBody: {
                  'required': true,
                  'content': {
                    'application/json': {
                      'schema': {
                        'type': 'object',
                        'properties': {
                          'void': {'type': 'string'},
                          'null': {'type': 'integer'},
                          'list': {'type': 'boolean'},
                          'get': {'type': 'number'},
                          'a-b': {'type': 'string'},
                        },
                        'required': ['void', 'null', 'list', 'get', 'a-b'],
                      },
                    },
                  },
                },
                responses: _jsonResp({'type': 'string'}),
              ),
            },
          },
          components: {
            'Tree': {
              'type': 'object',
              'properties': {
                'label': {'type': 'string'},
                'kids': {
                  'type': 'array',
                  'items': {r'$ref': '#/components/schemas/Tree'},
                },
              },
              'required': ['label', 'kids'],
            },
          },
        ),
      );
      expect(out, contains('ApiAB get aB => ApiAB._(_client);'));
      expect(out, contains('Future<Tree> void_({ClientOptions? options})'));
      expect(out, contains('Future<String> null_(ABNullInput input,'));
      expect(out, contains('required String void_'));
      expect(out, contains('required int null_'));
      expect(out, contains('required bool list'));
      expect(out, contains('required double get'));
      expect(out, contains('required String aB'));
      expect(out, contains('extension type Tree.fromValue('));
      expect(out, contains(r'_$decodeTree(e0);'));
    });

    test(
      'skips file/binary procedures (including JSON format: binary) with warnings',
      () async {
        final warnings = <String>[];
        final out = await _generate(
          _doc({
            '/upload': {
              'post': _op(
                'media.upload',
                requestBody: {
                  'required': true,
                  'content': {
                    'multipart/form-data': {
                      'schema': {'type': 'string', 'format': 'binary'},
                    },
                  },
                },
              ),
            },
            '/rawBinary': {
              'post': _op(
                'media.rawBinary',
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
            '/list': {
              'post': _op(
                'media.list',
                responses: _jsonResp({
                  'type': 'array',
                  'items': {
                    'type': 'object',
                    'properties': {
                      'id': {'type': 'string'},
                    },
                    'required': ['id'],
                  },
                }),
              ),
            },
          }),
          warnings: warnings,
        );
        expect(warnings, hasLength(2));
        expect(warnings[0], contains('media.upload'));
        expect(warnings[1], contains('media.rawBinary'));
        expect(out, isNot(contains('upload')));
        expect(out, isNot(contains('rawBinary')));
        expect(out, contains('Future<List<MediaListOutputItem>> list('));
      },
    );

    test(
      'reuses shared error component data across procedures without numbering',
      () async {
        final out = await _generate(
          _doc(
            {
              '/a': {
                'post': _op(
                  'items.get',
                  responses: {
                    '200': {
                      'description': 'OK',
                      'content': <String, Object?>{},
                    },
                    '404': {
                      'description': 'Not found',
                      'content': {
                        'application/json': {
                          'schema': {r'$ref': '#/components/schemas/NotFound'},
                        },
                      },
                    },
                  },
                ),
              },
              '/b': {
                'post': _op(
                  'items.delete',
                  responses: {
                    '200': {
                      'description': 'OK',
                      'content': <String, Object?>{},
                    },
                    '404': {
                      'description': 'Not found',
                      'content': {
                        'application/json': {
                          'schema': {r'$ref': '#/components/schemas/NotFound'},
                        },
                      },
                    },
                  },
                ),
              },
            },
            components: {
              'NotFound': {
                'type': 'object',
                'properties': {
                  'defined': {'const': true},
                  'code': {'const': 'NOT_FOUND'},
                  'message': {'type': 'string'},
                  'data': {
                    'type': 'object',
                    'properties': {
                      'id': {'type': 'string'},
                    },
                    'required': ['id'],
                  },
                },
                'required': ['defined', 'code', 'message', 'data'],
              },
            },
          ),
        );
        expect(out, contains('extension type NotFoundData.fromValue('));
        expect(out, isNot(contains('NotFoundData2')));
      },
    );

    test('fails on unknown schema with procedure and path in error', () async {
      final error = await _failure(
        _doc({
          '/bad': {
            'post': _op(
              'reports.run',
              responses: _jsonResp({
                'type': 'object',
                'properties': {
                  'payload': {'type': 'unknown-kind'},
                },
              }),
            ),
          },
        }),
      );
      expect(error, contains('reports.run'));
      expect(error, contains('output.properties.payload'));
    });

    test('fails on missing spec and colliding router members', () async {
      final missing = await _failure('', withSpec: false);
      expect(missing, contains('re-orpc-spec'));

      final collision = await _failure(
        _doc({
          '/a': {'post': _op('users.get_one')},
          '/b': {'post': _op('users.getOne')},
        }),
      );
      expect(collision, contains('`users.getOne`'));
      expect(collision, contains('`users.get_one`'));
    });
  });
}
