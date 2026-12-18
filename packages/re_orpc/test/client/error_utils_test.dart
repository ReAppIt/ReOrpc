import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/error_utils.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void main() {
  test('isDefinedError', () {
    final definedError = createORPCErrorFromJson({
      'defined': true,
      'code': 'BAD_REQUEST',
      'message': 'Bad Request',
    });

    expect(isDefinedError(definedError), isTrue);
    expect(isDefinedError(ORPCError('BAD_REQUEST')), isFalse);
    expect(isDefinedError(StateError('Regular error')), isFalse);
    expect(isDefinedError({'code': 'ERROR', 'defined': true}), isFalse);
    expect(isDefinedError(null), isFalse);
    expect(isDefinedError(undefined), isFalse);
  });

  group('toORPCError', () {
    test('returns same error if already ORPCError', () {
      final error = ORPCError('BAD_REQUEST', message: 'Bad request');
      expect(toORPCError(error), same(error));
    });

    test('converts regular error to ORPCError', () {
      final original = StateError('Something went wrong');
      final result = toORPCError(original);

      expect(result, isA<ORPCError>());
      expect(result.code, 'INTERNAL_SERVER_ERROR');
      expect(result.message, 'Internal Server Error');
      expect(result.cause, same(original));
    });

    test('converts arbitrary object to ORPCError', () {
      final result = toORPCError('Error string');

      expect(result, isA<ORPCError>());
      expect(result.code, 'INTERNAL_SERVER_ERROR');
      expect(result.message, 'Internal Server Error');
      expect(result.cause, 'Error string');
    });
  });

  group('isORPCErrorJson', () {
    Map<String, Object?> validJson() => {
      'defined': true,
      'code': 'BAD_REQUEST',
      'message': 'Bad request',
      'data': 'data',
    };

    test('returns true for valid ORPC error JSON', () {
      expect(isORPCErrorJson(validJson()), isTrue);
    });

    test('returns true for valid ORPC error JSON without data', () {
      final json = validJson()..remove('data');
      expect(isORPCErrorJson(json), isTrue);
    });

    test('returns false for object missing defined field', () {
      final json = validJson()..remove('defined');
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for object missing code field', () {
      final json = validJson()..remove('code');
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for object missing message field', () {
      final json = validJson()..remove('message');
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for object with invalid defined type', () {
      final json = validJson()..['defined'] = 'true';
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for object with invalid message type', () {
      final json = validJson()..['message'] = 400;
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for object with extra keys', () {
      final json = validJson()..['extraKey'] = 'extra';
      expect(isORPCErrorJson(json), isFalse);
    });

    test('returns false for non-object values', () {
      expect(isORPCErrorJson(null), isFalse);
      expect(isORPCErrorJson(undefined), isFalse);
      expect(isORPCErrorJson('string'), isFalse);
      expect(isORPCErrorJson(123), isFalse);
      expect(isORPCErrorJson(true), isFalse);
      expect(isORPCErrorJson(<Object?>[]), isFalse);
    });
  });

  group('createORPCErrorFromJson', () {
    Map<String, Object?> validJson() => {
      'defined': true,
      'code': 'BAD_REQUEST',
      'message': 'Bad request',
      'data': 'data',
    };

    test('creates ORPCError from valid JSON', () {
      final created = createORPCErrorFromJson(validJson());

      expect(created, isA<ORPCError>());
      expect(created.code, 'BAD_REQUEST');
      expect(created.message, 'Bad request');
      expect(created.data, 'data');
      expect(created.defined, isTrue);
    });

    test('creates ORPCError from JSON without data', () {
      final json = validJson()..remove('data');
      final created = createORPCErrorFromJson(json);

      expect(created, isA<ORPCError>());
      expect(created.data, isNull);
    });

    test('accepts additional cause option', () {
      final cause = StateError('Original cause');
      final created = createORPCErrorFromJson(validJson(), cause: cause);

      expect(created, isA<ORPCError>());
      expect(created.cause, same(cause));
    });
  });
}
