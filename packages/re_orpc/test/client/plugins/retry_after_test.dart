import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/plugins/retry_after.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _FakeCodec implements StandardLinkCodec {
  _FakeCodec({
    FutureOr<StandardRequest> Function(
      Object? input,
      List<String> path,
      ClientOptions options,
    )?
    onEncode,
  }) : _onEncode = onEncode;

  final FutureOr<StandardRequest> Function(
    Object? input,
    List<String> path,
    ClientOptions options,
  )?
  _onEncode;

  @override
  FutureOr<StandardRequest> encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  ) {
    if (_onEncode != null) {
      return _onEncode(input, path, options);
    }
    return StandardRequest(
      method: 'POST',
      url: '/test',
      headers: const {},
      body: undefined,
      signal: options.signal,
    );
  }

  @override
  Future<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  ) async => StandardLinkCodecOutput(await response.resolveBody());
}

final class _FakeTransport implements StandardLinkTransport {
  _FakeTransport(this._onSend);

  final Future<StandardLazyResponse> Function(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  )
  _onSend;

  final List<(StandardRequest, List<String>, ClientOptions)> sendCalls = [];

  @override
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  ) {
    sendCalls.add((request, path, options));
    return _onSend(request, path, options);
  }
}

final class _Tag {
  const _Tag(this.value);
  final String value;
}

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
  group('RetryAfterLinkPlugin', () {
    test('exposes upstream plugin name and ordering', () {
      const plugin = RetryAfterLinkPlugin();
      expect(plugin.name, '~retry-after');
      expect(plugin.before, isEmpty);
      expect(plugin.after, isEmpty);
    });

    group('core behavior', () {
      for (final status in [429, 503]) {
        test('retries on $status with retry-after header and succeeds', () {
          fakeAsync((async) {
            final codec = _FakeCodec();
            var calls = 0;
            final transport = _FakeTransport((_, _, _) async {
              calls++;
              if (calls == 1) {
                return StandardLazyResponse(
                  status: status,
                  headers: const {
                    'retry-after': ['2'],
                  },
                  resolveBody: ([_]) async => 'rate limited',
                );
              }
              return StandardLazyResponse(
                status: 200,
                headers: const {},
                resolveBody: ([_]) async => 'success',
              );
            });

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then((v) => result = v),
            );

            async.elapse(const Duration(milliseconds: 1999));
            expect(transport.sendCalls, hasLength(1));

            async.elapse(const Duration(milliseconds: 1));
            expect(result, 'success');
            expect(transport.sendCalls, hasLength(2));
            expect(async.pendingTimers, isEmpty);
          });
        });
      }

      test(
        'does not retry without retry-after header or on non-retryable status',
        () {
          final cases = <(int, StandardHeaders, String)>[
            (200, const {}, 'success'),
            (429, const {}, 'rate limited'),
            (
              500,
              const {
                'retry-after': ['1'],
              },
              'internal error',
            ),
          ];

          for (final (status, headers, body) in cases) {
            fakeAsync((async) {
              final codec = _FakeCodec();
              final transport = _FakeTransport(
                (_, _, _) async => StandardLazyResponse(
                  status: status,
                  headers: headers,
                  resolveBody: ([_]) async => body,
                ),
              );
              final link = StandardLink(
                codec,
                transport,
                options: const StandardLinkOptions(
                  plugins: [RetryAfterLinkPlugin()],
                ),
              );

              Object? result;
              unawaited(
                link
                    .call(const ['test'], 'input', const ClientOptions())
                    .then((v) => result = v),
              );

              async.flushTimers();
              expect(result, body);
              expect(transport.sendCalls, hasLength(1));
              expect(async.pendingTimers, isEmpty);
            });
          }
        },
      );
    });

    group('retry-after parsing', () {
      test('parses seconds, whitespace, fractional, and negative values', () {
        final cases = <(String, Duration)>[
          ('3', const Duration(seconds: 3)),
          ('  2  ', const Duration(seconds: 2)),
          ('0.5', const Duration(milliseconds: 500)),
          ('-5', Duration.zero),
        ];

        for (final (header, expectedDelay) in cases) {
          fakeAsync((async) {
            final codec = _FakeCodec();
            var calls = 0;
            final transport = _FakeTransport((_, _, _) async {
              calls++;
              if (calls == 1) {
                return StandardLazyResponse(
                  status: 429,
                  headers: {
                    'retry-after': [header],
                  },
                  resolveBody: ([_]) async => 'rate limited',
                );
              }
              return StandardLazyResponse(
                status: 200,
                headers: const {},
                resolveBody: ([_]) async => 'success',
              );
            });

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then((v) => result = v),
            );

            if (expectedDelay > Duration.zero) {
              async.elapse(expectedDelay - const Duration(milliseconds: 1));
              expect(transport.sendCalls, hasLength(1));
              async.elapse(const Duration(milliseconds: 1));
            } else {
              async.elapse(Duration.zero);
            }

            expect(result, 'success');
            expect(transport.sendCalls, hasLength(2));
            expect(async.pendingTimers, isEmpty);
          });
        }
      });

      test(
        'parses HTTP dates (IMF-fixdate, RFC 850, asctime, ISO-8601) via clock',
        () {
          final baseTime = DateTime.utc(2026, 12, 18, 12, 0, 0);
          final formats = <(String, String, Duration)>[
            (
              'IMF-fixdate',
              _formatHttpDate(baseTime.add(const Duration(seconds: 5))),
              const Duration(seconds: 5),
            ),
            (
              'RFC 850 future',
              'Friday, 18-Dec-26 12:00:04 GMT',
              const Duration(seconds: 4),
            ),
            (
              'asctime future',
              'Fri Dec 18 12:00:03 2026',
              const Duration(seconds: 3),
            ),
            (
              'ISO-8601 future',
              '2026-12-18T12:00:02Z',
              const Duration(seconds: 2),
            ),
            ('past HTTP date', 'Sun, 06 Nov 1994 08:49:37 GMT', Duration.zero),
            ('past RFC 850', 'Sunday, 06-Nov-94 08:49:37 GMT', Duration.zero),
          ];

          for (final (label, header, expectedDelay) in formats) {
            fakeAsync((async) {
              final codec = _FakeCodec();
              var calls = 0;
              final transport = _FakeTransport((_, _, _) async {
                calls++;
                if (calls == 1) {
                  return StandardLazyResponse(
                    status: 429,
                    headers: {
                      'retry-after': [header],
                    },
                    resolveBody: ([_]) async => 'rate limited',
                  );
                }
                return StandardLazyResponse(
                  status: 200,
                  headers: const {},
                  resolveBody: ([_]) async => 'success',
                );
              });

              final link = StandardLink(
                codec,
                transport,
                options: const StandardLinkOptions(
                  plugins: [RetryAfterLinkPlugin()],
                ),
              );

              Object? result;
              unawaited(
                link
                    .call(const ['test'], 'input', const ClientOptions())
                    .then((v) => result = v),
              );

              if (expectedDelay > Duration.zero) {
                async.elapse(expectedDelay - const Duration(milliseconds: 1));
                expect(transport.sendCalls, hasLength(1), reason: label);
                async.elapse(const Duration(milliseconds: 1));
              } else {
                async.elapse(Duration.zero);
              }

              expect(result, 'success', reason: label);
              expect(transport.sendCalls, hasLength(2), reason: label);
              expect(async.pendingTimers, isEmpty, reason: label);
            }, initialTime: baseTime);
          }
        },
      );

      test('uses live clock time when computing HTTP date delay', () {
        final baseTime = DateTime.utc(2026, 12, 18, 12, 0, 0);
        fakeAsync((async) {
          final codec = _FakeCodec();
          var calls = 0;
          final transport = _FakeTransport((_, _, _) async {
            calls++;
            if (calls == 1) {
              final target = clock.now().toUtc().add(
                const Duration(seconds: 5),
              );
              return StandardLazyResponse(
                status: 429,
                headers: {
                  'retry-after': [_formatHttpDate(target)],
                },
                resolveBody: ([_]) async => 'rate limited',
              );
            }
            return StandardLazyResponse(
              status: 200,
              headers: const {},
              resolveBody: ([_]) async => 'success',
            );
          });

          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [RetryAfterLinkPlugin()],
            ),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then((v) => result = v),
          );

          async.elapse(const Duration(milliseconds: 4999));
          expect(transport.sendCalls, hasLength(1));

          async.elapse(const Duration(milliseconds: 1));
          expect(result, 'success');
          expect(transport.sendCalls, hasLength(2));
          expect(async.pendingTimers, isEmpty);
        }, initialTime: baseTime);
      });

      test('does not retry on invalid retry-after values', () {
        const invalidValues = [
          'invalid',
          '',
          '   ',
          'Infinity',
          'NaN',
          'Sun, 30 Feb 2026 00:00:00 GMT',
        ];

        for (final val in invalidValues) {
          fakeAsync((async) {
            final codec = _FakeCodec();
            final transport = _FakeTransport(
              (_, _, _) async => StandardLazyResponse(
                status: 429,
                headers: {
                  'retry-after': [val],
                },
                resolveBody: ([_]) async => 'rate limited',
              ),
            );

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then((v) => result = v),
            );

            async.flushTimers();
            expect(result, 'rate limited', reason: 'value="$val"');
            expect(transport.sendCalls, hasLength(1), reason: 'value="$val"');
            expect(async.pendingTimers, isEmpty);
          });
        }
      });
    });

    test('respects maxAttempts option, counting the first request', () {
      fakeAsync((async) {
        final codec = _FakeCodec();
        final transport = _FakeTransport(
          (_, _, _) async => StandardLazyResponse(
            status: 429,
            headers: const {
              'retry-after': ['0'],
            },
            resolveBody: ([_]) async => 'rate limited',
          ),
        );

        final seen = <(int, String?)>[];
        final link = StandardLink(
          codec,
          transport,
          options: StandardLinkOptions(
            plugins: [
              RetryAfterLinkPlugin(
                resolveMaxAttempts: (response, options) {
                  seen.add((
                    response.status,
                    options.context.get<_Tag>()?.value,
                  ));
                  return 2;
                },
              ),
            ],
          ),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['test'],
                'input',
                const ClientOptions(context: ClientContext([_Tag('ctx')])),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'rate limited');
        expect(transport.sendCalls, hasLength(2));
        expect(seen, [(429, 'ctx'), (429, 'ctx')]);
        expect(async.pendingTimers, isEmpty);
      });
    });

    group('timeout and custom shouldRetry', () {
      test('stops retrying after timeout', () {
        fakeAsync((async) {
          final codec = _FakeCodec();
          final transport = _FakeTransport(
            (_, _, _) async => StandardLazyResponse(
              status: 429,
              headers: const {
                'retry-after': ['2'],
              },
              resolveBody: ([_]) async => 'rate limited',
            ),
          );

          final seen = <(int, ClientContext)>[];
          final link = StandardLink(
            codec,
            transport,
            options: StandardLinkOptions(
              plugins: [
                RetryAfterLinkPlugin(
                  resolveTimeout: (response, options) {
                    seen.add((response.status, options.context));
                    return const Duration(seconds: 3);
                  },
                ),
              ],
            ),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then((v) => result = v),
          );

          async.flushTimers();
          expect(result, 'rate limited');
          expect(transport.sendCalls, hasLength(2));
          expect(seen, [
            (429, const ClientContext()),
            (429, const ClientContext()),
          ]);
          expect(async.pendingTimers, isEmpty);
        });
      });

      test('respects custom resolveShouldRetry', () {
        fakeAsync((async) {
          final codec = _FakeCodec();
          var calls = 0;
          final transport = _FakeTransport((_, _, _) async {
            calls++;
            if (calls == 1) {
              return StandardLazyResponse(
                status: 400,
                headers: const {
                  'retry-after': ['1'],
                },
                resolveBody: ([_]) async => 'bad request',
              );
            }
            return StandardLazyResponse(
              status: 200,
              headers: const {},
              resolveBody: ([_]) async => 'success',
            );
          });

          final seenStatuses = <int>[];
          final link = StandardLink(
            codec,
            transport,
            options: StandardLinkOptions(
              plugins: [
                RetryAfterLinkPlugin(
                  resolveShouldRetry: (response, _) {
                    seenStatuses.add(response.status);
                    return response.status == 400;
                  },
                ),
              ],
            ),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then((v) => result = v),
          );

          async.flushTimers();
          expect(result, 'success');
          expect(transport.sendCalls, hasLength(2));
          expect(seenStatuses, [400, 200]);
          expect(async.pendingTimers, isEmpty);
        });
      });
    });

    group('request body', () {
      test('does not retry a Stream or AsyncIteratorObject body', () {
        final bodies = <(String, Object)>[
          (
            'Stream',
            Stream<List<int>>.fromIterable(const [
              [1, 2, 3],
            ]),
          ),
          (
            'AsyncIteratorObject',
            AsyncIteratorClass<Object?, Object?>(
              () async => const IteratorDone(),
              (_) {},
            ),
          ),
        ];

        for (final (label, body) in bodies) {
          fakeAsync((async) {
            final codec = _FakeCodec(
              onEncode: (_, _, _) => StandardRequest(
                method: 'POST',
                url: '/test',
                headers: const {},
                body: body,
              ),
            );
            final transport = _FakeTransport(
              (_, _, _) async => StandardLazyResponse(
                status: 429,
                headers: const {
                  'retry-after': ['0'],
                },
                resolveBody: ([_]) async => 'rate limited',
              ),
            );

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then((v) => result = v),
            );

            async.flushTimers();
            expect(result, 'rate limited', reason: label);
            expect(transport.sendCalls, hasLength(1), reason: label);
            expect(
              transport.sendCalls.single.$1.body,
              same(body),
              reason: label,
            );
            expect(async.pendingTimers, isEmpty);
          });
        }
      });

      test('retries replayable bodies such as Map and Uint8List', () {
        final bodies = <(String, Object)>[
          ('Map', const {'json': 'data'}),
          ('Uint8List', Uint8List.fromList(const [1, 2, 3])),
        ];

        for (final (label, body) in bodies) {
          fakeAsync((async) {
            final codec = _FakeCodec(
              onEncode: (_, _, _) => StandardRequest(
                method: 'POST',
                url: '/test',
                headers: const {},
                body: body,
              ),
            );
            var calls = 0;
            final transport = _FakeTransport((_, _, _) async {
              calls++;
              if (calls == 1) {
                return StandardLazyResponse(
                  status: 429,
                  headers: const {
                    'retry-after': ['0'],
                  },
                  resolveBody: ([_]) async => 'rate limited',
                );
              }
              return StandardLazyResponse(
                status: 200,
                headers: const {},
                resolveBody: ([_]) async => 'success',
              );
            });

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then((v) => result = v),
            );

            async.flushTimers();
            expect(result, 'success', reason: label);
            expect(transport.sendCalls, hasLength(2), reason: label);
            expect(async.pendingTimers, isEmpty);
          });
        }
      });
    });

    group('signal handling', () {
      test(
        'stops retrying immediately when signal is cancelled during delay',
        () {
          fakeAsync((async) {
            final codec = _FakeCodec();
            final transport = _FakeTransport(
              (_, _, _) async => StandardLazyResponse(
                status: 429,
                headers: const {
                  'retry-after': ['5'],
                },
                resolveBody: ([_]) async => 'rate limited',
              ),
            );
            final token = CancelToken();

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(
                plugins: [RetryAfterLinkPlugin()],
              ),
            );

            Object? result;
            unawaited(
              link
                  .call(const ['test'], 'input', ClientOptions(signal: token))
                  .then((v) => result = v),
            );

            async.elapse(const Duration(seconds: 2));
            expect(async.pendingTimers, hasLength(1));

            token.cancel('abort delay');
            async.flushMicrotasks();

            expect(result, 'rate limited');
            expect(transport.sendCalls, hasLength(1));
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test('does not retry if signal is already cancelled', () {
        fakeAsync((async) {
          final codec = _FakeCodec();
          final transport = _FakeTransport(
            (_, _, _) async => StandardLazyResponse(
              status: 429,
              headers: const {
                'retry-after': ['1'],
              },
              resolveBody: ([_]) async => 'rate limited',
            ),
          );
          final token = CancelToken()..cancel('already aborted');

          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [RetryAfterLinkPlugin()],
            ),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', ClientOptions(signal: token))
                .then((v) => result = v),
          );

          async.flushTimers();
          expect(result, 'rate limited');
          expect(transport.sendCalls, hasLength(1));
          expect(async.pendingTimers, isEmpty);
        });
      });
    });
  });
}
