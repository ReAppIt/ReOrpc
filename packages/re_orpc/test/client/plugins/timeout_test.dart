import 'dart:async';

import 'package:dio/dio.dart' show CancelToken, DioException, DioExceptionType;
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/plugins/retry.dart';
import 'package:re_orpc/src/client/plugins/retry_after.dart';
import 'package:re_orpc/src/client/plugins/timeout.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _FakeCodec implements StandardLinkCodec {
  _FakeCodec({
    FutureOr<StandardLinkCodecDecodedResponse> Function(
      StandardLazyResponse response,
      List<String> path,
      ClientOptions options,
    )?
    onDecode,
  }) : _onDecode = onDecode;

  final FutureOr<StandardLinkCodecDecodedResponse> Function(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  )?
  _onDecode;

  @override
  StandardRequest encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  ) => StandardRequest(
    method: 'POST',
    url: '/test',
    headers: const {},
    body: undefined,
    signal: options.signal,
  );

  @override
  FutureOr<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  ) async {
    if (_onDecode != null) {
      return _onDecode(response, path, options);
    }
    return StandardLinkCodecOutput(await response.resolveBody());
  }
}

final class _FakeTransport implements StandardLinkTransport {
  _FakeTransport(this._onSend);

  final Future<StandardLazyResponse> Function(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  )
  _onSend;

  final List<ClientOptions> seenOptions = [];

  @override
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  ) {
    seenOptions.add(options);
    return _onSend(request, path, options);
  }
}

_FakeTransport _makeAbortableTransport() => _FakeTransport((_, _, options) {
  final completer = Completer<StandardLazyResponse>();
  final signal = options.signal;
  if (signal != null) {
    if (signal.isCancelled) {
      completer.completeError(signal.cancelError!);
    } else {
      unawaited(
        signal.whenCancel.then((cancelError) {
          if (!completer.isCompleted) {
            completer.completeError(cancelError);
          }
        }),
      );
    }
  }
  return completer.future;
});

final class _TimeoutSetting {
  const _TimeoutSetting(this.duration);
  final Duration? duration;
}

void main() {
  group('TimeoutLinkPlugin', () {
    test('exposes upstream plugin name and ordering after ~retry', () {
      const plugin = TimeoutLinkPlugin(timeout: Duration(seconds: 1));
      expect(plugin.name, '~timeout');
      expect(plugin.before, isEmpty);
      expect(plugin.after, const ['~retry']);
    });

    test(
      'completes request and clears timeout when response arrives in time',
      () {
        fakeAsync((async) {
          final codec = _FakeCodec();
          final transport = _FakeTransport(
            (_, _, _) async => StandardLazyResponse(
              status: 200,
              headers: const {},
              resolveBody: ([_]) async => 'success',
            ),
          );

          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 5))],
            ),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then((v) => result = v),
          );

          async.flushMicrotasks();
          expect(result, 'success');
          expect(transport.seenOptions, hasLength(1));
          final signal = transport.seenOptions.single.signal;
          expect(signal, isA<CancelToken>());
          expect(signal!.isCancelled, isFalse);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test(
      'aborts with TimeoutError (never DioException) when timeout is exceeded',
      () {
        fakeAsync((async) {
          final codec = _FakeCodec();
          final transport = _makeAbortableTransport();

          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 1))],
            ),
          );

          Object? caught;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then<void>((_) {}, onError: (Object e) => caught = e),
          );

          async.elapse(const Duration(milliseconds: 999));
          expect(async.pendingTimers, hasLength(1));
          expect(caught, isNull);

          async.elapse(const Duration(milliseconds: 1));
          expect(
            caught,
            isA<TimeoutError>()
                .having((e) => e.name, 'name', 'TimeoutError')
                .having(
                  (e) => e.message,
                  'message',
                  'Request timed out after 1000ms',
                ),
          );
          expect(caught, isNot(isA<DioException>()));
          expect(transport.seenOptions.single.signal!.isCancelled, isTrue);
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('supports dynamic resolveTimeout based on interceptor options', () {
      fakeAsync((async) {
        final codec = _FakeCodec();
        final transport = _makeAbortableTransport();

        final seen = <(List<String>, Object?, Duration?)>[];
        final link = StandardLink(
          codec,
          transport,
          options: StandardLinkOptions(
            plugins: [
              TimeoutLinkPlugin(
                resolveTimeout: (options) {
                  final duration = options.context
                      .get<_TimeoutSetting>()
                      ?.duration;
                  seen.add((options.path, options.input, duration));
                  return duration;
                },
              ),
            ],
          ),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['test'],
                'input',
                const ClientOptions(
                  context: ClientContext([
                    _TimeoutSetting(Duration(seconds: 1)),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.elapse(const Duration(seconds: 1));
        expect(caught, isA<TimeoutError>());
        expect(seen, [
          (const ['test'], 'input', const Duration(seconds: 1)),
        ]);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('disables timeout when value or resolver result is null', () {
      final plugins = <TimeoutLinkPlugin>[
        const TimeoutLinkPlugin(timeout: null),
        TimeoutLinkPlugin(resolveTimeout: (_) => null),
      ];

      for (final plugin in plugins) {
        fakeAsync((async) {
          final codec = _FakeCodec();
          final transport = _FakeTransport((_, _, _) {
            final completer = Completer<StandardLazyResponse>();
            Timer(const Duration(seconds: 100), () {
              completer.complete(
                StandardLazyResponse(
                  status: 200,
                  headers: const {},
                  resolveBody: ([_]) async => 'success',
                ),
              );
            });
            return completer.future;
          });

          final link = StandardLink(
            codec,
            transport,
            options: StandardLinkOptions(plugins: [plugin]),
          );

          Object? result;
          unawaited(
            link
                .call(const ['test'], 'input', const ClientOptions())
                .then((v) => result = v),
          );

          async.elapse(const Duration(seconds: 100));
          expect(result, 'success');
          expect(transport.seenOptions.single.signal, isNull);
          expect(async.pendingTimers, isEmpty);
        });
      }
    });

    test('forwards cancellation from the caller signal before timeout', () {
      fakeAsync((async) {
        final codec = _FakeCodec();
        final transport = _makeAbortableTransport();
        final token = CancelToken();
        final reason = StateError('user cancelled');

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 5))],
          ),
        );

        Object? caught;
        unawaited(
          link
              .call(const ['test'], 'input', ClientOptions(signal: token))
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.elapse(const Duration(milliseconds: 500));
        token.cancel(reason);
        async.flushMicrotasks();

        expect(
          caught,
          isA<DioException>()
              .having((e) => e.type, 'type', DioExceptionType.cancel)
              .having((e) => e.error, 'error', same(reason)),
        );
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('passes through an already-cancelled caller signal without timer', () {
      fakeAsync((async) {
        final codec = _FakeCodec();
        final transport = _makeAbortableTransport();
        final token = CancelToken()..cancel('already cancelled');

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 5))],
          ),
        );

        Object? caught;
        unawaited(
          link
              .call(const ['test'], 'input', ClientOptions(signal: token))
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushMicrotasks();
        expect(
          caught,
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        );
        expect(transport.seenOptions.single.signal, same(token));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('applies timeout while caller signal is still active', () {
      fakeAsync((async) {
        final codec = _FakeCodec();
        final transport = _makeAbortableTransport();
        final token = CancelToken();

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 1))],
          ),
        );

        Object? caught;
        unawaited(
          link
              .call(const ['test'], 'input', ClientOptions(signal: token))
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.elapse(const Duration(seconds: 1));
        expect(
          caught,
          isA<TimeoutError>().having(
            (e) => e.message,
            'message',
            'Request timed out after 1000ms',
          ),
        );
        expect(token.isCancelled, isFalse);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test(
      'keeps forwarding caller CancelToken after a stream opens without timing out',
      () {
        fakeAsync((async) {
          final token = CancelToken();
          final codec = _FakeCodec(
            onDecode: (_, _, _) => StandardLinkCodecOutput(
              AsyncIteratorClass<Object?, Object?>(
                () async => const IteratorDone(),
                (_) {},
              ),
            ),
          );
          final transport = _FakeTransport(
            (_, _, _) async => StandardLazyResponse(
              status: 200,
              headers: const {},
              resolveBody: ([_]) async => undefined,
            ),
          );

          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [TimeoutLinkPlugin(timeout: Duration(seconds: 1))],
            ),
          );

          Object? output;
          unawaited(
            link
                .call(const ['stream'], undefined, ClientOptions(signal: token))
                .then((v) => output = v),
          );

          async.flushMicrotasks();
          expect(output, isA<AsyncIteratorObject<Object?, Object?>>());
          expect(async.pendingTimers, isEmpty);

          // Past timeout: stream signal is still live.
          async.elapse(const Duration(seconds: 5));
          final transportSignal = transport.seenOptions.single.signal!;
          expect(transportSignal.isCancelled, isFalse);

          // Cancelling caller token still cancels the stream's transport token.
          token.cancel('close stream');
          async.flushMicrotasks();
          expect(transportSignal.isCancelled, isTrue);
          expect(transportSignal.cancelError?.error, 'close stream');
        });
      },
    );

    test(
      'applies one timeout across all retries regardless of plugin registration order',
      () {
        final orders = [
          const [
            TimeoutLinkPlugin(timeout: Duration(milliseconds: 250)),
            RetryLinkPlugin(
              defaults: RetryContext(
                retry: 5,
                retryDelay: Duration(milliseconds: 100),
              ),
            ),
          ],
          const [
            RetryLinkPlugin(
              defaults: RetryContext(
                retry: 5,
                retryDelay: Duration(milliseconds: 100),
              ),
            ),
            TimeoutLinkPlugin(timeout: Duration(milliseconds: 250)),
          ],
        ];

        for (final plugins in orders) {
          fakeAsync((async) {
            final codec = _FakeCodec(
              onDecode: (_, _, _) => throw StateError('TRANSIENT'),
            );
            final transport = _FakeTransport(
              (_, _, _) async => StandardLazyResponse(
                status: 500,
                headers: const {},
                resolveBody: ([_]) async => undefined,
              ),
            );

            final link = StandardLink(
              codec,
              transport,
              options: StandardLinkOptions(plugins: plugins),
            );

            Object? caught;
            unawaited(
              link
                  .call(const ['test'], 'input', const ClientOptions())
                  .then<void>((_) {}, onError: (Object e) => caught = e),
            );

            async.elapse(const Duration(milliseconds: 250));
            expect(
              caught,
              isA<TimeoutError>().having(
                (e) => e.message,
                'message',
                'Request timed out after 250ms',
              ),
            );
            // Attempt 1 at 0ms, attempt 2 at 100ms, attempt 3 at 200ms; timeout at 250ms stops attempt 4.
            expect(transport.seenOptions, hasLength(3));
            expect(async.pendingTimers, isEmpty);
          });
        }
      },
    );

    test('aborts RetryAfterLinkPlugin mid-delay with TimeoutError', () {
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

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [
              TimeoutLinkPlugin(timeout: Duration(milliseconds: 500)),
              RetryAfterLinkPlugin(),
            ],
          ),
        );

        Object? caught;
        unawaited(
          link
              .call(const ['test'], 'input', const ClientOptions())
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.elapse(const Duration(milliseconds: 500));
        expect(
          caught,
          isA<TimeoutError>().having(
            (e) => e.message,
            'message',
            'Request timed out after 500ms',
          ),
        );
        expect(transport.seenOptions, hasLength(1));
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
