@Tags(['conformance'])
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/procedure.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

import 'server_helper.dart';

void main() {
  late ConformanceServer server;
  late RPCLink link;
  late ORPCClient orpc;

  setUpAll(() async {
    server = await ConformanceServer.start();
    link = RPCLink(origin: server.origin, url: '/rpc');
    orpc = ORPCClient(link);
  });

  tearDownAll(() async {
    link.close(force: true);
    await server.stop();
  });

  group('streams.ticks', () {
    test(
      'delivers values, EventMeta (id, retry), returnValue, and resumes via lastEventId',
      () async {
        final stream =
            streamProcedure<Map<String, Object?>, Map<String, Object?>>(
              orpc,
              const ['streams', 'ticks'],
              const {'count': 3, 'retryMs': 500},
              (v) => v! as Map<String, Object?>,
              (v) => v! as Map<String, Object?>,
              null,
            );

        final events = await stream.toList();
        expect(events, hasLength(3));

        for (var i = 0; i < 3; i++) {
          final n = i + 1;
          expectDeepEqual(events[i], {
            'n': n,
            'at': DateTime.utc(1970, 1, 1, 0, 0, n),
          });
          expect(getEventMeta(events[i]), EventMeta(id: '$n', retry: 500));
        }

        expect(await stream.returnValue, {'total': 3});

        // Resume from last-event-id: '2' -> yields 3, 4
        final resumed =
            streamProcedure<Map<String, Object?>, Map<String, Object?>>(
              orpc,
              const ['streams', 'ticks'],
              const {'count': 2},
              (v) => v! as Map<String, Object?>,
              (v) => v! as Map<String, Object?>,
              const ClientOptions(lastEventId: '2'),
            );

        final resumedEvents = await resumed.toList();
        expect(resumedEvents.map((e) => e['n']), [3, 4]);
        expect(getEventMeta(resumedEvents[0]), const EventMeta(id: '3'));
        expect(getEventMeta(resumedEvents[1]), const EventMeta(id: '4'));
        expect(await resumed.returnValue, {'total': 2});
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  group('streams.withError', () {
    test(
      'yields events then ends with ORPCError carrying native DateTime',
      () async {
        final stream = streamProcedure<Map<String, Object?>, void>(
          orpc,
          const ['streams', 'withError'],
          const {'yieldBeforeError': 2, 'code': 'CONFLICT'},
          (v) => v! as Map<String, Object?>,
          (_) {},
          null,
        );

        final events = <Map<String, Object?>>[];
        final errors = <Object>[];
        final done = Completer<void>();

        final sub = stream.listen(
          events.add,
          onError: errors.add,
          onDone: done.complete,
          cancelOnError: false,
        );
        await done.future;
        await sub.cancel();

        expect(events, [
          {'n': 1},
          {'n': 2},
        ]);
        expect(getEventMeta(events[0]), const EventMeta(id: '1'));
        expect(getEventMeta(events[1]), const EventMeta(id: '2'));

        expect(errors, hasLength(1));
        expect(errors.single, isA<ORPCError>());
        final error = errors.single as ORPCError;
        expect(error.code, 'CONFLICT');
        expect(error.message, 'Stream failed');
        expectDeepEqual(error.data, {'at': DateTime.utc(1970)});

        await expectLater(stream.returnValue, throwsA(same(error)));
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  group('streams.endless cancellation', () {
    test(
      'cancelling listener closes HTTP connection and drops open-streams to 0',
      () async {
        final stream = streamProcedure<Map<String, Object?>, void>(
          orpc,
          const ['streams', 'endless'],
          const {'intervalMs': 20},
          (v) => v! as Map<String, Object?>,
          (_) {},
          null,
        );

        final firstEvent = Completer<Map<String, Object?>>();
        final sub = stream.listen((event) {
          if (!firstEvent.isCompleted) {
            firstEvent.complete(event);
          }
        });

        final first = await firstEvent.future;
        expect(first['seq'], 1);
        expect(await server.openStreamsCount(), greaterThanOrEqualTo(1));

        await sub.cancel();
        await expectLater(stream.returnValue, throwsStateError);
        expect(await server.waitForOpenStreams(0), 0);
      },
    );

    test(
      'cancelling CancelToken closes HTTP connection and drops open-streams to 0',
      () async {
        final token = CancelToken();
        final stream = streamProcedure<Map<String, Object?>, void>(
          orpc,
          const ['streams', 'endless'],
          const {'intervalMs': 20},
          (v) => v! as Map<String, Object?>,
          (_) {},
          ClientOptions(signal: token),
        );

        final firstEvent = Completer<void>();
        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          (_) {
            if (!firstEvent.isCompleted) {
              firstEvent.complete();
            }
          },
          onError: errors.add,
          onDone: done.complete,
        );

        await firstEvent.future;
        expect(await server.openStreamsCount(), greaterThanOrEqualTo(1));

        token.cancel('stop stream');
        await done.future;
        await sub.cancel();

        expect(errors, [
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ]);
        await expectLater(stream.returnValue, throwsA(isA<DioException>()));
        expect(await server.waitForOpenStreams(0), 0);
      },
    );

    test(
      'raw AsyncIteratorObject.cancel closes HTTP connection and drops open-streams to 0',
      () async {
        final raw = await orpc.child('streams').child('endless').call({
          'intervalMs': 20,
        });
        final iterator = raw! as AsyncIteratorObject<Object?, Object?>;

        final first = await iterator.next() as IteratorYield<Object?, Object?>;
        expect(first.value, {'seq': 1});
        expect(await server.openStreamsCount(), greaterThanOrEqualTo(1));

        await iterator.cancel();
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  group('live.changes and live.notify', () {
    test(
      'receives initial wildcard and subsequent broadcasts until cancelled',
      () async {
        final stream = streamProcedure<List<String>, void>(
          orpc,
          const ['live', 'changes'],
          undefined,
          (raw) =>
              ((raw! as Map<String, Object?>)['namespaces']! as List<Object?>)
                  .cast<String>(),
          (_) {},
          null,
        );

        final received = <List<String>>[];
        final firstArrived = Completer<void>();
        final secondArrived = Completer<void>();

        final sub = stream.listen((namespaces) {
          received.add(namespaces);
          if (received.length == 1 && !firstArrived.isCompleted) {
            firstArrived.complete();
          } else if (received.length == 2 && !secondArrived.isCompleted) {
            secondArrived.complete();
          }
        });

        await firstArrived.future;
        expect(received[0], ['*']);

        final notifyResult = await orpc.child('live').child('notify').call({
          'namespaces': ['users', 'posts'],
        });
        expect(notifyResult, {'listeners': 1});

        await secondArrived.future;
        expect(received[1], ['users', 'posts']);

        await sub.cancel();
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  group('plain cut and silent streams', () {
    test(
      '/plain/cut-stream (mid-event) yields event 1 then fails with EventStreamDecoderError',
      () async {
        final plainLink = RPCLink(origin: server.origin, url: '/plain');
        addTearDown(() => plainLink.close(force: true));

        final stream = streamProcedure<Map<String, Object?>, void>(
          ORPCClient(plainLink),
          const ['cut-stream'],
          undefined,
          (v) => v! as Map<String, Object?>,
          (_) {},
          null,
        );

        final events = <Map<String, Object?>>[];
        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          events.add,
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(events, [
          {'n': 1},
        ]);
        expect(getEventMeta(events.single), const EventMeta(id: '1'));
        expect(errors, [isA<EventStreamDecoderError>()]);
      },
    );

    test(
      '/plain/cut-stream?mode=eof yields event 1 then fails with EventStreamDecoderError',
      () async {
        final plainLink = RPCLink(
          origin: server.origin,
          url: '/plain?mode=eof',
        );
        addTearDown(() => plainLink.close(force: true));

        final stream = streamProcedure<Map<String, Object?>, void>(
          ORPCClient(plainLink),
          const ['cut-stream'],
          undefined,
          (v) => v! as Map<String, Object?>,
          (_) {},
          null,
        );

        final events = <Map<String, Object?>>[];
        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          events.add,
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(events, [
          {'n': 1},
        ]);
        expect(getEventMeta(events.single), const EventMeta(id: '1'));
        expect(errors, [isA<EventStreamDecoderError>()]);
      },
    );

    test(
      '/plain/silent-stream fails after short eventStreamIdleTimeout and closes connection',
      () async {
        final plainLink = RPCLink(
          origin: server.origin,
          url: '/plain',
          eventStreamIdleTimeout: const Duration(milliseconds: 150),
        );
        addTearDown(() => plainLink.close(force: true));

        final stream = streamProcedure<Object?, void>(
          ORPCClient(plainLink),
          const ['silent-stream'],
          undefined,
          (v) => v,
          (_) {},
          null,
        );

        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          (_) {},
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(errors, [
          isA<EventStreamDecoderError>().having(
            (e) => e.message,
            'message',
            'Event Stream idle timeout',
          ),
        ]);
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });
}
