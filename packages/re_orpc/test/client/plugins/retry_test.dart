import 'dart:async';

import 'package:dio/dio.dart' show CancelToken, DioException, DioExceptionType;
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/dio/event_stream.dart';
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/plugins/retry.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

StandardResponse _makeResponse(int status) =>
    StandardResponse(status: status, headers: const {}, body: undefined);

final class _FakeCodec implements StandardLinkCodec {
  _FakeCodec({
    FutureOr<StandardRequest> Function(
      Object? input,
      List<String> path,
      ClientOptions options,
    )?
    onEncode,
    required FutureOr<StandardLinkCodecDecodedResponse> Function(
      StandardLazyResponse response,
      List<String> path,
      ClientOptions options,
    )
    onDecode,
  }) : _onEncode = onEncode,
       _onDecode = onDecode;

  final FutureOr<StandardRequest> Function(
    Object? input,
    List<String> path,
    ClientOptions options,
  )?
  _onEncode;
  final FutureOr<StandardLinkCodecDecodedResponse> Function(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  )
  _onDecode;

  final List<(Object?, List<String>, ClientOptions)> encodeCalls = [];
  int decodeCalls = 0;

  @override
  FutureOr<StandardRequest> encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  ) {
    encodeCalls.add((input, path, options));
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
  FutureOr<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  ) {
    decodeCalls++;
    return _onDecode(response, path, options);
  }
}

final class _FakeTransport implements StandardLinkTransport {
  _FakeTransport({
    Future<StandardLazyResponse> Function(
      StandardRequest request,
      List<String> path,
      ClientOptions options,
    )?
    onSend,
  }) : _onSend = onSend;

  final Future<StandardLazyResponse> Function(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  )?
  _onSend;

  int sendCalls = 0;

  @override
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  ) async {
    sendCalls++;
    if (_onSend != null) {
      return _onSend(request, path, options);
    }
    return StandardLazyResponse(
      status: 200,
      headers: const {},
      resolveBody: ([_]) async => undefined,
    );
  }
}

final class _CustomIterator implements AsyncIteratorObject<Object?, Object?> {
  _CustomIterator({required this.onNext, required this.onCancel});

  final Future<IteratorResult<Object?, Object?>> Function() onNext;
  final Future<void> Function() onCancel;

  @override
  Future<IteratorResult<Object?, Object?>> next() => onNext();

  @override
  Future<void> cancel() => onCancel();
}

final class _Tag {
  const _Tag(this.value);
  final String value;
}

void main() {
  group('isRetryableError', () {
    final cases = <(int, bool)>[
      (200, true),
      (302, true),
      (400, false),
      (404, false),
      (408, true),
      (429, true),
      (500, true),
      (503, true),
    ];

    for (final (status, expected) in cases) {
      test('errors from a $status response -> $expected', () {
        final response = _makeResponse(status);

        expect(
          isRetryableError(
            ORPCError('ERROR', cause: ResponseError(response: response)),
          ),
          expected,
        );
        expect(
          isRetryableError(MalformedResponseError(response: response)),
          expected,
        );
      });
    }

    test('errors without a response -> true', () {
      expect(isRetryableError(ORPCError('BAD_REQUEST')), isTrue);
      expect(isRetryableError(const FormatException('bad format')), isTrue);
      expect(
        isRetryableError(const EventStreamDecoderError('cut off')),
        isTrue,
      );
      expect(isRetryableError('FAIL'), isTrue);
    });
  });

  group('RetryLinkPlugin', () {
    test('exposes upstream plugin name and ordering', () {
      const plugin = RetryLinkPlugin();
      expect(plugin.name, '~retry');
      expect(plugin.before, isEmpty);
      expect(plugin.after, isEmpty);
    });

    test('does not retry by default', () {
      fakeAsync((async) {
        final codec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final transport = _FakeTransport();
        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushMicrotasks();
        expect(caught, isA<StateError>());
        expect(codec.decodeCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('retries until max attempts and then throws', () {
      fakeAsync((async) {
        final codec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final transport = _FakeTransport();
        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(
                  context: ClientContext([
                    RetryContext(retry: 1, retryDelay: Duration.zero),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(caught, isA<StateError>());
        expect(codec.decodeCalls, 2);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('respects resolveShouldRetry returning false', () {
      fakeAsync((async) {
        final codec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final transport = _FakeTransport();
        var shouldRetryCalls = 0;

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  context: ClientContext([
                    RetryContext(
                      retry: 5,
                      retryDelay: Duration.zero,
                      resolveShouldRetry: (_) async {
                        shouldRetryCalls++;
                        return false;
                      },
                    ),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(caught, isA<StateError>());
        expect(shouldRetryCalls, 1);
        expect(codec.decodeCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('does not retry client error responses by default', () {
      fakeAsync((async) {
        final error = ORPCError(
          'BAD_REQUEST',
          cause: ResponseError(response: _makeResponse(400)),
        );
        final codec = _FakeCodec(onDecode: (_, _, _) => throw error);
        final transport = _FakeTransport();
        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(
                  context: ClientContext([
                    RetryContext(retry: 3, retryDelay: Duration.zero),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(caught, same(error));
        expect(codec.decodeCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('retries client error responses when shouldRetry allows it', () {
      fakeAsync((async) {
        var calls = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            calls++;
            if (calls == 1) {
              throw ORPCError(
                'NOT_FOUND',
                cause: ResponseError(response: _makeResponse(404)),
              );
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final transport = _FakeTransport();
        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(
                  context: ClientContext([
                    RetryContext(
                      retry: 3,
                      retryDelay: Duration.zero,
                      shouldRetry: true,
                    ),
                  ]),
                ),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'OK');
        expect(codec.decodeCalls, 2);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('calls onRetry cleanup with success/failure state', () {
      fakeAsync((async) {
        var count = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            count++;
            if (count < 3) {
              throw StateError('FAIL_$count');
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final transport = _FakeTransport();
        final attemptsSeen = <int>[];
        final cleanResults = <bool>[];

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  context: ClientContext([
                    RetryContext(
                      retry: 3,
                      retryDelay: Duration.zero,
                      onRetry: (options) {
                        attemptsSeen.add(options.attempt);
                        return cleanResults.add;
                      },
                    ),
                  ]),
                ),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'OK');
        expect(attemptsSeen, [1, 2]);
        expect(cleanResults, [false, true]);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('does not retry when signal is already cancelled before the call', () {
      fakeAsync((async) {
        final token = CancelToken()..cancel('before call');
        final codec = _FakeCodec(
          onDecode: (_, _, _) => const StandardLinkCodecOutput('OK'),
        );
        final transport = _FakeTransport(
          onSend: (_, _, options) async {
            if (options.signal?.isCancelled ?? false) {
              throw options.signal!.cancelError!;
            }
            return StandardLazyResponse(
              status: 200,
              headers: const {},
              resolveBody: ([_]) async => undefined,
            );
          },
        );

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  signal: token,
                  context: const ClientContext([
                    RetryContext(retry: 3, retryDelay: Duration.zero),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(
          caught,
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        );
        expect(transport.sendCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('uses constructor defaults and allows per-call overrides', () {
      fakeAsync((async) {
        var calls = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            calls++;
            if (calls == 1) {
              throw StateError('FAIL_1');
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final transport = _FakeTransport();

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [
              RetryLinkPlugin(
                defaults: RetryContext(retry: 1, retryDelay: Duration.zero),
              ),
            ],
          ),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'OK');
        expect(codec.decodeCalls, 2);

        // Per-call retry: 0 overrides plugin default retry: 1.
        final failingCodec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final overrideLink = StandardLink(
          failingCodec,
          transport,
          options: const StandardLinkOptions(
            plugins: [
              RetryLinkPlugin(
                defaults: RetryContext(retry: 3, retryDelay: Duration.zero),
              ),
            ],
          ),
        );

        Object? caught;
        unawaited(
          overrideLink
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(
                  context: ClientContext([RetryContext(retry: 0)]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(caught, isA<StateError>());
        expect(failingCodec.decodeCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('falls back to the plugin default onRetry', () {
      fakeAsync((async) {
        var calls = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            calls++;
            if (calls < 2) {
              throw StateError('FAIL');
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final attempts = <int>[];
        final link = StandardLink(
          codec,
          _FakeTransport(),
          options: StandardLinkOptions(
            plugins: [
              RetryLinkPlugin(
                defaults: RetryContext(
                  retry: 1,
                  onRetry: (options) {
                    attempts.add(options.attempt);
                    return null;
                  },
                ),
              ),
            ],
          ),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                null,
                const ClientOptions(
                  context: ClientContext([
                    RetryContext(retryDelay: Duration.zero),
                  ]),
                ),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'OK');
        expect(attempts, [1]);
      });
    });

    test('supports dynamic resolveRetry', () {
      fakeAsync((async) {
        var calls = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            calls++;
            if (calls < 3) {
              throw StateError('FAIL_$calls');
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final transport = _FakeTransport();

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  context: ClientContext([
                    RetryContext(
                      resolveRetry: (opts) async =>
                          opts.path.first == 'planet' ? 2 : 0,
                      retryDelay: Duration.zero,
                    ),
                  ]),
                ),
              )
              .then((v) => result = v),
        );

        async.flushTimers();
        expect(result, 'OK');
        expect(codec.decodeCalls, 3);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('uses default 2s retryDelay when lastEventRetry is null', () {
      fakeAsync((async) {
        var calls = 0;
        final codec = _FakeCodec(
          onDecode: (_, _, _) {
            calls++;
            if (calls == 1) {
              throw StateError('FAIL_1');
            }
            return const StandardLinkCodecOutput('OK');
          },
        );
        final transport = _FakeTransport();

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(
            plugins: [RetryLinkPlugin(defaults: RetryContext(retry: 1))],
          ),
        );

        Object? result;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                const ClientOptions(),
              )
              .then((v) => result = v),
        );

        async.elapse(const Duration(milliseconds: 1999));
        expect(codec.decodeCalls, 1);
        expect(result, isNull);
        expect(async.pendingTimers, hasLength(1));

        async.elapse(const Duration(milliseconds: 1));
        expect(result, 'OK');
        expect(codec.decodeCalls, 2);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('ends retry delay immediately when signal is cancelled mid-delay', () {
      fakeAsync((async) {
        final codec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final transport = _FakeTransport();
        final token = CancelToken();

        var onRetryCalls = 0;
        final cleanResults = <bool>[];

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  signal: token,
                  context: ClientContext([
                    RetryContext(
                      retry: 3,
                      retryDelay: const Duration(seconds: 5),
                      onRetry: (_) {
                        onRetryCalls++;
                        return cleanResults.add;
                      },
                    ),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.elapse(const Duration(milliseconds: 1));
        expect(async.pendingTimers, hasLength(1));

        token.cancel('user aborted');
        async.flushMicrotasks();

        expect(
          caught,
          isA<DioException>()
              .having((e) => e.type, 'type', DioExceptionType.cancel)
              .having((e) => e.error, 'error', 'user aborted'),
        );
        expect(codec.decodeCalls, 1);
        expect(onRetryCalls, 1);
        expect(cleanResults, [false]);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('throws resolveRetryDelay error without retrying it', () {
      fakeAsync((async) {
        final codec = _FakeCodec(
          onDecode: (_, _, _) => throw StateError('FAIL'),
        );
        final transport = _FakeTransport();

        var delayCalls = 0;
        var onRetryCalls = 0;

        final link = StandardLink(
          codec,
          transport,
          options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
        );

        Object? caught;
        unawaited(
          link
              .call(
                const ['planet', 'create'],
                const {'name': 'Earth'},
                ClientOptions(
                  context: ClientContext([
                    RetryContext(
                      retry: 1,
                      resolveRetryDelay: (_) async {
                        delayCalls++;
                        throw StateError('DELAY_FAIL');
                      },
                      onRetry: (_) {
                        onRetryCalls++;
                        return null;
                      },
                    ),
                  ]),
                ),
              )
              .then<void>((_) {}, onError: (Object e) => caught = e),
        );

        async.flushTimers();
        expect(
          caught,
          isA<StateError>().having((e) => e.message, 'message', 'DELAY_FAIL'),
        );
        expect(delayCalls, 1);
        expect(onRetryCalls, 0);
        expect(codec.decodeCalls, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    group('AsyncIteratorObject', () {
      test(
        'retries iterator, forwards lastEventId, lastEventRetry, context, and preserves EventMeta',
        () {
          fakeAsync((async) {
            var callCount = 0;
            final codec = _FakeCodec(
              onDecode: (_, _, _) {
                callCount++;
                if (callCount == 1) {
                  var step = 0;
                  return StandardLinkCodecOutput(
                    AsyncIteratorClass<Object?, Object?>(() async {
                      if (step++ == 0) {
                        return IteratorYield(
                          withEventMeta(<String, Object?>{
                            'phase': 'first',
                          }, const EventMeta(id: 'evt-1', retry: 0)),
                        );
                      }
                      throw withEventMeta<StateError>(
                        StateError('ITER_FAIL'),
                        const EventMeta(id: 'evt-2', retry: 0),
                      );
                    }, (_) {}),
                  );
                }

                var step = 0;
                return StandardLinkCodecOutput(
                  AsyncIteratorClass<Object?, Object?>(() async {
                    if (step++ == 0) {
                      return IteratorYield(
                        withEventMeta(<String, Object?>{
                          'phase': 'second',
                        }, const EventMeta(id: 'evt-3')),
                      );
                    }
                    return IteratorDone(
                      withEventMeta(<String, Object?>{
                        'done': true,
                      }, const EventMeta(id: 'close-1')),
                    );
                  }, (_) {}),
                );
              },
            );
            final transport = _FakeTransport();

            final seenAttemptOptions = <RetryLinkPluginAttemptOptions>[];
            final pauseController = StreamPauseController();

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['planet', 'create'],
                    const {'name': 'Earth'},
                    ClientOptions(
                      lastEventId: 'init-id',
                      context: ClientContext([
                        const _Tag('keep-me'),
                        pauseController,
                        RetryContext(
                          retry: 1,
                          resolveShouldRetry: (opts) {
                            seenAttemptOptions.add(opts);
                            return true;
                          },
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );

            async.flushTimers();
            expect(iterator, isNotNull);

            IteratorResult<Object?, Object?>? first;
            unawaited(iterator!.next().then((v) => first = v));
            async.flushTimers();
            expect(first, isA<IteratorYield<Object?, Object?>>());
            final firstValue =
                (first! as IteratorYield<Object?, Object?>).value;
            expect(firstValue, {'phase': 'first'});
            expect(
              getEventMeta(firstValue),
              const EventMeta(id: 'evt-1', retry: 0),
            );

            IteratorResult<Object?, Object?>? second;
            unawaited(iterator!.next().then((v) => second = v));
            async.flushTimers();
            expect(second, isA<IteratorYield<Object?, Object?>>());
            final secondValue =
                (second! as IteratorYield<Object?, Object?>).value;
            expect(secondValue, {'phase': 'second'});
            expect(getEventMeta(secondValue), const EventMeta(id: 'evt-3'));

            IteratorResult<Object?, Object?>? done;
            unawaited(iterator!.next().then((v) => done = v));
            async.flushTimers();
            expect(done, isA<IteratorDone<Object?, Object?>>());
            final doneValue = (done! as IteratorDone<Object?, Object?>).value;
            expect(doneValue, {'done': true});
            expect(getEventMeta(doneValue), const EventMeta(id: 'close-1'));

            expect(codec.encodeCalls, hasLength(2));
            expect(codec.encodeCalls[0].$3.lastEventId, 'init-id');
            expect(codec.encodeCalls[1].$3.lastEventId, 'evt-2');
            expect(
              codec.encodeCalls[1].$3.context.get<StreamPauseController>(),
              same(pauseController),
            );
            expect(
              codec.encodeCalls[1].$3.context.get<_Tag>()?.value,
              'keep-me',
            );

            expect(seenAttemptOptions, hasLength(1));
            expect(seenAttemptOptions.single.lastEventRetry, Duration.zero);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test('honours lastEventRetry as default delay when reopening stream', () {
        fakeAsync((async) {
          var callCount = 0;
          final codec = _FakeCodec(
            onDecode: (_, _, _) {
              callCount++;
              if (callCount == 1) {
                var step = 0;
                return StandardLinkCodecOutput(
                  AsyncIteratorClass<Object?, Object?>(() async {
                    if (step++ == 0) {
                      return IteratorYield(
                        withEventMeta(<String, Object?>{
                          'n': 1,
                        }, const EventMeta(id: '1', retry: 350)),
                      );
                    }
                    throw StateError('CUT');
                  }, (_) {}),
                );
              }
              return StandardLinkCodecOutput(
                AsyncIteratorClass<Object?, Object?>(
                  () async => const IteratorDone('reconnected'),
                  (_) {},
                ),
              );
            },
          );
          final transport = _FakeTransport();
          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(
              plugins: [RetryLinkPlugin(defaults: RetryContext(retry: 1))],
            ),
          );

          AsyncIteratorObject<Object?, Object?>? iterator;
          unawaited(
            link
                .call(const ['stream'], undefined, const ClientOptions())
                .then(
                  (v) => iterator = v! as AsyncIteratorObject<Object?, Object?>,
                ),
          );
          async.flushMicrotasks();

          unawaited(iterator!.next());
          async.flushMicrotasks();

          IteratorResult<Object?, Object?>? second;
          unawaited(iterator!.next().then((v) => second = v));

          async.elapse(const Duration(milliseconds: 349));
          expect(codec.decodeCalls, 1);
          expect(second, isNull);

          async.elapse(const Duration(milliseconds: 1));
          expect(codec.decodeCalls, 2);
          expect(second, const IteratorDone<Object?, Object?>('reconnected'));
          expect(async.pendingTimers, isEmpty);
        });
      });

      test('throws FormatException when retry response is not an iterator', () {
        fakeAsync((async) {
          var callCount = 0;
          final codec = _FakeCodec(
            onDecode: (_, _, _) {
              callCount++;
              if (callCount == 1) {
                return StandardLinkCodecOutput(
                  AsyncIteratorClass<Object?, Object?>(
                    () async => throw StateError('ITER_FAIL'),
                    (_) {},
                  ),
                );
              }
              return const StandardLinkCodecOutput('NOT_ITERATOR');
            },
          );
          final transport = _FakeTransport();
          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
          );

          AsyncIteratorObject<Object?, Object?>? iterator;
          unawaited(
            link
                .call(
                  const ['planet', 'create'],
                  const {'name': 'Earth'},
                  const ClientOptions(
                    context: ClientContext([
                      RetryContext(retry: 1, retryDelay: Duration.zero),
                    ]),
                  ),
                )
                .then(
                  (v) => iterator = v! as AsyncIteratorObject<Object?, Object?>,
                ),
          );
          async.flushMicrotasks();

          Object? caught;
          unawaited(
            iterator!.next().then<void>(
              (_) {},
              onError: (Object e) => caught = e,
            ),
          );
          async.flushTimers();

          expect(caught, isA<FormatException>());
          expect(async.pendingTimers, isEmpty);
        });
      });

      test('supports manual cancel cleanup on inner iterator', () {
        fakeAsync((async) {
          var cleanupCalls = 0;
          var step = 0;
          final codec = _FakeCodec(
            onDecode: (_, _, _) => StandardLinkCodecOutput(
              AsyncIteratorClass<Object?, Object?>(() async {
                step++;
                return IteratorYield(step);
              }, (_) => cleanupCalls++),
            ),
          );
          final transport = _FakeTransport();
          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
          );

          AsyncIteratorObject<Object?, Object?>? iterator;
          unawaited(
            link
                .call(
                  const ['planet', 'create'],
                  const {'name': 'Earth'},
                  const ClientOptions(
                    context: ClientContext([
                      RetryContext(retry: 1, retryDelay: Duration.zero),
                    ]),
                  ),
                )
                .then(
                  (v) => iterator = v! as AsyncIteratorObject<Object?, Object?>,
                ),
          );
          async.flushMicrotasks();

          unawaited(iterator!.next());
          async.flushMicrotasks();
          unawaited(iterator!.cancel());
          async.flushMicrotasks();

          expect(cleanupCalls, 1);
          expect(async.pendingTimers, isEmpty);
        });
      });

      test(
        'automatically cleans up retried iterator when cancelled during in-flight reconnect',
        () {
          fakeAsync((async) {
            var cleanupCalls = 0;
            var retriedCancelCalls = 0;
            final reconnect = Completer<void>();

            var callCount = 0;
            final codec = _FakeCodec(
              onDecode: (_, _, _) async {
                callCount++;
                if (callCount == 1) {
                  return StandardLinkCodecOutput(
                    AsyncIteratorClass<Object?, Object?>(
                      () async => throw StateError('ITER_FAIL'),
                      (_) => cleanupCalls++,
                    ),
                  );
                }

                await reconnect.future;
                return StandardLinkCodecOutput(
                  _CustomIterator(
                    onNext: () async => const IteratorYield('RETRIED'),
                    onCancel: () async => retriedCancelCalls++,
                  ),
                );
              },
            );
            final transport = _FakeTransport();
            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['planet', 'create'],
                    const {'name': 'Earth'},
                    const ClientOptions(
                      context: ClientContext([
                        RetryContext(
                          retry: 1,
                          retryDelay: Duration(milliseconds: 50),
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );
            async.flushMicrotasks();

            IteratorResult<Object?, Object?>? nextResult;
            unawaited(iterator!.next().then((v) => nextResult = v));

            async.elapse(const Duration(milliseconds: 60));
            expect(codec.decodeCalls, 2);

            unawaited(iterator!.cancel());
            async.flushMicrotasks();

            reconnect.complete();
            async.flushMicrotasks();

            expect(nextResult, const IteratorDone<Object?, Object?>());
            expect(cleanupCalls, 1);
            expect(retriedCancelCalls, 1);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test('stops reconnecting once the iterator is cancelled', () {
        fakeAsync((async) {
          var decodeCount = 0;
          var onRetryCalls = 0;

          final codec = _FakeCodec(
            onDecode: (_, _, _) {
              decodeCount++;
              if (decodeCount == 1) {
                return StandardLinkCodecOutput(
                  AsyncIteratorClass<Object?, Object?>(
                    () async => throw StateError('DISCONNECTED'),
                    (_) {},
                  ),
                );
              }
              throw StateError('SERVER_DOWN');
            },
          );
          final transport = _FakeTransport();
          final link = StandardLink(
            codec,
            transport,
            options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
          );

          AsyncIteratorObject<Object?, Object?>? iterator;
          unawaited(
            link
                .call(
                  const ['stream'],
                  undefined,
                  ClientOptions(
                    context: ClientContext([
                      RetryContext(
                        retry: double.infinity,
                        retryDelay: const Duration(milliseconds: 10),
                        onRetry: (_) {
                          onRetryCalls++;
                          return null;
                        },
                      ),
                    ]),
                  ),
                )
                .then(
                  (v) => iterator = v! as AsyncIteratorObject<Object?, Object?>,
                ),
          );
          async.flushMicrotasks();

          IteratorResult<Object?, Object?>? nextResult;
          unawaited(iterator!.next().then((v) => nextResult = v));

          async.elapse(const Duration(milliseconds: 35));
          expect(codec.decodeCalls, greaterThan(1));

          unawaited(iterator!.cancel());
          async.flushMicrotasks();

          final callsAtCancel = codec.decodeCalls;
          final onRetryAtCancel = onRetryCalls;

          expect(async.pendingTimers, isEmpty);
          async.elapse(const Duration(seconds: 1));

          expect(codec.decodeCalls, callsAtCancel);
          expect(onRetryCalls, onRetryAtCancel);
          expect(nextResult, const IteratorDone<Object?, Object?>());
          expect(async.pendingTimers, isEmpty);
        });
      });

      test(
        'does not send further requests when cancelled during retry delay',
        () {
          fakeAsync((async) {
            final codec = _FakeCodec(
              onDecode: (_, _, _) => StandardLinkCodecOutput(
                AsyncIteratorClass<Object?, Object?>(
                  () async => throw StateError('DISCONNECTED'),
                  (_) {},
                ),
              ),
            );
            final transport = _FakeTransport();

            var onRetryCalls = 0;
            final cleanResults = <bool>[];

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['stream'],
                    undefined,
                    ClientOptions(
                      context: ClientContext([
                        RetryContext(
                          retry: 3,
                          retryDelay: const Duration(seconds: 1),
                          onRetry: (_) {
                            onRetryCalls++;
                            return cleanResults.add;
                          },
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );
            async.flushMicrotasks();

            IteratorResult<Object?, Object?>? nextResult;
            unawaited(iterator!.next().then((v) => nextResult = v));

            async.elapse(const Duration(milliseconds: 10));
            expect(onRetryCalls, 1);
            expect(async.pendingTimers, hasLength(1));

            unawaited(iterator!.cancel());
            async.flushMicrotasks();

            // Timer is cleared immediately without waiting out the 1s delay.
            expect(async.pendingTimers, isEmpty);
            expect(nextResult, const IteratorDone<Object?, Object?>());

            async.elapse(const Duration(seconds: 5));
            expect(transport.sendCalls, 1);
            expect(onRetryCalls, 1);
            expect(cleanResults, [false]);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test(
        'stops stream retry immediately when caller CancelToken cancels mid-delay',
        () {
          fakeAsync((async) {
            final token = CancelToken();
            final codec = _FakeCodec(
              onDecode: (_, _, _) => StandardLinkCodecOutput(
                AsyncIteratorClass<Object?, Object?>(
                  () async => throw StateError('DISCONNECTED'),
                  (_) {},
                ),
              ),
            );
            final transport = _FakeTransport();
            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['stream'],
                    undefined,
                    ClientOptions(
                      signal: token,
                      context: const ClientContext([
                        RetryContext(
                          retry: 3,
                          retryDelay: Duration(seconds: 5),
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );
            async.flushMicrotasks();

            Object? caught;
            unawaited(
              iterator!.next().then<void>(
                (_) {},
                onError: (Object e) => caught = e,
              ),
            );

            async.elapse(const Duration(milliseconds: 10));
            expect(async.pendingTimers, hasLength(1));

            token.cancel('stop');
            async.flushMicrotasks();

            expect(
              caught,
              isA<DioException>().having(
                (e) => e.type,
                'type',
                DioExceptionType.cancel,
              ),
            );
            expect(transport.sendCalls, 1);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test(
        'does not retry or call onRetry when caller CancelToken cancels during stream pull',
        () {
          fakeAsync((async) {
            final token = CancelToken();
            var onRetryCalls = 0;

            final codec = _FakeCodec(
              onDecode: (_, _, _) => StandardLinkCodecOutput(
                AsyncIteratorClass<Object?, Object?>(() async {
                  await token.whenCancel;
                  throw token.cancelError!;
                }, (_) {}),
              ),
            );
            final transport = _FakeTransport();
            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['stream'],
                    undefined,
                    ClientOptions(
                      signal: token,
                      context: ClientContext([
                        RetryContext(
                          retry: 3,
                          retryDelay: Duration.zero,
                          onRetry: (_) {
                            onRetryCalls++;
                            return null;
                          },
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );
            async.flushMicrotasks();

            Object? caught;
            unawaited(
              iterator!.next().then<void>(
                (_) {},
                onError: (Object e) => caught = e,
              ),
            );
            async.flushMicrotasks();

            token.cancel('stop stream');
            async.flushTimers();

            expect(
              caught,
              isA<DioException>().having(
                (e) => e.type,
                'type',
                DioExceptionType.cancel,
              ),
            );
            expect(onRetryCalls, 0);
            expect(transport.sendCalls, 1);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );

      test(
        'cancelling iterator aborts an in-flight reconnect transport request',
        () {
          fakeAsync((async) {
            CancelToken? reconnectToken;
            final cleanResults = <bool>[];
            var sendCount = 0;

            final codec = _FakeCodec(
              onDecode: (_, _, _) => StandardLinkCodecOutput(
                AsyncIteratorClass<Object?, Object?>(
                  () async => throw StateError('DISCONNECTED'),
                  (_) {},
                ),
              ),
            );
            final transport = _FakeTransport(
              onSend: (_, _, options) {
                sendCount++;
                if (sendCount == 1) {
                  return Future<StandardLazyResponse>.value(
                    StandardLazyResponse(
                      status: 200,
                      headers: const {},
                      resolveBody: ([_]) async => undefined,
                    ),
                  );
                }
                reconnectToken = options.signal;
                final completer = Completer<StandardLazyResponse>();
                unawaited(
                  options.signal!.whenCancel.then((cancelError) {
                    if (!completer.isCompleted) {
                      completer.completeError(cancelError);
                    }
                  }),
                );
                return completer.future;
              },
            );

            final link = StandardLink(
              codec,
              transport,
              options: const StandardLinkOptions(plugins: [RetryLinkPlugin()]),
            );

            AsyncIteratorObject<Object?, Object?>? iterator;
            unawaited(
              link
                  .call(
                    const ['stream'],
                    undefined,
                    ClientOptions(
                      context: ClientContext([
                        RetryContext(
                          retry: 3,
                          retryDelay: const Duration(milliseconds: 20),
                          onRetry: (_) => cleanResults.add,
                        ),
                      ]),
                    ),
                  )
                  .then(
                    (v) =>
                        iterator = v! as AsyncIteratorObject<Object?, Object?>,
                  ),
            );
            async.flushMicrotasks();

            IteratorResult<Object?, Object?>? nextResult;
            unawaited(iterator!.next().then((v) => nextResult = v));

            async.elapse(const Duration(milliseconds: 20));
            expect(sendCount, 2);
            expect(reconnectToken, isNotNull);
            expect(reconnectToken!.isCancelled, isFalse);

            unawaited(iterator!.cancel());
            async.flushMicrotasks();

            expect(reconnectToken!.isCancelled, isTrue);
            expect(nextResult, const IteratorDone<Object?, Object?>());
            expect(cleanResults, [false]);
            expect(async.pendingTimers, isEmpty);
          });
        },
      );
    });
  });
}
