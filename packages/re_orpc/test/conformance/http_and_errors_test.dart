@Tags(['conformance'])
library;

import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/rpc_link.dart';
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/client/utils.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

import 'server_helper.dart';

void main() {
  late ConformanceServer server;

  setUpAll(() async {
    server = await ConformanceServer.start();
  });

  tearDownAll(() async {
    await server.stop();
  });

  group('http', () {
    test(
      'http.getAllowed uses GET and falls back to POST past maxUrlLength',
      () async {
        final getLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          method: (_, _, _) => 'GET',
          maxUrlLength: 200,
        );
        addTearDown(() => getLink.close(force: true));
        final orpc = ORPCClient(getLink);

        // No input via GET (?data=)
        expectDeepEqual(await orpc.child('http').child('getAllowed').call(), {
          'method': 'GET',
          'message': '',
          'at': null,
        });

        // Small input with native Date + special form-encoded characters via GET
        final at = DateTime.utc(2025, 5, 6, 7, 8, 9, 123);
        expectDeepEqual(
          await orpc.child('http').child('getAllowed').call({
            'message': 'hi there *~+&',
            'at': at,
          }),
          {'method': 'GET', 'message': 'hi there *~+&', 'at': at},
        );

        // Large input exceeding maxUrlLength falls back to POST
        final bigMessage = 'x' * 250;
        expectDeepEqual(
          await orpc.child('http').child('getAllowed').call({
            'message': bigMessage,
            'at': at,
          }),
          {'method': 'POST', 'message': bigMessage, 'at': at},
        );
      },
    );

    test(
      'http.postOnly accepts POST and fails on GET with MalformedResponseError',
      () async {
        final postLink = RPCLink(origin: server.origin, url: '/rpc');
        final getLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          method: (_, _, _) => 'GET',
        );
        addTearDown(() {
          postLink.close(force: true);
          getLink.close(force: true);
        });

        expect(
          await ORPCClient(
            postLink,
          ).child('http').child('postOnly').call({'ok': true}),
          {'ok': true},
        );

        Object? caught;
        try {
          await ORPCClient(
            getLink,
          ).child('http').child('postOnly').call({'ok': true});
        } on Object catch (e) {
          caught = e;
        }

        expect(caught, isA<MalformedResponseError>());
        final error = caught! as MalformedResponseError;
        expect(error.response.status, 404);
        expect(error.message, 'Not Found');
      },
    );

    test(
      'http.inspect echoes method, headers, content-type, and last-event-id',
      () async {
        final postLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          headers: (_, path, _) async => {
            'X-Test-Header': 'from-${path.join('.')}',
          },
        );
        final getLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          method: (_, _, _) => 'GET',
          headers: (_, _, _) => const {'X-Mode': 'get'},
        );
        addTearDown(() {
          postLink.close(force: true);
          getLink.close(force: true);
        });

        final withInput =
            await ORPCClient(postLink).child('http').child('inspect').call({
                  'tag': 'alpha',
                }, const ClientOptions(lastEventId: 'evt-42'))
                as Map<String, Object?>;
        expect(withInput['method'], 'POST');
        expect(withInput['tag'], 'alpha');
        final postHeaders = withInput['headers']! as Map<String, Object?>;
        expect(postHeaders['x-test-header'], 'from-http.inspect');
        expect(postHeaders['last-event-id'], 'evt-42');
        expect(postHeaders['content-type'], 'application/json');

        // Undefined input must omit content-type header completely.
        final withoutInput =
            await ORPCClient(
                  postLink,
                ).child('http').child('inspect').call(undefined)
                as Map<String, Object?>;
        expect(withoutInput['method'], 'POST');
        expect(withoutInput['tag'], isNull);
        final noInputHeaders = withoutInput['headers']! as Map<String, Object?>;
        expect(noInputHeaders.containsKey('content-type'), isFalse);

        final viaGet =
            await ORPCClient(
                  getLink,
                ).child('http').child('inspect').call({'tag': 'beta'})
                as Map<String, Object?>;
        expect(viaGet['method'], 'GET');
        expect(viaGet['tag'], 'beta');
        expect((viaGet['headers']! as Map<String, Object?>)['x-mode'], 'get');
      },
    );
  });

  group('errors', () {
    late RPCLink link;
    late ORPCClient orpc;

    setUp(() {
      link = RPCLink(origin: server.origin, url: '/rpc');
      orpc = ORPCClient(link);
    });

    tearDown(() => link.close(force: true));

    test(
      'errors.defined decodes defined ORPCError with native data and status',
      () async {
        // NOT_FOUND with Date + BigInt
        final notFound = await safe(
          orpc.child('errors').child('defined').call({
            'code': 'NOT_FOUND',
            'id': 'item-1',
          }),
        );
        expect(notFound.isSuccess, isFalse);
        expect(notFound.definedError, isNotNull);
        expect(notFound.definedError, same(notFound.error));
        expect(notFound.definedError!.defined, isTrue);
        expect(notFound.definedError!.code, 'NOT_FOUND');
        expect(notFound.definedError!.message, 'Item not found');
        expectDeepEqual(notFound.definedError!.data, {
          'id': 'item-1',
          'when': DateTime.utc(1970),
          'score': BigInt.from(42),
        });
        expect(
          (notFound.definedError!.cause! as ResponseError).response.status,
          404,
        );

        // FORBIDDEN with no data
        final forbidden = await safe(
          orpc.child('errors').child('defined').call({'code': 'FORBIDDEN'}),
        );
        expect(forbidden.definedError, isNotNull);
        expect(forbidden.definedError!.defined, isTrue);
        expect(forbidden.definedError!.code, 'FORBIDDEN');
        expect(forbidden.definedError!.message, 'Access denied');
        expect(forbidden.definedError!.data, isNull);
        expect(
          (forbidden.definedError!.cause! as ResponseError).response.status,
          403,
        );

        // CONFLICT with Date + Set
        final conflict = await safe(
          orpc.child('errors').child('defined').call({'code': 'CONFLICT'}),
        );
        expect(conflict.definedError, isNotNull);
        expect(conflict.definedError!.defined, isTrue);
        expect(conflict.definedError!.code, 'CONFLICT');
        expectDeepEqual(conflict.definedError!.data, {
          'at': DateTime.utc(1970, 1, 1, 0, 0, 1),
          'keys': <Object?>{'k1', 'k2'},
        });
        expect(
          (conflict.definedError!.cause! as ResponseError).response.status,
          409,
        );

        // OK succeeds
        final ok = await safe(
          orpc.child('errors').child('defined').call({'code': 'OK'}),
        );
        expect(ok.isSuccess, isTrue);
        expect(ok.data, {'ok': true});
      },
    );

    test(
      'errors.undefinedError decodes undefined ORPCError with native data and status',
      () async {
        final res = await safe(
          orpc.child('errors').child('undefinedError').call({}),
        );
        expect(res.isSuccess, isFalse);
        expect(res.definedError, isNull);
        expect(res.error, isA<ORPCError>());

        final err = res.error! as ORPCError;
        expect(err.defined, isFalse);
        expect(err.code, 'INTERNAL_SERVER_ERROR');
        expect(err.message, 'Unexpected failure');
        expectDeepEqual(err.data, {
          'at': DateTime.utc(1970),
          'count': BigInt.from(99),
          'url': Uri.parse('https://example.com/error'),
        });
        expect((err.cause! as ResponseError).response.status, 500);

        final custom = await safe(
          orpc.child('errors').child('undefinedError').call({
            'code': 'TOO_MANY_REQUESTS',
            'message': 'Slow down',
            'includeNatives': false,
          }),
        );
        final customErr = custom.error! as ORPCError;
        expect(customErr.defined, isFalse);
        expect(customErr.code, 'TOO_MANY_REQUESTS');
        expect(customErr.message, 'Slow down');
        expect(customErr.data, isNull);
        expect((customErr.cause! as ResponseError).response.status, 429);

        expect(
          await orpc.child('errors').child('undefinedError').call({
            'throwError': false,
          }),
          {'ok': true},
        );
      },
    );
  });

  group('cancellation', () {
    test('retry.slow is aborted promptly by CancelToken', () async {
      final link = RPCLink(origin: server.origin, url: '/rpc');
      addTearDown(() => link.close(force: true));
      final orpc = ORPCClient(link);

      final token = CancelToken();
      final stopwatch = Stopwatch()..start();
      final future = orpc.child('retry').child('slow').call({
        'delayMs': 5000,
      }, ClientOptions(signal: token));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      token.cancel('user cancelled');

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
  });

  group('plain non-oRPC routes', () {
    test('/plain/html (200 HTML) throws MalformedResponseError', () async {
      final link = RPCLink(origin: server.origin, url: '/plain');
      addTearDown(() => link.close(force: true));

      Object? caught;
      try {
        await ORPCClient(link).child('html').call();
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isA<MalformedResponseError>());
      final error = caught! as MalformedResponseError;
      expect(error.response.status, 200);
      expect(
        error.response.body,
        isA<String>().having((s) => s, 'html', contains('Captive Portal')),
      );
    });

    test('/plain/untyped (no content type) is never a result', () async {
      final link = RPCLink(origin: server.origin, url: '/plain');
      addTearDown(() => link.close(force: true));

      await expectLater(
        ORPCClient(link).child('untyped').call(),
        throwsA(isA<MalformedResponseError>()),
      );
    });

    test(
      '/plain/redirect (unfollowed 302) throws MalformedResponseError',
      () async {
        // POST does not auto-follow 302 in dart:io HttpClient.
        final postLink = RPCLink(origin: server.origin, url: '/plain');
        // GET with followRedirects: false also receives the raw 302.
        final noFollowDio = Dio(BaseOptions(followRedirects: false));
        final getLink = RPCLink(
          origin: server.origin,
          url: '/plain',
          dio: noFollowDio,
          method: (_, _, _) => 'GET',
        );
        addTearDown(() {
          postLink.close(force: true);
          noFollowDio.close(force: true);
        });

        for (final link in [postLink, getLink]) {
          Object? caught;
          try {
            await ORPCClient(link).child('redirect').call();
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<MalformedResponseError>());
          final error = caught! as MalformedResponseError;
          expect(error.response.status, 302);
          expect(error.message, 'Unexpected redirect response (302).');
          expect(error.response.headers['location'], ['/plain/html']);
        }
      },
    );

    test(
      '/plain/bad-gateway (502 HTML) throws MalformedResponseError',
      () async {
        final link = RPCLink(origin: server.origin, url: '/plain');
        addTearDown(() => link.close(force: true));

        Object? caught;
        try {
          await ORPCClient(link).child('bad-gateway').call();
        } on Object catch (e) {
          caught = e;
        }

        expect(caught, isA<MalformedResponseError>());
        final error = caught! as MalformedResponseError;
        expect(error.response.status, 502);
      },
    );
  });
}
