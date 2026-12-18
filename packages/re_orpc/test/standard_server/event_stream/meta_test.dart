import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:test/test.dart';

final class _SampleBox {
  _SampleBox(this._value);

  final int _value;

  int getValue() => _value;
}

void main() {
  test('withEventMeta and getEventMeta attach and validate metadata', () {
    final data = <String, Object?>{'value': 123};
    final untagged = <String, Object?>{'value': 123};
    final applied = withEventMeta(
      data,
      const EventMeta(id: '123', retry: 10000, comments: ['hello', 'world']),
    );

    expect(applied, same(data));
    expect(
      getEventMeta(applied),
      const EventMeta(id: '123', retry: 10000, comments: ['hello', 'world']),
    );
    expect(getEventMeta(untagged), isNull);
    expect(getEventMeta(1), isNull);
    expect(getEventMeta(1.5), isNull);
    expect(getEventMeta('str'), isNull);
    expect(getEventMeta(true), isNull);
    expect(getEventMeta((1, 2)), isNull);
    expect(getEventMeta(null), isNull);

    expect(
      () => withEventMeta(data, const EventMeta(id: '123\n')),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's id must not contain a carriage return, newline or NULL character",
        ),
      ),
    );
    expect(
      () => withEventMeta(data, const EventMeta(id: '123\r')),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's id must not contain a carriage return, newline or NULL character",
        ),
      ),
    );
    expect(
      () => withEventMeta(data, const EventMeta(id: '123\x00')),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's id must not contain a carriage return, newline or NULL character",
        ),
      ),
    );
    expect(
      () => withEventMeta(data, const EventMeta(retry: -1)),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's retry must be a integer and >= 0",
        ),
      ),
    );
    expect(
      () => withEventMeta(data, const EventMeta(comments: ['hi\n'])),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's comment must not contain a carriage return or newline character",
        ),
      ),
    );
    expect(
      () => withEventMeta(data, const EventMeta(comments: ['hi\r'])),
      throwsA(
        isA<EventStreamEncoderError>().having(
          (e) => e.message,
          'message',
          "Event's comment must not contain a carriage return or newline character",
        ),
      ),
    );
  });

  test(
    'withEventMeta only attaches metadata when at least one field is set',
    () {
      final emptyMetaTarget = <String, Object?>{'value': 123};
      expect(
        withEventMeta(emptyMetaTarget, const EventMeta()),
        same(emptyMetaTarget),
      );
      expect(getEventMeta(emptyMetaTarget), isNull);

      final emptyId = <String, Object?>{'value': 1};
      withEventMeta(emptyId, const EventMeta(id: ''));
      expect(getEventMeta(emptyId), const EventMeta(id: ''));

      final zeroRetry = <String, Object?>{'value': 2};
      withEventMeta(zeroRetry, const EventMeta(retry: 0));
      expect(getEventMeta(zeroRetry), const EventMeta(retry: 0));

      final emptyComments = <String, Object?>{'value': 3};
      withEventMeta(emptyComments, const EventMeta(comments: []));
      expect(getEventMeta(emptyComments), const EventMeta(comments: []));

      final emptyComment = <String, Object?>{'value': 4};
      withEventMeta(emptyComment, const EventMeta(comments: ['']));
      expect(getEventMeta(emptyComment), const EventMeta(comments: ['']));
    },
  );

  test(
    'withEventMeta rejects primitives and records when meta is non-empty',
    () {
      expect(
        () => withEventMeta('hello', const EventMeta(id: '1')),
        throwsArgumentError,
      );
      expect(
        () => withEventMeta(42, const EventMeta(id: '1')),
        throwsArgumentError,
      );
      expect(
        () => withEventMeta(true, const EventMeta(id: '1')),
        throwsArgumentError,
      );
      expect(
        () => withEventMeta((1, 2), const EventMeta(id: '1')),
        throwsArgumentError,
      );
      // Empty metadata is a no-op and returns the value unchanged.
      expect(withEventMeta('hello', const EventMeta()), 'hello');
    },
  );

  test('withEventMeta preserves object identity and class methods', () {
    final box = withEventMeta(_SampleBox(123), const EventMeta(id: '123'));
    expect(box, isA<_SampleBox>());
    expect(box.getValue(), 123);
    expect(getEventMeta(box), const EventMeta(id: '123'));

    final map = withEventMeta({'key': 'value'}, const EventMeta(id: '123'));
    expect(map['key'], 'value');
    expect(map.length, 1);
    expect(getEventMeta(map), const EventMeta(id: '123'));
  });

  group('unwrapEvent', () {
    test('returns null meta for primitives and null', () {
      expect(unwrapEvent(1), (1, null));
      expect(unwrapEvent('1'), ('1', null));
      expect(unwrapEvent(true), (true, null));
      expect(unwrapEvent<Object?>(null), (null, null));
    });

    test('returns object and null meta when untagged', () {
      final data = <String, Object?>{'value': 123};
      final (resolvedData, resolvedMeta) = unwrapEvent(data);
      expect(resolvedData, same(data));
      expect(resolvedMeta, isNull);
    });

    test('returns object and attached meta when tagged', () {
      final data = <String, Object?>{'value': 123};
      const meta = EventMeta(id: '123');
      final applied = withEventMeta(data, meta);
      final (resolvedData, resolvedMeta) = unwrapEvent(applied);
      expect(resolvedData, same(data));
      expect(resolvedMeta, meta);
    });
  });
}
