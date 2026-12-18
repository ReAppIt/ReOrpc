@Tags(['conformance'])
library;

import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

import 'server_helper.dart';

void main() {
  late ConformanceServer server;
  late RPCLink link;
  late ORPCClient orpc;

  setUpAll(() async {
    server = await ConformanceServer.start();
    link = RPCLink(origin: server.origin, url: '/rpc');
    orpc = ORPCClient(link);
  });

  tearDownAll(() async {
    link.close(force: true);
    await server.stop();
  });

  group('values', () {
    final echoCases = <(String, Object?, Object?)>[
      ('undefined', undefined, null),
      ('null', null, null),
      ('bool true', true, true),
      ('bool false', false, false),
      ('int', 42, 42),
      ('negative int', -9007199254740991, -9007199254740991),
      ('double', 3.14159, 3.14159),
      ('string', 'hello world € 🎉', 'hello world € 🎉'),
      ('NaN', double.nan, double.nan),
      ('Infinity', double.infinity, double.infinity),
      ('-Infinity', double.negativeInfinity, double.negativeInfinity),
      (
        'BigInt positive',
        BigInt.parse('90071992547409931234567890'),
        BigInt.parse('90071992547409931234567890'),
      ),
      (
        'BigInt negative',
        BigInt.parse('-123456789012345678901234567890'),
        BigInt.parse('-123456789012345678901234567890'),
      ),
      (
        'DateTime UTC',
        DateTime.utc(2025, 4, 5, 6, 7, 8, 912),
        DateTime.utc(2025, 4, 5, 6, 7, 8, 912),
      ),
      ('DateTime epoch', DateTime.utc(1970), DateTime.utc(1970)),
      (
        'DateTime local normalized to UTC',
        DateTime.fromMillisecondsSinceEpoch(1700000000123),
        DateTime.fromMillisecondsSinceEpoch(1700000000123, isUtc: true),
      ),
      (
        'Uri',
        Uri.parse('https://example.com/path?x=1&y=two#frag'),
        Uri.parse('https://example.com/path?x=1&y=two#frag'),
      ),
      (
        'Set',
        <Object?>{'alpha', 'beta', DateTime.utc(2025)},
        <Object?>{'alpha', 'beta', DateTime.utc(2025)},
      ),
      (
        'RPCMap',
        RPCMap<Object?, Object?>({
          BigInt.from(7): Uri.parse('https://example.com/7'),
          'when': DateTime.utc(2025),
        }),
        RPCMap<Object?, Object?>({
          BigInt.from(7): Uri.parse('https://example.com/7'),
          'when': DateTime.utc(2025),
        }),
      ),
      ('plain object', {'a': 1, 'b': 'two'}, {'a': 1, 'b': 'two'}),
      ('array', [1, 'two', true, null], [1, 'two', true, null]),
    ];

    for (final (name, input, expected) in echoCases) {
      test('values.echo round-trips $name alone', () async {
        final actual = await orpc.child('values').child('echo').call(input);
        expectDeepEqual(actual, expected);
      });
    }

    test(
      'values.echo round-trips every native value nested together',
      () async {
        final when = DateTime.utc(2025, 3, 14, 9, 26, 53, 589);
        final big = BigInt.parse('9007199254740999');
        final url = Uri.parse('https://example.com/nested?k=v');

        final payload = {
          'str': 'café € 🎉',
          'num': 2.5,
          'nan': double.nan,
          'inf': double.infinity,
          'negInf': double.negativeInfinity,
          'big': big,
          'when': when,
          'url': url,
          'omitted': undefined,
          'explicitNull': null,
          'list': [undefined, big, when, url, double.nan],
          'set': <Object?>{when, big, url},
          'map': RPCMap<Object?, Object?>({
            big: <Object?>{when},
            url: {'inner': double.negativeInfinity},
          }),
        };

        final actual = await orpc.child('values').child('echo').call(payload);
        expectDeepEqual(actual, {
          'str': 'café € 🎉',
          'num': 2.5,
          'nan': double.nan,
          'inf': double.infinity,
          'negInf': double.negativeInfinity,
          'big': big,
          'when': when,
          'url': url,
          'explicitNull': null,
          'list': [null, big, when, url, double.nan],
          'set': <Object?>{when, big, url},
          'map': RPCMap<Object?, Object?>({
            big: <Object?>{when},
            url: {'inner': double.negativeInfinity},
          }),
        });
      },
    );

    test(
      'values.natives round-trips typed native values both directions',
      () async {
        final count = BigInt.parse('9007199254740995');
        final when = DateTime.utc(2025, 1, 2, 3, 4, 5, 678);
        final tags = <String>{'one', 'two'};
        final lookup = RPCMap<String, DateTime>({'start': when});

        final actual = await orpc.child('values').child('natives').call({
          'count': count,
          'when': when,
          'tags': tags,
          'lookup': lookup,
        });

        expectDeepEqual(actual, {
          'count': count,
          'when': when,
          'tags': <Object?>{'one', 'two'},
          'lookup': RPCMap<Object?, Object?>({'start': when}),
          'url': Uri.parse('https://example.com/native?x=1'),
          'nan': double.nan,
          'inf': double.infinity,
          'negInf': double.negativeInfinity,
          'nested': {
            'dates': <Object?>{when},
            'byId': RPCMap<Object?, Object?>({
              count: Uri.parse('https://example.com/nested'),
            }),
          },
        });
      },
    );

    test(
      'values.nothing and values.ping handle no input and no output',
      () async {
        expect(await orpc.child('values').child('nothing').call(), isNull);
        expect(await orpc.child('values').child('ping').call(), isNull);
      },
    );

    test(
      'values.echo deserializes an invalid Date echoed by the server as null',
      () async {
        final invalidDateLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          transportInterceptors: [
            (options, next) => next(
              options.copyWith(
                request: options.request.copyWith(
                  body: {
                    'json': null,
                    'meta': [
                      ['date'],
                    ],
                  },
                ),
              ),
            ),
          ],
        );
        addTearDown(() => invalidDateLink.close(force: true));

        expect(
          await ORPCClient(
            invalidDateLink,
          ).child('values').child('echo').call(),
          isNull,
        );
      },
    );
  });

  group('schemas', () {
    test('voidOut, undefinedOut, nullOut, anyOut', () async {
      final schemas = orpc.child('schemas');
      expect(await schemas.child('voidOut').call(), isNull);
      expect(await schemas.child('undefinedOut').call(), isNull);
      expect(await schemas.child('nullOut').call(), isNull);
      expect(await schemas.child('anyOut').call({'x': BigInt.from(99)}), {
        'x': BigInt.from(99),
      });
    });

    test('optionalOut, nullableOut, profile', () async {
      final schemas = orpc.child('schemas');
      final expectedProfile = {
        'id': 'u1',
        'name': 'Ada',
        'role': 'admin',
        'createdAt': DateTime.utc(1970),
        'score': BigInt.parse('9007199254740993'),
        'tags': <Object?>{'alpha', 'beta'},
        'rating': 4.5,
        'age': 30,
        'active': true,
        'weights': {'a': 1.5, 'b': 2},
        'milestones': RPCMap<Object?, Object?>({
          'launch': DateTime.utc(1970, 1, 1, 0, 0, 1),
        }),
      };

      expectDeepEqual(
        await schemas.child('optionalOut').call({'present': true}),
        expectedProfile,
      );
      expect(
        await schemas.child('optionalOut').call({'present': false}),
        isNull,
      );

      expectDeepEqual(
        await schemas.child('nullableOut').call({'present': true}),
        expectedProfile,
      );
      expect(
        await schemas.child('nullableOut').call({'present': false}),
        isNull,
      );

      expectDeepEqual(
        await schemas.child('profile').call({
          'id': 'u42',
          'since': DateTime.utc(2024),
        }),
        {...expectedProfile, 'id': 'u42'},
      );
    });

    test('optionalInput, union, tree, tupleAndRecord', () async {
      final schemas = orpc.child('schemas');

      expect(await schemas.child('optionalInput').call(), 'default');
      expect(
        await schemas.child('optionalInput').call({'label': 'custom'}),
        'custom',
      );

      expect(
        await schemas.child('union').call({'kind': 'text', 'body': 'hi'}),
        {'kind': 'text', 'body': 'hi'},
      );
      expect(
        await schemas.child('union').call({'kind': 'metric', 'value': 3.5}),
        {'kind': 'metric', 'value': 3.5},
      );

      final tree = {
        'id': 'root',
        'children': [
          {'id': 'leaf', 'children': <Object?>[]},
        ],
      };
      expect(await schemas.child('tree').call(tree), tree);

      expect(await schemas.child('tupleAndRecord').call(), {
        'pair': ['rank', 1],
        'scores': {'first': 1, 'second': 2.5},
        'values': [1, 2.5, 3],
      });
    });
  });

  group('inferred', () {
    test(
      'record, list, money, shape, maybeRecord, unionOther, unknownOut, asyncNothing',
      () async {
        final inferred = orpc.child('inferred');

        Map<String, Object?> expectedTask(String id) => {
          'id': id,
          'position': 1,
          'weight': 2.5,
          'done': false,
          'due': DateTime.utc(1970),
          'note': 'first',
          'maybe': null,
          'tags': ['core'],
          'extra': {'priority': 1.5},
          'status': 'open',
          'pair': ['k', 3],
          'homepage': Uri.parse('https://example.com/tasks/1'),
          'owner': {'id': 'o1', 'name': 'Sam'},
        };

        expectDeepEqual(
          await inferred.child('record').call(),
          expectedTask('t1'),
        );
        expectDeepEqual(
          await inferred.child('record').call({'id': 't9'}),
          expectedTask('t9'),
        );
        expectDeepEqual(await inferred.child('list').call(), [
          expectedTask('t1'),
          expectedTask('t2'),
        ]);

        expect(
          await inferred.child('money').call({
            'cents': 1999,
            'currency': 'EUR',
          }),
          {'cents': 1999, 'currency': 'EUR'},
        );

        expect(await inferred.child('shape').call({'kind': 'circle'}), {
          'kind': 'circle',
          'radius': 5,
        });
        expect(await inferred.child('shape').call({'kind': 'square'}), {
          'kind': 'square',
          'side': 4,
        });

        expectDeepEqual(
          await inferred.child('maybeRecord').call({'found': true}),
          expectedTask('t1'),
        );
        expect(
          await inferred.child('maybeRecord').call({'found': false}),
          isNull,
        );

        expect(await inferred.child('unionOther').call({'asNumber': true}), 7);
        expect(
          await inferred.child('unionOther').call({'asNumber': false}),
          'seven',
        );

        expect(await inferred.child('unknownOut').call(), {'opaque': true});
        expect(await inferred.child('asyncNothing').call(), isNull);
      },
    );
  });
}
