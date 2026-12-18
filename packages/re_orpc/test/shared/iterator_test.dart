import 'dart:async';

import 'package:re_orpc/src/shared/iterator.dart';
import 'package:test/test.dart';

final class _FakeIterator<Y, R> implements AsyncIteratorObject<Y, R> {
  _FakeIterator({required this.onNext, this.onCancel});

  final Future<IteratorResult<Y, R>> Function() onNext;
  final Future<void> Function()? onCancel;

  @override
  Future<IteratorResult<Y, R>> next() => onNext();

  @override
  Future<void> cancel() async => onCancel?.call();
}

void main() {
  group('AsyncIteratorClass', () {
    test('calls provided next function and returns its result', () async {
      var nextCalls = 0;
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(() async {
        nextCalls++;
        return const IteratorDone(42);
      }, cleanups.add);

      final result = await iterator.next();

      expect(nextCalls, 1);
      expect(result, const IteratorDone<int, int>(42));
      expect(cleanups, [const AsyncCleanupSuccess()]);
      expect(await iterator.next(), const IteratorDone<int, int>());
      expect(cleanups, hasLength(1));
    });

    test('serializes concurrent next calls in order', () async {
      var time = 0;
      var nextCalls = 0;
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(() async {
        nextCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        final value = time++;
        return value == 2 ? IteratorDone(value) : IteratorYield(value);
      }, cleanups.add);

      final results = await Future.wait([
        iterator.next(),
        iterator.next(),
        iterator.next(),
        iterator.next(),
      ]);

      expect(results, const [
        IteratorYield<int, int>(0),
        IteratorYield<int, int>(1),
        IteratorDone<int, int>(2),
        IteratorDone<int, int>(),
      ]);
      expect(nextCalls, 3);
      expect(cleanups, [const AsyncCleanupSuccess()]);
    });

    test('propagates errors and runs cleanup once with error state', () async {
      final error = StateError('Failed');
      var nextCalls = 0;
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(() async {
        nextCalls++;
        throw error;
      }, cleanups.add);

      final first = expectLater(iterator.next(), throwsA(same(error)));
      final rest = await Future.wait([
        iterator.next(),
        iterator.next(),
        iterator.next(),
      ]);
      await first;

      expect(nextCalls, 1);
      expect(rest, const [
        IteratorDone<int, int>(),
        IteratorDone<int, int>(),
        IteratorDone<int, int>(),
      ]);
      expect(cleanups, [AsyncCleanupError(error)]);
    });

    test('runs cleanup once with success when done', () async {
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(
        () async => const IteratorDone(),
        cleanups.add,
      );

      await iterator.next();
      await iterator.next();
      await iterator.next();

      expect(cleanups, [const AsyncCleanupSuccess()]);
    });

    test(
      'cancel calls cleanup once with cancelled and never calls next',
      () async {
        var nextCalls = 0;
        final cleanups = <AsyncCleanupState>[];
        final iterator = AsyncIteratorClass<int, int>(() async {
          nextCalls++;
          return const IteratorYield(1);
        }, cleanups.add);

        await Future.wait([
          iterator.cancel(),
          iterator.cancel(),
          iterator.cancel(),
        ]);

        expect(nextCalls, 0);
        expect(cleanups, [const AsyncCleanupCancelled()]);
        expect(await iterator.next(), const IteratorDone<int, int>());
        expect(cleanups, hasLength(1));
      },
    );

    test('ends a waiting next when its call resolves after cancel', () async {
      final started = Completer<void>();
      final deferred = Completer<IteratorResult<int, int>>();
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(() {
        started.complete();
        return deferred.future;
      }, cleanups.add);

      final pending = iterator.next();
      await started.future;

      await iterator.cancel();
      deferred.complete(const IteratorYield(42));

      expect(await pending, const IteratorDone<int, int>());
      expect(cleanups, [const AsyncCleanupCancelled()]);
    });

    test('ends a waiting next when its call rejects after cancel', () async {
      final started = Completer<void>();
      final deferred = Completer<IteratorResult<int, int>>();
      final cleanups = <AsyncCleanupState>[];
      final iterator = AsyncIteratorClass<int, int>(() {
        started.complete();
        return deferred.future;
      }, cleanups.add);

      final pending = iterator.next();
      await started.future;

      await iterator.cancel();
      deferred.completeError(StateError('Late'));

      expect(await pending, const IteratorDone<int, int>());
      expect(cleanups, [const AsyncCleanupCancelled()]);
    });
  });

  group('wrapAsyncIterator', () {
    test(
      'runs next inside runWith, maps results, and finishes once after completion',
      () async {
        const zoneKey = #iteratorContext;
        final calls = <String>[];
        final stores = <String>[];
        var step = 0;
        var finishCount = 0;
        var cancelCount = 0;

        final iterator = _FakeIterator<int, int>(
          onNext: () async {
            calls.add('next:$step');
            stores.add(Zone.current[zoneKey] as String? ?? 'missing');
            if (step == 0) {
              step++;
              return const IteratorYield(1);
            }
            step++;
            return const IteratorDone(2);
          },
          onCancel: () async {
            cancelCount++;
            calls.add('cancel');
          },
        );

        final wrapped = wrapAsyncIterator<int, int, String, String>(
          iterator,
          runWith: <T>(run) =>
              runZoned(run, zoneValues: {zoneKey: 'iterator-context'}),
          mapResult: (result) => switch (result) {
            IteratorYield(:final value) => () {
              calls.add('map:yield');
              return IteratorYield<String, String>('mapped:$value');
            }(),
            IteratorDone(:final value) => () {
              calls.add('map:done');
              return IteratorDone<String, String>('mapped:$value');
            }(),
          },
          onFinish: () {
            finishCount++;
            calls.add('finish');
          },
        );

        expect(
          await wrapped.next(),
          const IteratorYield<String, String>('mapped:1'),
        );
        expect(
          await wrapped.next(),
          const IteratorDone<String, String>('mapped:2'),
        );
        expect(await wrapped.next(), const IteratorDone<String, String>());

        expect(calls, ['next:0', 'map:yield', 'next:1', 'map:done', 'finish']);
        expect(stores, ['iterator-context', 'iterator-context']);
        expect(cancelCount, 0);
        expect(finishCount, 1);
      },
    );

    test(
      'maps next errors and finishes without cancelling a failed iterator',
      () async {
        var cancelCount = 0;
        var finishCount = 0;
        final seen = <String>[];

        final iterator = _FakeIterator<int, void>(
          onNext: () async => throw StateError('next failed'),
          onCancel: () async => cancelCount++,
        );

        final wrapped = wrapAsyncIterator<int, void, int, void>(
          iterator,
          onError: (error) => seen.add((error as StateError).message),
          mapError: (error) =>
              FormatException('mapped:${(error as StateError).message}'),
          onFinish: () => finishCount++,
        );

        await expectLater(
          wrapped.next(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'mapped:next failed',
            ),
          ),
        );
        expect(seen, ['next failed']);
        expect(cancelCount, 0);
        expect(finishCount, 1);
      },
    );

    test('cancels unfinished iterators when cancelled early', () async {
      final calls = <String>[];

      final iterator = _FakeIterator<int, String>(
        onNext: () async {
          calls.add('next');
          return const IteratorYield(1);
        },
        onCancel: () async => calls.add('cancel'),
      );

      final wrapped = wrapAsyncIterator<int, String, int, String>(iterator);

      expect(await wrapped.next(), const IteratorYield<int, String>(1));
      await wrapped.cancel();
      expect(calls, ['next', 'cancel']);
    });

    test(
      'propagates cleanup errors after reporting them and still finishes',
      () async {
        const zoneKey = #cleanupContext;
        final calls = <String>[];
        var finishCount = 0;
        String? cleanupStore;

        final iterator = _FakeIterator<int, void>(
          onNext: () async {
            calls.add('next');
            return const IteratorYield(1);
          },
          onCancel: () async {
            cleanupStore = Zone.current[zoneKey] as String?;
            calls.add('cancel');
            throw StateError('cleanup failed');
          },
        );

        final wrapped = wrapAsyncIterator<int, void, int, void>(
          iterator,
          runWith: <T>(run) =>
              runZoned(run, zoneValues: {zoneKey: 'cleanup-context'}),
          onError: (error) =>
              calls.add('error:${(error as StateError).message}'),
          onFinish: () {
            finishCount++;
            calls.add('finish');
          },
        );

        expect(await wrapped.next(), const IteratorYield<int, void>(1));
        await expectLater(
          wrapped.cancel(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'cleanup failed',
            ),
          ),
        );

        expect(calls, ['next', 'cancel', 'error:cleanup failed', 'finish']);
        expect(cleanupStore, 'cleanup-context');
        expect(finishCount, 1);
      },
    );

    test(
      'rethrows mapping errors and closes the source iterator when mapping fails',
      () async {
        final calls = <String>[];
        var finishCount = 0;

        final iterator = _FakeIterator<int, void>(
          onNext: () async {
            calls.add('next');
            return const IteratorYield(1);
          },
          onCancel: () async => calls.add('cancel'),
        );

        final wrapped = wrapAsyncIterator<int, void, int, void>(
          iterator,
          mapResult: (_) {
            calls.add('map');
            throw StateError('map failed');
          },
          onFinish: () {
            finishCount++;
            calls.add('finish');
          },
        );

        await expectLater(
          wrapped.next(),
          throwsA(
            isA<StateError>().having((e) => e.message, 'message', 'map failed'),
          ),
        );
        expect(calls, ['next', 'map', 'cancel', 'finish']);
        expect(finishCount, 1);
      },
    );

    test('can be cancelled while an iteration is pending', () async {
      final cleanups = <AsyncCleanupState>[];
      final started = Completer<void>();
      final pull = Completer<void>();
      final iterator = AsyncIteratorClass<String, String>(() async {
        started.complete();
        await pull.future;
        return const IteratorDone('done');
      }, cleanups.add);

      final wrapped = wrapAsyncIterator<String, String, String, String>(
        iterator,
      );

      final nextFuture = wrapped.next();
      await started.future;
      await wrapped.cancel();

      expect(cleanups, [const AsyncCleanupCancelled()]);

      pull.complete();
      expect(await nextFuture, const IteratorDone<String, String>());
    });
  });
}
