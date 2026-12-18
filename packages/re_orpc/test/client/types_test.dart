import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/types.dart';
import 'package:test/test.dart';

class _Base {
  const _Base(this.label);
  final String label;
}

final class _Sub extends _Base {
  const _Sub(super.label);
}

void main() {
  group('ClientContext', () {
    test('returns null when empty or type is absent', () {
      const empty = ClientContext();
      expect(empty.values, isEmpty);
      expect(empty.get<String>(), isNull);

      const withInt = ClientContext([42]);
      expect(withInt.get<String>(), isNull);
      expect(withInt.get<int>(), 42);
    });

    test('returns the last value of matching type', () {
      const ctx = ClientContext([_Base('first'), _Sub('second')]);
      expect(ctx.get<_Base>()?.label, 'second');
      expect(ctx.get<_Sub>()?.label, 'second');

      const overridden = ClientContext([
        _Base('first'),
        _Sub('second'),
        _Base('third'),
      ]);
      expect(overridden.get<_Base>()?.label, 'third');
      expect(overridden.get<_Sub>()?.label, 'second');
    });

    test('withValue appends without mutating the original', () {
      const base = ClientContext(['a']);
      final next = base.withValue('b');

      expect(base.get<String>(), 'a');
      expect(next.get<String>(), 'b');
      expect(next.values, ['a', 'b']);
    });

    test('supports value equality and unmodifiable values', () {
      const a = ClientContext([1, 'x']);
      const b = ClientContext([1, 'x']);
      const c = ClientContext([1, 'y']);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(() => a.values.add('z'), throwsUnsupportedError);
    });
  });

  group('ClientOptions', () {
    test('defaults and copyWith', () {
      const defaults = ClientOptions();
      expect(defaults.signal, isNull);
      expect(defaults.lastEventId, isNull);
      expect(defaults.context, const ClientContext());

      final token = CancelToken();
      final updated = defaults.copyWith(
        signal: token,
        lastEventId: 'evt-1',
        context: const ClientContext(['tag']),
      );

      expect(updated.signal, same(token));
      expect(updated.lastEventId, 'evt-1');
      expect(updated.context.get<String>(), 'tag');
      expect(
        updated.copyWith(lastEventId: 'evt-2'),
        ClientOptions(
          signal: token,
          lastEventId: 'evt-2',
          context: const ClientContext(['tag']),
        ),
      );
    });
  });
}
