import 'dart:convert';
import 'dart:typed_data';

import 'package:re_orpc/src/client/rpc_json_serializer.dart';
import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _Person {
  const _Person(this.name, this.date);

  final String name;
  final DateTime date;

  Map<String, Object?> toJson() => {'name': name, 'date': date};

  @override
  bool operator ==(Object other) =>
      other is _Person && other.name == name && other.date == date;

  @override
  int get hashCode => Object.hash(name, date);
}

final class _PersonWithData {
  const _PersonWithData(this.name, this.data);

  final String name;
  final Object? data;

  Map<String, Object?> toJson() => {'name': name, 'data': data};
}

final class _Human {
  const _Human(this.name, this.age);

  final String name;
  final int age;

  @override
  bool operator ==(Object other) =>
      other is _Human && other.name == name && other.age == age;

  @override
  int get hashCode => Object.hash(name, age);
}

final class _Unhandled {
  const _Unhandled(this.label);

  final String label;
}

String _encodeEnvelope(RPCJsonSerialization serialized) => jsonEncode({
  'json': serialized.json,
  if (serialized.meta != null) 'meta': serialized.meta,
});

RPCJsonSerialization _decodeEnvelope(String wire) {
  final raw = jsonDecode(wire) as Map<String, Object?>;
  final rawMeta = raw['meta'] as List<Object?>?;
  final meta = rawMeta
      ?.map((entry) => (entry! as List<Object?>).cast<Object>())
      .toList();
  return RPCJsonSerialization(raw['json'], meta);
}

Object? _roundTripThroughWire(RPCJsonSerializer serializer, Object? value) =>
    serializer.deserializeJson(
      _decodeEnvelope(_encodeEnvelope(serializer.serializeJson(value))),
    );

Matcher _throwsFormatMessage(String expected) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', expected),
);

/// Deep equality check that distinguishes [RPCMap] from plain [Map],
/// handles `NaN`, and checks [Set] order and [DateTime.isUtc].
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
  if (expected is _PersonWithData) {
    expect(actual, isA<_PersonWithData>());
    final p = actual! as _PersonWithData;
    expect(p.name, expected.name);
    _expectDeepEqual(p.data, expected.data);
    return;
  }
  expect(actual, equals(expected));
}

void main() {
  group('wire format table (serializeJson -> jsonEncode)', () {
    final serializer = RPCJsonSerializer();

    final epochUtc = DateTime.utc(1970);
    final withMicros = DateTime.utc(2023, 1, 1, 12, 30, 45, 678, 999);
    final preEpochWithMicros = DateTime.utc(1969, 12, 31, 23, 59, 59, 999, 500);
    final localEpoch = DateTime.fromMillisecondsSinceEpoch(0);

    test('matches exact wire JSON for {at: Date(0)}', () {
      final serialized = serializer.serializeJson({'at': epochUtc});
      expect(
        jsonEncode(serialized),
        '{"json":{"at":"1970-01-01T00:00:00.000Z"},"meta":[["date","at"]]}',
      );
      expect(_encodeEnvelope(serialized), jsonEncode(serialized));
    });

    final cases =
        <
          ({
            String name,
            Object? value,
            String wireJson,
            List<List<Object>>? rootMeta,
            bool omitWhenProperty,
          })
        >[
          (
            name: 'undefined',
            value: undefined,
            wireJson: 'null',
            rootMeta: [
              ['undefined'],
            ],
            omitWhenProperty: true,
          ),
          (
            name: 'null',
            value: null,
            wireJson: 'null',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'bool',
            value: true,
            wireJson: 'true',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'string',
            value: 'hello',
            wireJson: '"hello"',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'int',
            value: 42,
            wireJson: '42',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'double',
            value: 1.5,
            wireJson: '1.5',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'NaN',
            value: double.nan,
            wireJson: 'null',
            rootMeta: [
              ['nan'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'Infinity',
            value: double.infinity,
            wireJson: '"Infinity"',
            rootMeta: [
              ['infinity'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: '-Infinity',
            value: double.negativeInfinity,
            wireJson: '"-Infinity"',
            rootMeta: [
              ['infinity'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'BigInt',
            value: BigInt.parse('9007199254740993'),
            wireJson: '"9007199254740993"',
            rootMeta: [
              ['bigint'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'DateTime (UTC epoch)',
            value: epochUtc,
            wireJson: '"1970-01-01T00:00:00.000Z"',
            rootMeta: [
              ['date'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'DateTime (UTC cuts microseconds)',
            value: withMicros,
            wireJson: '"2023-01-01T12:30:45.678Z"',
            rootMeta: [
              ['date'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'DateTime (pre-epoch cuts microseconds)',
            value: preEpochWithMicros,
            wireJson: '"1969-12-31T23:59:59.999Z"',
            rootMeta: [
              ['date'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'DateTime (local converted to UTC)',
            value: localEpoch,
            wireJson: '"1970-01-01T00:00:00.000Z"',
            rootMeta: [
              ['date'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'Uri',
            value: Uri.parse('https://orpc.dev/'),
            wireJson: '"https://orpc.dev/"',
            rootMeta: [
              ['url'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'Set',
            value: <Object?>{1, 'a'},
            wireJson: '[1,"a"]',
            rootMeta: [
              ['set'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'RPCMap',
            value: const RPCMap<Object?, Object?>({'k': 1}),
            wireJson: '[["k",1]]',
            rootMeta: [
              ['map'],
            ],
            omitWhenProperty: false,
          ),
          (
            name: 'object',
            value: <String, Object?>{'x': 1},
            wireJson: '{"x":1}',
            rootMeta: null,
            omitWhenProperty: false,
          ),
          (
            name: 'array',
            value: <Object?>[1, 2],
            wireJson: '[1,2]',
            rootMeta: null,
            omitWhenProperty: false,
          ),
        ];

    List<List<Object>>? prefixMeta(
      List<List<Object>>? entries,
      List<Object> prefix,
    ) {
      if (entries == null) {
        return null;
      }
      return [
        for (final entry in entries) [entry[0], ...prefix, ...entry.sublist(1)],
      ];
    }

    String expectedEnvelope(String jsonText, List<List<Object>>? meta) =>
        meta == null
        ? '{"json":$jsonText}'
        : '{"json":$jsonText,"meta":${jsonEncode(meta)}}';

    for (final c in cases) {
      test('${c.name}: alone, in object, list, Set, and RPCMap', () {
        // Alone.
        expect(
          jsonEncode(serializer.serializeJson(c.value)),
          expectedEnvelope(c.wireJson, c.rootMeta),
        );

        // Nested in object.
        if (c.omitWhenProperty) {
          expect(
            jsonEncode(serializer.serializeJson({'v': c.value})),
            '{"json":{}}',
          );
          final keepUndefined = RPCJsonSerializer(
            omitUndefinedProperties: false,
          );
          expect(
            jsonEncode(keepUndefined.serializeJson({'v': c.value})),
            expectedEnvelope(
              '{"v":${c.wireJson}}',
              prefixMeta(c.rootMeta, ['v']),
            ),
          );
        } else {
          expect(
            jsonEncode(serializer.serializeJson({'v': c.value})),
            expectedEnvelope(
              '{"v":${c.wireJson}}',
              prefixMeta(c.rootMeta, ['v']),
            ),
          );
        }

        // Nested in list.
        expect(
          jsonEncode(serializer.serializeJson([c.value])),
          expectedEnvelope('[${c.wireJson}]', prefixMeta(c.rootMeta, [0])),
        );

        // Inside a Set (nested entries before container).
        final setMeta = <List<Object>>[
          ...?prefixMeta(c.rootMeta, [0]),
          ['set'],
        ];
        expect(
          jsonEncode(serializer.serializeJson(<Object?>{c.value})),
          expectedEnvelope('[${c.wireJson}]', setMeta),
        );

        // As key and value of an RPCMap (key & value entries before container).
        final mapMeta = <List<Object>>[
          ...?prefixMeta(c.rootMeta, [0, 0]),
          ...?prefixMeta(c.rootMeta, [0, 1]),
          ['map'],
        ];
        expect(
          jsonEncode(
            serializer.serializeJson(
              RPCMap<Object?, Object?>({c.value: c.value}),
            ),
          ),
          expectedEnvelope('[[${c.wireJson},${c.wireJson}]]', mapMeta),
        );
      });
    }
  });

  group('reverse wire format table (jsonDecode -> deserializeJson)', () {
    final serializer = RPCJsonSerializer();

    final cases =
        <
          ({
            String name,
            String wireJson,
            List<List<Object>>? rootMeta,
            Object? expected,
          })
        >[
          (
            name: 'undefined arrives as null',
            wireJson: 'null',
            rootMeta: [
              ['undefined'],
            ],
            expected: null,
          ),
          (name: 'null', wireJson: 'null', rootMeta: null, expected: null),
          (name: 'bool', wireJson: 'false', rootMeta: null, expected: false),
          (name: 'string', wireJson: '"abc"', rootMeta: null, expected: 'abc'),
          (
            name: 'integer JSON number arrives as int',
            wireJson: '1',
            rootMeta: null,
            expected: 1,
          ),
          (
            name: 'fractional JSON number arrives as double',
            wireJson: '1.5',
            rootMeta: null,
            expected: 1.5,
          ),
          (
            name: 'NaN',
            wireJson: 'null',
            rootMeta: [
              ['nan'],
            ],
            expected: double.nan,
          ),
          (
            name: 'Infinity',
            wireJson: '"Infinity"',
            rootMeta: [
              ['infinity'],
            ],
            expected: double.infinity,
          ),
          (
            name: '-Infinity',
            wireJson: '"-Infinity"',
            rootMeta: [
              ['infinity'],
            ],
            expected: double.negativeInfinity,
          ),
          (
            name: 'BigInt',
            wireJson: '"-9007199254740993"',
            rootMeta: [
              ['bigint'],
            ],
            expected: BigInt.parse('-9007199254740993'),
          ),
          (
            name: 'UTC DateTime',
            wireJson: '"1970-01-01T00:00:00.000Z"',
            rootMeta: [
              ['date'],
            ],
            expected: DateTime.utc(1970),
          ),
          (
            name: 'offset DateTime arrives as UTC',
            wireJson: '"2023-01-01T02:00:00.000+02:00"',
            rootMeta: [
              ['date'],
            ],
            expected: DateTime.utc(2023, 1, 1),
          ),
          (
            name: 'invalid date (null) arrives as null',
            wireJson: 'null',
            rootMeta: [
              ['date'],
            ],
            expected: null,
          ),
          (
            name: 'invalid date (bad string) arrives as null',
            wireJson: '"not-a-date"',
            rootMeta: [
              ['date'],
            ],
            expected: null,
          ),
          (
            name: 'Uri',
            wireJson: '"https://orpc.dev/docs?a=1#top"',
            rootMeta: [
              ['url'],
            ],
            expected: Uri.parse('https://orpc.dev/docs?a=1#top'),
          ),
          (
            name: 'Set preserves order',
            wireJson: '["b","a",1]',
            rootMeta: [
              ['set'],
            ],
            expected: <Object?>{'b', 'a', 1},
          ),
          (
            name: 'RPCMap',
            wireJson: '[["k",1],[2,"v"]]',
            rootMeta: [
              ['map'],
            ],
            expected: const RPCMap<Object?, Object?>({'k': 1, 2: 'v'}),
          ),
          (
            name: 'object',
            wireJson: '{"a":1}',
            rootMeta: null,
            expected: <String, Object?>{'a': 1},
          ),
          (
            name: 'array',
            wireJson: '[1,"two"]',
            rootMeta: null,
            expected: <Object?>[1, 'two'],
          ),
        ];

    List<List<Object>>? prefixMeta(
      List<List<Object>>? entries,
      List<Object> prefix,
    ) {
      if (entries == null) {
        return null;
      }
      return [
        for (final entry in entries) [entry[0], ...prefix, ...entry.sublist(1)],
      ];
    }

    String buildWire(String jsonText, List<List<Object>>? meta) => meta == null
        ? '{"json":$jsonText}'
        : '{"json":$jsonText,"meta":${jsonEncode(meta)}}';

    for (final c in cases) {
      test('${c.name}: alone, in object, list, Set, and RPCMap', () {
        // Alone.
        _expectDeepEqual(
          serializer.deserializeJson(
            _decodeEnvelope(buildWire(c.wireJson, c.rootMeta)),
          ),
          c.expected,
        );

        // In object.
        _expectDeepEqual(
          serializer.deserializeJson(
            _decodeEnvelope(
              buildWire('{"v":${c.wireJson}}', prefixMeta(c.rootMeta, ['v'])),
            ),
          ),
          <String, Object?>{'v': c.expected},
        );

        // In list.
        _expectDeepEqual(
          serializer.deserializeJson(
            _decodeEnvelope(
              buildWire('[${c.wireJson}]', prefixMeta(c.rootMeta, [0])),
            ),
          ),
          <Object?>[c.expected],
        );

        // In Set.
        final setMeta = <List<Object>>[
          ...?prefixMeta(c.rootMeta, [0]),
          ['set'],
        ];
        _expectDeepEqual(
          serializer.deserializeJson(
            _decodeEnvelope(buildWire('[${c.wireJson}]', setMeta)),
          ),
          <Object?>{c.expected},
        );

        // As key and value of RPCMap.
        final mapMeta = <List<Object>>[
          ...?prefixMeta(c.rootMeta, [0, 0]),
          ...?prefixMeta(c.rootMeta, [0, 1]),
          ['map'],
        ];
        _expectDeepEqual(
          serializer.deserializeJson(
            _decodeEnvelope(
              buildWire('[[${c.wireJson},${c.wireJson}]]', mapMeta),
            ),
          ),
          RPCMap<Object?, Object?>({c.expected: c.expected}),
        );
      });
    }
  });

  group('supported data types round-trip', () {
    final serializer = RPCJsonSerializer(
      handlers: {
        'person': RPCJsonSerializerHandler(
          condition: (data) => data is _Person,
          serialize: (data) => (data! as _Person).toJson(),
          deserialize: (data) {
            final map = data! as Map<Object?, Object?>;
            return _Person(map['name']! as String, map['date']! as DateTime);
          },
        ),
        'person2': RPCJsonSerializerHandler(
          condition: (data) => data is _PersonWithData,
          serialize: (data) => (data! as _PersonWithData).toJson(),
          deserialize: (data) {
            final map = data! as Map<Object?, Object?>;
            return _PersonWithData(map['name']! as String, map['data']);
          },
        ),
      },
    );

    final types = <({String name, Object? value, Object? expected})>[
      (name: 'string', value: 'some-string', expected: 'some-string'),
      (name: 'int', value: 123, expected: 123),
      (name: 'double', value: 12.5, expected: 12.5),
      (name: 'NaN', value: double.nan, expected: double.nan),
      (name: 'Infinity', value: double.infinity, expected: double.infinity),
      (
        name: '-Infinity',
        value: double.negativeInfinity,
        expected: double.negativeInfinity,
      ),
      (name: 'true', value: true, expected: true),
      (name: 'false', value: false, expected: false),
      (name: 'null', value: null, expected: null),
      (name: 'undefined', value: undefined, expected: null),
      (
        name: 'date',
        value: DateTime.utc(2023, 1, 1),
        expected: DateTime.utc(2023, 1, 1),
      ),
      (
        name: 'BigInt',
        value: BigInt.parse('99999999999999999999999999999'),
        expected: BigInt.parse('99999999999999999999999999999'),
      ),
      (
        name: 'URL',
        value: Uri.parse('https://example.com/'),
        expected: Uri.parse('https://example.com/'),
      ),
      (
        name: 'object',
        value: <String, Object?>{'a': 1, 'b': 2, 'c': 3},
        expected: <String, Object?>{'a': 1, 'b': 2, 'c': 3},
      ),
      (name: 'array', value: <Object?>[1, 2, 3], expected: <Object?>[1, 2, 3]),
      (
        name: 'map',
        value: const RPCMap<Object?, Object?>({1: 2, 3: 4}),
        expected: const RPCMap<Object?, Object?>({1: 2, 3: 4}),
      ),
      (name: 'set', value: <Object?>{1, 2, 3}, expected: <Object?>{1, 2, 3}),
      (
        name: 'person - 1',
        value: _Person('alice', DateTime.utc(2023, 1, 1)),
        expected: _Person('alice', DateTime.utc(2023, 1, 1)),
      ),
      (
        name: 'person - 2',
        value: _PersonWithData('alice - 2', [
          {'nested': DateTime.utc(2023, 1, 2)},
          Uri.parse('https://orpc.dev/'),
        ]),
        expected: _PersonWithData('alice - 2', [
          {'nested': DateTime.utc(2023, 1, 2)},
          Uri.parse('https://orpc.dev/'),
        ]),
      ),
      (
        name: 'toJSON string property',
        value: <String, Object?>{
          'value': <String, Object?>{'toJSON': 'hello'},
        },
        expected: <String, Object?>{
          'value': <String, Object?>{'toJSON': 'hello'},
        },
      ),
    ];

    for (final t in types) {
      group(t.name, () {
        test('flat', () {
          _expectDeepEqual(
            _roundTripThroughWire(serializer, t.value),
            t.expected,
          );
        });

        test('nested object', () {
          final isUndef = t.value == undefined;
          final expectedObj = isUndef
              ? <String, Object?>{'nested': <String, Object?>{}}
              : <String, Object?>{
                  'data': t.expected,
                  'nested': <String, Object?>{'data': t.expected},
                };
          _expectDeepEqual(
            _roundTripThroughWire(serializer, {
              'data': t.value,
              'nested': {'data': t.value},
            }),
            expectedObj,
          );
        });

        test('nested array', () {
          _expectDeepEqual(
            _roundTripThroughWire(serializer, [
              t.value,
              [t.value],
            ]),
            [
              t.expected,
              [t.expected],
            ],
          );
        });

        test('complex', () {
          final isUndef = t.value == undefined;
          final specialKey = r'!@#$%^^&()[]>?<~_<:"~+!_';
          _expectDeepEqual(
            _roundTripThroughWire(serializer, {
              'date': DateTime.utc(2023, 1, 1),
              'url': Uri.parse('https://example.com/'),
              specialKey: t.value,
              'list': [t.value],
              'map': RPCMap<Object?, Object?>({t.value: t.value}),
              'set': <Object?>{t.value},
              'nested': {'nested': t.value},
            }),
            <String, Object?>{
              'date': DateTime.utc(2023, 1, 1),
              'url': Uri.parse('https://example.com/'),
              if (!isUndef) specialKey: t.expected,
              'list': [t.expected],
              'map': RPCMap<Object?, Object?>({t.expected: t.expected}),
              'set': <Object?>{t.expected},
              'nested': <String, Object?>{if (!isUndef) 'nested': t.expected},
            },
          );
        });
      });
    }
  });

  group('wire format', () {
    final serializer = RPCJsonSerializer();

    test(
      'produces plain JSON values plus meta describing how to restore them',
      () {
        final serialized = serializer.serializeJson({
          'id': BigInt.from(7),
          'createdAt': DateTime.utc(2023, 1, 1),
          'tags': {'a'},
          'scores': const RPCMap<Object?, Object?>({'x': 1}),
          'homepage': Uri.parse('https://orpc.dev/'),
          'missing': double.nan,
          'max': double.infinity,
          'min': double.negativeInfinity,
        });

        expect(serialized.json, {
          'id': '7',
          'createdAt': '2023-01-01T00:00:00.000Z',
          'tags': ['a'],
          'scores': [
            ['x', 1],
          ],
          'homepage': 'https://orpc.dev/',
          'missing': null,
          'max': 'Infinity',
          'min': '-Infinity',
        });

        expect(serialized.meta, [
          ['bigint', 'id'],
          ['date', 'createdAt'],
          ['set', 'tags'],
          ['map', 'scores'],
          ['url', 'homepage'],
          ['nan', 'missing'],
          ['infinity', 'max'],
          ['infinity', 'min'],
        ]);
      },
    );

    test('omits meta entirely for pure JSON payloads', () {
      final serialized = serializer.serializeJson({
        'name': 'test',
        'items': [1, 'two', true, null],
      });
      expect(serialized.meta, isNull);
      expect(
        jsonEncode(serialized),
        '{"json":{"name":"test","items":[1,"two",true,null]}}',
      );
      expect(
        serializer.deserializeJson(const RPCJsonSerialization({'a': 1}, [])),
        {'a': 1},
      );
    });

    test('uses String segments for keys and int segments for indexes', () {
      final serialized = serializer.serializeJson({
        'list': [
          {'at': DateTime.utc(1970)},
        ],
      });
      final entry = serialized.meta!.single;
      expect(entry, ['date', 'list', 0, 'at']);
      expect(entry[0], isA<String>());
      expect(entry[1], isA<String>());
      expect(entry[2], isA<int>());
      expect(entry[3], isA<String>());
    });
  });

  group('edge cases', () {
    final serializer = RPCJsonSerializer();

    test('formats years as JavaScript toISOString does', () {
      final expected = {
        DateTime.utc(0): '0000-01-01T00:00:00.000Z',
        DateTime.utc(9999, 12, 31): '9999-12-31T00:00:00.000Z',
        DateTime.utc(-1): '-000001-01-01T00:00:00.000Z',
        DateTime.utc(10000): '+010000-01-01T00:00:00.000Z',
        DateTime.utc(2024, 2, 29, 23, 59, 59, 7, 999):
            '2024-02-29T23:59:59.007Z',
      };

      for (final MapEntry(key: date, value: wire) in expected.entries) {
        expect(serializer.serializeJson(date).json, wire);
        expect(
          serializer.deserializeJson(
            RPCJsonSerialization(wire, const [
              ['date'],
            ]),
          ),
          DateTime.utc(
            date.year,
            date.month,
            date.day,
            date.hour,
            date.minute,
            date.second,
            date.millisecond,
          ),
        );
      }
    });

    test('reads a date without a time as UTC', () {
      expect(
        serializer.deserializeJson(
          const RPCJsonSerialization('2023-01-01', [
            ['date'],
          ]),
        ),
        DateTime.utc(2023),
      );
    });

    test('rejects a URL without a scheme', () {
      for (final wire in ['not-a-url', '/path', '']) {
        expect(
          () => serializer.deserializeJson(
            RPCJsonSerialization(wire, const [
              ['url'],
            ]),
          ),
          throwsFormatException,
        );
      }
    });

    test(
      'accepts safe int bounds and throws ArgumentError naming BigInt beyond them',
      () {
        const maxSafe = 9007199254740991;
        const minSafe = -9007199254740991;

        expect(serializer.serializeJson(maxSafe).json, maxSafe);
        expect(serializer.serializeJson(minSafe).json, minSafe);

        for (final unsafe in [
          maxSafe + 1,
          minSafe - 1,
          0x7fffffffffffffff,
          -0x8000000000000000,
        ]) {
          expect(
            () => serializer.serializeJson(unsafe),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.message.toString(),
                'message',
                contains('BigInt'),
              ),
            ),
          );
          expect(
            () => serializer.serializeJson({
              'nested': [unsafe],
            }),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.message.toString(),
                'message',
                contains('BigInt'),
              ),
            ),
          );
        }
      },
    );

    test('throws ArgumentError for plain Map with non-String key', () {
      expect(() => serializer.serializeJson({1: 'a'}), throwsArgumentError);
      expect(
        () => serializer.serializeJson(<Object?, Object?>{'ok': 1, null: 2}),
        throwsArgumentError,
      );
      expect(
        () => serializer.serializeJson({
          'nested': {DateTime.utc(2023): 'x'},
        }),
        throwsArgumentError,
      );
    });

    test('serializes and deserializes undefined inside arrays', () {
      final serialized = serializer.serializeJson([undefined, 1, undefined]);
      expect(serialized.json, [null, 1, null]);
      expect(serialized.meta, [
        ['undefined', 0],
        ['undefined', 2],
      ]);
      expect(_roundTripThroughWire(serializer, [undefined, 1, undefined]), [
        null,
        1,
        null,
      ]);
    });

    test('serializes and deserializes undefined inside sets and maps', () {
      final setSerialized = serializer.serializeJson(<Object?>{undefined, 1});
      expect(setSerialized.json, [null, 1]);
      expect(setSerialized.meta, [
        ['undefined', 0],
        ['set'],
      ]);
      _expectDeepEqual(
        _roundTripThroughWire(serializer, <Object?>{undefined, 1}),
        <Object?>{null, 1},
      );

      final mapSerialized = serializer.serializeJson(
        const RPCMap<Object?, Object?>({undefined: undefined}),
      );
      expect(mapSerialized.json, [
        [null, null],
      ]);
      expect(mapSerialized.meta, [
        ['undefined', 0, 0],
        ['undefined', 0, 1],
        ['map'],
      ]);
      _expectDeepEqual(
        _roundTripThroughWire(
          serializer,
          const RPCMap<Object?, Object?>({undefined: undefined}),
        ),
        const RPCMap<Object?, Object?>({null: null}),
      );
    });

    test('omits undefined object properties by default', () {
      final serialized = serializer.serializeJson({'a': 1, 'b': undefined});
      expect(serialized.json, {'a': 1});
      expect(serialized.meta, isNull);
    });

    test(
      'preserves undefined object properties when omitUndefinedProperties is false',
      () {
        final custom = RPCJsonSerializer(omitUndefinedProperties: false);
        final serialized = custom.serializeJson({'a': 1, 'b': undefined});
        expect(serialized.json, {'a': 1, 'b': null});
        expect(serialized.meta, [
          ['undefined', 'b'],
        ]);

        expect(_roundTripThroughWire(custom, {'a': 1, 'b': undefined}), {
          'a': 1,
          'b': null,
        });
      },
    );

    test('round-trips empty containers', () {
      _expectDeepEqual(
        _roundTripThroughWire(serializer, <String, Object?>{}),
        <String, Object?>{},
      );
      _expectDeepEqual(
        _roundTripThroughWire(serializer, <Object?>[]),
        <Object?>[],
      );
      _expectDeepEqual(
        _roundTripThroughWire(serializer, <Object?>{}),
        <Object?>{},
      );
      _expectDeepEqual(
        _roundTripThroughWire(serializer, const RPCMap<Object?, Object?>({})),
        const RPCMap<Object?, Object?>({}),
      );
      expect(_roundTripThroughWire(serializer, ''), '');
    });

    test('round-trips empty and numeric-looking object keys', () {
      final value = <String, Object?>{
        '': 'empty',
        '0': 'zero',
        '00': 'padded',
        'ключ': 'unicode',
      };
      _expectDeepEqual(_roundTripThroughWire(serializer, value), value);
    });

    test('round-trips deeply nested structures', () {
      Object? value = DateTime.utc(2023, 1, 1);
      Object? expected = DateTime.utc(2023, 1, 1);
      for (var i = 0; i < 100; i++) {
        value = <String, Object?>{
          'nested': value,
          'list': <Object?>[i],
        };
        expected = <String, Object?>{
          'nested': expected,
          'list': <Object?>[i],
        };
      }

      _expectDeepEqual(_roundTripThroughWire(serializer, value), expected);
    });

    test('passes through values no handler understands', () {
      const sym = Symbol('sym');
      expect(serializer.serializeJson(sym).json, same(sym));

      String fn() => 'x';
      expect(serializer.serializeJson(fn).json, same(fn));

      const unhandled = _Unhandled('keep');
      expect(serializer.serializeJson(unhandled).json, same(unhandled));

      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(serializer.serializeJson(bytes).json, same(bytes));
    });
  });

  group('serialized output', () {
    final serializer = RPCJsonSerializer();

    test('keeps values and key order when a later key is omitted', () {
      final result = serializer.serializeJson({
        'at': DateTime.utc(1970),
        'skip': undefined,
        'id': BigInt.one,
        'name': 'a',
      });

      expect(
        jsonEncode(result.json),
        '{"at":"1970-01-01T00:00:00.000Z","id":"1","name":"a"}',
      );
      expect(result.meta, [
        ['date', 'at'],
        ['bigint', 'id'],
      ]);
    });

    test('never shares containers with the input', () {
      final item = {'a': 1};
      final list = [item];
      final nested = {'b': 'x'};
      final input = {'list': list, 'nested': nested};
      final json =
          serializer.serializeJson(input).json! as Map<String, Object?>;

      expect(json, input);
      expect(json, isNot(same(input)));
      expect(json['list'], isNot(same(list)));
      expect((json['list']! as List<Object?>).single, isNot(same(item)));
      expect(json['nested'], isNot(same(nested)));
    });
  });

  group('custom handlers', () {
    test('supports overriding default handlers', () {
      final serializer = RPCJsonSerializer(
        handlers: {
          'date': RPCJsonSerializerHandler(
            condition: (data) => data is DateTime,
            serialize: (value) =>
                '___TEST___${(value! as DateTime).millisecondsSinceEpoch}',
            deserialize: (value) => DateTime.fromMillisecondsSinceEpoch(
              int.parse((value! as String).substring(10)),
              isUtc: true,
            ),
          ),
        },
      );

      final date = DateTime.utc(2023, 1, 1);
      final serialized = serializer.serializeJson({'value': date});
      expect(serialized.json, {
        'value': '___TEST___${date.millisecondsSinceEpoch}',
      });
      expect(serialized.meta, [
        ['date', 'value'],
      ]);
      _expectDeepEqual(_roundTripThroughWire(serializer, {'value': date}), {
        'value': date,
      });
    });

    test(
      'serializes like the defaults when only unused null handler is set',
      () {
        final serializer = RPCJsonSerializer(handlers: {'unused': null});
        final defaults = RPCJsonSerializer();

        final date = DateTime.utc(2023, 1, 1);
        final data = {
          'value': date,
          'list': [undefined],
          'text': 'a',
        };
        expect(
          jsonEncode(serializer.serializeJson(data)),
          jsonEncode(defaults.serializeJson(data)),
        );
        _expectDeepEqual(_roundTripThroughWire(serializer, data), {
          'value': date,
          'list': [null],
          'text': 'a',
        });
      },
    );

    test('supports disabling default handlers with null', () {
      final serializer = RPCJsonSerializer(
        handlers: {'date': null, 'map': null},
      );

      final date = DateTime.utc(2023, 1, 1);
      final rpcMap = const RPCMap<Object?, Object?>({'a': 1});
      final serialized = serializer.serializeJson({
        'value': date,
        'map': rpcMap,
        'list': [undefined],
      });
      expect(serialized.json, {
        'value': date,
        'map': same(rpcMap),
        'list': [null],
      });
      expect(serialized.meta, [
        ['undefined', 'list', 0],
      ]);
    });

    test(
      'keeps serializing non-terminal handler results so nested values restore',
      () {
        final serializer = RPCJsonSerializer(
          handlers: {
            'person': RPCJsonSerializerHandler(
              condition: (data) => data is _Person,
              serialize: (data) => (data! as _Person).toJson(),
              deserialize: (data) {
                final map = data! as Map<Object?, Object?>;
                return _Person(
                  map['name']! as String,
                  map['date']! as DateTime,
                );
              },
            ),
          },
        );

        final person = _Person('alice', DateTime.utc(2023, 1, 1));
        final restored =
            _roundTripThroughWire(serializer, {'person': person})!
                as Map<String, Object?>;

        expect(restored['person'], isA<_Person>());
        expect((restored['person']! as _Person).date, DateTime.utc(2023, 1, 1));
        expect(restored['person'], person);
      },
    );

    test(
      'treats terminal handler results as final without further serialization',
      () {
        final serializer = RPCJsonSerializer(
          handlers: {
            'person': RPCJsonSerializerHandler(
              condition: (data) => data is _Person,
              serialize: (data) => (data! as _Person).toJson(),
              deserialize: (data) => data,
              isTerminal: true,
            ),
          },
        );

        final date = DateTime.utc(2023, 1, 1);
        final serialized = serializer.serializeJson({
          'person': _Person('alice', date),
        });

        final personJson =
            (serialized.json! as Map<String, Object?>)['person']!
                as Map<String, Object?>;
        expect(personJson['date'], same(date));
        expect(serialized.meta, [
          ['person', 'person'],
        ]);
      },
    );

    test(
      'keeps every built-in type working when any built-in handler is customized',
      () {
        final serializer = RPCJsonSerializer(
          handlers: {
            'undefined': RPCJsonSerializerHandler(
              condition: (data) => data == undefined,
              serialize: (_) => null,
              deserialize: (_) => null,
              isTerminal: true,
            ),
          },
        );

        final value = <String, Object?>{
          'date': DateTime.utc(2023, 1, 1),
          'nan': double.nan,
          'infinity': double.infinity,
          'negativeInfinity': double.negativeInfinity,
          'url': Uri.parse('https://orpc.dev/'),
          'set': <Object?>{1, 2},
          'map': const RPCMap<Object?, Object?>({'a': 1}),
          'bigint': BigInt.from(123),
          'list': <Object?>[undefined],
          'plain': 'text',
        };

        final expected = <String, Object?>{
          ...value,
          'list': <Object?>[null],
        };

        _expectDeepEqual(_roundTripThroughWire(serializer, value), expected);
      },
    );
  });

  for (final variant in [
    (
      label: 'built-in handlers kept',
      extra: <String, RPCJsonSerializerHandler?>{},
    ),
    (
      label: 'a built-in handler overridden',
      extra: <String, RPCJsonSerializerHandler?>{'url': null},
    ),
  ]) {
    group('custom primitive handlers with ${variant.label}', () {
      final serializer = RPCJsonSerializer(
        handlers: {
          ...variant.extra,
          'negZero': RPCJsonSerializerHandler(
            condition: (data) =>
                data is double && data == 0.0 && data.isNegative,
            serialize: (_) => '-0',
            deserialize: (_) => -0.0,
            isTerminal: true,
          ),
          'secret': RPCJsonSerializerHandler(
            condition: (data) => data is String && data.startsWith('secret:'),
            serialize: (data) => (data! as String).substring(7),
            deserialize: (data) => 'secret:${data! as String}',
            isTerminal: true,
          ),
          'flag': RPCJsonSerializerHandler(
            condition: (data) => data is bool,
            serialize: (data) => (data! as bool) ? 1 : 0,
            deserialize: (data) => data == 1,
            isTerminal: true,
          ),
          'nil': RPCJsonSerializerHandler(
            condition: (data) => data == null,
            serialize: (_) => 'null',
            deserialize: (_) => null,
            isTerminal: true,
          ),
        },
      );

      test(
        'runs custom handlers for strings, booleans, finite numbers and null',
        () {
          final value = <String, Object?>{
            'zero': -0.0,
            'text': 'secret:abc',
            'flag': true,
            'nil': null,
          };
          final serialized = serializer.serializeJson(value);

          expect(serialized.json, {
            'zero': '-0',
            'text': 'abc',
            'flag': 1,
            'nil': 'null',
          });
          expect(serialized.meta, [
            ['negZero', 'zero'],
            ['secret', 'text'],
            ['flag', 'flag'],
            ['nil', 'nil'],
          ]);

          final restored =
              _roundTripThroughWire(serializer, value)! as Map<String, Object?>;
          final zero = restored['zero']! as double;
          expect(zero == 0.0 && zero.isNegative, isTrue);
          expect(restored['text'], 'secret:abc');
          expect(restored['flag'], isTrue);
          expect(restored['nil'], isNull);
        },
      );

      test('leaves primitives no custom handler matches untouched', () {
        final serialized = serializer.serializeJson({
          'zero': 0,
          'num': 1.5,
          'text': 'plain',
        });

        expect(serialized.json, {'zero': 0, 'num': 1.5, 'text': 'plain'});
        expect(serialized.meta, isNull);
      });

      test('still gives built-in handlers precedence over custom handlers', () {
        final numbers = RPCJsonSerializer(
          handlers: {
            ...variant.extra,
            'number': RPCJsonSerializerHandler(
              condition: (data) => data is num,
              serialize: (data) => 'n$data',
              deserialize: (data) => num.parse((data! as String).substring(1)),
              isTerminal: true,
            ),
          },
        );

        final serialized = numbers.serializeJson([
          1,
          double.nan,
          double.infinity,
        ]);

        expect(serialized.json, ['n1', null, 'Infinity']);
        expect(serialized.meta, [
          ['number', 0],
          ['nan', 1],
          ['infinity', 2],
        ]);
      });
    });
  }

  group('unknown types', () {
    final serializer = RPCJsonSerializer(handlers: {'url': null});

    test(
      'leaves unknown values in serialized form while restoring known values inside',
      () {
        _expectDeepEqual(
          serializer.deserializeJson(
            const RPCJsonSerialization(
              {
                'person': {'name': 'alice', 'date': '2023-01-01T00:00:00.000Z'},
                'url': 'https://orpc.dev/',
              },
              [
                ['date', 'person', 'date'],
                ['person', 'person'],
                ['url', 'url'],
              ],
            ),
          ),
          {
            'person': {'name': 'alice', 'date': DateTime.utc(2023, 1, 1)},
            'url': 'https://orpc.dev/',
          },
        );
      },
    );

    test('skips unknown entries without walking their paths', () {
      _expectDeepEqual(
        serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'a': {
                'b': {'x': '1', 'y': '2', 'z': '3'},
              },
              'v': '4',
            },
            [
              ['bigint', 'a', 'b', 'x'],
              ['unknown', 'a', 'b', 'y'],
              ['bigint', 'a', 'b', 'z'],
              ['unknown', 'missing', 'deep'],
              ['bigint', 'v'],
              ['unknown', 'v', 'x'],
            ],
          ),
        ),
        {
          'a': {
            'b': {'x': BigInt.from(1), 'y': '2', 'z': BigInt.from(3)},
          },
          'v': BigInt.from(4),
        },
      );
    });
  });

  group('deserialize', () {
    final serializer = RPCJsonSerializer();

    test('does not mutate the input and can deserialize repeatedly', () {
      final value = <String, Object?>{
        'count': BigInt.from(10),
        'list': [
          {
            'tags': <Object?>{'a'},
            'nested': [
              DateTime.utc(2023, 1, 1),
              Uri.parse('https://orpc.dev/'),
            ],
          },
        ],
        'map': RPCMap<Object?, Object?>({
          BigInt.one: <Object?>{'a'},
        }),
      };
      final payload = serializer.serializeJson(value);
      final snapshot = jsonEncode(payload);

      _expectDeepEqual(serializer.deserializeJson(payload), value);
      _expectDeepEqual(serializer.deserializeJson(payload), value);
      expect(jsonEncode(payload), snapshot);
    });

    test('deserializes const unmodifiable inputs without mutating them', () {
      const payload = RPCJsonSerialization(
        {
          'a': ['1', '2'],
        },
        [
          ['bigint', 'a', 0],
          ['bigint', 'a', 1],
        ],
      );

      _expectDeepEqual(serializer.deserializeJson(payload), {
        'a': [BigInt.one, BigInt.two],
      });
    });

    test('restores entries that share, leave and return to a path prefix', () {
      final payload = const RPCJsonSerialization(
        {
          'a': {
            'b': {'x': '1', 'y': '2'},
            'z': '3',
          },
          'c': [
            '4',
            {'w': '5', 'v': '6'},
          ],
        },
        [
          ['bigint', 'a', 'b', 'x'],
          ['bigint', 'a', 'z'],
          ['bigint', 'a', 'b', 'y'],
          ['bigint', 'c', 1, 'w'],
          ['bigint', 'c', '1', 'v'],
          ['bigint', 'c', 0],
        ],
      );
      final snapshot = jsonEncode(payload);

      _expectDeepEqual(serializer.deserializeJson(payload), {
        'a': {
          'b': {'x': BigInt.from(1), 'y': BigInt.from(2)},
          'z': BigInt.from(3),
        },
        'c': [
          BigInt.from(4),
          {'w': BigInt.from(5), 'v': BigInt.from(6)},
        ],
      });
      expect(jsonEncode(payload), snapshot);
    });

    test('rejects walking into a container shared by several slots', () {
      final shared = <String, Object?>{'x': '1', 'y': '2'};

      expect(
        () => serializer.deserializeJson(
          RPCJsonSerialization(
            [shared, shared],
            const [
              ['bigint', 0, 'x'],
              ['bigint', 1, 'y'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "1" cannot be walked into.',
        ),
      );

      expect(shared, {'x': '1', 'y': '2'});
    });

    test('rejects walking into a cycle', () {
      final cyclic = <String, Object?>{'id': '1'};
      cyclic['self'] = cyclic;

      expect(
        () => serializer.deserializeJson(
          RPCJsonSerialization(cyclic, const [
            ['bigint', 'self', 'id'],
          ]),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "self" cannot be walked into.',
        ),
      );
    });

    test('still restores through one slot of a shared container', () {
      final shared = <String, Object?>{'x': '1'};

      final result = serializer.deserializeJson(
        RPCJsonSerialization(
          [shared, shared],
          const [
            ['bigint', 0, 'x'],
          ],
        ),
      );

      _expectDeepEqual(result, [
        {'x': BigInt.one},
        {'x': '1'},
      ]);
      expect(shared, {'x': '1'});
    });
  });

  group('security and validation', () {
    final serializer = RPCJsonSerializer();

    for (final segment in [
      'doesNotExist',
      '__proto__',
      'constructor',
      'prototype',
    ]) {
      test(
        'throws FormatException when meta references missing "$segment"',
        () {
          final expected =
              'Invalid RPC serialized data: segment "$segment" does not exist.';

          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(
                {'o': <String, Object?>{}},
                [
                  ['date', segment],
                ],
              ),
            ),
            _throwsFormatMessage(expected),
          );

          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(
                {'o': <String, Object?>{}},
                [
                  ['date', 'o', segment],
                ],
              ),
            ),
            _throwsFormatMessage(expected),
          );

          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(
                {'o': <String, Object?>{}},
                [
                  ['date', segment, 'o'],
                ],
              ),
            ),
            _throwsFormatMessage(expected),
          );
        },
      );
    }

    test(
      'throws FormatException for invalid list indices and empty meta entry',
      () {
        for (final bad in <Object>[-1, 2, '01', 'length', 'foo', 1.5]) {
          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(
                const ['1'],
                [
                  ['bigint', bad],
                ],
              ),
            ),
            _throwsFormatMessage(
              'Invalid RPC serialized data: segment "$bad" does not exist.',
            ),
          );
        }

        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(1, [<Object>[]]),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: meta entry is empty.',
          ),
        );

        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(null, [
              ['date', 'a'],
            ]),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "json" cannot be walked into.',
          ),
        );
      },
    );

    for (final type in [
      'nonexistent',
      '__proto__',
      'constructor',
      'prototype',
      'toString',
      'hasOwnProperty',
      'valueOf',
    ]) {
      test('ignores unknown meta type "$type"', () {
        expect(
          serializer.deserializeJson(
            RPCJsonSerialization(1, [
              [type],
            ]),
          ),
          1,
        );
      });
    }

    test('throws FormatException for corrupted built-in payloads', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization('not-a-bigint', [
            ['bigint'],
          ]),
        ),
        throwsFormatException,
      );
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            [
              ['only-key'],
            ],
            [
              ['map'],
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            [1],
            [
              ['map'],
            ],
          ),
        ),
        throwsFormatException,
      );
    });

    for (final entry in [
      (
        type: 'undefined',
        expected: 'null',
        rejected: <Object?>['text', 1, true, <Object?>[], <String, Object?>{}],
      ),
      (
        type: 'nan',
        expected: 'null',
        rejected: <Object?>['text', 1, true, <Object?>[], <String, Object?>{}],
      ),
      (
        type: 'infinity',
        expected: '"Infinity" or "-Infinity"',
        rejected: <Object?>[
          null,
          'text',
          'infinity',
          1,
          true,
          <Object?>[],
          <String, Object?>{},
        ],
      ),
      (
        type: 'bigint',
        expected: 'a string',
        rejected: <Object?>[null, 1, true, <Object?>[], <String, Object?>{}],
      ),
      (
        type: 'url',
        expected: 'a string',
        rejected: <Object?>[null, 1, true, <Object?>[], <String, Object?>{}],
      ),
      (
        type: 'date',
        expected: 'a string or null',
        rejected: <Object?>[1, true, <Object?>[], <String, Object?>{}],
      ),
      (
        type: 'set',
        expected: 'an array',
        rejected: <Object?>[null, 'text', 1, true, <String, Object?>{}],
      ),
      (
        type: 'map',
        expected: 'an array',
        rejected: <Object?>[null, 'text', 1, true, <String, Object?>{}],
      ),
    ]) {
      test('${entry.type} rejects mistyped serialized values', () {
        for (final value in entry.rejected) {
          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(
                {'value': value},
                [
                  [entry.type, 'value'],
                ],
              ),
            ),
            _throwsFormatMessage(
              'Invalid RPC serialized data: type "${entry.type}" expects '
              '${entry.expected}.',
            ),
          );
        }
      });
    }

    test(
      'bigint accepts 0, -0 and up to 4300 digits, rejecting non-canonical strings',
      () {
        expect(
          serializer.deserializeJson(
            const RPCJsonSerialization('0', [
              ['bigint'],
            ]),
          ),
          BigInt.zero,
        );
        expect(
          serializer.deserializeJson(
            const RPCJsonSerialization('-0', [
              ['bigint'],
            ]),
          ),
          BigInt.zero,
        );

        final maxDigits = '9' * 4300;
        expect(
          serializer.deserializeJson(
            RPCJsonSerialization(maxDigits, const [
              ['bigint'],
            ]),
          ),
          BigInt.parse(maxDigits),
        );
        expect(
          serializer.deserializeJson(
            RPCJsonSerialization('-$maxDigits', const [
              ['bigint'],
            ]),
          ),
          BigInt.parse('-$maxDigits'),
        );

        for (final bad in [
          '9' * 4301,
          '-${'9' * 4301}',
          '0x10',
          '0o7',
          '0b1',
          '',
          ' ',
          ' 1 ',
          '1\n',
          '+1',
          '01',
          '-',
          '1e3',
          '1.0',
          '1n',
        ]) {
          expect(
            () => serializer.deserializeJson(
              RPCJsonSerialization(bad, const [
                ['bigint'],
              ]),
            ),
            _throwsFormatMessage(
              'Invalid RPC serialized data: type "bigint" expects a decimal '
              'integer string of at most 4300 digits.',
            ),
          );
        }
      },
    );

    test('rejects a value already restored by an earlier meta entry', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {'value': '1'},
            [
              ['bigint', 'value'],
              ['url', 'value'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: type "url" expects a string.',
        ),
      );
    });

    test(
      'serializes and restores __proto__ and constructor/prototype keys as plain data',
      () {
        final input = jsonDecode('{"__proto__": {"polluted": true}}');
        _expectDeepEqual(_roundTripThroughWire(serializer, input), {
          '__proto__': {'polluted': true},
        });

        final nested = serializer.deserializeJson(
          RPCJsonSerialization(
            jsonDecode('{"__proto__": {"when": "2023-01-01T00:00:00.000Z"}}'),
            const [
              ['date', '__proto__', 'when'],
            ],
          ),
        );
        _expectDeepEqual(nested, {
          '__proto__': {'when': DateTime.utc(2023, 1, 1)},
        });

        final direct = serializer.deserializeJson(
          RPCJsonSerialization(
            jsonDecode('{"__proto__": "2023-01-01T00:00:00.000Z"}'),
            const [
              ['date', '__proto__'],
            ],
          ),
        );
        _expectDeepEqual(direct, {'__proto__': DateTime.utc(2023, 1, 1)});

        final chain = serializer.deserializeJson(
          RPCJsonSerialization(
            jsonDecode(
              '{"constructor": {"prototype": {"when": "2023-01-01T00:00:00.000Z"}}}',
            ),
            const [
              ['date', 'constructor', 'prototype', 'when'],
            ],
          ),
        );
        _expectDeepEqual(chain, {
          'constructor': {
            'prototype': {'when': DateTime.utc(2023, 1, 1)},
          },
        });
      },
    );
  });

  group('meta cannot descend into restored values', () {
    final serializer = RPCJsonSerializer(
      handlers: {
        'human': RPCJsonSerializerHandler(
          condition: (v) => v is _Human,
          serialize: (v) {
            final h = v! as _Human;
            return {'name': h.name, 'age': h.age};
          },
          deserialize: (v) {
            if (v is! Map<Object?, Object?> ||
                v['name'] is! String ||
                v['age'] is! int) {
              throw const FormatException('invalid human');
            }
            return _Human(v['name']! as String, v['age']! as int);
          },
        ),
        'identity': RPCJsonSerializerHandler(
          condition: (_) => false,
          serialize: (v) => v,
          deserialize: (v) {
            if (v is! Map<Object?, Object?> || v['name'] is! String) {
              throw const FormatException('invalid');
            }
            return v;
          },
        ),
        'list': RPCJsonSerializerHandler(
          condition: (_) => false,
          serialize: (v) => v,
          deserialize: (v) {
            if (v is! List<Object?> || !v.every((item) => item is String)) {
              throw const FormatException('invalid list');
            }
            return v;
          },
        ),
        'bytes': RPCJsonSerializerHandler(
          condition: (_) => false,
          serialize: (v) => v,
          deserialize: (v) {
            if (v is! Uint8List || v.any((b) => b > 9)) {
              throw const FormatException('invalid bytes');
            }
            return v;
          },
        ),
        'double': RPCJsonSerializerHandler(
          condition: (_) => false,
          serialize: (v) => v,
          deserialize: (v) => (v! as int) * 2 + 100,
        ),
      },
    );

    test('rejects a meta path that descends into a custom handler result', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'p': {'name': 'http://evil/', 'age': 1},
            },
            [
              ['human', 'p'],
              ['url', 'p', 'name'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "p" cannot be walked into.',
        ),
      );
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'p': {'name': '123', 'age': 1},
            },
            [
              ['human', 'p'],
              ['bigint', 'p', 'name'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "p" cannot be walked into.',
        ),
      );
    });

    test('rejects descent into a root-level custom handler result', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {'name': '123', 'age': 1},
            [
              ['human'],
              ['bigint', 'name'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "json" cannot be walked into.',
        ),
      );
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {'x': '1', 'name': '2'},
            [
              ['bigint', 'x'],
              ['identity'],
              ['bigint', 'name'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "json" cannot be walked into.',
        ),
      );
    });

    test(
      'rejects descent when entries share a path prefix with earlier ones',
      () {
        const json = {
          'p': {'name': 'http://evil/', 'age': 1, 'at': null},
          'q': '2020-01-01T00:00:00.000Z',
        };

        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(json, [
              ['date', 'p', 'at'],
              ['human', 'p'],
              ['url', 'p', 'name'],
            ]),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "p" cannot be walked into.',
          ),
        );
        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(json, [
              ['human', 'p'],
              ['date', 'q'],
              ['url', 'p', 'name'],
            ]),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "p" cannot be walked into.',
          ),
        );
        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(
              {
                'a': {
                  'b': {'name': '1', 'c': null},
                },
              },
              [
                ['date', 'a', 'b', 'c'],
                ['identity', 'a', 'b'],
                ['bigint', 'a', 'b', 'name'],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "b" cannot be walked into.',
          ),
        );
        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(
              {
                'a': {
                  'name': '1',
                  'b': {'x': '2', 'y': '3'},
                },
              },
              [
                ['bigint', 'a', 'b', 'x'],
                ['identity', 'a'],
                ['bigint', 'a', 'b', 'y'],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "a" cannot be walked into.',
          ),
        );
      },
    );

    test('treats numeric and string segments as the same position', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            [
              {'name': '123', 'age': 1},
            ],
            [
              ['human', 0],
              ['bigint', '0', 'name'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "0" cannot be walked into.',
        ),
      );
    });

    test(
      'rejects descent even when the handler returned the validated object itself',
      () {
        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(
              {
                'p': {'name': '1'},
              },
              [
                ['identity', 'p'],
                ['bigint', 'p', 'name'],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "p" cannot be walked into.',
          ),
        );
        expect(
          () => serializer.deserializeJson(
            const RPCJsonSerialization(
              {
                'l': ['1'],
              },
              [
                ['list', 'l'],
                ['bigint', 'l', 0],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "l" cannot be walked into.',
          ),
        );
      },
    );

    test(
      'rejects descent into a non-JSON value the handler returned as is',
      () {
        final bytes = Uint8List.fromList([1]);

        expect(
          () => serializer.deserializeJson(
            RPCJsonSerialization(
              {'b': bytes},
              const [
                ['bytes', 'b'],
                ['double', 'b', 0],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "b" cannot be walked into.',
          ),
        );
        expect(
          () => serializer.deserializeJson(
            RPCJsonSerialization(
              {'b': bytes, 'c': bytes},
              const [
                ['bytes', 'b'],
                ['double', 'c', 0],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "c" cannot be walked into.',
          ),
        );
        expect(bytes[0], 1);
      },
    );

    test(
      'does not let a payload mutate a shared instance returned by a handler',
      () {
        final currencies = <String, Map<String, Object?>>{
          'USD': {'code': 'USD', 'symbol': r'$'},
        };
        final s = RPCJsonSerializer(
          handlers: {
            'currency': RPCJsonSerializerHandler(
              condition: (_) => false,
              serialize: (v) => (v! as Map<String, Object?>)['code'],
              isTerminal: true,
              deserialize: (code) {
                if (code is! String || !currencies.containsKey(code)) {
                  throw const FormatException('invalid currency');
                }
                return currencies[code];
              },
            ),
          },
        );

        expect(
          () => s.deserializeJson(
            const RPCJsonSerialization(
              {'c': 'USD'},
              [
                ['currency', 'c'],
                ['date', 'c', 'symbol'],
              ],
            ),
          ),
          _throwsFormatMessage(
            'Invalid RPC serialized data: segment "c" cannot be walked into.',
          ),
        );
        expect(currencies['USD']!['symbol'], r'$');
      },
    );

    test('rejects descent into built-in Set and RPCMap results', () {
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'a': ['2020-01-01T00:00:00.000Z'],
            },
            [
              ['set', 'a'],
              ['date', 'a', 0],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "a" cannot be walked into.',
        ),
      );
      expect(
        () => serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'a': [
                ['k', '2020-01-01T00:00:00.000Z'],
              ],
            },
            [
              ['map', 'a'],
              ['date', 'a', 'k'],
            ],
          ),
        ),
        _throwsFormatMessage(
          'Invalid RPC serialized data: segment "a" cannot be walked into.',
        ),
      );
    });

    test('still stacks handlers on the same position', () {
      _expectDeepEqual(
        serializer.deserializeJson(
          const RPCJsonSerialization(
            {
              'p': {'name': 'x', 'age': 1},
            },
            [
              ['identity', 'p'],
              ['human', 'p'],
            ],
          ),
        ),
        {'p': const _Human('x', 1)},
      );
    });

    test(
      'still round-trips nested custom and built-in values (children-first order)',
      () {
        final value = <String, Object?>{
          'p': const _Human('x', 1),
          's': <Object?>{DateTime.utc(1970), const _Human('y', 2)},
          'm': RPCMap<Object?, Object?>({
            BigInt.one: <Object?>{undefined},
            'k': [const _Human('z', 3)],
          }),
        };
        final expected = <String, Object?>{
          'p': const _Human('x', 1),
          's': <Object?>{DateTime.utc(1970), const _Human('y', 2)},
          'm': RPCMap<Object?, Object?>({
            BigInt.one: <Object?>{null},
            'k': [const _Human('z', 3)],
          }),
        };

        _expectDeepEqual(
          serializer.deserializeJson(serializer.serializeJson(value)),
          expected,
        );
        _expectDeepEqual(_roundTripThroughWire(serializer, value), expected);
      },
    );
  });
}
