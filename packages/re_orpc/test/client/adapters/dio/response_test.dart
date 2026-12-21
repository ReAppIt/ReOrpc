import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/response.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void main() {
  group('toStandardLazyResponse', () {
    test(
      'exposes status, normalized headers, and lazy body resolution',
      () async {
        var listened = false;
        final body = ResponseBody(
          Stream<List<int>>.fromIterable(['{"value":123}'.codeUnits])
              .map((b) {
                listened = true;
                return ResponseBody.fromBytes(b, 206).stream;
              })
              .asyncExpand((s) => s),
          206,
        );

        final response = Response<ResponseBody>(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 206,
          headers: Headers.fromMap({
            'X-Custom-Header': ['custom-value'],
            'Content-Type': ['application/json'],
          }),
          data: body,
        );

        final lazy = toStandardLazyResponse(response);

        expect(lazy.status, 206);
        expect(lazy.headers, {
          'x-custom-header': ['custom-value'],
          'content-type': ['application/json'],
        });
        expect(listened, isFalse);

        expect(await lazy.resolveBody(), {'value': 123});
        expect(listened, isTrue);
      },
    );

    test('returns undefined when response data is null', () async {
      final response = Response<ResponseBody>(
        requestOptions: RequestOptions(path: '/empty'),
        statusCode: 204,
      );

      final lazy = toStandardLazyResponse(response);
      expect(lazy.status, 204);
      expect(await lazy.resolveBody(), undefined);
    });

    test('reports a connection lost mid-body as a DioException', () async {
      Response<ResponseBody> response(String contentType, Object error) {
        final stream = Stream<Uint8List>.multi((controller) {
          controller
            ..add(utf8.encode('data: 1\n\n'))
            ..addError(error, StackTrace.fromString('origin'))
            ..close();
        });
        return Response<ResponseBody>(
          requestOptions: RequestOptions(path: '/cut'),
          statusCode: 200,
          headers: Headers.fromMap({
            'content-type': [contentType],
          }),
          data: ResponseBody(stream, 200),
        );
      }

      final lost = StateError('connection closed');
      final isLost = isA<DioException>()
          .having((e) => e.type, 'type', DioExceptionType.connectionError)
          .having((e) => e.error, 'error', same(lost))
          .having((e) => e.requestOptions.path, 'path', '/cut')
          .having((e) => '${e.stackTrace}', 'stackTrace', 'origin');

      await expectLater(
        toStandardLazyResponse(
          response('application/json', lost),
        ).resolveBody(),
        throwsA(isLost),
      );

      final events =
          (await toStandardLazyResponse(
                response('text/event-stream', lost),
              ).resolveBody())!
              as AsyncIteratorObject<Object?, Object?>;
      expect(await events.next(), const IteratorYield<Object?, Object?>(1));
      await expectLater(events.next(), throwsA(isLost));

      final timeout = DioException.receiveTimeout(
        timeout: const Duration(seconds: 1),
        requestOptions: RequestOptions(path: '/cut'),
      );
      await expectLater(
        toStandardLazyResponse(
          response('application/json', timeout),
        ).resolveBody(),
        throwsA(same(timeout)),
      );
    });

    test('forwards explicit body hint to toStandardBody', () async {
      final response = Response<ResponseBody>(
        requestOptions: RequestOptions(path: '/hint'),
        statusCode: 200,
        headers: Headers.fromMap({
          'content-type': ['text/plain'],
        }),
        data: ResponseBody.fromString('{"a":1}', 200),
      );

      final lazy = toStandardLazyResponse(response);
      expect(await lazy.resolveBody(StandardBodyHint.json), {'a': 1});
    });
  });
}
