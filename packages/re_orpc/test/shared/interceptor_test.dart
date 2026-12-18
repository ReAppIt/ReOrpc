import 'dart:async';

import 'package:re_orpc/src/shared/interceptor.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:test/test.dart';

final class _CustomAsyncIterator implements AsyncIteratorObject<String, void> {
  _CustomAsyncIterator(this._error);

  final Object _error;

  @override
  Future<IteratorResult<String, void>> next() => Future.error(_error);

  @override
  Future<void> cancel() async {}
}

void main() {
  group('intercept', () {
    test(
      'keeps interceptor result and defers main until next is called',
      () async {
        final calls = <String>[];
        late Future<String> Function([Map<String, String>?]) savedNext;

        Future<String> interceptor1(
          Map<String, String> options,
          Future<String> Function([Map<String, String>?]) next,
        ) {
          calls.add('i1:${options['foo']}');
          return next();
        }

        Future<String> interceptor2(
          Map<String, String> options,
          Future<String> Function([Map<String, String>?]) next,
        ) async {
          calls.add('i2:${options['foo']}');
          savedNext = next;
          return '__interceptor2__';
        }

        var mainCalls = 0;
        Map<String, String>? mainOptions;
        Future<String> mainHandler(Map<String, String> options) async {
          mainCalls++;
          mainOptions = options;
          return '__main__';
        }

        final result = await intercept(
          [interceptor1, interceptor2],
          {'foo': 'bar'},
          mainHandler,
        );

        expect(result, '__interceptor2__');
        expect(calls, ['i1:bar', 'i2:bar']);
        expect(mainCalls, 0);

        expect(await savedNext(), '__main__');
        expect(mainCalls, 1);
        expect(mainOptions, {'foo': 'bar'});
      },
    );

    test('allows an interceptor to replace forwarded options', () async {
      final seen = <Map<String, String>>[];

      Future<String> interceptor1(
        Map<String, String> options,
        Future<String> Function([Map<String, String>?]) next,
      ) {
        seen.add(options);
        return next({'bar': 'foo'});
      }

      Future<String> interceptor2(
        Map<String, String> options,
        Future<String> Function([Map<String, String>?]) next,
      ) {
        seen.add(options);
        return next();
      }

      Future<String> mainHandler(Map<String, String> options) async {
        seen.add(options);
        return '__main__';
      }

      final result = await intercept(
        [interceptor1, interceptor2],
        {'foo': 'bar'},
        mainHandler,
      );

      expect(result, '__main__');
      expect(seen, [
        {'foo': 'bar'},
        {'bar': 'foo'},
        {'bar': 'foo'},
      ]);
    });

    test('keeps a user-provided next key in options untouched', () async {
      final seen = <Map<String, String>>[];

      Future<String> interceptor1(
        Map<String, String> options,
        Future<String> Function([Map<String, String>?]) next,
      ) {
        seen.add(options);
        return next();
      }

      Future<String> interceptor2(
        Map<String, String> options,
        Future<String> Function([Map<String, String>?]) next,
      ) {
        seen.add(options);
        return next({'bar': 'foo', 'next': 'hello2'});
      }

      Future<String> mainHandler(Map<String, String> options) async {
        seen.add(options);
        return '__main__';
      }

      final result = await intercept(
        [interceptor1, interceptor2],
        {'foo': 'bar', 'next': 'hello'},
        mainHandler,
      );

      expect(result, '__main__');
      expect(seen, [
        {'foo': 'bar', 'next': 'hello'},
        {'foo': 'bar', 'next': 'hello'},
        {'bar': 'foo', 'next': 'hello2'},
      ]);
    });

    test('allows calling next multiple times', () async {
      var i1Calls = 0;
      var i2Calls = 0;
      var mainCalls = 0;

      Future<Object?> multi(
        Map<String, String> options,
        Future<Object?> Function([Map<String, String>?]) next,
      ) async => [await next(), await next(), await next()];

      Future<Object?> interceptor1(
        Map<String, String> options,
        Future<Object?> Function([Map<String, String>?]) next,
      ) {
        i1Calls++;
        return next();
      }

      Future<Object?> interceptor2(
        Map<String, String> options,
        Future<Object?> Function([Map<String, String>?]) next,
      ) async {
        i2Calls++;
        if (i2Calls == 1) {
          return '__interceptor2__';
        }
        return next();
      }

      Future<Object?> mainHandler(Map<String, String> options) async {
        mainCalls++;
        return '__main__';
      }

      final result = await intercept<Map<String, String>, Object?>(
        [multi, interceptor1, interceptor2],
        {'foo': 'bar'},
        mainHandler,
      );

      expect(result, ['__interceptor2__', '__main__', '__main__']);
      expect(i1Calls, 3);
      expect(i2Calls, 3);
      expect(mainCalls, 2);
    });

    test(
      'allows overriding options independently for each next call',
      () async {
        final i1Seen = <({String foo, int requestId})>[];
        final i2Seen = <({String foo, int requestId})>[];
        final mainSeen = <({String foo, int requestId})>[];

        Future<Object?> multi(
          ({String foo, int requestId}) options,
          Future<Object?> Function([({String foo, int requestId})?]) next,
        ) async => [
          await next((foo: 'first', requestId: 1)),
          await next((foo: 'second', requestId: 2)),
          await next((foo: 'third', requestId: 3)),
        ];

        Future<Object?> interceptor1(
          ({String foo, int requestId}) options,
          Future<Object?> Function([({String foo, int requestId})?]) next,
        ) {
          i1Seen.add(options);
          return next();
        }

        Future<Object?> interceptor2(
          ({String foo, int requestId}) options,
          Future<Object?> Function([({String foo, int requestId})?]) next,
        ) {
          i2Seen.add(options);
          return next();
        }

        Future<Object?> mainHandler(
          ({String foo, int requestId}) options,
        ) async {
          mainSeen.add(options);
          return '${options.foo}:${options.requestId}';
        }

        final result = await intercept<({String foo, int requestId}), Object?>(
          [multi, interceptor1, interceptor2],
          (foo: 'initial', requestId: 0),
          mainHandler,
        );

        final expectedOptions = [
          (foo: 'first', requestId: 1),
          (foo: 'second', requestId: 2),
          (foo: 'third', requestId: 3),
        ];

        expect(result, ['first:1', 'second:2', 'third:3']);
        expect(i1Seen, expectedOptions);
        expect(i2Seen, expectedOptions);
        expect(mainSeen, expectedOptions);
      },
    );

    test('calls main directly when interceptors list is empty', () async {
      var mainCalls = 0;
      Map<String, String>? seen;

      final result = await intercept<Map<String, String>, String>(
        const [],
        {'foo': 'bar'},
        (options) async {
          mainCalls++;
          seen = options;
          return '__main__';
        },
      );

      expect(result, '__main__');
      expect(mainCalls, 1);
      expect(seen, {'foo': 'bar'});
    });
  });

  group('lifecycle interceptors', () {
    test(
      'runs start, success, and finish hooks for successful calls',
      () async {
        final events = <String>[];
        OnFinishState<String>? finishState;

        final result = await intercept<Map<String, String>, String>(
          [
            onStart((options) => events.add('start:${options['foo']}')),
            onSuccess(
              (res, options) => events.add('success:$res:${options['foo']}'),
            ),
            onError((err, options) => events.add('error:$err')),
            onFinish((state, options) {
              finishState = state;
              events.add('finish:${state.isSuccess}:${options['foo']}');
            }),
          ],
          {'foo': 'bar'},
          (_) async => '__main__',
        );

        expect(result, '__main__');
        expect(events, [
          'start:bar',
          'finish:true:bar',
          'success:__main__:bar',
        ]);
        expect(finishState, (error: null, data: '__main__', isSuccess: true));
      },
    );

    test('runs start, error, and finish hooks for failed calls', () async {
      final error = StateError('__error__');
      final events = <String>[];
      OnFinishState<String>? finishState;

      await expectLater(
        intercept<Map<String, String>, String>(
          [
            onStart((options) => events.add('start:${options['foo']}')),
            onSuccess((res, options) => events.add('success:$res')),
            onError(
              (err, options) => events.add('error:$err:${options['foo']}'),
            ),
            onFinish((state, options) {
              finishState = state;
              events.add('finish:${state.isSuccess}:${options['foo']}');
            }),
          ],
          {'foo': 'bar'},
          (_) => Future<String>.error(error),
        ),
        throwsA(same(error)),
      );

      expect(events, ['start:bar', 'finish:false:bar', 'error:$error:bar']);
      expect(finishState, (error: error, data: null, isSuccess: false));
    });
  });

  group('onFinish', () {
    test('gives each call its own state when calls overlap', () async {
      final recorded = <OnFinishState<String>>[];
      final interceptor = onFinish<String, String>(
        (state, _) => recorded.add(state),
      );
      final error = StateError('__error__');
      final firstCompleter = Completer<String>();

      final first = interceptor('first', ([_]) => firstCompleter.future);

      await expectLater(
        interceptor('second', ([_]) => Future<String>.error(error)),
        throwsA(same(error)),
      );

      firstCompleter.complete('__first__');
      expect(await first, '__first__');

      expect(recorded, [
        (error: error, data: null, isSuccess: false),
        (error: null, data: '__first__', isSuccess: true),
      ]);
    });
  });

  group('onAsyncIteratorObjectError', () {
    test('does not invoke callback for non-iterator output', () async {
      var called = false;

      final result = await intercept<Map<String, String>, Object?>(
        [onAsyncIteratorObjectError((_, _) => called = true)],
        {'foo': 'bar'},
        (_) async => '__OUTPUT__',
      );

      expect(result, '__OUTPUT__');
      expect(called, isFalse);
    });

    test(
      'invokes callback when returned async iterator errors while consumed',
      () async {
        final error = StateError('__ITERATOR_ERROR__');
        var step = 0;
        final iterator = AsyncIteratorClass<String, String>(() async {
          if (step++ == 0) {
            return const IteratorYield('event');
          }
          throw error;
        }, (_) {});

        final seen = <(Object, Map<String, String>)>[];

        final wrapped = await intercept(
          [
            onAsyncIteratorObjectError<
              Map<String, String>,
              AsyncIteratorClass<String, String>
            >((err, options) => seen.add((err, options))),
          ],
          {'foo': 'bar'},
          (_) async => iterator,
        );

        expect(
          await wrapped.next(),
          const IteratorYield<String, String>('event'),
        );
        await expectLater(wrapped.next(), throwsA(same(error)));

        expect(seen, hasLength(1));
        expect(seen.first.$1, same(error));
        expect(seen.first.$2, {'foo': 'bar'});
      },
    );

    test(
      'does not invoke callback when async iterator completes successfully',
      () async {
        var step = 0;
        final iterator = AsyncIteratorClass<String, String>(() async {
          if (step++ == 0) {
            return const IteratorYield('event');
          }
          return const IteratorDone('done');
        }, (_) {});

        var called = false;

        final wrapped =
            await intercept<Map<String, String>, Object?>(
                  [onAsyncIteratorObjectError((_, _) => called = true)],
                  {'foo': 'bar'},
                  (_) async => iterator,
                )
                as AsyncIteratorObject<Object?, Object?>;

        expect(
          await wrapped.next(),
          const IteratorYield<String, String>('event'),
        );
        expect(
          await wrapped.next(),
          const IteratorDone<String, String>('done'),
        );
        expect(called, isFalse);
      },
    );

    test('wraps custom AsyncIteratorObject implementations as well', () async {
      final error = StateError('custom error');
      final seen = <Object>[];

      final wrapped =
          await intercept<Map<String, String>, Object?>(
                [onAsyncIteratorObjectError((err, _) => seen.add(err))],
                {'foo': 'bar'},
                (_) async => _CustomAsyncIterator(error),
              )
              as AsyncIteratorObject<Object?, Object?>;

      await expectLater(wrapped.next(), throwsA(same(error)));
      expect(seen, [same(error)]);
    });
  });
}
