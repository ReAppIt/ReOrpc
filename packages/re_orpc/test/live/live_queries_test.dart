import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/live/live_queries.dart';
import 'package:test/test.dart';

final class _FakeChangesSource {
  final List<StreamController<Iterable<String>>> controllers = [];
  final List<bool> cancelled = [];
  int openCount = 0;

  Stream<Iterable<String>> open() {
    final index = openCount++;
    late final StreamController<Iterable<String>> controller;
    controller = StreamController<Iterable<String>>(
      onCancel: () {
        cancelled[index] = true;
      },
    );
    controllers.add(controller);
    cancelled.add(false);
    return controller.stream;
  }

  StreamController<Iterable<String>> get latest => controllers.last;
}

void main() {
  group('watch basics and deduplication', () {
    test(
      'does nothing until listened to, is single-subscription, and fetches on listen',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          var fetchCalls = 0;
          final live = LiveQueries(changes: source.open);

          final stream = live.watch<int>(const ['items'], () async {
            fetchCalls++;
            return 10;
          });

          expect(stream.isBroadcast, isFalse);
          expect(source.openCount, 0);
          expect(fetchCalls, 0);

          final values = <int>[];
          final sub = stream.listen(values.add);
          async.flushMicrotasks();

          expect(source.openCount, 1);
          expect(fetchCalls, 1);
          expect(values, [10]);
          expect(() => stream.listen((_) {}), throwsStateError);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'emits initial null for nullable type and suppresses duplicate null',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final responses = <int?>[null, null, 7, null, null];
          var index = 0;
          final live = LiveQueries(changes: source.open);

          final values = <int?>[];
          final sub = live
              .watch<int?>(const ['items'], () async => responses[index++])
              .listen(values.add);
          async.flushMicrotasks();
          expect(values, [null]);

          // First event refetches; still null so deduplicated.
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(values, [null]);

          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(values, [null, 7]);

          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(values, [null, 7, null]);

          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(values, [null, 7, null]);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'deduplicates nested maps, lists, and sets with DeepCollectionEquality',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final payloads = <Map<String, Object?>>[
            {
              'meta': {'a': 1, 'b': 2},
              'list': [1, 2],
              'tags': {'x', 'y'},
            },
            // Same deep contents with different map key and set iteration order.
            {
              'tags': {'y', 'x'},
              'list': [1, 2],
              'meta': {'b': 2, 'a': 1},
            },
            // Different list order -> should emit.
            {
              'meta': {'a': 1, 'b': 2},
              'list': [2, 1],
              'tags': {'x', 'y'},
            },
            // Different set element -> should emit.
            {
              'meta': {'a': 1, 'b': 2},
              'list': [2, 1],
              'tags': {'x', 'z'},
            },
          ];
          var index = 0;
          final live = LiveQueries(changes: source.open);

          final emitted = <Map<String, Object?>>[];
          final sub = live
              .watch<Map<String, Object?>>(const [
                'board',
              ], () async => payloads[index++])
              .listen(emitted.add);
          async.flushMicrotasks();

          // First event triggers fetch #2 (equal to #1 -> suppressed).
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(emitted, hasLength(1));

          // Fetch #3 (list order changed -> emits).
          source.latest.add(const ['board']);
          async.flushMicrotasks();
          expect(emitted, hasLength(2));
          expect(emitted.last['list'], [2, 1]);

          // Fetch #4 (set changed -> emits).
          source.latest.add(const ['board']);
          async.flushMicrotasks();
          expect(emitted, hasLength(3));
          expect(emitted.last['tags'], {'x', 'z'});

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'filters namespaces, supports custom allNamespaces, and snapshots input',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open, allNamespaces: 'ALL');

          final inputNamespaces = ['alpha'];
          var alphaFetches = 0;
          var betaFetches = 0;
          final alphaValues = <int>[];
          final betaValues = <int>[];

          final subA = live
              .watch<int>(inputNamespaces, () async => ++alphaFetches)
              .listen(alphaValues.add);
          // Mutating the caller's list must not alter subscribed namespaces.
          inputNamespaces.add('beta');

          final subB = live
              .watch<int>(const ['beta'], () async => ++betaFetches)
              .listen(betaValues.add);
          async.flushMicrotasks();

          // Initial event refetches both.
          source.latest.add(const ['init']);
          async.flushMicrotasks();
          expect(alphaValues, [1, 2]);
          expect(betaValues, [1, 2]);

          // Default '*' does not match when allNamespaces is 'ALL'.
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(alphaFetches, 2);
          expect(betaFetches, 2);

          // Single-pass lazy iterable matching only beta.
          var iteratorPasses = 0;
          Iterable<String> lazyNamespaces() sync* {
            iteratorPasses++;
            yield 'beta';
          }

          source.latest.add(lazyNamespaces());
          async.flushMicrotasks();
          expect(iteratorPasses, 1);
          expect(alphaFetches, 2);
          expect(betaFetches, 3);

          // Custom allNamespaces matches both watchers.
          source.latest.add(const ['ALL']);
          async.flushMicrotasks();
          expect(alphaFetches, 3);
          expect(betaFetches, 4);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('two watchers on overlapping namespaces refetch accurately', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);

        var countA = 0;
        var countB = 0;
        final valuesA = <int>[];
        final valuesB = <int>[];

        final subA = live
            .watch<int>(const ['users', 'shared'], () async => ++countA)
            .listen(valuesA.add);
        final subB = live
            .watch<int>(const ['posts', 'shared'], () async => ++countB)
            .listen(valuesB.add);
        async.flushMicrotasks();

        // Consume first event.
        source.latest.add(const ['*']);
        async.flushMicrotasks();
        expect(valuesA, [1, 2]);
        expect(valuesB, [1, 2]);

        source.latest.add(const ['users']);
        async.flushMicrotasks();
        expect(valuesA, [1, 2, 3]);
        expect(valuesB, [1, 2]);

        source.latest.add(const ['posts']);
        async.flushMicrotasks();
        expect(valuesA, [1, 2, 3]);
        expect(valuesB, [1, 2, 3]);

        source.latest.add(const ['shared']);
        async.flushMicrotasks();
        expect(valuesA, [1, 2, 3, 4]);
        expect(valuesB, [1, 2, 3, 4]);

        source.latest.add(const ['unrelated']);
        async.flushMicrotasks();
        expect(countA, 4);
        expect(countB, 4);

        unawaited(subA.cancel());
        unawaited(subB.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('fetch serialization and coalescing', () {
    test('one change during a fetch triggers one follow-up fetch after it', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        final completers = <Completer<int>>[];

        final values = <int>[];
        final sub = live
            .watch<int>(const ['items'], () {
              final completer = Completer<int>();
              completers.add(completer);
              return completer.future;
            })
            .listen(values.add);
        async.flushMicrotasks();

        // Consume initial event while fetch #1 is still in flight.
        expect(completers, hasLength(1));
        source.latest.add(const ['*']);
        async.flushMicrotasks();
        expect(completers, hasLength(1));

        completers[0].complete(1);
        async.flushMicrotasks();
        expect(values, [1]);
        expect(completers, hasLength(2));

        completers[1].complete(2);
        async.flushMicrotasks();
        expect(values, [1, 2]);
        expect(completers, hasLength(2));

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'several changes during one fetch coalesce into exactly one more fetch',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];

          final values = <int>[];
          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add);
          async.flushMicrotasks();

          // Finish initial fetch and consume first event.
          completers[0].complete(1);
          async.flushMicrotasks();
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          completers[1].complete(1);
          async.flushMicrotasks();
          expect(values, [1]);
          expect(completers, hasLength(2));

          // Trigger fetch #3, then fire four more changes while it is in flight.
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(completers, hasLength(3));

          source.latest.add(const ['items']);
          source.latest.add(const ['*']);
          source.latest.add(const ['items']);
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(completers, hasLength(3));

          completers[2].complete(2);
          async.flushMicrotasks();
          expect(values, [1, 2]);
          expect(completers, hasLength(4));

          // A new change during fetch #4 queues fetch #5.
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(completers, hasLength(4));

          completers[3].complete(3);
          async.flushMicrotasks();
          expect(values, [1, 2, 3]);
          expect(completers, hasLength(5));

          completers[4].complete(4);
          async.flushMicrotasks();
          expect(values, [1, 2, 3, 4]);
          expect(completers, hasLength(5));

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );
  });

  group('fetch errors', () {
    test(
      'emits fetch error without ending stream and preserves last emitted value for dedup',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          var call = 0;

          final values = <int>[];
          final errors = <Object>[];
          var done = false;

          final sub = live
              .watch<int>(const ['items'], () {
                call++;
                if (call == 1) {
                  return Future<int>.value(10);
                }
                if (call == 2) {
                  return Future<int>.error(FormatException('async fail'));
                }
                if (call == 3) {
                  throw StateError('sync fail');
                }
                if (call == 4) {
                  return Future<int>.value(10);
                }
                return Future<int>.value(20);
              })
              .listen(
                values.add,
                onError: errors.add,
                onDone: () => done = true,
              );
          async.flushMicrotasks();
          expect(values, [10]);
          expect(errors, isEmpty);

          // Call #2 fails asynchronously.
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(errors, [isA<FormatException>()]);
          expect(done, isFalse);

          // Call #3 throws synchronously.
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(errors, [isA<FormatException>(), isA<StateError>()]);
          expect(done, isFalse);

          // Call #4 returns 10 again -> matches last emitted value -> suppressed.
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(values, [10]);

          // Call #5 returns 20 -> emits.
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          expect(values, [10, 20]);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('cancelOnError cancels watcher and skips queued refetch', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        final completers = <Completer<int>>[];
        final errors = <Object>[];

        live
            .watch<int>(const ['items'], () {
              final completer = Completer<int>();
              completers.add(completer);
              return completer.future;
            })
            .listen((_) {}, onError: errors.add, cancelOnError: true);
        async.flushMicrotasks();

        // Queue a refetch while initial fetch is in flight.
        source.latest.add(const ['*']);
        async.flushMicrotasks();

        completers[0].completeError(Exception('boom'));
        async.flushMicrotasks();

        expect(errors, hasLength(1));
        expect(completers, hasLength(1));
        expect(source.cancelled[0], isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'initial fetch failure leaves baseline unset and does not disturb sibling watchers',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          var callA = 0;

          final valuesA = <int?>[];
          final errorsA = <Object>[];
          final valuesB = <int>[];

          final subA = live
              .watch<int?>(const ['a'], () async {
                callA++;
                if (callA == 1) {
                  throw Exception('initial fail');
                }
                return null;
              })
              .listen(valuesA.add, onError: errorsA.add);
          final subB = live
              .watch<int>(const ['b'], () async => 5)
              .listen(valuesB.add);
          async.flushMicrotasks();

          expect(errorsA, hasLength(1));
          expect(valuesA, isEmpty);
          expect(valuesB, [5]);

          // First event refetches A -> null is emitted because nothing was emitted yet.
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(valuesA, [null]);
          expect(valuesB, [5]);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );
  });

  group('shared changes stream and first event', () {
    test(
      'opens on first watcher, shares across watchers, closes on last cancel, and reopens',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);

          expect(source.openCount, 0);

          final sub1 = live
              .watch<int>(const ['a'], () async => 1)
              .listen((_) {});
          async.flushMicrotasks();
          expect(source.openCount, 1);
          expect(source.cancelled[0], isFalse);

          final sub2 = live
              .watch<int>(const ['b'], () async => 2)
              .listen((_) {});
          async.flushMicrotasks();
          expect(source.openCount, 1);

          unawaited(sub1.cancel());
          async.flushMicrotasks();
          expect(source.cancelled[0], isFalse);

          unawaited(sub2.cancel());
          async.flushMicrotasks();
          expect(source.cancelled[0], isTrue);

          final sub3 = live
              .watch<int>(const ['c'], () async => 3)
              .listen((_) {});
          async.flushMicrotasks();
          expect(source.openCount, 2);
          expect(source.cancelled[1], isFalse);

          unawaited(sub3.cancel());
          async.flushMicrotasks();
          expect(source.cancelled[1], isTrue);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'first event of every connection refetches every watcher regardless of namespaces',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(
            changes: source.open,
            reconnectDelay: (_) => const Duration(seconds: 1),
          );

          var fetchesA = 0;
          var fetchesB = 0;
          final subA = live
              .watch<int>(const ['a'], () async => ++fetchesA)
              .listen((_) {});
          final subB = live
              .watch<int>(const ['b'], () async => ++fetchesB)
              .listen((_) {});
          async.flushMicrotasks();
          expect(fetchesA, 1);
          expect(fetchesB, 1);

          // First event names neither 'a' nor 'b', yet refetches both.
          source.latest.add(const []);
          async.flushMicrotasks();
          expect(fetchesA, 2);
          expect(fetchesB, 2);

          // Second event filters normally.
          source.latest.add(const ['unrelated']);
          async.flushMicrotasks();
          expect(fetchesA, 2);
          expect(fetchesB, 2);

          // Drop connection and reconnect; first event on new connection refetches both.
          unawaited(source.latest.close());
          async.elapse(const Duration(seconds: 1));
          expect(source.openCount, 2);
          expect(fetchesA, 2);
          expect(fetchesB, 2);

          source.latest.add(const ['other']);
          async.flushMicrotasks();
          expect(fetchesA, 3);
          expect(fetchesB, 3);

          // Next event on the new connection filters normally again.
          source.latest.add(const ['a']);
          async.flushMicrotasks();
          expect(fetchesA, 4);
          expect(fetchesB, 3);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );
  });

  group('reconnection and backoff', () {
    test(
      'default backoff doubles from 1s to 30s cap and resets after an event',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final errors = <Object>[];

          final sub = live
              .watch<int>(const ['items'], () async => 1)
              .listen((_) {}, onError: errors.add);
          async.flushMicrotasks();
          expect(source.openCount, 1);

          final expectedDelays = [1, 2, 4, 8, 16, 30, 30];
          for (var i = 0; i < expectedDelays.length; i++) {
            final seconds = expectedDelays[i];
            final currentCount = source.openCount;
            // Alternate error+close and clean close without ever delivering an event.
            if (i.isEven) {
              source.latest.addError(Exception('drop $i'));
              unawaited(source.latest.close());
            } else {
              unawaited(source.latest.close());
            }
            async.flushMicrotasks();
            expect(source.openCount, currentCount);

            async.elapse(
              Duration(seconds: seconds) - const Duration(milliseconds: 1),
            );
            expect(source.openCount, currentCount);

            async.elapse(const Duration(milliseconds: 1));
            expect(source.openCount, currentCount + 1);
          }

          // Deliver one event to reset attempt counter, then fail again -> 1s delay.
          source.latest.add(const ['items']);
          async.flushMicrotasks();

          final beforeResetDrop = source.openCount;
          source.latest.addError(Exception('drop after healthy'));
          async.flushMicrotasks();

          async.elapse(const Duration(milliseconds: 999));
          expect(source.openCount, beforeResetDrop);
          async.elapse(const Duration(milliseconds: 1));
          expect(source.openCount, beforeResetDrop + 1);

          // Watchers never receive connection errors.
          expect(errors, isEmpty);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('throwing changes factory counts as a failed connection', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final attempts = <int>[];
        var calls = 0;
        var fetchValue = 1;

        final live = LiveQueries(
          changes: () {
            calls++;
            if (calls <= 2) {
              throw StateError('cannot open #$calls');
            }
            return source.open();
          },
          reconnectDelay: (attempt) {
            attempts.add(attempt);
            return Duration(seconds: attempt);
          },
        );

        final values = <int>[];
        final errors = <Object>[];
        final sub = live
            .watch<int>(const ['items'], () async => fetchValue)
            .listen(values.add, onError: errors.add);
        async.flushMicrotasks();

        expect(calls, 1);
        expect(attempts, [1]);
        expect(values, [1]);
        expect(errors, isEmpty);

        async.elapse(const Duration(seconds: 1));
        expect(calls, 2);
        expect(attempts, [1, 2]);

        fetchValue = 2;
        async.elapse(const Duration(seconds: 2));
        expect(calls, 3);
        expect(source.openCount, 1);

        source.latest.add(const ['*']);
        async.flushMicrotasks();
        expect(values, [1, 2]);
        expect(errors, isEmpty);

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'changes stream failing during an in-flight fetch keeps fetch intact',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(
            changes: source.open,
            reconnectDelay: (_) => const Duration(seconds: 2),
          );
          final completers = <Completer<int>>[];
          final values = <int>[];
          final errors = <Object>[];

          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add, onError: errors.add);
          async.flushMicrotasks();
          expect(completers, hasLength(1));

          // Connection fails while fetch #1 is still pending.
          source.latest.addError(Exception('socket reset'));
          async.flushMicrotasks();
          expect(errors, isEmpty);
          expect(source.cancelled[0], isTrue);

          // Fetch #1 still delivers its value.
          completers[0].complete(1);
          async.flushMicrotasks();
          expect(values, [1]);

          // Reconnect fires, first event refetches.
          async.elapse(const Duration(seconds: 2));
          expect(source.openCount, 2);
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(completers, hasLength(2));

          completers[1].complete(2);
          async.flushMicrotasks();
          expect(values, [1, 2]);
          expect(errors, isEmpty);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'watcher listened to during reconnect delay fetches immediately and shares scheduled reconnect',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(
            changes: source.open,
            reconnectDelay: (_) => const Duration(seconds: 4),
          );

          var aVal = 1;
          var bVal = 10;
          final valuesA = <int>[];
          final valuesB = <int>[];

          final subA = live
              .watch<int>(const ['a'], () async => aVal)
              .listen(valuesA.add);
          async.flushMicrotasks();
          expect(valuesA, [1]);

          // Fail connection -> enters 4s reconnect delay.
          source.latest.addError(Exception('offline'));
          async.flushMicrotasks();
          expect(source.openCount, 1);

          // Halfway through the delay, start watcher B.
          async.elapse(const Duration(seconds: 2));
          final subB = live
              .watch<int>(const ['b'], () async => bVal)
              .listen(valuesB.add);
          async.flushMicrotasks();

          // Watcher B fetches immediately, but no premature second changes stream opens.
          expect(valuesB, [10]);
          expect(source.openCount, 1);

          // Remaining 2s elapse -> reconnect opens once, first event refetches both.
          aVal = 2;
          bVal = 20;
          async.elapse(const Duration(seconds: 2));
          expect(source.openCount, 2);

          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(valuesA, [1, 2]);
          expect(valuesB, [10, 20]);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'cancelling last watcher during reconnect delay cancels timer and resets attempts',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final attempts = <int>[];
          final live = LiveQueries(
            changes: source.open,
            reconnectDelay: (attempt) {
              attempts.add(attempt);
              return const Duration(seconds: 5);
            },
          );

          final sub1 = live
              .watch<int>(const ['a'], () async => 1)
              .listen((_) {});
          async.flushMicrotasks();

          source.latest.addError(Exception('drop'));
          async.flushMicrotasks();
          expect(attempts, [1]);
          expect(async.pendingTimers, hasLength(1));

          unawaited(sub1.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);

          async.elapse(const Duration(seconds: 10));
          expect(source.openCount, 1);

          // New watcher opens immediately and starts backoff fresh at attempt 1.
          final sub2 = live
              .watch<int>(const ['a'], () async => 1)
              .listen((_) {});
          async.flushMicrotasks();
          expect(source.openCount, 2);

          source.latest.addError(Exception('drop again'));
          async.flushMicrotasks();
          expect(attempts, [1, 1]);

          unawaited(sub2.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('negative reconnectDelay is clamped to zero', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(
          changes: source.open,
          reconnectDelay: (_) => const Duration(seconds: -5),
        );

        final sub = live.watch<int>(const ['a'], () async => 1).listen((_) {});
        async.flushMicrotasks();

        source.latest.addError(Exception('drop'));
        async.flushMicrotasks();
        expect(source.openCount, 1);

        async.elapse(Duration.zero);
        expect(source.openCount, 2);

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('global pause and resume', () {
    test(
      'pause closes stream, ignores in-flight fetch settlement, and resume reopens and refetches',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];
          final values = <int>[];
          final errors = <Object>[];

          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add, onError: errors.add);
          async.flushMicrotasks();

          completers[0].complete(1);
          async.flushMicrotasks();
          expect(values, [1]);

          // Start a second fetch, then pause while it is in flight.
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(completers, hasLength(2));

          live.pause();
          // Second pause is idempotent.
          live.pause();
          async.flushMicrotasks();
          expect(source.cancelled[0], isTrue);

          // In-flight fetch settles while paused -> emits nothing and keeps baseline at 1.
          completers[1].complete(2);
          async.flushMicrotasks();
          expect(values, [1]);
          expect(completers, hasLength(2));

          // Resume reopens stream and refetches; returning 2 now emits because 2 was never emitted.
          live.resume();
          // Second resume is idempotent.
          live.resume();
          async.flushMicrotasks();
          expect(source.openCount, 2);
          expect(completers, hasLength(3));

          completers[2].complete(2);
          async.flushMicrotasks();
          expect(values, [1, 2]);
          expect(errors, isEmpty);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'in-flight fetch error while paused is discarded and quick resume runs fresh fetch after it settles',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];
          final values = <int>[];
          final errors = <Object>[];

          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add, onError: errors.add);
          async.flushMicrotasks();
          expect(completers, hasLength(1));

          // Pause then immediately resume while fetch #1 is still in flight.
          live.pause();
          live.resume();
          async.flushMicrotasks();

          // One fetch at a time: fetch #2 does not start until fetch #1 settles.
          expect(completers, hasLength(1));

          // Fetch #1 fails (e.g. backgrounded socket error) -> ignored, fetch #2 starts.
          completers[0].completeError(Exception('socket killed in background'));
          async.flushMicrotasks();
          expect(errors, isEmpty);
          expect(completers, hasLength(2));

          completers[1].complete(42);
          async.flushMicrotasks();
          expect(values, [42]);
          expect(errors, isEmpty);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'pause cancels pending reconnect timer and listener added while paused waits for resume',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(
            changes: source.open,
            reconnectDelay: (_) => const Duration(seconds: 5),
          );

          final subA = live
              .watch<int>(const ['a'], () async => 1)
              .listen((_) {});
          async.flushMicrotasks();

          source.latest.addError(Exception('drop'));
          async.flushMicrotasks();
          expect(async.pendingTimers, hasLength(1));

          live.pause();
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);

          // Adding watcher B while paused does not fetch or open changes.
          var bFetches = 0;
          final valuesB = <int>[];
          final subB = live
              .watch<int>(const ['b'], () async => ++bFetches)
              .listen(valuesB.add);
          async.flushMicrotasks();
          expect(bFetches, 0);
          expect(source.openCount, 1);

          async.elapse(const Duration(seconds: 10));
          expect(source.openCount, 1);

          // Resume immediately opens stream and fetches B.
          live.resume();
          async.flushMicrotasks();
          expect(source.openCount, 2);
          expect(bFetches, 1);
          expect(valuesB, [1]);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('pause starts the reconnect backoff again', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final attempts = <int>[];
        final live = LiveQueries(
          changes: source.open,
          reconnectDelay: (attempt) {
            attempts.add(attempt);
            return const Duration(seconds: 1);
          },
        );

        final sub = live.watch<int>(const ['a'], () async => 1).listen((_) {});
        async.flushMicrotasks();

        source.latest.addError(Exception('drop'));
        async.elapse(const Duration(seconds: 1));
        source.latest.addError(Exception('drop'));
        async.flushMicrotasks();
        expect(attempts, [1, 2]);

        live.pause();
        live.resume();
        async.flushMicrotasks();
        source.latest.addError(Exception('drop'));
        async.flushMicrotasks();
        expect(attempts, [1, 2, 1]);

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'a pause inside the changes function cancels the stream it returns',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          var pauseOnOpen = true;
          late final LiveQueries live;
          live = LiveQueries(
            changes: () {
              final stream = source.open();
              if (pauseOnOpen) {
                live.pause();
              }
              return stream;
            },
          );

          var fetches = 0;
          final sub = live
              .watch<int>(const ['a'], () async => ++fetches)
              .listen((_) {});
          async.flushMicrotasks();
          expect(source.cancelled[0], isTrue);

          pauseOnOpen = false;
          live.resume();
          async.flushMicrotasks();
          expect(source.openCount, 2);
          expect(fetches, 2);

          // The new connection is the live one: its first event refetches.
          source.latest.add(const ['other']);
          async.flushMicrotasks();
          expect(fetches, 3);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(source.cancelled[1], isTrue);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'resume without pause is a no-op and pause/resume with no watchers opens nothing',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);

          live.pause();
          live.resume();
          async.flushMicrotasks();
          expect(source.openCount, 0);

          var fetches = 0;
          final sub = live
              .watch<int>(const ['a'], () async => ++fetches)
              .listen((_) {});
          async.flushMicrotasks();
          expect(fetches, 1);
          expect(source.openCount, 1);

          // Resume while not paused does nothing.
          live.resume();
          async.flushMicrotasks();
          expect(fetches, 1);
          expect(source.openCount, 1);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );
  });

  group('per-watcher subscription pause and resume', () {
    test(
      'paused subscription receives nothing while paused and gets at most one fresh value on resume',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          var serverValue = 1;
          var fetchCalls = 0;

          final values = <int>[];
          final sub = live
              .watch<int>(const ['items'], () async {
                fetchCalls++;
                return serverValue;
              })
              .listen(values.add);
          async.flushMicrotasks();
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(values, [1]);
          expect(fetchCalls, 2);

          sub.pause();
          serverValue = 2;
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          serverValue = 3;
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          serverValue = 4;
          source.latest.add(const ['items']);
          async.flushMicrotasks();

          // No fetches or emissions while paused.
          expect(values, [1]);
          expect(fetchCalls, 2);

          // Resume fetches once and emits only the latest value (no backlog).
          sub.resume();
          async.flushMicrotasks();
          expect(fetchCalls, 3);
          expect(values, [1, 4]);

          // Pausing with no changes does not refetch on resume.
          sub.pause();
          source.latest.add(const ['unrelated']);
          async.flushMicrotasks();
          sub.resume();
          async.flushMicrotasks();
          expect(fetchCalls, 3);
          expect(values, [1, 4]);

          // Pausing when change reverts to same value emits nothing on resume.
          sub.pause();
          serverValue = 5;
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          serverValue = 4;
          source.latest.add(const ['items']);
          async.flushMicrotasks();
          sub.resume();
          async.flushMicrotasks();
          expect(fetchCalls, 4);
          expect(values, [1, 4]);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'pausing during an in-flight fetch discards it and fetches fresh on resume',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];
          final values = <int>[];

          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add);
          async.flushMicrotasks();
          expect(completers, hasLength(1));

          sub.pause();
          completers[0].complete(1);
          async.flushMicrotasks();
          expect(values, isEmpty);

          sub.resume();
          async.flushMicrotasks();
          expect(completers, hasLength(2));

          completers[1].complete(2);
          async.flushMicrotasks();
          expect(values, [2]);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'pausing and resuming before an in-flight fetch settles discards it and refetches once',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];
          final values = <int>[];

          final sub = live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(values.add);
          async.flushMicrotasks();
          expect(completers, hasLength(1));

          sub.pause();
          source.latest.add(const ['items']);
          sub.resume();
          async.flushMicrotasks();

          // One fetch at a time: fetch #2 waits for fetch #1 to settle.
          expect(completers, hasLength(1));

          completers[0].complete(1);
          async.flushMicrotasks();
          expect(values, isEmpty);
          expect(completers, hasLength(2));

          completers[1].complete(2);
          async.flushMicrotasks();
          expect(values, [2]);

          unawaited(sub.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('pausing inside onData and resuming later does not refetch', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        var fetchCalls = 0;
        final values = <int>[];

        late final StreamSubscription<int> sub;
        sub = live.watch<int>(const ['items'], () async => ++fetchCalls).listen(
          (value) {
            values.add(value);
            sub.pause();
          },
        );
        async.flushMicrotasks();
        expect(values, [1]);

        sub.resume();
        async.flushMicrotasks();
        expect(fetchCalls, 1);

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a pause after a failed fetch does not refetch on resume', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        var fetchCalls = 0;
        final errors = <Object>[];

        final sub = live
            .watch<int>(const ['items'], () async {
              fetchCalls++;
              throw Exception('fail');
            })
            .listen((_) {}, onError: errors.add);
        async.flushMicrotasks();
        expect(errors, hasLength(1));

        sub.pause();
        sub.resume();
        async.flushMicrotasks();
        expect(fetchCalls, 1);

        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'locally paused watcher does not block sibling watcher and respects global resume',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          var valA = 1;
          var valB = 10;
          final valuesA = <int>[];
          final valuesB = <int>[];

          final subA = live
              .watch<int>(const ['shared'], () async => valA)
              .listen(valuesA.add);
          final subB = live
              .watch<int>(const ['shared'], () async => valB)
              .listen(valuesB.add);
          async.flushMicrotasks();
          source.latest.add(const ['*']);
          async.flushMicrotasks();
          expect(valuesA, [1]);
          expect(valuesB, [10]);

          subA.pause();
          valA = 2;
          valB = 20;
          source.latest.add(const ['shared']);
          async.flushMicrotasks();
          expect(valuesA, [1]);
          expect(valuesB, [10, 20]);

          // Global pause/resume leaves locally paused subA silent until subA resumes.
          live.pause();
          valA = 3;
          valB = 30;
          live.resume();
          async.flushMicrotasks();
          expect(valuesA, [1]);
          expect(valuesB, [10, 20, 30]);

          subA.resume();
          async.flushMicrotasks();
          expect(valuesA, [1, 3]);

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );
  });

  group('cancel and close', () {
    test(
      'cancelling a watcher drops its in-flight fetch result and errors',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completersA = <Completer<int>>[];
          final completersB = <Completer<int>>[];
          final valuesA = <int>[];
          final errorsB = <Object>[];

          final subA = live
              .watch<int>(const ['a'], () {
                final completer = Completer<int>();
                completersA.add(completer);
                return completer.future;
              })
              .listen(valuesA.add);
          final subB = live
              .watch<int>(const ['b'], () {
                final completer = Completer<int>();
                completersB.add(completer);
                return completer.future;
              })
              .listen((_) {}, onError: errorsB.add);
          async.flushMicrotasks();

          // Queue a follow-up on both before cancelling.
          source.latest.add(const ['*']);
          async.flushMicrotasks();

          unawaited(subA.cancel());
          unawaited(subB.cancel());
          async.flushMicrotasks();
          expect(source.cancelled[0], isTrue);

          completersA[0].complete(99);
          completersB[0].completeError(Exception('late error'));
          async.flushMicrotasks();

          expect(valuesA, isEmpty);
          expect(errorsB, isEmpty);
          expect(completersA, hasLength(1));
          expect(completersB, hasLength(1));
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'close ends all watchers, drops in-flight fetches, rejects later listens, and is idempotent',
      () {
        fakeAsync((async) {
          final source = _FakeChangesSource();
          final live = LiveQueries(changes: source.open);
          final completers = <Completer<int>>[];
          final values = <int>[];
          final errors = <Object>[];
          var done = false;

          final unwatchedBeforeClose = live.watch<int>(const [
            'late',
          ], () async => 1);

          live
              .watch<int>(const ['items'], () {
                final completer = Completer<int>();
                completers.add(completer);
                return completer.future;
              })
              .listen(
                values.add,
                onError: errors.add,
                onDone: () => done = true,
              );
          async.flushMicrotasks();
          expect(completers, hasLength(1));

          var closed = false;
          unawaited(live.close().then((_) => closed = true));
          unawaited(live.close());
          async.flushMicrotasks();

          expect(closed, isTrue);
          expect(done, isTrue);
          expect(source.cancelled[0], isTrue);

          // In-flight fetch settling after close is ignored cleanly.
          completers[0].complete(123);
          async.flushMicrotasks();
          expect(values, isEmpty);
          expect(errors, isEmpty);

          // Listening after close throws StateError for both new and pre-created streams.
          expect(() => unwatchedBeforeClose.listen((_) {}), throwsStateError);
          expect(
            () => live.watch<int>(const ['x'], () async => 1).listen((_) {}),
            throwsStateError,
          );

          // pause/resume after close are no-ops.
          live.pause();
          live.resume();
          async.flushMicrotasks();
          expect(source.openCount, 1);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('a fetch that completes in the same turn as close emits nothing', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        final completer = Completer<int>();
        final values = <int>[];
        var done = false;

        live
            .watch<int>(const ['items'], () => completer.future)
            .listen(values.add, onDone: () => done = true);
        async.flushMicrotasks();

        completer.complete(5);
        unawaited(live.close());
        async.flushMicrotasks();

        expect(values, isEmpty);
        expect(done, isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('close during reconnect delay cancels timer and never reconnects', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(
          changes: source.open,
          reconnectDelay: (_) => const Duration(seconds: 3),
        );
        var done = false;

        live
            .watch<int>(const ['items'], () async => 1)
            .listen((_) {}, onDone: () => done = true);
        async.flushMicrotasks();

        source.latest.addError(Exception('lost'));
        async.flushMicrotasks();
        expect(async.pendingTimers, hasLength(1));

        var closed = false;
        unawaited(live.close().then((_) => closed = true));
        async.flushMicrotasks();

        expect(closed, isTrue);
        expect(done, isTrue);
        expect(async.pendingTimers, isEmpty);

        async.elapse(const Duration(seconds: 10));
        expect(source.openCount, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('close completes even when a watcher subscription is paused', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        var done = false;

        final sub = live
            .watch<int>(const ['items'], () async => 1)
            .listen((_) {}, onDone: () => done = true);
        async.flushMicrotasks();

        sub.pause();

        var closed = false;
        unawaited(live.close().then((_) => closed = true));
        async.flushMicrotasks();

        expect(closed, isTrue);
        expect(source.cancelled[0], isTrue);
        expect(done, isFalse);

        // Resuming the paused subscription delivers its final done event.
        sub.resume();
        async.flushMicrotasks();
        expect(done, isTrue);
        unawaited(sub.cancel());
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('cancelling inside onData skips a queued follow-up fetch', () {
      fakeAsync((async) {
        final source = _FakeChangesSource();
        final live = LiveQueries(changes: source.open);
        final completers = <Completer<int>>[];
        final values = <int>[];

        late StreamSubscription<int> sub;
        sub = live
            .watch<int>(const ['items'], () {
              final completer = Completer<int>();
              completers.add(completer);
              return completer.future;
            })
            .listen((value) {
              values.add(value);
              unawaited(sub.cancel());
            });
        async.flushMicrotasks();

        // Queue a follow-up fetch while initial fetch is in flight.
        source.latest.add(const ['*']);
        async.flushMicrotasks();

        completers[0].complete(7);
        async.flushMicrotasks();

        expect(values, [7]);
        expect(completers, hasLength(1));
        expect(source.cancelled[0], isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a failing cancel of the changes stream is ignored', () {
      fakeAsync((async) {
        final cancelCompleter = Completer<void>();
        final controller = StreamController<Iterable<String>>(
          onCancel: () => cancelCompleter.future,
        );
        final live = LiveQueries(changes: () => controller.stream);

        live.watch<int>(const ['items'], () async => 1).listen((_) {});
        async.flushMicrotasks();

        // close() does not wait for the changes stream to finish cancelling.
        var closed = false;
        unawaited(live.close().then((_) => closed = true));
        async.flushMicrotasks();
        expect(closed, isTrue);

        cancelCompleter.completeError(Exception('teardown error'));
        async.flushMicrotasks();
        unawaited(controller.close());
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
