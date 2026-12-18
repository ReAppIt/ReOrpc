import 'package:re_orpc/src/client/async_iterator_object.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:test/test.dart';

AsyncIteratorClass<Y, R> _iteratorFrom<Y, R>(
  List<IteratorResult<Y, R>> steps, {
  Object? error,
}) {
  var index = 0;
  return AsyncIteratorClass<Y, R>(() async {
    if (index < steps.length) {
      return steps[index++];
    }
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return IteratorDone<Y, R>();
  }, (_) {});
}

void main() {
  group('wrapAsyncIteratorPreservingEventMeta', () {
    test(
      'preserves metadata when mapping yielded and returned values',
      () async {
        final event = withEventMeta(<String, Object?>{
          'order': 2,
        }, const EventMeta(id: 'id-2'));
        final returned = withEventMeta(<String, Object?>{
          'order': 3,
        }, const EventMeta(retry: 4000));

        final iterator = _iteratorFrom<Object?, Object?>([
          const IteratorYield(1),
          IteratorYield(event),
          IteratorDone(returned),
        ]);

        final seen = <IteratorResult<Object?, Object?>>[];
        final mapped =
            wrapAsyncIteratorPreservingEventMeta<
              Object?,
              Object?,
              Map<String, Object?>,
              Map<String, Object?>
            >(
              iterator,
              mapResult: (result) async {
                seen.add(result);
                return switch (result) {
                  IteratorYield(:final value) => IteratorYield({
                    'mapped': value,
                  }),
                  IteratorDone(:final value) => IteratorDone({'mapped': value}),
                };
              },
            );

        final first = await mapped.next();
        expect(
          first,
          isA<IteratorYield<Map<String, Object?>, Map<String, Object?>>>(),
        );
        final firstValue =
            (first as IteratorYield<Map<String, Object?>, Map<String, Object?>>)
                .value;
        expect(firstValue, {'mapped': 1});
        expect(getEventMeta(firstValue), isNull);

        final second = await mapped.next();
        final secondValue =
            (second
                    as IteratorYield<
                      Map<String, Object?>,
                      Map<String, Object?>
                    >)
                .value;
        expect(secondValue, {
          'mapped': {'order': 2},
        });
        expect(getEventMeta(secondValue), const EventMeta(id: 'id-2'));

        final third = await mapped.next();
        final thirdValue =
            (third as IteratorDone<Map<String, Object?>, Map<String, Object?>>)
                .value;
        expect(thirdValue, {
          'mapped': {'order': 3},
        });
        expect(getEventMeta(thirdValue), const EventMeta(retry: 4000));

        expect(seen, [
          const IteratorYield<Object?, Object?>(1),
          IteratorYield<Object?, Object?>(event),
          IteratorDone<Object?, Object?>(returned),
        ]);
      },
    );

    test(
      'returns original results unchanged when mapper keeps same value',
      () async {
        final event = withEventMeta(<String, Object?>{
          'order': 1,
        }, const EventMeta(id: 'id-1'));
        final returned = withEventMeta(<String, Object?>{
          'order': 2,
        }, const EventMeta(retry: 2000));

        final iterator = _iteratorFrom<Object?, Object?>([
          IteratorYield(event),
          IteratorDone(returned),
        ]);

        final mapped =
            wrapAsyncIteratorPreservingEventMeta<
              Object?,
              Object?,
              Object?,
              Object?
            >(iterator, mapResult: (result) async => result);

        final first = await mapped.next() as IteratorYield<Object?, Object?>;
        expect(first.value, same(event));
        expect(getEventMeta(first.value), const EventMeta(id: 'id-1'));

        final second = await mapped.next() as IteratorDone<Object?, Object?>;
        expect(second.value, same(returned));
        expect(getEventMeta(second.value), const EventMeta(retry: 2000));
      },
    );

    test('preserves metadata when mapping errors', () async {
      final error = withEventMeta(
        StateError('TEST'),
        const EventMeta(id: 'error-1'),
      );
      final onErrorSeen = <Object>[];
      final mapErrorSeen = <Object>[];

      final iterator = _iteratorFrom<Object?, Object?>(const [], error: error);

      final mapped =
          wrapAsyncIteratorPreservingEventMeta<
            Object?,
            Object?,
            Object?,
            Object?
          >(
            iterator,
            onError: onErrorSeen.add,
            mapError: (cause) async {
              mapErrorSeen.add(cause);
              return FormatException('mapped: $cause');
            },
          );

      Object? caught;
      try {
        await mapped.next();
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isA<FormatException>());
      expect(getEventMeta(caught), const EventMeta(id: 'error-1'));
      expect(onErrorSeen, [same(error)]);
      expect(mapErrorSeen, [same(error)]);
    });

    test(
      'does not reattach metadata when mapped errors stay identical or become non-targets',
      () async {
        final error = withEventMeta(
          StateError('TEST'),
          const EventMeta(id: 'error-1'),
        );

        final sameError =
            wrapAsyncIteratorPreservingEventMeta<
              Object?,
              Object?,
              Object?,
              Object?
            >(
              _iteratorFrom<Object?, Object?>(const [], error: error),
              mapError: (cause) async => cause,
            );

        await expectLater(sameError.next(), throwsA(same(error)));

        final primitiveError =
            wrapAsyncIteratorPreservingEventMeta<
              Object?,
              Object?,
              Object?,
              Object?
            >(
              _iteratorFrom<Object?, Object?>(const [], error: error),
              mapError: (_) async => 'mapped error',
            );

        Object? caught;
        try {
          await primitiveError.next();
        } on Object catch (e) {
          caught = e;
        }
        expect(caught, 'mapped error');
        expect(getEventMeta(caught), isNull);

        final primitiveValue =
            wrapAsyncIteratorPreservingEventMeta<
              Object?,
              Object?,
              String,
              String
            >(
              _iteratorFrom<Object?, Object?>([
                IteratorYield(
                  withEventMeta(<String, Object?>{
                    'n': 1,
                  }, const EventMeta(id: 'id-1')),
                ),
              ]),
              mapResult: (_) => const IteratorYield('plain-string'),
            );
        expect(
          await primitiveValue.next(),
          const IteratorYield<String, String>('plain-string'),
        );
      },
    );
  });
}
