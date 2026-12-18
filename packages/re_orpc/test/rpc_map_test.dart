import 'dart:collection';

import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void main() {
  group('RPCMap', () {
    test('extends MapView and delegates reads and writes', () {
      final backing = <Object?, Object?>{'a': 1, 2: 'two'};
      final map = RPCMap<Object?, Object?>(backing);

      expect(map, isA<MapView<Object?, Object?>>());
      expect(map, isA<Map<Object?, Object?>>());
      expect(map.length, 2);
      expect(map['a'], 1);
      expect(map[2], 'two');
      expect(map.containsKey(2), isTrue);
      expect(map.containsValue('two'), isTrue);

      map['c'] = 3;
      expect(backing['c'], 3);
      expect(map.remove('a'), 1);
      expect(backing.containsKey('a'), isFalse);

      map.clear();
      expect(backing, isEmpty);
    });

    test('supports non-String keys and preserves insertion order', () {
      final keyDate = DateTime.utc(2023, 1, 1);
      final map = RPCMap<Object?, Object?>({
        1: 'int',
        keyDate: 'date',
        BigInt.from(7): 'bigint',
        null: 'null',
        undefined: 'undefined',
      });

      expect(map.keys.toList(), [1, keyDate, BigInt.from(7), null, undefined]);
      expect(map.values.toList(), [
        'int',
        'date',
        'bigint',
        'null',
        'undefined',
      ]);
    });

    test('supports const empty construction', () {
      const map = RPCMap<String, int>({});

      expect(map, isEmpty);
      expect(() => map['a'] = 1, throwsUnsupportedError);
    });
  });
}
