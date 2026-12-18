import 'package:re_orpc/src/shared/plugin.dart';
import 'package:test/test.dart';

final class _TestPlugin implements OrderablePlugin {
  _TestPlugin(
    this.name, {
    this.before = const [],
    this.after = const [],
    this.metadata,
  });

  @override
  final String name;

  @override
  final List<String> before;

  @override
  final List<String> after;

  final int? metadata;
}

void main() {
  group('sortPlugins', () {
    test('handles empty list and single plugin', () {
      expect(sortPlugins<_TestPlugin>([]), isEmpty);

      final single = _TestPlugin('a');
      expect(sortPlugins([single]), [single]);
    });

    test('preserves order when there are no dependencies', () {
      final plugins = [_TestPlugin('a'), _TestPlugin('b'), _TestPlugin('c')];
      expect(sortPlugins(plugins), plugins);
    });

    test('sorts with simple before and after constraints', () {
      final withBefore = [
        _TestPlugin('b'),
        _TestPlugin('a', before: ['b']),
        _TestPlugin('c'),
      ];
      expect(sortPlugins(withBefore), [
        withBefore[1],
        withBefore[0],
        withBefore[2],
      ]);

      final withAfter = [
        _TestPlugin('c'),
        _TestPlugin('b', after: ['a']),
        _TestPlugin('a'),
      ];
      expect(sortPlugins(withAfter), [
        withAfter[0],
        withAfter[2],
        withAfter[1],
      ]);
    });

    test('handles multiple before and after constraints', () {
      final multipleBefore = [
        _TestPlugin('c'),
        _TestPlugin('b'),
        _TestPlugin('a', before: ['b', 'c']),
      ];
      expect(sortPlugins(multipleBefore), [
        multipleBefore[2],
        multipleBefore[0],
        multipleBefore[1],
      ]);

      final multipleAfter = [
        _TestPlugin('c', after: ['a', 'b']),
        _TestPlugin('a'),
        _TestPlugin('b'),
      ];
      expect(sortPlugins(multipleAfter), [
        multipleAfter[1],
        multipleAfter[2],
        multipleAfter[0],
      ]);
    });

    test('handles mixed before and after constraints', () {
      final plugins = [
        _TestPlugin('logging', after: ['handler']),
        _TestPlugin('handler'),
        _TestPlugin('auth', before: ['handler']),
      ];
      expect(sortPlugins(plugins), [plugins[2], plugins[1], plugins[0]]);
    });

    test('handles complex middleware-style pipeline', () {
      final plugins = [
        _TestPlugin('auth', before: ['handler']),
        _TestPlugin('handler'),
        _TestPlugin('validation', before: ['handler']),
        _TestPlugin('logging', after: ['handler']),
        _TestPlugin('cors', before: ['auth', 'validation']),
      ];
      expect(sortPlugins(plugins), [
        plugins[4],
        plugins[0],
        plugins[2],
        plugins[1],
        plugins[3],
      ]);
    });

    test('handles diamond dependency pattern', () {
      final plugins = [
        _TestPlugin('d', after: ['b', 'c']),
        _TestPlugin('b', after: ['a']),
        _TestPlugin('c', after: ['a']),
        _TestPlugin('a'),
      ];
      expect(sortPlugins(plugins), [
        plugins[3],
        plugins[1],
        plugins[2],
        plugins[0],
      ]);
    });

    test('handles chain dependencies', () {
      final plugins = [
        _TestPlugin('e', after: ['d']),
        _TestPlugin('d', after: ['c']),
        _TestPlugin('c', after: ['b']),
        _TestPlugin('b', after: ['a']),
        _TestPlugin('a'),
      ];
      expect(sortPlugins(plugins), [
        plugins[4],
        plugins[3],
        plugins[2],
        plugins[1],
        plugins[0],
      ]);
    });

    test('handles partial ordering with independent groups', () {
      final plugins = [
        _TestPlugin('b'),
        _TestPlugin('a', before: ['b']),
        _TestPlugin('y'),
        _TestPlugin('x', before: ['y']),
        _TestPlugin('z'),
      ];
      expect(sortPlugins(plugins), [
        plugins[1],
        plugins[0],
        plugins[3],
        plugins[2],
        plugins[4],
      ]);
    });

    test('handles star/hub pattern', () {
      final plugins = [
        _TestPlugin('final', after: ['a', 'b', 'c', 'd']),
        _TestPlugin('a'),
        _TestPlugin('b'),
        _TestPlugin('c'),
        _TestPlugin('d'),
      ];
      expect(sortPlugins(plugins), [
        plugins[1],
        plugins[2],
        plugins[3],
        plugins[4],
        plugins[0],
      ]);
    });

    test('handles reverse star pattern', () {
      final plugins = [
        _TestPlugin('init'),
        _TestPlugin('a', after: ['init']),
        _TestPlugin('b', after: ['init']),
        _TestPlugin('c', after: ['init']),
        _TestPlugin('d', after: ['init']),
      ];
      expect(sortPlugins(plugins), plugins);
    });

    test('ignores unknown plugin ids without throwing', () {
      final plugins = [
        _TestPlugin('a', before: ['unknown1'], after: ['unknown2']),
        _TestPlugin('b'),
      ];
      expect(() => sortPlugins(plugins), returnsNormally);
    });

    test('preserves custom plugin properties', () {
      final plugins = [
        _TestPlugin('b', metadata: 1),
        _TestPlugin('a', metadata: 2, before: ['b']),
      ];
      final result = sortPlugins(plugins);
      expect(result[0].metadata, 2);
      expect(result[1].metadata, 1);
    });

    test('supports a plugin used multiple times', () {
      final plugin1 = _TestPlugin('plugin1');
      final plugins = [
        plugin1,
        _TestPlugin('plugin2', before: ['plugin1']),
        plugin1,
      ];
      expect(sortPlugins(plugins), [plugins[1], plugins[0], plugins[2]]);
    });

    test(
      'keeps registration order among plugins with no relative constraints',
      () {
        final declaredOutOfOrder = [
          _TestPlugin('c', after: ['b', 'a']),
          _TestPlugin('a'),
          _TestPlugin('b'),
        ];
        expect(sortPlugins(declaredOutOfOrder), [
          declaredOutOfOrder[1],
          declaredOutOfOrder[2],
          declaredOutOfOrder[0],
        ]);

        final beforeDeclaredOutOfOrder = [
          _TestPlugin('a'),
          _TestPlugin('b'),
          _TestPlugin('c', before: ['b', 'a']),
        ];
        expect(sortPlugins(beforeDeclaredOutOfOrder), [
          beforeDeclaredOutOfOrder[2],
          beforeDeclaredOutOfOrder[0],
          beforeDeclaredOutOfOrder[1],
        ]);

        final unrelatedAfterMovedPlugin = [
          _TestPlugin('b'),
          _TestPlugin('c'),
          _TestPlugin('a', before: ['b']),
          _TestPlugin('d'),
        ];
        expect(sortPlugins(unrelatedAfterMovedPlugin), [
          unrelatedAfterMovedPlugin[1],
          unrelatedAfterMovedPlugin[2],
          unrelatedAfterMovedPlugin[0],
          unrelatedAfterMovedPlugin[3],
        ]);
      },
    );

    test('does not depend on where an unrelated plugin sits', () {
      final tracing = _TestPlugin('tracing');
      final optOut = _TestPlugin('opt-out', after: ['tracing']);
      final plain = _TestPlugin('plain');

      expect(
        sortPlugins([plain, optOut, tracing]).map((p) => p.name).toList(),
        ['plain', 'tracing', 'opt-out'],
      );
      expect(
        sortPlugins([optOut, plain, tracing]).map((p) => p.name).toList(),
        ['plain', 'tracing', 'opt-out'],
      );
    });

    test('detects circular dependencies', () {
      final directCircle = [
        _TestPlugin('a', before: ['b']),
        _TestPlugin('b', before: ['a']),
      ];
      expect(
        () => sortPlugins(directCircle),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            matches(RegExp('circular dependency', caseSensitive: false)),
          ),
        ),
      );

      final indirectCircle = [
        _TestPlugin('a', before: ['b']),
        _TestPlugin('b', before: ['c']),
        _TestPlugin('c', before: ['a']),
      ];
      expect(
        () => sortPlugins(indirectCircle),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            matches(RegExp('circular dependency', caseSensitive: false)),
          ),
        ),
      );

      final selfReference = [
        _TestPlugin('a', before: ['a']),
      ];
      expect(
        () => sortPlugins(selfReference),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            matches(RegExp('circular dependency', caseSensitive: false)),
          ),
        ),
      );
    });

    test('detects subtle circular dependencies', () {
      final plugins = [
        _TestPlugin('a', before: ['b'], after: ['c']),
        _TestPlugin('b', before: ['c']),
        _TestPlugin('c', after: ['b']),
      ];
      expect(
        () => sortPlugins(plugins),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            matches(RegExp('circular dependency', caseSensitive: false)),
          ),
        ),
      );
    });

    test('names a plugin in the cycle, not one merely waiting on it', () {
      final plugins = [
        _TestPlugin('bystander', after: ['a']),
        _TestPlugin('a', before: ['b']),
        _TestPlugin('b', before: ['a']),
      ];

      expect(
        () => sortPlugins(plugins),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(matches(RegExp('"a"|"b"')), isNot(contains('bystander'))),
          ),
        ),
      );
    });
  });
}
