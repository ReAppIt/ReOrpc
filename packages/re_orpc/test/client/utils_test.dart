import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/error_utils.dart';
import 'package:re_orpc/src/client/utils.dart';
import 'package:test/test.dart';

void main() {
  group('safe', () {
    test('captures successful value', () async {
      final result = await safe(Future<int>.value(1));

      expect(result.error, isNull);
      expect(result.data, 1);
      expect(result.definedError, isNull);
      expect(result.isSuccess, isTrue);
    });

    test('captures non-ORPC error with definedError null', () async {
      final error = StateError('boom');
      final result = await safe<int>(Future<int>.error(error));

      expect(result.error, same(error));
      expect(result.data, isNull);
      expect(result.definedError, isNull);
      expect(result.isSuccess, isFalse);
    });

    test('captures defined ORPCError in both error and definedError', () async {
      final error = createORPCErrorFromJson({
        'defined': true,
        'code': 'BAD_GATEWAY',
        'message': 'Bad Gateway',
        'data': {'reason': 'down'},
      });
      final result = await safe<int>(Future<int>.error(error));

      expect(result.error, same(error));
      expect(result.data, isNull);
      expect(result.definedError, same(error));
      expect(result.isSuccess, isFalse);
    });

    test('captures undefined ORPCError with definedError null', () async {
      final error = ORPCError('BAD_GATEWAY');
      final result = await safe<int>(Future<int>.error(error));

      expect(result.error, same(error));
      expect(result.data, isNull);
      expect(result.definedError, isNull);
      expect(result.isSuccess, isFalse);
    });
  });
}
