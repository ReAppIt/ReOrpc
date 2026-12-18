@Tags(['conformance'])
library;

import 'dart:async';

import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/procedure.dart';
import 'package:re_orpc/src/live/live_queries.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

import 'server_helper.dart';

final class _EventCollector<T> {
  final List<T> events = <T>[];
  final List<Object> errors = <Object>[];
  Completer<void>? _waiter;

  void add(T value) {
    events.add(value);
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
  }

  void addError(Object error) {
    errors.add(error);
  }

  Future<T> waitForCount(int count) async {
    while (events.length < count) {
      final waiter = _waiter ??= Completer<void>();
      await waiter.future.timeout(const Duration(seconds: 5));
    }
    return events[count - 1];
  }
}

Stream<List<String>> _openChanges(
  ORPCClient orpc, {
  void Function(List<String> namespaces)? onEvent,
}) {
  final stream = streamProcedure<List<String>, void>(
    orpc,
    const ['live', 'changes'],
    undefined,
    (raw) => ((raw! as Map<String, Object?>)['namespaces']! as List<Object?>)
        .cast<String>(),
    (_) {},
    null,
  );
  if (onEvent == null) {
    return stream;
  }
  return stream.map((namespaces) {
    onEvent(namespaces);
    return namespaces;
  });
}

Future<Map<String, Object?>> _getCounter(ORPCClient orpc, String name) {
  return callProcedure<Map<String, Object?>>(
    orpc,
    const ['live', 'getCounter'],
    {'name': name},
    (raw) => raw! as Map<String, Object?>,
    null,
  );
}

Future<Map<String, Object?>> _bumpCounter(
  ORPCClient orpc,
  String name, {
  int delta = 1,
  bool notify = true,
}) {
  return callProcedure<Map<String, Object?>>(
    orpc,
    const ['live', 'bumpCounter'],
    {'name': name, 'delta': delta, 'notify': notify},
    (raw) => raw! as Map<String, Object?>,
    null,
  );
}

Future<int> _notify(ORPCClient orpc, List<String> namespaces) {
  return callProcedure<int>(
    orpc,
    const ['live', 'notify'],
    {'namespaces': namespaces},
    (raw) => (raw! as Map<String, Object?>)['listeners']! as int,
    null,
  );
}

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

  group('LiveQueries conformance', () {
    test(
      'emits initial value, updates on bumpCounter, and ignores unrelated namespaces',
      () async {
        const counter = 'live_conformance_basic';
        final initialEventSeen = Completer<void>();
        final otherEventSeen = Completer<void>();
        final secondFetchDone = Completer<void>();
        var fetchCount = 0;

        final live = LiveQueries(
          changes: () => _openChanges(
            orpc,
            onEvent: (namespaces) {
              if (!initialEventSeen.isCompleted) {
                initialEventSeen.complete();
              } else if (namespaces.contains('unrelated_namespace') &&
                  !otherEventSeen.isCompleted) {
                otherEventSeen.complete();
              }
            },
          ),
        );
        addTearDown(live.close);

        final collector = _EventCollector<Map<String, Object?>>();
        final sub = live
            .watch<Map<String, Object?>>(const [counter], () async {
              final result = await _getCounter(orpc, counter);
              fetchCount++;
              if (fetchCount == 2 && !secondFetchDone.isCompleted) {
                secondFetchDone.complete();
              }
              return result;
            })
            .listen(collector.add, onError: collector.addError);
        addTearDown(sub.cancel);

        expect(await collector.waitForCount(1), {'name': counter, 'value': 0});
        await initialEventSeen.future.timeout(const Duration(seconds: 5));
        await secondFetchDone.future.timeout(const Duration(seconds: 5));

        final bumped1 = await _bumpCounter(orpc, counter);
        expect(bumped1, {'name': counter, 'value': 1});
        expect(await collector.waitForCount(2), {'name': counter, 'value': 1});

        final fetchesBeforeUnrelated = fetchCount;
        expect(await _notify(orpc, const ['unrelated_namespace']), 1);
        await otherEventSeen.future.timeout(const Duration(seconds: 5));
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(fetchCount, fetchesBeforeUnrelated);
        expect(collector.events, [
          {'name': counter, 'value': 0},
          {'name': counter, 'value': 1},
        ]);

        // Subsequent matching bump still delivers cleanly.
        final bumped2 = await _bumpCounter(orpc, counter, delta: 2);
        expect(bumped2, {'name': counter, 'value': 3});
        expect(await collector.waitForCount(3), {'name': counter, 'value': 3});
        expect(collector.errors, isEmpty);

        await sub.cancel();
        await live.close();
        expect(await server.waitForOpenStreams(0), 0);
      },
    );

    test(
      'bump with notify: false is picked up after live.notify(["*"])',
      () async {
        const counter = 'live_conformance_wildcard';
        final initialEventSeen = Completer<void>();
        final secondFetchDone = Completer<void>();
        var fetchCount = 0;

        final live = LiveQueries(
          changes: () => _openChanges(
            orpc,
            onEvent: (_) {
              if (!initialEventSeen.isCompleted) {
                initialEventSeen.complete();
              }
            },
          ),
        );
        addTearDown(live.close);

        final collector = _EventCollector<Map<String, Object?>>();
        final sub = live
            .watch<Map<String, Object?>>(const [counter], () async {
              final result = await _getCounter(orpc, counter);
              fetchCount++;
              if (fetchCount == 2 && !secondFetchDone.isCompleted) {
                secondFetchDone.complete();
              }
              return result;
            })
            .listen(collector.add, onError: collector.addError);
        addTearDown(sub.cancel);

        expect(await collector.waitForCount(1), {'name': counter, 'value': 0});
        await initialEventSeen.future.timeout(const Duration(seconds: 5));
        await secondFetchDone.future.timeout(const Duration(seconds: 5));

        final silentBump = await _bumpCounter(
          orpc,
          counter,
          delta: 5,
          notify: false,
        );
        expect(silentBump, {'name': counter, 'value': 5});
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(collector.events, [
          {'name': counter, 'value': 0},
        ]);
        expect(fetchCount, 2);

        expect(await _notify(orpc, const ['*']), 1);
        expect(await collector.waitForCount(2), {'name': counter, 'value': 5});
        expect(collector.errors, isEmpty);

        await sub.cancel();
        await live.close();
        expect(await server.waitForOpenStreams(0), 0);
      },
    );

    test(
      'two watchers share one server stream and release it on last cancel and close()',
      () async {
        const counterA = 'live_conformance_shared_a';
        const counterB = 'live_conformance_shared_b';
        const counterC = 'live_conformance_shared_c';

        final baseline = await server.waitForOpenStreams(0);
        expect(baseline, 0);

        final live = LiveQueries(changes: () => _openChanges(orpc));
        addTearDown(live.close);

        final collectorA = _EventCollector<Map<String, Object?>>();
        final collectorB = _EventCollector<Map<String, Object?>>();

        final subA = live
            .watch<Map<String, Object?>>(const [
              counterA,
            ], () => _getCounter(orpc, counterA))
            .listen(collectorA.add, onError: collectorA.addError);
        final subB = live
            .watch<Map<String, Object?>>(const [
              counterB,
            ], () => _getCounter(orpc, counterB))
            .listen(collectorB.add, onError: collectorB.addError);

        expect(await collectorA.waitForCount(1), {
          'name': counterA,
          'value': 0,
        });
        expect(await collectorB.waitForCount(1), {
          'name': counterB,
          'value': 0,
        });
        expect(await server.waitForOpenStreams(baseline + 1), baseline + 1);

        // Cancelling the first watcher keeps the shared stream open.
        await subA.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(await server.openStreamsCount(), baseline + 1);

        await _bumpCounter(orpc, counterB);
        expect(await collectorB.waitForCount(2), {
          'name': counterB,
          'value': 1,
        });

        // Cancelling the last watcher closes the server stream.
        await subB.cancel();
        expect(await server.waitForOpenStreams(baseline), baseline);

        // A later watcher opens a new stream; close() tears it down again.
        final collectorC = _EventCollector<Map<String, Object?>>();
        final doneC = Completer<void>();
        live
            .watch<Map<String, Object?>>(const [
              counterC,
            ], () => _getCounter(orpc, counterC))
            .listen(
              collectorC.add,
              onError: collectorC.addError,
              onDone: doneC.complete,
            );

        expect(await collectorC.waitForCount(1), {
          'name': counterC,
          'value': 0,
        });
        expect(await server.waitForOpenStreams(baseline + 1), baseline + 1);

        await live.close();
        await doneC.future.timeout(const Duration(seconds: 5));
        expect(await server.waitForOpenStreams(baseline), baseline);
        expect(
          () => live
              .watch<Map<String, Object?>>(const [
                counterC,
              ], () => _getCounter(orpc, counterC))
              .listen((_) {}),
          throwsStateError,
        );
        expect(collectorA.errors, isEmpty);
        expect(collectorB.errors, isEmpty);
        expect(collectorC.errors, isEmpty);
      },
    );

    test(
      'pause() closes server stream and resume() reopens it and picks up missed changes',
      () async {
        const counter = 'live_conformance_pause_resume';
        final baseline = await server.waitForOpenStreams(0);
        expect(baseline, 0);

        final live = LiveQueries(changes: () => _openChanges(orpc));
        addTearDown(live.close);

        final collector = _EventCollector<Map<String, Object?>>();
        final sub = live
            .watch<Map<String, Object?>>(const [
              counter,
            ], () => _getCounter(orpc, counter))
            .listen(collector.add, onError: collector.addError);
        addTearDown(sub.cancel);

        expect(await collector.waitForCount(1), {'name': counter, 'value': 0});
        expect(await server.waitForOpenStreams(baseline + 1), baseline + 1);

        live.pause();
        expect(await server.waitForOpenStreams(baseline), baseline);

        final whilePaused = await _bumpCounter(orpc, counter, delta: 4);
        expect(whilePaused, {'name': counter, 'value': 4});
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(collector.events, [
          {'name': counter, 'value': 0},
        ]);

        live.resume();
        expect(await collector.waitForCount(2), {'name': counter, 'value': 4});
        expect(await server.waitForOpenStreams(baseline + 1), baseline + 1);

        final afterResume = await _bumpCounter(orpc, counter);
        expect(afterResume, {'name': counter, 'value': 5});
        expect(await collector.waitForCount(3), {'name': counter, 'value': 5});
        expect(collector.errors, isEmpty);

        await sub.cancel();
        await live.close();
        expect(await server.waitForOpenStreams(baseline), baseline);
      },
    );
  });
}
