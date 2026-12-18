import 'dart:convert';

import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/rpc_json_serializer.dart';
import 'package:re_orpc/src/client/rpc_serializer.dart';
import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void _expectDeepEqual(Object? actual, Object? expected) {
  if (expected is double && expected.isNaN) {
    expect(actual, isA<double>().having((d) => d.isNaN, 'isNaN', isTrue));
    return;
  }
  if (expected is DateTime) {
    expect(actual, isA<DateTime>());
    final date = actual! as DateTime;
    expect(date.isUtc, expected.isUtc);
    expect(date, expected);
    return;
  }
  if (expected is RPCMap<Object?, Object?>) {
    expect(actual, isA<RPCMap<Object?, Object?>>());
    final actualEntries = (actual! as RPCMap<Object?, Object?>).entries
        .toList();
    final expectedEntries = expected.entries.toList();
    expect(actualEntries.length, expectedEntries.length);
    for (var i = 0; i < expectedEntries.length; i++) {
      _expectDeepEqual(actualEntries[i].key, expectedEntries[i].key);
      _expectDeepEqual(actualEntries[i].value, expectedEntries[i].value);
    }
    return;
  }
  if (expected is Map<Object?, Object?>) {
    expect(actual, isA<Map<String, Object?>>());
    expect(actual, isNot(isA<RPCMap<Object?, Object?>>()));
    final actualMap = actual! as Map<String, Object?>;
    expect(actualMap.keys.toList(), expected.keys.toList());
    for (final key in expected.keys) {
      _expectDeepEqual(actualMap[key], expected[key]);
    }
    return;
  }
  if (expected is Set<Object?>) {
    expect(actual, isA<Set<Object?>>());
    final actualList = (actual! as Set<Object?>).toList();
    final expectedList = expected.toList();
    expect(actualList.length, expectedList.length);
    for (var i = 0; i < expectedList.length; i++) {
      _expectDeepEqual(actualList[i], expectedList[i]);
    }
    return;
  }
  if (expected is List<Object?>) {
    expect(actual, isA<List<Object?>>());
    final actualList = actual! as List<Object?>;
    expect(actualList.length, expected.length);
    for (var i = 0; i < expected.length; i++) {
      _expectDeepEqual(actualList[i], expected[i]);
    }
    return;
  }
  expect(actual, equals(expected));
}

AsyncIteratorClass<Object?, Object?> _iteratorFrom(
  List<IteratorResult<Object?, Object?>> steps, {
  Object? error,
}) {
  var index = 0;
  return AsyncIteratorClass<Object?, Object?>(() async {
    if (index < steps.length) {
      return steps[index++];
    }
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return const IteratorDone<Object?, Object?>();
  }, (_) {});
}

void main() {
  group('RPCSerializer', () {
    group('built-in data types through wire JSON', () {
      final serializer = RPCSerializer();

      Object? roundTrip(Object? value) {
        final serialized = serializer.serialize(value);
        if (serialized == undefined) {
          return serializer.deserialize(undefined);
        }
        return serializer.deserialize(jsonDecode(jsonEncode(serialized)));
      }

      final cases = <(String, Object?, Object?)>[
        ('null', null, null),
        ('bool true', true, true),
        ('bool false', false, false),
        ('int', 42, 42),
        ('double', 3.14, 3.14),
        ('string', 'hello', 'hello'),
        ('NaN', double.nan, double.nan),
        ('Infinity', double.infinity, double.infinity),
        ('-Infinity', double.negativeInfinity, double.negativeInfinity),
        (
          'BigInt',
          BigInt.parse('9007199254740993'),
          BigInt.parse('9007199254740993'),
        ),
        (
          'DateTime',
          DateTime.utc(2025, 1, 2, 3, 4, 5, 678),
          DateTime.utc(2025, 1, 2, 3, 4, 5, 678),
        ),
        (
          'Uri',
          Uri.parse('https://example.com/a?b=1'),
          Uri.parse('https://example.com/a?b=1'),
        ),
        (
          'Set',
          <Object?>{1, 'two', DateTime.utc(2025)},
          <Object?>{1, 'two', DateTime.utc(2025)},
        ),
        (
          'RPCMap',
          RPCMap<Object?, Object?>({BigInt.one: DateTime.utc(2025), 'k': 2}),
          RPCMap<Object?, Object?>({BigInt.one: DateTime.utc(2025), 'k': 2}),
        ),
        ('empty object', <String, Object?>{}, <String, Object?>{}),
        ('empty list', <Object?>[], <Object?>[]),
      ];

      for (final (name, input, expected) in cases) {
        test('$name flat', () {
          _expectDeepEqual(roundTrip(input), expected);
        });

        test('$name nested in object', () {
          _expectDeepEqual(roundTrip({'data': input}), {'data': expected});
        });

        test('$name nested in complex structure', () {
          _expectDeepEqual(
            roundTrip({
              '!@#\$%^^&()[]>?<~_<:"~+!_': input,
              'list': [input],
              'map': RPCMap<Object?, Object?>({input: input}),
              'set': <Object?>{input},
              'nested': {'nested': input},
            }),
            {
              '!@#\$%^^&()[]>?<~_<:"~+!_': expected,
              'list': [expected],
              'map': RPCMap<Object?, Object?>({expected: expected}),
              'set': <Object?>{expected},
              'nested': {'nested': expected},
            },
          );
        });
      }

      test('undefined serializes to undefined and deserializes to null', () {
        expect(serializer.serialize(undefined), undefined);
        expect(serializer.deserialize(undefined), isNull);
      });

      test('wire JSON puts json first and omits meta when empty', () {
        expect(jsonEncode(serializer.serialize({'a': 1})), '{"json":{"a":1}}');
        expect(
          jsonEncode(serializer.serialize({'at': DateTime.utc(1970)})),
          '{"json":{"at":"1970-01-01T00:00:00.000Z"},"meta":[["date","at"]]}',
        );
      });
    });

    group('AsyncIteratorObject', () {
      final serializer = RPCSerializer();
      final date = DateTime.utc(2025, 6, 1, 12, 0, 0);

      AsyncIteratorObject<Object?, Object?> roundTripIterator(
        AsyncIteratorObject<Object?, Object?> iterator,
      ) {
        final serialized = serializer.serialize(iterator);
        return serializer.deserialize(serialized)!
            as AsyncIteratorObject<Object?, Object?>;
      }

      test('on success preserves values and event metadata', () async {
        final iterator = _iteratorFrom([
          const IteratorYield(1),
          IteratorYield(
            withEventMeta(<String, Object?>{
              'order': 2,
              'date': date,
            }, const EventMeta(retry: 1000)),
          ),
          IteratorDone(
            withEventMeta(<String, Object?>{
              'order': 3,
            }, const EventMeta(id: '123456')),
          ),
        ]);

        final deserialized = roundTripIterator(iterator);

        final first =
            await deserialized.next() as IteratorYield<Object?, Object?>;
        expect(first.value, 1);
        expect(getEventMeta(first.value), isNull);

        final second =
            await deserialized.next() as IteratorYield<Object?, Object?>;
        expect(second.value, {'order': 2, 'date': date});
        expect(getEventMeta(second.value), const EventMeta(retry: 1000));

        final third =
            await deserialized.next() as IteratorDone<Object?, Object?>;
        expect(third.value, {'order': 3});
        expect(getEventMeta(third.value), const EventMeta(id: '123456'));
      });

      test(
        'maps undefined yielded and done values to null on deserialize',
        () async {
          final iterator = _iteratorFrom([
            const IteratorYield(undefined),
            const IteratorDone(undefined),
          ]);

          final deserialized = roundTripIterator(iterator);
          expect(
            await deserialized.next(),
            const IteratorYield<Object?, Object?>(null),
          );
          expect(
            await deserialized.next(),
            const IteratorDone<Object?, Object?>(null),
          );
        },
      );

      test(
        'on error with ORPCError preserves error, data, meta, and cause',
        () async {
          final error = withEventMeta(
            ORPCError('BAD_GATEWAY', data: {'order': 3, 'at': date}),
            const EventMeta(id: '123456'),
          );

          final iterator = _iteratorFrom([
            const IteratorYield(1),
            IteratorYield(
              withEventMeta(<String, Object?>{
                'order': 2,
                'date': date,
              }, const EventMeta(retry: 1000)),
            ),
          ], error: error);

          final deserialized = roundTripIterator(iterator);
          expect(
            await deserialized.next(),
            const IteratorYield<Object?, Object?>(1),
          );
          final second =
              await deserialized.next() as IteratorYield<Object?, Object?>;
          expect(second.value, {'order': 2, 'date': date});
          expect(getEventMeta(second.value), const EventMeta(retry: 1000));

          Object? caught;
          try {
            await deserialized.next();
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<ORPCError>());
          final orpcError = caught! as ORPCError;
          expect(orpcError.code, 'BAD_GATEWAY');
          expect(orpcError.defined, isFalse);
          expect(orpcError.data, {'order': 3, 'at': date});
          expect(orpcError.cause, isA<EventStreamErrorEvent>());
          expect(getEventMeta(orpcError), const EventMeta(id: '123456'));
        },
      );

      test(
        'keeps non-EventStreamErrorEvent errors untouched on deserialize',
        () async {
          final error = withEventMeta(
            StateError('UNKNOWN'),
            const EventMeta(id: '123456'),
          );
          final iterator = _iteratorFrom([
            IteratorYield(serializer.serialize(1)),
            IteratorYield(
              withEventMeta(
                serializer.serialize({'order': 2, 'date': date})!,
                const EventMeta(retry: 1000),
              ),
            ),
          ], error: error);

          final deserialized =
              serializer.deserialize(iterator)!
                  as AsyncIteratorObject<Object?, Object?>;

          expect(
            await deserialized.next(),
            const IteratorYield<Object?, Object?>(1),
          );
          final second =
              await deserialized.next() as IteratorYield<Object?, Object?>;
          expect(second.value, {'order': 2, 'date': date});
          expect(getEventMeta(second.value), const EventMeta(retry: 1000));
          await expectLater(deserialized.next(), throwsA(same(error)));
        },
      );

      test('keeps a data-less error event as is', () async {
        final event = EventStreamErrorEvent(undefined);
        final deserialized =
            serializer.deserialize(_iteratorFrom(const [], error: event))!
                as AsyncIteratorObject<Object?, Object?>;

        await expectLater(deserialized.next(), throwsA(same(event)));
      });

      test('keeps an error event with malformed data as is', () async {
        final event = EventStreamErrorEvent('Upstream is down');
        final deserialized =
            serializer.deserialize(_iteratorFrom(const [], error: event))!
                as AsyncIteratorObject<Object?, Object?>;

        await expectLater(deserialized.next(), throwsA(same(event)));
      });

      test(
        'deserializes an error event whose payload is not an ORPCError',
        () async {
          final event = EventStreamErrorEvent({
            'json': {'value': 1234},
          });
          final deserialized =
              serializer.deserialize(_iteratorFrom(const [], error: event))!
                  as AsyncIteratorObject<Object?, Object?>;

          Object? caught;
          try {
            await deserialized.next();
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<EventStreamErrorEvent>());
          final err = caught! as EventStreamErrorEvent;
          expect(err.data, {'value': 1234});
          expect(err.cause, same(event));
        },
      );
    });

    group('constructor options', () {
      test('forwards custom handlers to RPCJsonSerializer', () {
        final serializer = RPCSerializer(
          handlers: {
            'date': RPCJsonSerializerHandler(
              condition: (data) => data is DateTime,
              serialize: (data) =>
                  '__TEST_DATE__${(data! as DateTime).toUtc().toIso8601String()}',
              deserialize: (serialized) => DateTime.parse(
                (serialized! as String).replaceFirst('__TEST_DATE__', ''),
              ),
              isTerminal: true,
            ),
          },
        );

        final date = DateTime.utc(2023, 1, 1);
        final serialized = serializer.serialize(date)! as Map<String, Object?>;
        expect(serialized['json'], '__TEST_DATE__${date.toIso8601String()}');
        expect(serializer.deserialize(serialized), date);
      });
    });

    group('malformed and malicious payloads', () {
      final serializer = RPCSerializer();

      final invalidPayloads = <(String, Object?)>[
        ('a string', 'hello'),
        (
          'an array',
          [
            {'json': 1},
          ],
        ),
        ('null', null),
        ('a number', 1),
        ('an RPCMap', RPCMap<Object?, Object?>({'json': 1})),
        ('an unknown key', {'status': 'maintenance'}),
        ('maps key', {'json': 1, 'maps': <Object?>[]}),
        ('blobs key', {'json': 1, 'blobs': <Object?>[]}),
        ('a non-array meta', {'json': 1, 'meta': 'x'}),
        ('a null meta', {'json': 1, 'meta': null}),
        (
          'a non-list meta entry',
          {
            'json': 1,
            'meta': ['date'],
          },
        ),
        (
          'an empty meta entry',
          {
            'json': 1,
            'meta': [<Object?>[]],
          },
        ),
        (
          'a non-string meta type',
          {
            'json': 1,
            'meta': [
              [123],
            ],
          },
        ),
        (
          'a double meta segment',
          {
            'json': 1,
            'meta': [
              ['date', 1.5],
            ],
          },
        ),
        (
          'a null meta segment',
          {
            'json': 1,
            'meta': [
              ['date', null],
            ],
          },
        ),
        (
          'a bool meta segment',
          {
            'json': 1,
            'meta': [
              ['date', true],
            ],
          },
        ),
        (
          'a map meta segment',
          {
            'json': 1,
            'meta': [
              ['date', <String, Object?>{}],
            ],
          },
        ),
      ];

      for (final (label, body) in invalidPayloads) {
        test('rejects a payload that is or has $label', () {
          expect(
            () => serializer.deserialize(body),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                'Invalid RPC serialized data format.',
              ),
            ),
          );
        });
      }

      test('treats a missing json key as null', () {
        expect(serializer.deserialize(<String, Object?>{}), isNull);
      });

      test('rejects meta paths escaping the payload', () {
        final body = jsonDecode(
          jsonEncode({
            'json': {'o': <String, Object?>{}},
            'meta': [
              ['date', '__proto__', 'polluted'],
            ],
          }),
        );

        expect(
          () => serializer.deserialize(body),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('Invalid RPC serialized data'),
            ),
          ),
        );
      });

      test('rejects blobs smuggled in plain bodies', () {
        final body = jsonDecode(
          '{"json":[1],"meta":[["set"]],"maps":[["length"]],"blobs":[4294967295]}',
        );

        expect(
          () => serializer.deserialize(body),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Invalid RPC serialized data format.',
            ),
          ),
        );
      });
    });
  });
}
