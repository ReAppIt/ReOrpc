import 'dart:async';

import 'package:re_orpc/re_orpc.dart';
import 'package:test/test.dart';

import 'golden/api.dart';
import 'golden/edge_cases.dart';

Matcher _throwsDecodeError(String procedure) => throwsA(
  isA<FormatException>().having(
    (error) => error.message,
    'message',
    startsWith('$procedure: '),
  ),
);

AsyncIteratorClass<Object?, Object?> _iteratorOf(
  List<Object?> events, {
  Object? returnValue,
  void Function(AsyncCleanupState state)? onCleanup,
}) {
  var index = 0;
  return AsyncIteratorClass<Object?, Object?>(
    () async {
      if (index < events.length) {
        return IteratorYield<Object?, Object?>(events[index++]);
      }
      return IteratorDone<Object?, Object?>(returnValue);
    },
    (state) {
      onCleanup?.call(state);
    },
  );
}

final class _RecordingLink implements ClientLink {
  final List<({List<String> path, Object? input, ClientOptions options})>
  calls = [];
  Object? nextResponse;

  ({List<String> path, Object? input, ClientOptions options}) get lastCall =>
      calls.last;

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) async {
    calls.add((path: path, input: input, options: options));
    return nextResponse;
  }
}

Map<String, Object?> _validProfileMap({
  bool includeNick = false,
  Object? nick,
}) => <String, Object?>{
  'id': 'p1',
  'name': 'Ada',
  'role': 'admin',
  'createdAt': DateTime.utc(2025, 1, 2),
  'score': BigInt.parse('9007199254740993'),
  'tags': <Object?>{'alpha', 'beta'},
  if (includeNick) 'nick': nick,
  'rating': 4,
  'age': 30,
  'active': true,
  'weights': <String, Object?>{'a': 1, 'b': 2.5},
  'milestones': RPCMap<Object?, Object?>({'launch': DateTime.utc(2025, 6, 1)}),
};

Map<String, Object?> _validTaskRecordMap({
  bool includeMaybe = false,
  Object? maybe,
  bool includeNote = false,
  Object? note,
}) => <String, Object?>{
  'id': 't1',
  'position': 1,
  'weight': 2,
  'done': false,
  'due': DateTime.utc(2025, 2, 3),
  if (includeNote) 'note': note,
  if (includeMaybe) 'maybe': maybe,
  'tags': <Object?>['core', 'urgent'],
  'extra': <String, Object?>{'priority': 3},
  'status': 'open',
  'pair': <Object?>['k', 3],
  'homepage': Uri.parse('https://example.com/tasks/1'),
  'owner': <String, Object?>{'id': 'o1', 'name': 'Sam'},
};

Map<String, Object?> _validCollectionsMap({
  bool includeOptNullableList = false,
  Object? optNullableList,
  bool includeOptNullableMap = false,
  Object? optNullableMap,
}) => <String, Object?>{
  'nestedStrings': <Object?>[
    <Object?>['a', 'b'],
  ],
  'nestedDoubles': <Object?>[
    <Object?>[1, 2.5],
  ],
  'nullableStrings': <Object?>['x', null],
  'nullableDoubles': <Object?>[1, null, 2.5],
  'nullableCircles': <Object?>[
    <String, Object?>{'kind': 'circle', 'radius': 3},
    null,
  ],
  'statuses': <Object?>['open', 'closed'],
  'doubleSet': <Object?>{1, 2.5},
  'circleMap': <String, Object?>{
    'first': <String, Object?>{'kind': 'circle', 'radius': 4},
  },
  'listMap': <String, Object?>{
    'tags': <Object?>['one', 'two'],
  },
  'doubleRpcMap': RPCMap<Object?, Object?>({BigInt.one: 2}),
  'anyRpcMap': RPCMap<Object?, Object?>({'k': 123, 2: null}),
  'nullableList': <Object?>['n1'],
  if (includeOptNullableList) 'optNullableList': optNullableList,
  if (includeOptNullableMap) 'optNullableMap': optNullableMap,
};

void main() {
  late _RecordingLink link;
  late Api api;
  late EdgeApi edgeApi;

  setUp(() {
    link = _RecordingLink();
    api = Api(link);
    edgeApi = EdgeApi(link);
  });

  group('client construction and options', () {
    test(
      'Api(link, interceptors) and Api.client(client) forward calls',
      () async {
        final intercepted = <List<String>>[];
        Future<Object?> record(
          ORPCClientInterceptorOptions options,
          Future<Object?> Function([ORPCClientInterceptorOptions? options])
          next,
        ) {
          intercepted.add(options.path);
          return next();
        }

        final withInterceptors = Api(link, interceptors: [record]);
        await withInterceptors.values.ping();
        expect(link.lastCall.path, ['values', 'ping']);
        expect(intercepted, [
          ['values', 'ping'],
        ]);

        final token = CancelToken();
        final prefixed = Api.client(
          ORPCClient(link, path: const ['v1'], interceptors: [record]),
        );
        final opts = ClientOptions(
          signal: token,
          lastEventId: '42',
          context: const ClientContext(['tag']),
        );
        await prefixed.values.ping(options: opts);
        expect(link.lastCall.path, ['v1', 'values', 'ping']);
        expect(link.lastCall.options, opts);
        expect(link.lastCall.options.signal, same(token));
        expect(link.lastCall.options.lastEventId, '42');
        expect(link.lastCall.options.context.get<String>(), 'tag');
        expect(intercepted, [
          ['values', 'ping'],
          ['v1', 'values', 'ping'],
        ]);
      },
    );
  });

  group('inputs', () {
    test(
      'no-request-body procedures send undefined by default, null as null, and values as given',
      () async {
        await api.values.ping();
        expect(link.lastCall.input, same(undefined));

        await api.values.ping(input: null);
        expect(link.lastCall.input, isNull);

        await api.values.ping(input: 'payload');
        expect(link.lastCall.input, 'payload');

        await api.schemas.voidOut();
        expect(link.lastCall.input, same(undefined));

        await api.schemas.nullOut();
        expect(link.lastCall.input, same(undefined));

        await edgeApi.u.ping();
        expect(link.lastCall.input, same(undefined));

        await edgeApi.u.undefined();
        expect(link.lastCall.input, same(undefined));

        await edgeApi.u.undefined(input: null);
        expect(link.lastCall.input, isNull);

        await edgeApi.u.undefined(input: 42);
        expect(link.lastCall.input, 42);
      },
    );

    test(
      'non-identifier path segments send exact decoded wire segments',
      () async {
        await edgeApi.aB.c();
        expect(link.lastCall.path, ['a.b', 'c']);
        expect(link.lastCall.input, same(undefined));

        await edgeApi.xY.get();
        expect(link.lastCall.path, ['x-y', 'get']);

        await edgeApi.cafU00e9.get();
        expect(link.lastCall.path, ['café', 'get']);

        await edgeApi.caf.get();
        expect(link.lastCall.path, ['caf', 'get']);

        await edgeApi.$2fa.verify(input: '123456');
        expect(link.lastCall.path, ['2fa', 'verify']);
        expect(link.lastCall.input, '123456');
      },
    );

    test(
      'omitted optional inputs send undefined, provided send payload',
      () async {
        link.nextResponse = 'default';
        final omitted = await api.schemas.optionalInput();
        expect(omitted, 'default');
        expect(link.lastCall.path, ['schemas', 'optionalInput']);
        expect(link.lastCall.input, same(undefined));

        link.nextResponse = 'custom';
        final provided = await api.schemas.optionalInput(
          input: SchemasOptionalInputInput(label: 'custom'),
        );
        expect(provided, 'custom');
        expect(link.lastCall.input, {'label': 'custom'});
      },
    );

    test(
      'untyped named input sends undefined when omitted and exact value when given',
      () async {
        link.nextResponse = null;
        await api.values.echo();
        expect(link.lastCall.input, same(undefined));

        await api.values.echo(input: null);
        expect(link.lastCall.input, isNull);

        await api.values.echo(input: undefined);
        expect(link.lastCall.input, same(undefined));

        final payload = {'a': 1, 'b': BigInt.two};
        link.nextResponse = payload;
        expect(await api.values.echo(input: payload), same(payload));
        expect(link.lastCall.input, same(payload));

        link.nextResponse = null;
        await api.schemas.anyOut();
        expect(link.lastCall.input, same(undefined));

        await api.schemas.anyOut(input: null);
        expect(link.lastCall.input, isNull);

        link.nextResponse = 'ok';
        expect(await api.schemas.anyOut(input: 'ok'), 'ok');
        expect(link.lastCall.input, 'ok');
      },
    );

    test(
      'optional-nullable inputs distinguish omitted, null, and value',
      () async {
        link.nextResponse = 'ok';
        await edgeApi.c.optNullableInput();
        expect(link.lastCall.input, same(undefined));

        await edgeApi.c.optNullableInput(input: (value: null));
        expect(link.lastCall.input, isNull);

        await edgeApi.c.optNullableInput(input: (value: 'hello'));
        expect(link.lastCall.input, 'hello');

        final dt = DateTime.utc(2025, 3, 4);
        await edgeApi.c.optNullableMapInput();
        expect(link.lastCall.input, same(undefined));

        await edgeApi.c.optNullableMapInput(input: (value: null));
        expect(link.lastCall.input, isNull);

        await edgeApi.c.optNullableMapInput(input: (value: {'start': dt}));
        expect(link.lastCall.input, isA<RPCMap<Object?, Object?>>());
        expect(link.lastCall.input, {'start': dt});
      },
    );

    test(
      'required inputs omit absent optional fields and wrap native maps as RPCMap',
      () async {
        link.nextResponse = _validProfileMap();
        await api.schemas.profile(SchemasProfileInput(id: 'u1'));
        final sentWithoutSince = link.lastCall.input! as Map<String, Object?>;
        expect(sentWithoutSince, {'id': 'u1'});
        expect(sentWithoutSince.containsKey('since'), isFalse);

        final since = DateTime.utc(2025, 1, 1);
        await api.schemas.profile(SchemasProfileInput(id: 'u2', since: since));
        expect(link.lastCall.input, {'id': 'u2', 'since': since});

        final when = DateTime.utc(2025, 5, 6);
        final lookupDate = DateTime.utc(2025, 7, 8);
        link.nextResponse = <String, Object?>{
          'count': BigInt.from(7),
          'when': when,
          'tags': <Object?>{'x'},
          'lookup': RPCMap<Object?, Object?>({'k': lookupDate}),
          'url': Uri.parse('https://example.com'),
          'nan': double.nan,
          'inf': double.infinity,
          'negInf': double.negativeInfinity,
          'nested': <String, Object?>{
            'dates': <Object?>{when},
            'byId': RPCMap<Object?, Object?>({
              BigInt.from(7): Uri.parse('https://example.com/7'),
            }),
          },
        };
        await api.values.natives(
          ValuesNativesInput(
            count: BigInt.from(7),
            when: when,
            tags: {'x'},
            lookup: {'k': lookupDate},
          ),
        );
        final sentNatives = link.lastCall.input! as Map<String, Object?>;
        expect(sentNatives['count'], BigInt.from(7));
        expect(sentNatives['when'], when);
        expect(sentNatives['tags'], {'x'});
        expect(sentNatives['lookup'], isA<RPCMap<Object?, Object?>>());
        expect(sentNatives['lookup'], {'k': lookupDate});
      },
    );

    test('recursive component input preserves nested tree structure', () async {
      final tree = TreeNode(
        id: 'root',
        children: [TreeNode(id: 'leaf', children: const [])],
      );
      link.nextResponse = <String, Object?>{
        'id': 'root',
        'children': <Object?>[
          <String, Object?>{'id': 'leaf', 'children': <Object?>[]},
        ],
      };
      final out = await api.schemas.tree(tree);
      expect(out.id, 'root');
      expect(out.children.single.id, 'leaf');
      expect(link.lastCall.input, {
        'id': 'root',
        'children': [
          {'id': 'leaf', 'children': <Object?>[]},
        ],
      });
    });
  });

  group('outputs', () {
    test('null-only and never outputs return Future<void>', () async {
      link.nextResponse = null;
      final Future<void> f1 = api.schemas.nullOut();
      final Future<void> f2 = edgeApi.c.alwaysThrows();
      await Future.wait([f1, f2]);
    });

    test(
      'empty-content outputs pass values through verbatim as Object?',
      () async {
        for (final value in [
          null,
          42,
          'hi',
          {'opaque': true},
        ]) {
          link.nextResponse = value;
          expect(await api.values.echo(input: value), value);
          expect(await api.values.nothing(), value);
          expect(await api.values.ping(), value);
          expect(await api.schemas.voidOut(), value);
          expect(await api.schemas.undefinedOut(), value);
          expect(await api.inferred.unknownOut(), value);
          expect(await api.inferred.asyncNothing(), value);
        }
      },
    );

    test(
      'nullable outputs accept null while plain Profile output rejects null',
      () async {
        link.nextResponse = null;
        await expectLater(
          api.schemas.optionalOut(SchemasOptionalOutInput(present: false)),
          _throwsDecodeError('schemas.optionalOut'),
        );
        expect(
          await api.schemas.nullableOut(
            SchemasNullableOutInput(present: false),
          ),
          isNull,
        );
        expect(
          await api.inferred.maybeRecord(
            InferredMaybeRecordInput(found: false),
          ),
          isNull,
        );

        link.nextResponse = _validProfileMap();
        final Profile optProfile = await api.schemas.optionalOut(
          SchemasOptionalOutInput(present: true),
        );
        expect(optProfile.name, 'Ada');

        final nullableProfile = await api.schemas.nullableOut(
          SchemasNullableOutInput(present: true),
        );
        expect(nullableProfile?.id, 'p1');

        link.nextResponse = <String, Object?>{'id': 123};
        await expectLater(
          api.schemas.optionalOut(SchemasOptionalOutInput(present: true)),
          _throwsDecodeError('schemas.optionalOut'),
        );
      },
    );
  });

  group('eager decoders', () {
    test(
      'Profile decoder accepts valid data including int-to-double and open enum',
      () async {
        final raw = _validProfileMap()..['role'] = 'future-role';
        link.nextResponse = raw;
        final profile = await api.schemas.profile(
          SchemasProfileInput(id: 'p1'),
        );
        expect(profile.id, 'p1');
        expect(profile.role, 'future-role');
        expect(profile.createdAt, DateTime.utc(2025, 1, 2));
        expect(profile.score, BigInt.parse('9007199254740993'));
        expect(profile.tags, {'alpha', 'beta'});
        expect(profile.rating, 4.0);
        expect(profile.rating, isA<double>());
        expect(profile.age, 30);
        expect(profile.active, isTrue);
        expect(profile.weights, {'a': 1.0, 'b': 2.5});
        expect(profile.milestones, {'launch': DateTime.utc(2025, 6, 1)});
      },
    );

    test(
      'Profile decoder rejects wrong types, doubles for ints, and missing fields',
      () async {
        Future<void> expectRejected(Object? raw) async {
          link.nextResponse = raw;
          await expectLater(
            api.schemas.profile(SchemasProfileInput(id: 'p1')),
            _throwsDecodeError('schemas.profile'),
          );
        }

        await expectRejected(null);
        await expectRejected('not-a-map');
        await expectRejected(<Object?>[]);
        await expectRejected(_validProfileMap()..remove('id'));
        await expectRejected(_validProfileMap()..['id'] = 123);
        await expectRejected(_validProfileMap()..['role'] = 99);
        await expectRejected(_validProfileMap()..['createdAt'] = '2025-01-02');
        await expectRejected(_validProfileMap()..['score'] = 42);
        await expectRejected(_validProfileMap()..['tags'] = <Object?>['alpha']);
        await expectRejected(_validProfileMap()..['tags'] = <Object?>{123});
        await expectRejected(_validProfileMap()..['nick'] = 123);
        await expectRejected(_validProfileMap()..['rating'] = '4.5');
        // Both fractional and whole-valued doubles must fail where int is declared.
        await expectRejected(_validProfileMap()..['age'] = 30.5);
        await expectRejected(_validProfileMap()..['age'] = 30.0);
        await expectRejected(_validProfileMap()..['age'] = '30');
        await expectRejected(_validProfileMap()..['active'] = 'true');
        await expectRejected(
          _validProfileMap()..['weights'] = <String, Object?>{'a': 'bad'},
        );
        // Native map requires RPCMap, not plain Map.
        await expectRejected(
          _validProfileMap()
            ..['milestones'] = <String, Object?>{'launch': DateTime.utc(2025)},
        );
        await expectRejected(
          _validProfileMap()
            ..['milestones'] = RPCMap<Object?, Object?>({
              123: DateTime.utc(2025),
            }),
        );
        await expectRejected(
          _validProfileMap()
            ..['milestones'] = RPCMap<Object?, Object?>({
              'launch': '2025-01-01',
            }),
        );
      },
    );

    test(
      'TaskRecord, list, recursive tree, and non-null Object decoders validate eagerly',
      () async {
        link.nextResponse = _validTaskRecordMap();
        final task = await api.inferred.record();
        expect(task.position, 1);
        expect(task.weight, 2.0);
        expect(task.homepage, Uri.parse('https://example.com/tasks/1'));
        expect(task.owner.name, 'Sam');
        expect(task.pair, ['k', 3]);

        for (final mutated in [
          _validTaskRecordMap()..['position'] = 1.5,
          _validTaskRecordMap()..['position'] = 1.0,
          _validTaskRecordMap()..['homepage'] = 'https://example.com/tasks/1',
          _validTaskRecordMap()..['tags'] = <Object?>[42],
          _validTaskRecordMap()..['pair'] = 'not-a-list',
          _validTaskRecordMap()..['owner'] = <String, Object?>{'id': 'o1'},
          _validTaskRecordMap()..['due'] = 'not-a-date',
          _validTaskRecordMap()..['note'] = 99,
        ]) {
          link.nextResponse = mutated;
          await expectLater(
            api.inferred.record(),
            _throwsDecodeError('inferred.record'),
          );
        }

        // List decoder validates every item eagerly.
        link.nextResponse = <Object?>[
          _validTaskRecordMap(),
          {'id': 1},
        ];
        await expectLater(
          api.inferred.list(),
          _throwsDecodeError('inferred.list'),
        );

        // Recursive decoder validates deeply nested children eagerly.
        link.nextResponse = <String, Object?>{
          'id': 'root',
          'children': <Object?>[
            <String, Object?>{'id': 42, 'children': <Object?>[]},
          ],
        };
        await expectLater(
          api.schemas.tree(TreeNode(id: 'root', children: const [])),
          _throwsDecodeError('schemas.tree'),
        );

        // Non-null Object union rejects null, accepts String or num.
        link.nextResponse = 'seven';
        expect(
          await api.inferred.unionOther(
            InferredUnionOtherInput(asNumber: false),
          ),
          'seven',
        );
        link.nextResponse = 7;
        expect(
          await api.inferred.unionOther(
            InferredUnionOtherInput(asNumber: true),
          ),
          7,
        );
        link.nextResponse = null;
        await expectLater(
          api.inferred.unionOther(InferredUnionOtherInput(asNumber: false)),
          _throwsDecodeError('inferred.unionOther'),
        );

        // String decoder rejects wrong type.
        link.nextResponse = 123;
        await expectLater(
          api.schemas.optionalInput(),
          _throwsDecodeError('schemas.optionalInput'),
        );
      },
    );

    test(
      'union decoders accept unknown tags and reject malformed known variants',
      () async {
        link.nextResponse = <String, Object?>{'kind': 'circle', 'radius': 5};
        final circle = await api.inferred.shape(
          InferredShapeInput(kind: InferredShapeInputKind.circle),
        );
        expect(circle.kind, 'circle');
        expect(circle.asCircle?.radius, 5.0);
        expect(circle.asSquare, isNull);

        // A variant added by a newer backend.
        link.nextResponse = <String, Object?>{'kind': 'triangle', 'sides': 3};
        final unknown = await api.inferred.shape(
          InferredShapeInput(kind: InferredShapeInputKind.circle),
        );
        expect(unknown.kind, 'triangle');
        expect(unknown['sides'], 3);
        expect(unknown.asCircle, isNull);
        expect(unknown.asSquare, isNull);

        for (final bad in [
          <String, Object?>{'radius': 5},
          <String, Object?>{'kind': 123, 'radius': 5},
          <String, Object?>{'kind': 'circle', 'radius': 'five'},
        ]) {
          link.nextResponse = bad;
          await expectLater(
            api.inferred.shape(
              InferredShapeInput(kind: InferredShapeInputKind.circle),
            ),
            _throwsDecodeError('inferred.shape'),
          );
        }

        // Standalone object with const literal rejects wrong literal value.
        link.nextResponse = <String, Object?>{'kind': 'circle', 'radius': 2};
        expect((await edgeApi.a.circle()).radius, 2.0);

        link.nextResponse = <String, Object?>{'kind': 'square', 'radius': 2};
        await expectLater(edgeApi.a.circle(), _throwsDecodeError('a.circle'));

        link.nextResponse = <String, Object?>{'kind': 1, 'radius': 2};
        await expectLater(edgeApi.a.circle(), _throwsDecodeError('a.circle'));
      },
    );
  });

  group('optional and nullable fields including ({T? value})?', () {
    test(
      'constructs and reads omitted, explicit null, and present values',
      () async {
        final omitted = Profile(
          id: '1',
          name: 'A',
          role: ProfileRole.admin,
          createdAt: DateTime.utc(2025),
          score: BigInt.one,
          tags: const {'t'},
          rating: 1.0,
          age: 10,
          active: true,
          weights: const {'w': 1.0},
          milestones: {'m': DateTime.utc(2025)},
        );
        expect(omitted.json.containsKey('nick'), isFalse);
        expect(omitted.nick, isNull);

        final explicitNull = Profile(
          id: '1',
          name: 'A',
          role: ProfileRole.member,
          createdAt: DateTime.utc(2025),
          score: BigInt.one,
          tags: const {'t'},
          nick: (value: null),
          rating: 1.0,
          age: 10,
          active: true,
          weights: const {'w': 1.0},
          milestones: {'m': DateTime.utc(2025)},
        );
        expect(explicitNull.json.containsKey('nick'), isTrue);
        expect(explicitNull.json['nick'], isNull);
        expect(explicitNull.nick, (value: null));

        final present = Profile(
          id: '1',
          name: 'A',
          role: ProfileRole.member,
          createdAt: DateTime.utc(2025),
          score: BigInt.one,
          tags: const {'t'},
          nick: (value: 'ada'),
          rating: 1.0,
          age: 10,
          active: true,
          weights: const {'w': 1.0},
          milestones: {'m': DateTime.utc(2025)},
        );
        expect(present.json['nick'], 'ada');
        expect(present.nick, (value: 'ada'));

        // Decode direction for TaskRecord.maybe and note.
        link.nextResponse = _validTaskRecordMap();
        final decodedOmitted = await api.inferred.record();
        expect(decodedOmitted.note, isNull);
        expect(decodedOmitted.maybe, isNull);

        link.nextResponse = _validTaskRecordMap(
          includeMaybe: true,
          maybe: null,
        );
        final decodedNull = await api.inferred.record();
        expect(decodedNull.maybe, (value: null));

        link.nextResponse = _validTaskRecordMap(
          includeNote: true,
          note: 'hello',
          includeMaybe: true,
          maybe: 'val',
        );
        final decodedPresent = await api.inferred.record();
        expect(decodedPresent.note, 'hello');
        expect(decodedPresent.maybe, (value: 'val'));

        // Optional-nullable RPCMap field encodes to RPCMap when non-null.
        final dt = DateTime.utc(2025, 4, 5);
        final builtOmitted = ECollectionsOutput(
          nestedStrings: const [],
          nestedDoubles: const [],
          nullableStrings: const [],
          nullableDoubles: const [],
          nullableCircles: const [],
          statuses: const [],
          doubleSet: const {},
          circleMap: const {},
          listMap: const {},
          doubleRpcMap: const {},
          anyRpcMap: const {},
          nullableList: null,
        );
        expect(builtOmitted.json.containsKey('optNullableMap'), isFalse);
        expect(builtOmitted.optNullableMap, isNull);

        final builtNull = ECollectionsOutput(
          nestedStrings: const [],
          nestedDoubles: const [],
          nullableStrings: const [],
          nullableDoubles: const [],
          nullableCircles: const [],
          statuses: const [],
          doubleSet: const {},
          circleMap: const {},
          listMap: const {},
          doubleRpcMap: const {},
          anyRpcMap: const {},
          nullableList: null,
          optNullableMap: (value: null),
        );
        expect(builtNull.json.containsKey('optNullableMap'), isTrue);
        expect(builtNull.json['optNullableMap'], isNull);
        expect(builtNull.optNullableMap, (value: null));

        final builtValue = ECollectionsOutput(
          nestedStrings: const [],
          nestedDoubles: const [],
          nullableStrings: const [],
          nullableDoubles: const [],
          nullableCircles: const [],
          statuses: const [],
          doubleSet: const {},
          circleMap: const {},
          listMap: const {},
          doubleRpcMap: const {},
          anyRpcMap: const {},
          nullableList: null,
          optNullableMap: (value: {'k': dt}),
        );
        expect(
          builtValue.json['optNullableMap'],
          isA<RPCMap<Object?, Object?>>(),
        );
        expect(builtValue.optNullableMap?.value, {'k': dt});
      },
    );
  });

  group('streams', () {
    test(
      'decodes events and return value and rejects malformed payloads',
      () async {
        final t1 = DateTime.utc(2025, 1, 1);
        final t2 = DateTime.utc(2025, 1, 2);
        AsyncCleanupState? okCleanup;
        link.nextResponse = _iteratorOf(
          [
            withEventMeta(<String, Object?>{
              'n': 1,
              'at': t1,
            }, const EventMeta(id: '1', retry: 500)),
            withEventMeta(<String, Object?>{
              'n': 2,
              'at': t2,
            }, const EventMeta(id: '2')),
          ],
          returnValue: <String, Object?>{'total': 2},
          onCleanup: (state) => okCleanup = state,
        );
        final stream = api.streams.ticks();
        final events = await stream.toList();
        final ret = await stream.returnValue;
        expect(link.lastCall.input, same(undefined));
        expect(events.map((e) => (e.n, e.at)), [(1, t1), (2, t2)]);
        expect(getEventMeta(events[0])?.id, '1');
        expect(getEventMeta(events[0])?.retry, 500);
        expect(getEventMeta(events[1])?.id, '2');
        expect(ret.total, 2);
        expect(okCleanup, const AsyncCleanupSuccess());

        // Bad event fails stream and returnValue, and cancels the iterator.
        AsyncCleanupState? badEventCleanup;
        link.nextResponse = _iteratorOf(
          [
            <String, Object?>{'n': 1.5, 'at': t1},
          ],
          returnValue: <String, Object?>{'total': 1},
          onCleanup: (state) => badEventCleanup = state,
        );
        final badEventStream = api.streams.ticks();
        await expectLater(
          badEventStream.toList(),
          _throwsDecodeError('streams.ticks'),
        );
        await expectLater(
          badEventStream.returnValue,
          _throwsDecodeError('streams.ticks'),
        );
        expect(badEventCleanup, isA<AsyncCleanupCancelled>());

        // Bad return value fails both stream and returnValue naming the procedure.
        link.nextResponse = _iteratorOf(
          [
            <String, Object?>{'n': 1, 'at': t1},
          ],
          returnValue: <String, Object?>{'total': 1.5},
        );
        final badReturnStream = api.streams.ticks();
        await expectLater(
          badReturnStream.toList(),
          _throwsDecodeError('streams.ticks'),
        );
        await expectLater(
          badReturnStream.returnValue,
          _throwsDecodeError('streams.ticks'),
        );
      },
    );

    test(
      'void and null-only stream returns complete as Future<void>',
      () async {
        link.nextResponse = _iteratorOf([
          <String, Object?>{
            'namespaces': <Object?>['users'],
          },
        ]);
        final live = api.live.changes();
        final liveEvents = await live.toList();
        final Future<void> liveRet = live.returnValue;
        await liveRet;
        expect(liveEvents.single.namespaces, ['users']);

        link.nextResponse = _iteratorOf([
          <String, Object?>{'label': 'tick'},
        ], returnValue: null);
        final nullRetStream = edgeApi.c.nullReturnStream();
        final items = await nullRetStream.toList();
        final Future<void> ret = nullRetStream.returnValue;
        await ret;
        expect(items.single.label, 'tick');
      },
    );

    test(
      'cancelling a stream cancels the iterator, fails returnValue, and forwards options',
      () async {
        final gate = Completer<void>();
        AsyncCleanupState? cleanup;
        var pulls = 0;
        link.nextResponse = AsyncIteratorClass<Object?, Object?>(
          () async {
            pulls++;
            if (pulls == 1) {
              return IteratorYield<Object?, Object?>(<String, Object?>{
                'seq': 1,
              });
            }
            await gate.future;
            return const IteratorDone<Object?, Object?>();
          },
          (state) {
            cleanup = state;
            if (!gate.isCompleted) {
              gate.complete();
            }
          },
        );

        final callerToken = CancelToken();
        final stream = api.streams.endless(
          options: ClientOptions(
            signal: callerToken,
            lastEventId: '9',
            context: const ClientContext(['stream-ctx']),
          ),
        );
        final firstReceived = Completer<StreamsEndlessEvent>();
        late final StreamSubscription<StreamsEndlessEvent> sub;
        sub = stream.listen((event) {
          if (!firstReceived.isCompleted) {
            firstReceived.complete(event);
          }
        });

        final first = await firstReceived.future;
        expect(first.seq, 1.0);
        expect(link.lastCall.options.lastEventId, '9');
        expect(link.lastCall.options.context.get<String>(), 'stream-ctx');
        expect(link.lastCall.options.signal?.isCancelled, isFalse);

        await sub.cancel();
        expect(cleanup, isA<AsyncCleanupCancelled>());
        expect(link.lastCall.options.signal?.isCancelled, isTrue);
        await expectLater(stream.returnValue, throwsStateError);

        // Cancelling the caller's CancelToken also cancels the link's signal.
        final secondGate = Completer<void>();
        link.nextResponse = AsyncIteratorClass<Object?, Object?>(
          () async {
            await secondGate.future;
            return const IteratorDone<Object?, Object?>();
          },
          (_) {
            if (!secondGate.isCompleted) {
              secondGate.complete();
            }
          },
        );
        final callerCancel = CancelToken();
        final secondStream = api.streams.endless(
          options: ClientOptions(signal: callerCancel),
        );
        final secondSub = secondStream.listen((_) {});
        await Future<void>.microtask(() {});
        expect(link.lastCall.options.signal?.isCancelled, isFalse);
        callerCancel.cancel('stop');
        await Future<void>.microtask(() {});
        expect(link.lastCall.options.signal?.isCancelled, isTrue);
        await secondSub.cancel();
      },
    );

    test(
      'non-iterator stream response fails with FormatException naming procedure',
      () async {
        link.nextResponse = <String, Object?>{'not': 'a-stream'};
        final stream = api.streams.ticks();
        await expectLater(
          stream.toList(),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'streams.ticks: Expected an event stream.',
            ),
          ),
        );
        await expectLater(
          stream.returnValue,
          _throwsDecodeError('streams.ticks'),
        );
      },
    );
  });

  group('error wrappers', () {
    test('undefined errors with matching code return false and null data', () {
      final undefNotFound = ORPCError(
        'NOT_FOUND',
        data: <String, Object?>{
          'id': 'u1',
          'when': DateTime.utc(2025),
          'score': BigInt.from(42),
        },
      );
      final wrapped = ErrorsDefinedError(undefNotFound);
      expect(wrapped.isNotFound, isFalse);
      expect(wrapped.notFoundData, isNull);
      expect(wrapped.isConflict, isFalse);
      expect(wrapped.conflictData, isNull);
      expect(wrapped.isForbidden, isFalse);
      expect(wrapped.forbiddenData, isNull);

      final undefForbidden = ErrorsDefinedError(
        ORPCError('FORBIDDEN', data: 'extra'),
      );
      expect(undefForbidden.isForbidden, isFalse);
      expect(undefForbidden.forbiddenData, isNull);
    });

    test(
      'defined errors decode typed data and return null for other codes',
      () {
        final when = DateTime.utc(2025, 1, 1);
        final definedNotFound = ErrorsDefinedError(
          createORPCErrorFromJson({
            'defined': true,
            'code': 'NOT_FOUND',
            'message': 'Item not found',
            'data': <String, Object?>{
              'id': 'item-1',
              'when': when,
              'score': BigInt.from(42),
            },
          }),
        );
        expect(definedNotFound.isNotFound, isTrue);
        expect(definedNotFound.isConflict, isFalse);
        expect(definedNotFound.isForbidden, isFalse);
        expect(definedNotFound.conflictData, isNull);
        expect(definedNotFound.forbiddenData, isNull);
        final nfData = definedNotFound.notFoundData!;
        expect(nfData.id, 'item-1');
        expect(nfData.when, when);
        expect(nfData.score, BigInt.from(42));

        final definedConflict = ErrorsDefinedError(
          createORPCErrorFromJson({
            'defined': true,
            'code': 'CONFLICT',
            'message': 'Conflict',
            'data': <String, Object?>{
              'at': when,
              'keys': <Object?>{'k1', 'k2'},
            },
          }),
        );
        expect(definedConflict.isConflict, isTrue);
        expect(definedConflict.isNotFound, isFalse);
        expect(definedConflict.notFoundData, isNull);
        expect(definedConflict.conflictData!.at, when);
        expect(definedConflict.conflictData!.keys, {'k1', 'k2'});

        final definedForbidden = ErrorsDefinedError(
          createORPCErrorFromJson({
            'defined': true,
            'code': 'FORBIDDEN',
            'message': 'Denied',
            'data': {'reason': 'role'},
          }),
        );
        expect(definedForbidden.isForbidden, isTrue);
        expect(definedForbidden.forbiddenData, {'reason': 'role'});
        expect(definedForbidden.notFoundData, isNull);

        final badData = ErrorsDefinedError(
          createORPCErrorFromJson({
            'defined': true,
            'code': 'NOT_FOUND',
            'message': 'Bad',
            'data': <String, Object?>{
              'id': 'item-1',
              'when': when,
              'score': 42,
            },
          }),
        );
        expect(() => badData.notFoundData, throwsFormatException);

        // Inline error data typedef (ECollectionsBadStateErrorData = Circle).
        final badState = ECollectionsError(
          createORPCErrorFromJson({
            'defined': true,
            'code': 'BAD_STATE',
            'message': 'Bad state',
            'data': <String, Object?>{'kind': 'circle', 'radius': 7},
          }),
        );
        expect(badState.isBadState, isTrue);
        final ECollectionsBadStateErrorData? circleData = badState.badStateData;
        expect(circleData?.radius, 7.0);

        final undefBadState = ECollectionsError(
          ORPCError(
            'BAD_STATE',
            data: <String, Object?>{'kind': 'circle', 'radius': 7},
          ),
        );
        expect(undefBadState.isBadState, isFalse);
        expect(undefBadState.badStateData, isNull);
      },
    );
  });

  group('typedef names and union constructors', () {
    test('typedef names work as constructors and enum constants', () async {
      final postIn = HttpPostOnlyInput(ok: true);
      final postOut = HttpPostOnlyOutput(ok: false);
      expect(postIn.ok, isTrue);
      expect(postOut.ok, isFalse);

      link.nextResponse = <String, Object?>{'ok': true};
      final HttpPostOnlyOutput res = await api.http.postOnly(postIn);
      expect(res.ok, isTrue);
      expect(link.lastCall.input, {'ok': true});

      final moneyIn = InferredMoneyInput(cents: 500, currency: 'EUR');
      link.nextResponse = <String, Object?>{'cents': 500, 'currency': 'EUR'};
      final Money moneyOut = await api.inferred.money(moneyIn);
      expect(moneyOut.cents, 500);

      final notifyIn = LiveNotifyInput(namespaces: ['tasks']);
      link.nextResponse = <String, Object?>{'listeners': 2};
      expect((await api.live.notify(notifyIn)).listeners, 2);

      final anonCircle = CAnonCircleOutput(radius: 9);
      expect(anonCircle.kind, 'circle');
      expect(anonCircle.radius, 9.0);

      expect(DSecondEnumOutput.open, 'open');
      expect(DSecondEnumOutput.closed, 'closed');
      expect(DSecondEnumOutput.values, [
        DFirstEnumOutput.open,
        DFirstEnumOutput.closed,
      ]);

      final unionOut = SchemasUnionOutput.text(
        SchemasUnionInputText(body: 'hi'),
      );
      expect(unionOut.kind, 'text');
      expect(unionOut.asText?.body, 'hi');
    });

    test(
      'union constructors wrap pre-declared variants and escaped tags',
      () async {
        // Circle is declared before Shape and does not implement Shape;
        // Shape.circle wraps it. Square implements Shape and works both ways.
        final circle = Circle(radius: 3.5);
        final wrappedCircle = Shape.circle(circle);
        expect(wrappedCircle.kind, 'circle');
        expect(wrappedCircle.asCircle?.radius, 3.5);
        expect(wrappedCircle.asSquare, isNull);

        link.nextResponse = <String, Object?>{'kind': 'circle', 'radius': 3.5};
        final roundTripCircle = await edgeApi.b.shape(wrappedCircle);
        expect(roundTripCircle.asCircle?.radius, 3.5);

        final square = Square(side: 6);
        link.nextResponse = <String, Object?>{'kind': 'square', 'side': 6};
        final roundTripSquareDirect = await edgeApi.b.shape(square);
        expect(roundTripSquareDirect.asSquare?.side, 6.0);
        final roundTripSquareWrapped = await edgeApi.b.shape(
          Shape.square(square),
        );
        expect(roundTripSquareWrapped.asSquare?.side, 6.0);

        // Escaped union tag constructors (`$kind`, `default_`).
        final trickyKind = BTrickyUnionOutput.$kind(
          BTrickyUnionOutputKind(x: 'v'),
        );
        expect(trickyKind.kind, 'kind');
        expect(trickyKind.asKind?.x, 'v');
        expect(trickyKind.asDefault, isNull);

        final trickyDefault = BTrickyUnionOutput.default_(
          BTrickyUnionOutputDefault(y: 4),
        );
        expect(trickyDefault.kind, 'default');
        expect(trickyDefault.asDefault?.y, 4);
        expect(trickyDefault.asKind, isNull);

        // Conformance union constructors.
        final shapeCircle = InferredShapeOutput.circle(
          InferredShapeOutputCircle(radius: 2),
        );
        expect(shapeCircle.asCircle?.radius, 2.0);
        final shapeSquare = InferredShapeOutput.square(
          InferredShapeOutputSquare(side: 3),
        );
        expect(shapeSquare.asSquare?.side, 3.0);
      },
    );
  });

  group('cast-view getters', () {
    test(
      'no-conversion collections return live cast views with right element types',
      () async {
        final rawProfile = _validProfileMap();
        link.nextResponse = rawProfile;
        final profile = await api.schemas.profile(
          SchemasProfileInput(id: 'p1'),
        );

        // Set<String> cast view reflects underlying mutations.
        final tags = profile.tags;
        expect(tags, isA<Set<String>>());
        (rawProfile['tags']! as Set<Object?>).add('gamma');
        expect(tags, contains('gamma'));

        // RPCMap<String, DateTime> cast view reflects underlying mutations.
        final milestones = profile.milestones;
        expect(milestones, isA<Map<String, DateTime>>());
        final later = DateTime.utc(2026, 1, 1);
        (rawProfile['milestones']! as RPCMap<Object?, Object?>)['v2'] = later;
        expect(milestones['v2'], later);

        // List<String> cast view on TaskRecord.
        final rawTask = _validTaskRecordMap();
        link.nextResponse = rawTask;
        final task = await api.inferred.record();
        final taskTags = task.tags;
        expect(taskTags, isA<List<String>>());
        (rawTask['tags']! as List<Object?>).add('added');
        expect(taskTags, contains('added'));

        // Map<String, String> cast view on HttpInspectOutput.
        final rawInspect = <String, Object?>{
          'method': 'GET',
          'headers': <String, Object?>{'x-test': '1'},
          'tag': null,
        };
        link.nextResponse = rawInspect;
        final inspected = await api.http.inspect();
        final headers = inspected.headers;
        expect(headers, isA<Map<String, String>>());
        (rawInspect['headers']! as Map<String, Object?>)['x-more'] = '2';
        expect(headers['x-more'], '2');

        // List<TreeNodeOutput> cast view of extension-type objects.
        final rawTree = <String, Object?>{
          'id': 'root',
          'children': <Object?>[
            <String, Object?>{'id': 'c1', 'children': <Object?>[]},
          ],
        };
        link.nextResponse = rawTree;
        final tree = await api.schemas.tree(TreeNode(id: 'root', children: []));
        final children = tree.children;
        expect(children, isA<List<TreeNodeOutput>>());
        expect(children.single.id, 'c1');
        (rawTree['children']! as List<Object?>).add(<String, Object?>{
          'id': 'c2',
          'children': <Object?>[],
        });
        expect(children.map((c) => c.id), ['c1', 'c2']);
      },
    );

    test(
      'nullable, enum, object, nested, and double collections return right types',
      () async {
        final raw = _validCollectionsMap(
          includeOptNullableList: true,
          optNullableList: <Object?>['p', 'q'],
          includeOptNullableMap: true,
          optNullableMap: RPCMap<Object?, Object?>({
            'd': DateTime.utc(2025, 9, 1),
          }),
        );
        link.nextResponse = raw;
        final c = await edgeApi.e.collections();

        // Nested collections convert outer list/map, inner lists are cast views.
        expect(c.nestedStrings, isA<List<List<String>>>());
        expect(c.nestedStrings, [
          ['a', 'b'],
        ]);
        expect(c.nestedDoubles, isA<List<List<double>>>());
        expect(c.nestedDoubles, [
          [1.0, 2.5],
        ]);
        expect(c.nestedDoubles[0][0], isA<double>());

        // Nullable no-conversion cast views.
        expect(c.nullableStrings, isA<List<String?>>());
        expect(c.nullableStrings, ['x', null]);
        expect(c.nullableCircles, isA<List<Circle?>>());
        expect(c.nullableCircles[0]?.radius, 3.0);
        expect(c.nullableCircles[1], isNull);

        // Nullable double list rebuilds with toDouble().
        expect(c.nullableDoubles, isA<List<double?>>());
        expect(c.nullableDoubles, [1.0, null, 2.5]);
        expect(c.nullableDoubles[0], isA<double>());

        // Enum cast view (via typedef).
        expect(c.statuses, isA<List<ECollectionsOutputStatusesItem>>());
        expect(c.statuses, [DFirstEnumOutput.open, DFirstEnumOutput.closed]);

        // Double set rebuilds with toDouble().
        expect(c.doubleSet, isA<Set<double>>());
        expect(c.doubleSet, {1.0, 2.5});

        // Map<String, Circle> cast view and Map<String, List<String>> nested map.
        expect(c.circleMap, isA<Map<String, Circle>>());
        expect(c.circleMap['first']?.radius, 4.0);
        expect(c.listMap, isA<Map<String, List<String>>>());
        expect(c.listMap['tags'], ['one', 'two']);

        // RPCMap<BigInt, double> rebuilds with toDouble(); RPCMap<Object?, Object?> is a cast view.
        expect(c.doubleRpcMap, isA<Map<BigInt, double>>());
        expect(c.doubleRpcMap[BigInt.one], 2.0);
        expect(c.doubleRpcMap[BigInt.one], isA<double>());
        expect(c.anyRpcMap, isA<Map<Object?, Object?>>());
        expect(c.anyRpcMap['k'], 123);
        (raw['anyRpcMap']! as RPCMap<Object?, Object?>)['added'] = true;
        expect(c.anyRpcMap['added'], isTrue);

        // Nullable and optional-nullable collection getters.
        expect(c.nullableList, ['n1']);
        expect(c.optNullableList?.value, ['p', 'q']);
        expect(c.optNullableMap?.value, {'d': DateTime.utc(2025, 9, 1)});
      },
    );
  });
}
