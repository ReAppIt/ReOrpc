import 'package:dio/dio.dart';
import 'package:re_orpc/src/client/adapters/dio/response.dart';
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
