import 'package:dio/dio.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void main() {
  group('StandardRequest', () {
    test(
      'copyWith preserves unspecified fields and replaces specified ones',
      () {
        final token1 = CancelToken();
        final token2 = CancelToken();
        final request = StandardRequest(
          method: 'POST',
          url: '/rpc/users/get',
          headers: {
            'content-type': ['application/json'],
          },
          body: {'json': 1},
          signal: token1,
        );

        final updated = request.copyWith(
          method: 'GET',
          url: '/rpc/users/list',
          headers: {
            'accept': ['application/json'],
          },
          body: undefined,
          signal: token2,
        );

        expect(updated.method, 'GET');
        expect(updated.url, '/rpc/users/list');
        expect(updated.headers, {
          'accept': ['application/json'],
        });
        expect(updated.body, undefined);
        expect(updated.signal, same(token2));

        final sameBody = request.copyWith(url: '/other');
        expect(sameBody.method, 'POST');
        expect(sameBody.url, '/other');
        expect(sameBody.body, {'json': 1});
        expect(sameBody.signal, same(token1));

        final clearedBody = request.copyWith(body: null);
        expect(clearedBody.body, isNull);
      },
    );
  });

  group('StandardLazyResponse', () {
    test('forwards optional hint to resolveBody', () async {
      StandardBodyHint? receivedHint;
      final response = StandardLazyResponse(
        status: 200,
        headers: {
          'content-type': ['application/json'],
        },
        resolveBody: ([hint]) async {
          receivedHint = hint;
          return {'ok': true};
        },
      );

      expect(await response.resolveBody(StandardBodyHint.json), {'ok': true});
      expect(receivedHint, StandardBodyHint.json);
    });
  });
}
