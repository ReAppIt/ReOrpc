import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/orpc_stream.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:test/test.dart';

final class _Box {
  _Box(this.value);
  final int value;
}

void main() {
  group('ORPCStream', () {
    test('is lazy and opens only when listened to', () async {
      var openCalls = 0;
      final stream = ORPCStream<int, String>(
        open: (_) async {
          openCalls++;
          var index = 0;
          return AsyncIteratorClass<Object?, Object?>(() async {
            if (index == 0) {
              index++;
              return const IteratorYield(10);
            }
            return const IteratorDone('done');
          }, (_) {});
        },
        decodeEvent: (v) => v! as int,
        decodeReturn: (v) => v! as String,
      );

      expect(openCalls, 0);
      final events = await stream.toList();
      expect(openCalls, 1);
      expect(events, [10]);
      expect(await stream.returnValue, 'done');
    });

    test('is single-subscription', () async {
      final stream = ORPCStream<int, void>(
        open: (_) async => AsyncIteratorClass<Object?, Object?>(
          () async => const IteratorDone(),
          (_) {},
        ),
        decodeEvent: (v) => v! as int,
        decodeReturn: (_) {},
      );

      final sub = stream.listen((_) {});
      expect(() => stream.listen((_) {}), throwsStateError);
      await sub.cancel();
    });

    test(
      'preserves EventMeta on yielded and returned objects including decoded new instances',
      () async {
        final rawEvent1 = withEventMeta(<String, Object?>{
          'n': 1,
        }, const EventMeta(id: 'e1', retry: 500));
        final rawEvent2 = withEventMeta(<String, Object?>{
          'n': 2,
        }, const EventMeta(id: 'e2'));
        final rawReturn = withEventMeta(<String, Object?>{
          'total': 2,
        }, const EventMeta(id: 'close-1'));

        var step = 0;
        final stream = ORPCStream<_Box, _Box>(
          open: (_) async => AsyncIteratorClass<Object?, Object?>(() async {
            return switch (step++) {
              0 => IteratorYield(rawEvent1),
              1 => IteratorYield(rawEvent2),
              _ => IteratorDone(rawReturn),
            };
          }, (_) {}),
          decodeEvent: (v) => _Box((v! as Map<String, Object?>)['n']! as int),
          decodeReturn: (v) =>
              _Box((v! as Map<String, Object?>)['total']! as int),
        );

        final events = await stream.toList();
        expect(events.map((e) => e.value), [1, 2]);
        expect(getEventMeta(events[0]), const EventMeta(id: 'e1', retry: 500));
        expect(getEventMeta(events[1]), const EventMeta(id: 'e2'));

        final ret = await stream.returnValue;
        expect(ret.value, 2);
        expect(getEventMeta(ret), const EventMeta(id: 'close-1'));
      },
    );

    test(
      'ends on error even with cancelOnError false and fails returnValue with same error',
      () async {
        final error = ORPCError('CONFLICT', message: 'boom');
        var step = 0;
        final stream = ORPCStream<int, int>(
          open: (_) async => AsyncIteratorClass<Object?, Object?>(() async {
            if (step++ == 0) {
              return const IteratorYield(1);
            }
            throw error;
          }, (_) {}),
          decodeEvent: (v) => v! as int,
          decodeReturn: (v) => v! as int,
        );

        final values = <int>[];
        final errors = <Object>[];
        final done = Completer<void>();

        final sub = stream.listen(
          values.add,
          onError: errors.add,
          onDone: done.complete,
          cancelOnError: false,
        );

        await done.future;
        await sub.cancel();

        expect(values, [1]);
        expect(errors, [same(error)]);
        await expectLater(stream.returnValue, throwsA(same(error)));
      },
    );

    test(
      'never reports unhandled async error on returnValue when nobody listens to it',
      () async {
        final unhandled = <Object>[];

        await runZonedGuarded(() async {
          // Case 1: stream fails during iteration, returnValue untouched.
          final failing = ORPCStream<int, int>(
            open: (_) async => AsyncIteratorClass<Object?, Object?>(
              () async => throw ORPCError('INTERNAL_SERVER_ERROR'),
              (_) {},
            ),
            decodeEvent: (v) => v! as int,
            decodeReturn: (v) => v! as int,
          );
          final done1 = Completer<void>();
          final sub1 = failing.listen(
            (_) {},
            onError: (_) {},
            onDone: done1.complete,
          );
          await done1.future;
          await sub1.cancel();

          // Case 2: stream cancelled by listener, returnValue untouched.
          final cancellable = ORPCStream<int, int>(
            open: (_) async => AsyncIteratorClass<Object?, Object?>(
              () async => const IteratorYield(1),
              (_) {},
            ),
            decodeEvent: (v) => v! as int,
            decodeReturn: (v) => v! as int,
          );
          final sub2 = cancellable.listen((_) {});
          await sub2.cancel();

          // Case 3: stream fails during open, returnValue untouched.
          final failingOpen = ORPCStream<int, int>(
            open: (_) async => throw StateError('connect failed'),
            decodeEvent: (v) => v! as int,
            decodeReturn: (v) => v! as int,
          );
          final done3 = Completer<void>();
          final sub3 = failingOpen.listen(
            (_) {},
            onError: (_) {},
            onDone: done3.complete,
          );
          await done3.future;
          await sub3.cancel();

          await Future<void>.delayed(Duration.zero);
        }, (error, _) => unhandled.add(error));

        expect(unhandled, isEmpty);
      },
    );

    test('cancelling listener closes iterator and fails returnValue', () async {
      var cleanedUp = false;
      final firstSent = Completer<void>();
      var step = 0;

      final stream = ORPCStream<int, String>(
        open: (_) async => AsyncIteratorClass<Object?, Object?>(() async {
          if (step++ == 0) {
            return const IteratorYield(1);
          }
          return Completer<IteratorResult<Object?, Object?>>().future;
        }, (_) => cleanedUp = true),
        decodeEvent: (v) => v! as int,
        decodeReturn: (v) => v! as String,
      );

      final sub = stream.listen((value) {
        expect(value, 1);
        firstSent.complete();
      });

      await firstSent.future;
      await sub.cancel();

      expect(cleanedUp, isTrue);
      await expectLater(stream.returnValue, throwsStateError);
    });

    test('stops pulling events while its listener is paused', () async {
      var pulls = 0;
      final stream = ORPCStream<int, void>(
        open: (_) async => AsyncIteratorClass<Object?, Object?>(() async {
          await Future<void>.delayed(Duration.zero);
          return pulls < 5 ? IteratorYield(++pulls) : const IteratorDone();
        }, (_) {}),
        decodeEvent: (v) => v! as int,
        decodeReturn: (_) {},
      );

      late final StreamSubscription<int> sub;
      sub = stream.listen((_) => sub.pause());
      await pumpEventQueue();
      expect(pulls, 1);

      sub.resume();
      await pumpEventQueue();
      expect(pulls, 2);

      await sub.cancel();
    });

    test(
      'cancelling listener while open is pending aborts open CancelToken',
      () async {
        CancelToken? seenToken;
        final openStarted = Completer<void>();

        final stream = ORPCStream<int, void>(
          open: (options) async {
            seenToken = options.signal;
            openStarted.complete();
            await options.signal!.whenCancel;
            throw StateError('aborted');
          },
          decodeEvent: (v) => v! as int,
          decodeReturn: (_) {},
        );

        final sub = stream.listen((_) {});
        await openStarted.future;
        expect(seenToken?.isCancelled, isFalse);

        await sub.cancel();
        expect(seenToken?.isCancelled, isTrue);
        await expectLater(stream.returnValue, throwsStateError);
      },
    );

    test(
      'pausing listener pauses idle timeout both inside onData and mid-flight',
      () {
        fakeAsync((async) {
          final controller = StreamController<Uint8List>();
          final stream = ORPCStream<Map<String, Object?>, void>(
            open: (options) async => toAsyncIteratorObject(
              controller.stream,
              idleTimeout: const Duration(seconds: 5),
              pauseController: options.context.get<StreamPauseController>(),
            ),
            decodeEvent: (v) => v! as Map<String, Object?>,
            decodeReturn: (_) {},
          );

          final received = <Map<String, Object?>>[];
          final errors = <Object>[];
          late StreamSubscription<Map<String, Object?>> sub;
          sub = stream.listen((event) {
            received.add(event);
            if (received.length == 1) {
              // Pause inside onData before the next pull starts.
              sub.pause();
            }
          }, onError: errors.add);

          controller.add(Uint8List.fromList(utf8.encode('data: {"n":1}\n\n')));
          async.flushMicrotasks();
          expect(received, [
            {'n': 1},
          ]);

          // Paused inside onData: 10 minutes pass without idle timeout.
          async.elapse(const Duration(minutes: 10));
          expect(errors, isEmpty);

          // Resume -> pull starts, wait 3s, then pause mid-flight while waiting!
          sub.resume();
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 3));
          expect(errors, isEmpty);

          sub.pause();
          async.flushMicrotasks();
          async.elapse(const Duration(minutes: 10));
          expect(errors, isEmpty);

          // Resume again -> full 5s idle timeout runs and triggers cut-off error.
          sub.resume();
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 4, milliseconds: 999));
          expect(errors, isEmpty);

          async.elapse(const Duration(milliseconds: 1));
          expect(errors, [isA<EventStreamDecoderError>()]);
          expect(async.pendingTimers, isEmpty);

          unawaited(sub.cancel());
          unawaited(controller.close());
        });
      },
    );
  });
}
