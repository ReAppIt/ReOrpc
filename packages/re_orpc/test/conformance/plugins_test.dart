@Tags(['conformance'])
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/plugins/retry.dart';
import 'package:re_orpc/src/client/plugins/retry_after.dart';
import 'package:re_orpc/src/client/plugins/timeout.dart';
import 'package:re_orpc/src/client/procedure.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:test/test.dart';

import 'server_helper.dart';

String _formatHttpDate(DateTime utc) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${weekdays[utc.weekday - 1]}, ${two(utc.day)} '
      '${months[utc.month - 1]} ${utc.year} '
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} GMT';
}

void main() {
  late ConformanceServer server;

  setUpAll(() async {
    server = await ConformanceServer.start();
  });

  tearDownAll(() async {
    await server.stop();
  });

  group('RetryLinkPlugin', () {
    late RPCLink link;
    late ORPCClient orpc;

    setUp(() {
      link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [RetryLinkPlugin()],
      );
      orpc = ORPCClient(link);
    });

    tearDown(() => link.close(force: true));

    test(
      'retries transient failures until retry.failThenSucceed succeeds',
      () async {
        final result = await orpc.child('retry').child('failThenSucceed').call(
          const {'key': 'retry-500', 'failCount': 2},
          const ClientOptions(
            context: ClientContext([
              RetryContext(retry: 3, retryDelay: Duration(milliseconds: 10)),
            ]),
          ),
        );

        expect(result, {'key': 'retry-500', 'attempts': 3});
      },
    );

    test('does not retry BAD_REQUEST (400)', () async {
      var retryCount = 0;

      Object? caught;
      try {
        await orpc.child('retry').child('failThenSucceed').call(
          const {'key': 'retry-400', 'failCount': 2, 'code': 'BAD_REQUEST'},
          ClientOptions(
            context: ClientContext([
              RetryContext(
                retry: 3,
                retryDelay: const Duration(milliseconds: 10),
                onRetry: (_) {
                  retryCount++;
                  return null;
                },
              ),
            ]),
          ),
        );
      } on Object catch (error) {
        caught = error;
      }

      expect(retryCount, 0);
      expect(caught, isA<ORPCError>());
      final error = caught! as ORPCError;
      expect(error.code, 'BAD_REQUEST');
      expect(error.data, {'attempt': 1});
    });

    test('retries TIMEOUT (408) and TOO_MANY_REQUESTS (429)', () async {
      final timeoutResult = await orpc
          .child('retry')
          .child('failThenSucceed')
          .call(
            const {'key': 'retry-408', 'failCount': 2, 'code': 'TIMEOUT'},
            const ClientOptions(
              context: ClientContext([
                RetryContext(retry: 3, retryDelay: Duration(milliseconds: 10)),
              ]),
            ),
          );
      expect(timeoutResult, {'key': 'retry-408', 'attempts': 3});

      final rateLimitResult = await orpc
          .child('retry')
          .child('failThenSucceed')
          .call(
            const {
              'key': 'retry-429',
              'failCount': 2,
              'code': 'TOO_MANY_REQUESTS',
            },
            const ClientOptions(
              context: ClientContext([
                RetryContext(retry: 3, retryDelay: Duration(milliseconds: 10)),
              ]),
            ),
          );
      expect(rateLimitResult, {'key': 'retry-429', 'attempts': 3});
    });
  });

  group('RetryAfterLinkPlugin', () {
    late RPCLink link;
    late ORPCClient orpc;

    setUp(() {
      link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [RetryAfterLinkPlugin()],
      );
      orpc = ORPCClient(link);
    });

    tearDown(() => link.close(force: true));

    test('honours retry-after seconds on 429 and 503', () async {
      final stopwatch429 = Stopwatch()..start();
      final res429 = await orpc.child('retry').child('retryAfter').call(const {
        'key': 'ra-429-sec',
        'failCount': 1,
        'status': 'TOO_MANY_REQUESTS',
        'retryAfter': '0.08',
      });
      stopwatch429.stop();

      expect(res429, {'key': 'ra-429-sec', 'attempts': 2});
      expect(
        stopwatch429.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 60)),
      );

      final stopwatch503 = Stopwatch()..start();
      final res503 = await orpc.child('retry').child('retryAfter').call(const {
        'key': 'ra-503-sec',
        'failCount': 2,
        'status': 'SERVICE_UNAVAILABLE',
        'retryAfter': '0.05',
      });
      stopwatch503.stop();

      expect(res503, {'key': 'ra-503-sec', 'attempts': 3});
      expect(
        stopwatch503.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 80)),
      );
    });

    test('honours retry-after HTTP date on 429', () async {
      final retryAt = DateTime.now().toUtc().add(const Duration(seconds: 1));
      final res = await orpc.child('retry').child('retryAfter').call({
        'key': 'ra-429-date',
        'failCount': 1,
        'status': 'TOO_MANY_REQUESTS',
        'retryAfter': _formatHttpDate(retryAt),
      });

      expect(res, {'key': 'ra-429-date', 'attempts': 2});
    });

    test(
      'ignores retry-after on 500, missing header, or invalid header',
      () async {
        final cases = <(String, Map<String, Object?>, String)>[
          (
            '500 with retry-after',
            const {
              'key': 'ra-500-ignored',
              'failCount': 2,
              'status': 'INTERNAL_SERVER_ERROR',
              'retryAfter': '0.05',
            },
            'INTERNAL_SERVER_ERROR',
          ),
          (
            '429 without header',
            const {
              'key': 'ra-429-missing',
              'failCount': 2,
              'status': 'TOO_MANY_REQUESTS',
            },
            'TOO_MANY_REQUESTS',
          ),
          (
            '429 with invalid header',
            const {
              'key': 'ra-429-invalid',
              'failCount': 2,
              'status': 'TOO_MANY_REQUESTS',
              'retryAfter': 'not-a-valid-value',
            },
            'TOO_MANY_REQUESTS',
          ),
        ];

        for (final (label, input, expectedCode) in cases) {
          Object? caught;
          try {
            await orpc.child('retry').child('retryAfter').call(input);
          } on Object catch (error) {
            caught = error;
          }

          expect(caught, isA<ORPCError>(), reason: label);
          final error = caught! as ORPCError;
          expect(error.code, expectedCode, reason: label);
          expect(error.message, 'Retry later (attempt 1)', reason: label);
        }
      },
    );
  });

  group('TimeoutLinkPlugin', () {
    test('aborts retry.slow with TimeoutError at the timeout', () async {
      final link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [
          TimeoutLinkPlugin(timeout: Duration(milliseconds: 120)),
        ],
      );
      addTearDown(() => link.close(force: true));
      final orpc = ORPCClient(link);

      final stopwatch = Stopwatch()..start();
      Object? caught;
      try {
        await orpc.child('retry').child('slow').call(const {'delayMs': 5000});
      } on Object catch (error) {
        caught = error;
      }
      stopwatch.stop();

      expect(
        caught,
        isA<TimeoutError>().having(
          (e) => e.message,
          'message',
          'Request timed out after 120ms',
        ),
      );
      expect(caught, isNot(isA<DioException>()));
      expect(
        stopwatch.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 90)),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('still honours caller CancelToken before timeout', () async {
      final link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [TimeoutLinkPlugin(timeout: Duration(seconds: 5))],
      );
      addTearDown(() => link.close(force: true));
      final orpc = ORPCClient(link);

      final token = CancelToken();
      final stopwatch = Stopwatch()..start();
      final future = orpc.child('retry').child('slow').call(const {
        'delayMs': 5000,
      }, ClientOptions(signal: token));

      await Future<void>.delayed(const Duration(milliseconds: 60));
      token.cancel('caller cancelled');

      await expectLater(
        future,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('applies a single timeout across retries', () async {
      final link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [
          TimeoutLinkPlugin(timeout: Duration(milliseconds: 150)),
          RetryLinkPlugin(
            defaults: RetryContext(
              retry: 5,
              retryDelay: Duration(milliseconds: 80),
            ),
          ),
        ],
      );
      addTearDown(() => link.close(force: true));
      final orpc = ORPCClient(link);

      final stopwatch = Stopwatch()..start();
      Object? caught;
      try {
        await orpc.child('retry').child('failThenSucceed').call(const {
          'key': 'timeout-across-retries',
          'failCount': 10,
        });
      } on Object catch (error) {
        caught = error;
      }
      stopwatch.stop();

      expect(
        caught,
        isA<TimeoutError>().having(
          (e) => e.message,
          'message',
          'Request timed out after 150ms',
        ),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 350)));
    });
  });

  group('streams.resumable with RetryLinkPlugin', () {
    late RPCLink link;
    late ORPCClient orpc;

    setUp(() {
      link = RPCLink(
        origin: server.origin,
        url: '/rpc',
        plugins: const [RetryLinkPlugin()],
      );
      orpc = ORPCClient(link);
    });

    tearDown(() => link.close(force: true));

    test(
      'delivers every event once in order across break and reports resume in returnValue',
      () async {
        final startCount = await server.openStreamsCount();

        final stream =
            streamProcedure<Map<String, Object?>, Map<String, Object?>>(
              orpc,
              const ['streams', 'resumable'],
              const {
                'key': 'resumable-full',
                'total': 5,
                'failAfter': 2,
                'retryMs': 20,
              },
              (v) => v! as Map<String, Object?>,
              (v) => v! as Map<String, Object?>,
              const ClientOptions(
                context: ClientContext([RetryContext(retry: 3)]),
              ),
            );

        final events = await stream.toList();
        expect(events, hasLength(5));

        for (var i = 0; i < 5; i++) {
          final seq = i + 1;
          expectDeepEqual(events[i], {
            'seq': seq,
            'at': DateTime.utc(1970, 1, 1, 0, 0, seq),
          });
          expect(getEventMeta(events[i]), EventMeta(id: '$seq', retry: 20));
        }

        expect(await stream.returnValue, {'resumedFrom': '2', 'delivered': 3});
        expect(await server.waitForOpenStreams(startCount), startCount);
      },
    );

    test(
      'cancelling after reconnect returns /plain/open-streams to starting count',
      () async {
        final startCount = await server.openStreamsCount();

        final stream =
            streamProcedure<Map<String, Object?>, Map<String, Object?>>(
              orpc,
              const ['streams', 'resumable'],
              const {
                'key': 'resumable-cancel-after-reconnect',
                'total': 20,
                'failAfter': 2,
                'retryMs': 20,
              },
              (v) => v! as Map<String, Object?>,
              (v) => v! as Map<String, Object?>,
              const ClientOptions(
                context: ClientContext([RetryContext(retry: 3)]),
              ),
            );

        final received = <int>[];
        final resumedArrived = Completer<void>();
        final sub = stream.listen((event) {
          final seq = event['seq']! as int;
          received.add(seq);
          if (seq == 3 && !resumedArrived.isCompleted) {
            resumedArrived.complete();
          }
        });

        await resumedArrived.future;
        expect(received.take(3), [1, 2, 3]);

        await sub.cancel();
        await expectLater(stream.returnValue, throwsStateError);
        expect(await server.waitForOpenStreams(startCount), startCount);
      },
    );

    test(
      'cancelling during retry delay aborts reconnect and keeps /plain/open-streams clean',
      () async {
        final startCount = await server.openStreamsCount();
        final retryStarted = Completer<void>();

        final stream =
            streamProcedure<Map<String, Object?>, Map<String, Object?>>(
              orpc,
              const ['streams', 'resumable'],
              const {
                'key': 'resumable-cancel-during-delay',
                'total': 5,
                'failAfter': 1,
                'retryMs': 5000,
              },
              (v) => v! as Map<String, Object?>,
              (v) => v! as Map<String, Object?>,
              ClientOptions(
                context: ClientContext([
                  RetryContext(
                    retry: 3,
                    onRetry: (_) {
                      if (!retryStarted.isCompleted) {
                        retryStarted.complete();
                      }
                      return null;
                    },
                  ),
                ]),
              ),
            );

        final received = <int>[];
        final sub = stream.listen(
          (event) => received.add(event['seq']! as int),
        );

        await retryStarted.future;
        expect(received, [1]);

        final stopwatch = Stopwatch()..start();
        await sub.cancel();
        stopwatch.stop();

        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
        await expectLater(stream.returnValue, throwsStateError);
        expect(await server.waitForOpenStreams(startCount), startCount);
      },
    );
  });
}
