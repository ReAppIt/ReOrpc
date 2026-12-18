import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

Stream<Uint8List> _utf8Stream(List<String> chunks) =>
    Stream<Uint8List>.fromIterable(
      chunks.map((c) => Uint8List.fromList(utf8.encode(c))),
    );

void main() {
  group('toAsyncIteratorObject', () {
    test('decodes messages, comments, metadata, and close event', () async {
      final iterator = toAsyncIteratorObject(
        _utf8Stream([
          'event: message\ndata: {"order": 1}\nid: id-1\nretry: 10000\n\n',
          'event: message\ndata: {"order": 2}\nid: id-2\n\n',
          ': ping\n\n',
          'event: close\ndata: {"order": 3}\nid: id-3\nretry: 30000\n\n',
        ]),
      );

      final first = await iterator.next() as IteratorYield<Object?, Object?>;
      expect(first.value, {'order': 1});
      expect(
        getEventMeta(first.value),
        const EventMeta(id: 'id-1', retry: 10000),
      );

      final second = await iterator.next() as IteratorYield<Object?, Object?>;
      expect(second.value, {'order': 2});
      expect(getEventMeta(second.value), const EventMeta(id: 'id-2'));

      final third = await iterator.next() as IteratorDone<Object?, Object?>;
      expect(third.value, {'order': 3});
      expect(
        getEventMeta(third.value),
        const EventMeta(id: 'id-3', retry: 30000),
      );
    });

    test(
      'fails with EventStreamDecoderError when stream ends without close event',
      () async {
        final iterator = toAsyncIteratorObject(
          _utf8Stream([
            ': ping\n\n',
            'event: message\ndata: {"order": 1}\nid: id-1\nretry: 10000\n\n',
            'event: message\ndata: {"order": 2}\nid: id-2\n\n',
          ]),
        );

        final first = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(first.value, {'order': 1});
        expect(
          getEventMeta(first.value),
          const EventMeta(id: 'id-1', retry: 10000),
        );

        final second = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(second.value, {'order': 2});
        expect(getEventMeta(second.value), const EventMeta(id: 'id-2'));

        await expectLater(
          iterator.next(),
          throwsA(
            isA<EventStreamDecoderError>().having(
              (e) => e.message,
              'message',
              'Event Stream ended before complete',
            ),
          ),
        );
        expect(await iterator.next(), const IteratorDone<Object?, Object?>());
      },
    );

    test('fails with EventStreamDecoderError on empty stream', () async {
      final iterator = toAsyncIteratorObject(const Stream<Uint8List>.empty());

      await expectLater(
        iterator.next(),
        throwsA(
          isA<EventStreamDecoderError>().having(
            (e) => e.message,
            'message',
            'Event Stream ended before complete',
          ),
        ),
      );
      expect(await iterator.next(), const IteratorDone<Object?, Object?>());
    });

    test('fails with EventStreamDecoderError on null stream', () async {
      var closed = false;
      final iterator = toAsyncIteratorObject(
        null,
        onClose: () => closed = true,
      );

      await expectLater(
        iterator.next(),
        throwsA(
          isA<EventStreamDecoderError>().having(
            (e) => e.message,
            'message',
            'Event Stream ended before complete',
          ),
        ),
      );
      expect(await iterator.next(), const IteratorDone<Object?, Object?>());
      expect(closed, isTrue);
    });

    test('handles extra blank lines and CRLF endings', () async {
      final iterator = toAsyncIteratorObject(
        _utf8Stream([
          '\n: ping\n\n\n',
          'event: message\ndata: {"order": 1}\n\n\n',
          '\r\n: ping\r\n\r\n\r\n',
          'event: message\ndata: {"order": 2}\n\n\n',
          '\n\nevent: close\n\n\n',
        ]),
      );

      expect((await iterator.next() as IteratorYield<Object?, Object?>).value, {
        'order': 1,
      });
      expect((await iterator.next() as IteratorYield<Object?, Object?>).value, {
        'order': 2,
      });
      expect(
        await iterator.next(),
        const IteratorDone<Object?, Object?>(undefined),
      );
    });

    test(
      'treats unnamed messages with data as message events and does not attach meta to undefined',
      () async {
        final iterator = toAsyncIteratorObject(
          _utf8Stream([
            'data: {"order": 1}\nid: id-1\nretry: 10000\n\n',
            ': ping\nid: id-ignored\nretry: 20000\n\n',
            'event: message\ndata: {"order": 2}\n\n',
            'event:\ndata: {"order": 3}\nid: id-3\n\n',
            'data: 4\n\n',
            'data:\nid: id-empty\n\n',
            'event: close\nid: id-close\n\n',
          ]),
        );

        final first = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(first.value, {'order': 1});
        expect(
          getEventMeta(first.value),
          const EventMeta(id: 'id-1', retry: 10000),
        );

        expect(
          (await iterator.next() as IteratorYield<Object?, Object?>).value,
          {'order': 2},
        );

        final third = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(third.value, {'order': 3});
        expect(getEventMeta(third.value), const EventMeta(id: 'id-3'));

        expect(await iterator.next(), const IteratorYield<Object?, Object?>(4));
        expect(
          await iterator.next(),
          const IteratorYield<Object?, Object?>(undefined),
        );
        expect(getEventMeta(undefined), isNull);

        expect(
          await iterator.next(),
          const IteratorDone<Object?, Object?>(undefined),
        );
        expect(getEventMeta(undefined), isNull);
      },
    );

    test('throws EventStreamErrorEvent with metadata on error event', () async {
      var closed = false;
      final controller = StreamController<Uint8List>();
      final iterator = toAsyncIteratorObject(
        controller.stream,
        onClose: () => closed = true,
      );

      controller
        ..add(
          Uint8List.fromList(
            utf8.encode(
              'event: message\ndata: {"order": 1}\nid: id-1\nretry: 10000\n\n',
            ),
          ),
        )
        ..add(
          Uint8List.fromList(
            utf8.encode('event: message\ndata: {"order": 2}\nid: id-2\n\n'),
          ),
        )
        ..add(
          Uint8List.fromList(
            utf8.encode(
              'event: error\ndata: {"order": 3}\nid: id-3\nretry: 30000\n\n',
            ),
          ),
        )
        ..add(Uint8List.fromList(utf8.encode(': ping\n\n')));

      final first = await iterator.next() as IteratorYield<Object?, Object?>;
      expect(first.value, {'order': 1});
      expect(
        getEventMeta(first.value),
        const EventMeta(id: 'id-1', retry: 10000),
      );

      final second = await iterator.next() as IteratorYield<Object?, Object?>;
      expect(second.value, {'order': 2});
      expect(getEventMeta(second.value), const EventMeta(id: 'id-2'));

      Object? caught;
      try {
        await iterator.next();
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isA<EventStreamErrorEvent>());
      final error = caught! as EventStreamErrorEvent;
      expect(error.data, {'order': 3});
      expect(getEventMeta(error), const EventMeta(id: 'id-3', retry: 30000));
      expect(closed, isTrue);

      await controller.close();
    });

    test(
      'decodes multi-byte UTF-8 characters and BOM split across byte chunks',
      () async {
        // Split 2-byte (é), 3-byte (€), 4-byte (🎉) and 3-byte BOM across individual bytes.
        final payload =
            '\uFEFFdata: {"text":"café € 🎉"}\nid: u1\n\nevent: close\ndata: "done €"\n\n';
        final bytes = utf8.encode(payload);
        final singleByteChunks = <Uint8List>[
          for (final b in bytes) Uint8List.fromList([b]),
        ];

        final iterator = toAsyncIteratorObject(
          Stream<Uint8List>.fromIterable(singleByteChunks),
        );

        final first = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(first.value, {'text': 'café € 🎉'});
        expect(getEventMeta(first.value), const EventMeta(id: 'u1'));

        final second = await iterator.next() as IteratorDone<Object?, Object?>;
        expect(second.value, 'done €');
      },
    );

    test(
      'delivers complete events before failing on trailing incomplete frame',
      () async {
        final iterator = toAsyncIteratorObject(
          _utf8Stream(['id: 1\ndata: {"n":1}\n\ndata: {"n":2}']),
        );

        final first = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(first.value, {'n': 1});
        expect(getEventMeta(first.value), const EventMeta(id: '1'));

        await expectLater(
          iterator.next(),
          throwsA(isA<EventStreamDecoderError>()),
        );
      },
    );

    test(
      'cancel while waiting resolves pending next as done and calls onClose',
      () {
        fakeAsync((async) {
          var closed = false;
          final controller = StreamController<Uint8List>();
          final iterator = toAsyncIteratorObject(
            controller.stream,
            idleTimeout: const Duration(seconds: 10),
            onClose: () => closed = true,
          );

          controller.add(
            Uint8List.fromList(
              utf8.encode('event: message\ndata: {"order": 1}\nid: id-1\n\n'),
            ),
          );

          IteratorResult<Object?, Object?>? first;
          unawaited(iterator.next().then((v) => first = v));
          async.flushMicrotasks();
          expect(first, isA<IteratorYield<Object?, Object?>>());
          expect((first! as IteratorYield<Object?, Object?>).value, {
            'order': 1,
          });

          IteratorResult<Object?, Object?>? second;
          unawaited(iterator.next().then((v) => second = v));
          async.flushMicrotasks();
          expect(second, isNull);
          expect(async.pendingTimers, hasLength(1));

          var cancelDone = false;
          unawaited(iterator.cancel().then((_) => cancelDone = true));
          async.flushMicrotasks();

          expect(cancelDone, isTrue);
          expect(closed, isTrue);
          expect(second, const IteratorDone<Object?, Object?>());
          expect(async.pendingTimers, isEmpty);

          unawaited(controller.close());
        });
      },
    );

    test('propagates stream errors while reading', () {
      fakeAsync((async) {
        final controller = StreamController<Uint8List>();
        final iterator = toAsyncIteratorObject(controller.stream);

        controller.add(
          Uint8List.fromList(
            utf8.encode('event: message\ndata: {"order": 1}\n\n'),
          ),
        );

        IteratorResult<Object?, Object?>? first;
        unawaited(iterator.next().then((v) => first = v));
        async.flushMicrotasks();
        expect(first, isA<IteratorYield<Object?, Object?>>());
        expect((first! as IteratorYield<Object?, Object?>).value, {'order': 1});

        Object? caught;
        unawaited(
          iterator.next().then<void>((_) {}, onError: (Object e) => caught = e),
        );
        async.flushMicrotasks();

        Timer(const Duration(milliseconds: 10), () {
          controller.addError(StateError('Test error'));
        });

        async.elapse(const Duration(milliseconds: 10));
        expect(
          caught,
          isA<StateError>().having((e) => e.message, 'message', 'Test error'),
        );
        expect(async.pendingTimers, isEmpty);

        unawaited(controller.close());
      });
    });

    test(
      'reads its source only for a waiting next() of an unpaused consumer',
      () async {
        final pauseController = StreamPauseController();
        final controller = StreamController<Uint8List>();
        final iterator = toAsyncIteratorObject(
          controller.stream,
          pauseController: pauseController,
        );

        controller.add(Uint8List.fromList(utf8.encode('data: 1\n\n')));
        expect(await iterator.next(), const IteratorYield<Object?, Object?>(1));
        expect(controller.isPaused, isTrue);

        final pending = iterator.next();
        await pumpEventQueue();
        expect(controller.isPaused, isFalse);

        pauseController.pause();
        expect(controller.isPaused, isTrue);

        pauseController.resume();
        expect(controller.isPaused, isFalse);

        controller.add(Uint8List.fromList(utf8.encode('event: close\n\n')));
        expect(await pending, isA<IteratorDone<Object?, Object?>>());
        await controller.close();
      },
    );

    group('idleTimeout', () {
      test('rejects negative idleTimeout', () {
        expect(
          () => toAsyncIteratorObject(
            const Stream<Uint8List>.empty(),
            idleTimeout: const Duration(milliseconds: -1),
          ),
          throwsArgumentError,
        );
      });

      test(
        'fails as cut off after idleTimeout with no bytes and calls onClose',
        () {
          fakeAsync((async) {
            var closed = false;
            final controller = StreamController<Uint8List>();
            final iterator = toAsyncIteratorObject(
              controller.stream,
              idleTimeout: const Duration(seconds: 5),
              onClose: () => closed = true,
            );

            Object? caught;
            unawaited(
              iterator.next().then<void>(
                (_) {},
                onError: (Object e) => caught = e,
              ),
            );
            async.flushMicrotasks();

            async.elapse(const Duration(seconds: 4, milliseconds: 999));
            expect(caught, isNull);
            expect(closed, isFalse);

            async.elapse(const Duration(milliseconds: 1));
            expect(
              caught,
              isA<EventStreamDecoderError>().having(
                (e) => e.message,
                'message',
                'Event Stream idle timeout',
              ),
            );
            expect(closed, isTrue);
            expect(async.pendingTimers, isEmpty);

            unawaited(controller.close());
          });
        },
      );

      test(
        'resets timer when keep-alive or partial bytes arrive, not on empty chunks',
        () {
          fakeAsync((async) {
            final controller = StreamController<Uint8List>();
            final iterator = toAsyncIteratorObject(
              controller.stream,
              idleTimeout: const Duration(seconds: 5),
            );

            IteratorResult<Object?, Object?>? result;
            Object? caught;
            unawaited(
              iterator.next().then(
                (v) => result = v,
                onError: (Object e) => caught = e,
              ),
            );
            async.flushMicrotasks();

            // Empty chunk must not reset the timer.
            async.elapse(const Duration(seconds: 3));
            controller.add(Uint8List(0));
            async.flushMicrotasks();

            // Keep-alive comment at t=4s resets the 5s window to t=9s.
            async.elapse(const Duration(seconds: 1));
            controller.add(Uint8List.fromList(utf8.encode(': keep-alive\n\n')));
            async.flushMicrotasks();

            // Partial event at t=8s resets the 5s window to t=13s.
            async.elapse(const Duration(seconds: 4));
            expect(caught, isNull);
            controller.add(Uint8List.fromList(utf8.encode('data: {"ok":')));
            async.flushMicrotasks();

            // Rest of event arrives at t=12s -> succeeds!
            async.elapse(const Duration(seconds: 4));
            expect(caught, isNull);
            controller.add(Uint8List.fromList(utf8.encode('true}\n\n')));
            async.flushMicrotasks();

            expect(result, isA<IteratorYield<Object?, Object?>>());
            expect((result! as IteratorYield<Object?, Object?>).value, {
              'ok': true,
            });
            expect(async.pendingTimers, isEmpty);

            unawaited(iterator.cancel());
            async.flushMicrotasks();
            unawaited(controller.close());
          });
        },
      );

      test(
        'does not run between next() calls or while pauseController is paused',
        () {
          fakeAsync((async) {
            final pauseController = StreamPauseController();
            final controller = StreamController<Uint8List>();
            final iterator = toAsyncIteratorObject(
              controller.stream,
              idleTimeout: const Duration(seconds: 5),
              pauseController: pauseController,
            );

            // Before any next(): idle timer must not run.
            async.elapse(const Duration(minutes: 5));
            expect(async.pendingTimers, isEmpty);

            controller.add(Uint8List.fromList(utf8.encode('data: 1\n\n')));
            IteratorResult<Object?, Object?>? first;
            unawaited(iterator.next().then((v) => first = v));
            async.flushMicrotasks();
            expect(first, const IteratorYield<Object?, Object?>(1));

            // Between next() calls: idle timer must not run.
            async.elapse(const Duration(minutes: 5));
            expect(async.pendingTimers, isEmpty);

            // Start a pending next(), wait 3s, then pause for 10 minutes.
            Object? caught;
            unawaited(
              iterator.next().then<void>(
                (_) {},
                onError: (Object e) => caught = e,
              ),
            );
            async.flushMicrotasks();
            async.elapse(const Duration(seconds: 3));
            expect(caught, isNull);

            pauseController.pause();
            expect(async.pendingTimers, isEmpty);
            async.elapse(const Duration(minutes: 10));
            expect(caught, isNull);

            // Resuming restarts the 5s idle timer.
            pauseController.resume();
            async.elapse(const Duration(seconds: 4, milliseconds: 999));
            expect(caught, isNull);
            async.elapse(const Duration(milliseconds: 1));
            expect(caught, isA<EventStreamDecoderError>());
            expect(async.pendingTimers, isEmpty);

            unawaited(controller.close());
          });
        },
      );

      test('null idleTimeout disables idle timeout completely', () {
        fakeAsync((async) {
          final controller = StreamController<Uint8List>();
          final iterator = toAsyncIteratorObject(
            controller.stream,
            idleTimeout: null,
          );

          IteratorResult<Object?, Object?>? result;
          Object? caught;
          unawaited(
            iterator.next().then(
              (v) => result = v,
              onError: (Object e) => caught = e,
            ),
          );
          async.flushMicrotasks();

          async.elapse(const Duration(hours: 2));
          expect(caught, isNull);
          expect(async.pendingTimers, isEmpty);

          controller.add(
            Uint8List.fromList(utf8.encode('event: close\ndata: "ok"\n\n')),
          );
          async.flushMicrotasks();
          expect(caught, isNull);
          expect(result, const IteratorDone<Object?, Object?>('ok'));

          unawaited(controller.close());
        });
      });
    });
  });
}
