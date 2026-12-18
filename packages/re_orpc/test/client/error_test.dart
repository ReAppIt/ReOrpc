import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

class _ExtendedORPCError extends ORPCError {
  _ExtendedORPCError(super.code);
}

void main() {
  group('ORPCError', () {
    test(
      'stores code, message, data, cause, and defaults defined to false',
      () {
        final error = ORPCError(
          'BAD_GATEWAY',
          message: 'message',
          data: 'data',
          cause: 'cause',
        );

        expect(error.defined, isFalse);
        expect(error.code, 'BAD_GATEWAY');
        expect(error.message, 'message');
        expect(error.data, 'data');
        expect(error.cause, 'cause');
        expect(error.name, 'ORPCError');
      },
    );

    test('falls back to title-cased code as message', () {
      final error = ORPCError('BAD_GATEWAY');
      expect(error.message, 'Bad Gateway');
    });

    test('toJson returns wire object without cause', () {
      final error = ORPCError(
        'BAD_GATEWAY',
        message: 'message',
        data: 'data',
        cause: 'cause',
      );
      expect(error.toJson(), {
        'defined': false,
        'code': 'BAD_GATEWAY',
        'message': 'message',
        'data': 'data',
      });
    });

    test('supports subclassing and type checks', () {
      final orpcError = ORPCError('test');
      final extended = _ExtendedORPCError('test');
      final plainException = const FormatException('test');

      expect(orpcError, isA<ORPCError>());
      expect(orpcError, isA<Exception>());
      expect(orpcError, isNot(isA<_ExtendedORPCError>()));

      expect(extended, isA<ORPCError>());
      expect(extended, isA<_ExtendedORPCError>());
      expect(extended, isA<Exception>());

      expect(plainException, isNot(isA<ORPCError>()));
    });
  });

  group('ResponseError', () {
    test('stores response, custom message, and cause', () {
      const response = StandardResponse(
        status: 404,
        headers: {
          'x-request-id': ['abc'],
        },
        body: {'message': 'ignored'},
      );
      final cause = StateError('cause');
      final error = ResponseError(
        message: 'custom message',
        response: response,
        cause: cause,
      );

      expect(error, isA<Exception>());
      expect(error, isNot(isA<ORPCError>()));
      expect(error, isNot(isA<MalformedResponseError>()));
      expect(error.name, 'ResponseError');
      expect(error.message, 'custom message');
      expect(error.response, same(response));
      expect(error.cause, same(cause));
    });

    test('infers message from response status when omitted', () {
      final error = ResponseError(
        response: const StandardResponse(
          status: 404,
          headers: {},
          body: {'message': 'ignored'},
        ),
      );

      expect(error.message, 'Received a 404 response.');
      expect(error.cause, isNull);
    });
  });

  group('MalformedResponseError', () {
    test('stores response, custom message, and cause', () {
      const response = StandardResponse(
        status: 500,
        headers: {
          'x-header': ['value'],
        },
        body: {'something': 'unexpected'},
      );
      final cause = StateError('deserialize failed');
      final error = MalformedResponseError(
        message: 'Invalid RPC response format.',
        response: response,
        cause: cause,
      );

      expect(error, isA<Exception>());
      expect(error, isA<ResponseError>());
      expect(error, isNot(isA<ORPCError>()));
      expect(error.name, 'MalformedResponseError');
      expect(error.message, 'Invalid RPC response format.');
      expect(error.response, same(response));
      expect(error.cause, same(cause));
    });

    test('infers message from a string body', () {
      final error = MalformedResponseError(
        response: const StandardResponse(
          status: 500,
          headers: {},
          body: 'upstream exploded',
        ),
      );

      expect(error.message, 'upstream exploded');
    });

    test('infers message from body.message', () {
      final error = MalformedResponseError(
        response: const StandardResponse(
          status: 500,
          headers: {},
          body: {'message': 'upstream exploded', 'detail': 'ignored'},
        ),
      );

      expect(error.message, 'upstream exploded');
    });

    test('infers message from a common error code matching the status', () {
      expect(
        MalformedResponseError(
          response: const StandardResponse(
            status: 404,
            headers: {},
            body: {'detail': 'no message here'},
          ),
        ).message,
        'Not Found',
      );
      expect(
        MalformedResponseError(
          response: const StandardResponse(
            status: 503,
            headers: {},
            body: undefined,
          ),
        ).message,
        'Service Unavailable',
      );
      expect(
        MalformedResponseError(
          response: const StandardResponse(status: 411, headers: {}),
        ).message,
        'Length Required',
      );
    });

    test(
      'falls back to default message when status is uncommon and body has no message',
      () {
        final cases = <(String, Object?)>[
          ('empty string body', ''),
          ('empty body.message', {'message': ''}),
          ('oversized string body', 'x' * 257),
          ('oversized body.message', {'message': 'x' * 257}),
          ('non-string body.message', {'message': 42}),
          ('non-object body', 42),
        ];

        for (final (label, body) in cases) {
          final error = MalformedResponseError(
            response: StandardResponse(
              status: 599,
              headers: const {},
              body: body,
            ),
          );

          expect(error.message, 'Malformed oRPC Response', reason: label);
        }
      },
    );
  });
}
