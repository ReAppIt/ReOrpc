import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _FakeCodec implements StandardLinkCodec {
  _FakeCodec({required this.onEncode, required this.onDecode});

  final FutureOr<StandardRequest> Function(
    Object? input,
    List<String> path,
    ClientOptions options,
  )
  onEncode;
  final FutureOr<StandardLinkCodecDecodedResponse> Function(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  )
  onDecode;

  @override
  FutureOr<StandardRequest> encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  ) => onEncode(input, path, options);

  @override
  FutureOr<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  ) => onDecode(response, path, options);
}

final class _FakeTransport implements StandardLinkTransport {
  _FakeTransport(this.onSend);

  final Future<StandardLazyResponse> Function(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  )
  onSend;

  @override
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  ) => onSend(request, path, options);
}

final class _Tag {
  const _Tag(this.value);
  final String value;
}

final class _InterceptPlugin extends StandardLinkPlugin {
  @override
  String get name => 'test-plugin';

  @override
  StandardLinkOptions init(StandardLinkOptions options) =>
      options.copyWith(interceptors: [(_, _) async => '__INTERCEPTED__']);
}

void main() {
  group('StandardLink', () {
    test(
      'executes interceptors, codec, transportInterceptors, and transport in order',
      () async {
        final signal = CancelToken();
        final standardRequest = StandardRequest(
          method: 'POST',
          url: '/planet/create',
          headers: const {},
          body: '__standard_request__',
          signal: signal,
        );
        final standardResponse = StandardLazyResponse(
          status: 200,
          headers: const {},
          resolveBody: ([_]) async => '__body__',
        );

        final events = <String>[];
        final encodeCalls = <(Object?, List<String>, ClientOptions)>[];
        final sendCalls = <(StandardRequest, List<String>, ClientOptions)>[];
        final decodeCalls =
            <(StandardLazyResponse, List<String>, ClientOptions)>[];
        final interceptorSeen = <StandardLinkInterceptorOptions>[];
        final transportInterceptorSeen =
            <StandardLinkTransportInterceptorOptions>[];

        final codec = _FakeCodec(
          onEncode: (input, path, options) {
            events.add('encode');
            encodeCalls.add((input, path, options));
            return standardRequest;
          },
          onDecode: (response, path, options) {
            events.add('decode');
            decodeCalls.add((response, path, options));
            return const StandardLinkCodecOutput('__output__');
          },
        );
        final transport = _FakeTransport((request, path, options) async {
          events.add('send');
          sendCalls.add((request, path, options));
          return standardResponse;
        });

        final link = StandardLink(
          codec,
          transport,
          options: StandardLinkOptions(
            interceptors: [
              (options, next) async {
                events.add('interceptor:before');
                interceptorSeen.add(options);
                final result = await next();
                events.add('interceptor:after');
                return result;
              },
            ],
            transportInterceptors: [
              (options, next) async {
                events.add('transportInterceptor:before');
                transportInterceptorSeen.add(options);
                final response = await next();
                events.add('transportInterceptor:after');
                return response;
              },
            ],
          ),
        );

        const context = ClientContext([_Tag('ctx')]);
        final options = ClientOptions(
          context: context,
          signal: signal,
          lastEventId: '__lastEventId__',
        );

        final output = await link.call(
          const ['planet', 'create'],
          const {'name': 'Earth'},
          options,
        );

        expect(output, '__output__');
        expect(events, [
          'interceptor:before',
          'encode',
          'transportInterceptor:before',
          'send',
          'transportInterceptor:after',
          'decode',
          'interceptor:after',
        ]);

        expect(encodeCalls, hasLength(1));
        expect(encodeCalls[0].$1, const {'name': 'Earth'});
        expect(encodeCalls[0].$2, const ['planet', 'create']);
        expect(encodeCalls[0].$3, options);

        expect(sendCalls, hasLength(1));
        expect(sendCalls[0].$1, same(standardRequest));
        expect(sendCalls[0].$2, const ['planet', 'create']);
        expect(sendCalls[0].$3, options);

        expect(decodeCalls, hasLength(1));
        expect(decodeCalls[0].$1, same(standardResponse));
        expect(decodeCalls[0].$2, const ['planet', 'create']);
        expect(decodeCalls[0].$3, options);

        expect(interceptorSeen, hasLength(1));
        expect(interceptorSeen[0].path, const ['planet', 'create']);
        expect(interceptorSeen[0].input, const {'name': 'Earth'});
        expect(interceptorSeen[0].clientOptions, options);

        expect(transportInterceptorSeen, hasLength(1));
        expect(transportInterceptorSeen[0].request, same(standardRequest));
        expect(transportInterceptorSeen[0].path, const ['planet', 'create']);
        expect(transportInterceptorSeen[0].clientOptions, options);
      },
    );

    test(
      'propagates interceptor modifications to codec and transport',
      () async {
        late StandardRequest sentRequest;
        late Object? encodedInput;
        late List<String> encodedPath;

        final codec = _FakeCodec(
          onEncode: (input, path, options) {
            encodedInput = input;
            encodedPath = path;
            return StandardRequest(
              method: 'POST',
              url: '/${path.join('/')}',
              headers: const {},
              body: input,
            );
          },
          onDecode: (_, _, _) => const StandardLinkCodecOutput('ok'),
        );
        final transport = _FakeTransport((request, _, _) async {
          sentRequest = request;
          return StandardLazyResponse(
            status: 200,
            headers: const {},
            resolveBody: ([_]) async => undefined,
          );
        });

        final link = StandardLink(
          codec,
          transport,
          options: StandardLinkOptions(
            interceptors: [
              (options, next) => next(
                options.copyWith(path: const ['rewritten'], input: 'changed'),
              ),
            ],
            transportInterceptors: [
              (options, next) => next(
                options.copyWith(
                  request: options.request.copyWith(
                    headers: const {
                      'x-added': ['1'],
                    },
                  ),
                ),
              ),
            ],
          ),
        );

        expect(
          await link.call(const ['orig'], 'in', const ClientOptions()),
          'ok',
        );
        expect(encodedPath, const ['rewritten']);
        expect(encodedInput, 'changed');
        expect(sentRequest.headers, const {
          'x-added': ['1'],
        });
      },
    );

    test(
      'throws decoded error when codec returns StandardLinkCodecError',
      () async {
        final error = ORPCError('NOT_FOUND');
        final codec = _FakeCodec(
          onEncode: (_, _, _) => const StandardRequest(
            method: 'POST',
            url: '/test',
            headers: {},
            body: undefined,
          ),
          onDecode: (_, _, _) => StandardLinkCodecError(error),
        );
        final transport = _FakeTransport(
          (_, _, _) async => StandardLazyResponse(
            status: 404,
            headers: const {},
            resolveBody: ([_]) async => undefined,
          ),
        );

        final link = StandardLink(codec, transport);
        await expectLater(
          link.call(const ['test'], 'input', const ClientOptions()),
          throwsA(same(error)),
        );
      },
    );

    test('supports plugins', () async {
      final codec = _FakeCodec(
        onEncode: (_, _, _) => throw UnimplementedError(),
        onDecode: (_, _, _) => throw UnimplementedError(),
      );
      final transport = _FakeTransport(
        (_, _, _) async => throw UnimplementedError(),
      );

      final link = StandardLink(
        codec,
        transport,
        options: StandardLinkOptions(plugins: [_InterceptPlugin()]),
      );

      expect(
        await link.call(const ['test'], 'input', const ClientOptions()),
        '__INTERCEPTED__',
      );
    });
  });
}
