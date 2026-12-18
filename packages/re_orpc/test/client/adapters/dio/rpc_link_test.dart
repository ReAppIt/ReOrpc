import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/procedure.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

typedef _CapturedRequest = ({
  RequestOptions options,
  Uint8List? bodyBytes,
  Future<void>? cancelFuture,
});

final class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Uint8List? bodyBytes,
    Future<void>? cancelFuture,
  )
  _handler;

  final List<_CapturedRequest> requests = [];
  int closeCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Uint8List? bodyBytes;
    if (requestStream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
      bodyBytes = builder.takeBytes();
    }
    requests.add((
      options: options,
      bodyBytes: bodyBytes,
      cancelFuture: cancelFuture,
    ));
    return _handler(options, bodyBytes, cancelFuture);
  }

  @override
  void close({bool force = false}) => closeCalls++;
}

ResponseBody _jsonResponse(Object? body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: const {
      'content-type': ['application/json'],
    },
  );
}

void main() {
  group('RPCLink (Dio adapter)', () {
    test(
      'calls endpoint with byte stream, exact JSON bytes, and headers',
      () async {
        final adapter = _FakeAdapter(
          (_, _, _) async => _jsonResponse({'json': 'pong'}),
        );
        final dio = Dio()..httpClientAdapter = adapter;

        final client = ORPCClient(
          RPCLink(origin: 'http://api.example.com', dio: dio),
        );

        expect(await client.child('ping').call('input'), 'pong');
        expect(adapter.requests, hasLength(1));

        final captured = adapter.requests.single;
        expect(captured.options.uri.toString(), 'http://api.example.com/ping');
        expect(captured.options.method, 'POST');
        expect(captured.options.responseType, ResponseType.stream);
        expect(captured.options.validateStatus(500), isTrue);
        expect(captured.options.validateStatus(302), isTrue);
        expect(captured.options.headers['content-type'], 'application/json');
        expect(utf8.decode(captured.bodyBytes!), '{"json":"input"}');
      },
    );

    test('sends no body and no content-type when input is undefined', () async {
      final adapter = _FakeAdapter(
        (_, _, _) async => ResponseBody.fromBytes(const [], 200),
      );
      final dio = Dio()..httpClientAdapter = adapter;

      final client = ORPCClient(
        RPCLink(origin: 'http://api.example.com/', url: '/rpc', dio: dio),
      );

      expect(
        await client.child('values').child('nothing').call(undefined),
        isNull,
      );

      final captured = adapter.requests.single;
      expect(
        captured.options.uri.toString(),
        'http://api.example.com/rpc/values/nothing',
      );
      expect(captured.options.method, 'POST');
      expect(captured.bodyBytes, isNull);
      expect(captured.options.headers.containsKey('content-type'), isFalse);
    });

    test('sends QUERY requests with body-encoded input', () async {
      final adapter = _FakeAdapter(
        (_, _, _) async => _jsonResponse({'json': 'pong'}),
      );
      final dio = Dio()..httpClientAdapter = adapter;

      final client = ORPCClient(
        RPCLink(
          origin: 'http://api.example.com',
          method: (_, _, _) => 'QUERY',
          dio: dio,
        ),
      );

      expect(await client.child('ping').call('input'), 'pong');
      final captured = adapter.requests.single;
      expect(captured.options.method, 'QUERY');
      expect(utf8.decode(captured.bodyBytes!), '{"json":"input"}');
    });

    test(
      'supports async headers, base url query, and strips trailing slash from origin',
      () async {
        final adapter = _FakeAdapter(
          (_, _, _) async => _jsonResponse({'json': 'pong'}),
        );
        final dio = Dio()..httpClientAdapter = adapter;

        final client = ORPCClient(
          RPCLink(
            origin: 'http://api.example.com/',
            url: '/rpc?token=abc',
            headers: (_, path, input) async => {
              'X-Custom-Header': '${path.join('.')}:$input',
            },
            dio: dio,
          ),
        );

        expect(await client.child('ping').call('input'), 'pong');

        final captured = adapter.requests.single;
        expect(
          captured.options.uri.toString(),
          'http://api.example.com/rpc/ping?token=abc',
        );
        expect(captured.options.headers['x-custom-header'], 'ping:input');
      },
    );

    test('a call keeps the receive timeout of the Dio it was given', () async {
      final adapter = _FakeAdapter(
        (_, _, _) async => _jsonResponse({'json': 'ok'}),
      );
      final dio = Dio(BaseOptions(receiveTimeout: const Duration(seconds: 10)))
        ..httpClientAdapter = adapter;

      final client = ORPCClient(
        RPCLink(origin: 'http://api.example.com', dio: dio),
      );

      await client.child('ping').call();
      expect(
        adapter.requests.single.options.receiveTimeout,
        const Duration(seconds: 10),
      );
    });

    test('an ORPCStream drops the receive timeout of its Dio', () async {
      final adapter = _FakeAdapter(
        (_, _, _) async => ResponseBody.fromString(
          'event: close\ndata: {"json":"end"}\n\n',
          200,
          headers: const {
            'content-type': ['text/event-stream'],
          },
        ),
      );
      final dio = Dio(BaseOptions(receiveTimeout: const Duration(seconds: 10)))
        ..httpClientAdapter = adapter;

      final stream = streamProcedure<Object?, Object?>(
        ORPCClient(RPCLink(origin: 'http://api.example.com', dio: dio)),
        const ['feed'],
        undefined,
        (value) => value,
        (value) => value,
        null,
      );

      expect(await stream.toList(), isEmpty);
      expect(await stream.returnValue, 'end');
      expect(adapter.requests.single.options.receiveTimeout, Duration.zero);
    });

    test('an ORPCStream that nothing answers ends at the idle timeout', () {
      fakeAsync((async) {
        var adapterCancelled = false;
        final adapter = _FakeAdapter((_, _, cancelFuture) async {
          await cancelFuture;
          adapterCancelled = true;
          throw StateError('aborted');
        });
        final dio = Dio()..httpClientAdapter = adapter;

        final stream = streamProcedure<Object?, Object?>(
          ORPCClient(
            RPCLink(
              origin: 'http://api.example.com',
              dio: dio,
              eventStreamIdleTimeout: const Duration(seconds: 5),
            ),
          ),
          const ['feed'],
          undefined,
          (value) => value,
          (value) => value,
          null,
        );

        Object? error;
        stream.listen((_) {}, onError: (Object e) => error = e);

        async.elapse(const Duration(seconds: 4));
        expect(error, isNull);
        expect(adapterCancelled, isFalse);

        async.elapse(const Duration(seconds: 2));
        expect(
          error,
          isA<EventStreamDecoderError>().having(
            (e) => e.message,
            'message',
            'Event Stream idle timeout',
          ),
        );
        expect(adapterCancelled, isTrue);
      });
    });

    test('aborts in-flight request when CancelToken cancels', () async {
      final requestStarted = Completer<void>();
      final adapter = _FakeAdapter((_, _, cancelFuture) async {
        requestStarted.complete();
        await cancelFuture;
        throw StateError('aborted');
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ORPCClient(
        RPCLink(origin: 'http://api.example.com', dio: dio),
      );

      final cancelToken = CancelToken();
      final future = client
          .child('slow')
          .call(null, ClientOptions(signal: cancelToken));
      await requestStarted.future;
      cancelToken.cancel('stop');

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
    });

    test('a transport interceptor can replace the aborting signal', () async {
      final replacement = CancelToken();
      final requestStarted = Completer<void>();
      final adapter = _FakeAdapter((_, _, cancelFuture) async {
        requestStarted.complete();
        await cancelFuture;
        throw StateError('aborted');
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ORPCClient(
        RPCLink(
          origin: 'http://api.example.com',
          dio: dio,
          transportInterceptors: [
            (options, next) => next(
              options.copyWith(
                request: options.request.copyWith(signal: replacement),
              ),
            ),
          ],
        ),
      );

      final call = client.child('ping').call();
      await requestStarted.future;
      replacement.cancel('stop');

      await expectLater(
        call,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
    });

    test('close() leaves a Dio it was given open', () {
      final adapter = _FakeAdapter(
        (_, _, _) async => _jsonResponse({'json': 'ok'}),
      );
      final dio = Dio()..httpClientAdapter = adapter;

      RPCLink(origin: 'http://api.example.com', dio: dio).close(force: true);

      expect(adapter.closeCalls, 0);
    });

    test(
      'cancelling an event stream cancels Dio adapter request token',
      () async {
        final controller = StreamController<Uint8List>();
        var adapterCancelled = false;

        final adapter = _FakeAdapter((_, _, cancelFuture) async {
          unawaited(cancelFuture?.then((_) => adapterCancelled = true));
          return ResponseBody(
            controller.stream,
            200,
            headers: const {
              'content-type': ['text/event-stream'],
            },
          );
        });
        final dio = Dio()..httpClientAdapter = adapter;
        final client = ORPCClient(
          RPCLink(origin: 'http://api.example.com', dio: dio),
        );

        final result = await client.child('events').call();
        final iterator = result! as AsyncIteratorObject<Object?, Object?>;

        controller.add(
          Uint8List.fromList(utf8.encode('data: {"json":{"n":1}}\n\n')),
        );
        final first = await iterator.next();
        expect(first, isA<IteratorYield<Object?, Object?>>());
        expect((first as IteratorYield<Object?, Object?>).value, {'n': 1});

        await iterator.cancel();
        await Future<void>.microtask(() {});
        expect(adapterCancelled, isTrue);

        await controller.close();
      },
    );

    test(
      'throws MalformedResponseError for 302, 200 HTML, 502 HTML, and invalid JSON',
      () async {
        final cases = <(String, ResponseBody)>[
          (
            '302 redirect',
            ResponseBody.fromString(
              'Found',
              302,
              headers: const {
                'location': ['/login'],
                'content-type': ['text/plain; charset=utf-8'],
              },
            ),
          ),
          (
            '200 HTML',
            ResponseBody.fromString(
              '<html><body>Captive Portal</body></html>',
              200,
              headers: const {
                'content-type': ['text/html; charset=utf-8'],
              },
            ),
          ),
          (
            '502 HTML',
            ResponseBody.fromString(
              '<html><body>502 Bad Gateway</body></html>',
              502,
              headers: const {
                'content-type': ['text/html; charset=utf-8'],
              },
            ),
          ),
          (
            '200 invalid JSON',
            ResponseBody.fromString(
              '{broken',
              200,
              headers: const {
                'content-type': ['application/json'],
              },
            ),
          ),
        ];

        for (final (label, body) in cases) {
          final adapter = _FakeAdapter((_, _, _) async => body);
          final dio = Dio()..httpClientAdapter = adapter;
          final client = ORPCClient(
            RPCLink(origin: 'http://api.example.com', dio: dio),
          );

          await expectLater(
            client.child('test').call(),
            throwsA(isA<MalformedResponseError>()),
            reason: label,
          );
        }
      },
    );

    test('matches official @orpc/client requests byte-for-byte', () async {
      final cases =
          <
            (
              String label,
              String url,
              String Function(ClientOptions, List<String>, Object?)? method,
              int maxUrlLength,
              List<String> path,
              Object? input,
              ClientOptions options,
              String expectedMethod,
              String expectedUrl,
              String? expectedContentType,
              String? expectedLastEventId,
              String? expectedBody,
            )
          >[
            (
              'POST plain',
              '/rpc',
              null,
              2083,
              const ['users', 'get'],
              const {'id': 'u1'},
              const ClientOptions(),
              'POST',
              'http://127.0.0.1:9999/rpc/users/get',
              'application/json',
              null,
              '{"json":{"id":"u1"}}',
            ),
            (
              'POST undefined',
              '/rpc',
              null,
              2083,
              const ['values', 'nothing'],
              undefined,
              const ClientOptions(),
              'POST',
              'http://127.0.0.1:9999/rpc/values/nothing',
              null,
              null,
              null,
            ),
            (
              'POST null',
              '/rpc',
              null,
              2083,
              const ['values', 'echo'],
              null,
              const ClientOptions(),
              'POST',
              'http://127.0.0.1:9999/rpc/values/echo',
              'application/json',
              null,
              '{"json":null}',
            ),
            (
              'POST natives',
              '/rpc',
              null,
              2083,
              const ['values', 'echo'],
              {
                'at': DateTime.utc(1970),
                'big': BigInt.parse('9007199254740993'),
                'nan': double.nan,
                'inf': double.infinity,
                'negInf': double.negativeInfinity,
                'url': Uri.parse('https://example.com/a?b=1'),
                'set': <Object?>{'a', DateTime.utc(1970, 1, 1, 0, 0, 1)},
                'map': RPCMap<Object?, Object?>({
                  BigInt.one: DateTime.utc(1970, 1, 1, 0, 0, 2),
                }),
                'omitted': undefined,
                'arr': <Object?>[undefined, 1],
              },
              const ClientOptions(lastEventId: 'evt-9'),
              'POST',
              'http://127.0.0.1:9999/rpc/values/echo',
              'application/json',
              'evt-9',
              '{"json":{"at":"1970-01-01T00:00:00.000Z","big":"9007199254740993","nan":null,"inf":"Infinity","negInf":"-Infinity","url":"https://example.com/a?b=1","set":["a","1970-01-01T00:00:01.000Z"],"map":[["1","1970-01-01T00:00:02.000Z"]],"arr":[null,1]},"meta":[["date","at"],["bigint","big"],["nan","nan"],["infinity","inf"],["infinity","negInf"],["url","url"],["date","set",1],["set","set"],["bigint","map",0,0],["date","map",0,1],["map","map"],["undefined","arr",0]]}',
            ),
            (
              'GET undefined',
              '/rpc',
              (_, _, _) => 'GET',
              2083,
              const ['http', 'getAllowed'],
              undefined,
              const ClientOptions(),
              'GET',
              'http://127.0.0.1:9999/rpc/http/getAllowed?data=',
              null,
              null,
              null,
            ),
            (
              'GET special chars + date',
              '/rpc',
              (_, _, _) => 'GET',
              2083,
              const ['http', 'getAllowed'],
              {'message': 'a b*c~d+&=/#?', 'at': DateTime.utc(1970)},
              const ClientOptions(),
              'GET',
              'http://127.0.0.1:9999/rpc/http/getAllowed?data=%7B%22json%22%3A%7B%22message%22%3A%22a+b*c%7Ed%2B%26%3D%2F%23%3F%22%2C%22at%22%3A%221970-01-01T00%3A00%3A00.000Z%22%7D%2C%22meta%22%3A%5B%5B%22date%22%2C%22at%22%5D%5D%7D',
              null,
              null,
              null,
            ),
            (
              'GET existing query',
              '/rpc?existing=1',
              (_, _, _) => 'GET',
              2083,
              const ['http', 'getAllowed'],
              const {'message': 'a b'},
              const ClientOptions(),
              'GET',
              'http://127.0.0.1:9999/rpc/http/getAllowed?existing=1&data=%7B%22json%22%3A%7B%22message%22%3A%22a+b%22%7D%7D',
              null,
              null,
              null,
            ),
            (
              'GET past maxUrlLength',
              '/rpc',
              (_, _, _) => 'GET',
              40,
              const ['http', 'getAllowed'],
              const {'message': 'a long message that exceeds limit'},
              const ClientOptions(),
              'POST',
              'http://127.0.0.1:9999/rpc/http/getAllowed',
              'application/json',
              null,
              '{"json":{"message":"a long message that exceeds limit"}}',
            ),
            (
              'POST encoded segment',
              '/rpc',
              null,
              2083,
              const ['with/slash', 'a b'],
              const {'ok': true},
              const ClientOptions(),
              'POST',
              'http://127.0.0.1:9999/rpc/with%2Fslash/a%20b',
              'application/json',
              null,
              '{"json":{"ok":true}}',
            ),
          ];

      for (final (
            label,
            url,
            method,
            maxUrlLength,
            path,
            input,
            options,
            expectedMethod,
            expectedUrl,
            expectedContentType,
            expectedLastEventId,
            expectedBody,
          )
          in cases) {
        final adapter = _FakeAdapter(
          (_, _, _) async => ResponseBody.fromBytes(const [], 200),
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final link = RPCLink(
          origin: 'http://127.0.0.1:9999',
          url: url,
          dio: dio,
          method: method,
          maxUrlLength: maxUrlLength,
          headers: (_, _, _) => const {'x-custom': 'val'},
        );

        await link.call(path, input, options);

        final captured = adapter.requests.single;
        expect(captured.options.method, expectedMethod, reason: label);
        expect(captured.options.path, expectedUrl, reason: label);
        // Dart's `Uri.parse` normalizes RFC 3986 unreserved `%7E` to `~`.
        expect(
          captured.options.uri.toString(),
          expectedUrl.replaceAll('%7E', '~'),
          reason: label,
        );
        expect(
          captured.options.headers['content-type'],
          expectedContentType,
          reason: label,
        );
        expect(
          captured.options.headers['last-event-id'],
          expectedLastEventId,
          reason: label,
        );
        expect(captured.options.headers['x-custom'], 'val', reason: label);
        expect(
          captured.bodyBytes == null ? null : utf8.decode(captured.bodyBytes!),
          expectedBody,
          reason: label,
        );
      }
    });
  });
}
