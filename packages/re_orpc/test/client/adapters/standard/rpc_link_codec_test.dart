import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/rpc_link_codec.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/rpc_serializer.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

void main() {
  group('RPCLinkCodec', () {
    final serializer = RPCSerializer();

    test('uses sensible defaults when no options provided', () async {
      final codec = RPCLinkCodec();
      final request = await codec.encodeInput('input', const [
        'ping',
      ], const ClientOptions());

      expect(request.url, '/ping');
      expect(request.method, 'POST');
      expect(request.headers, isEmpty);
      expect(request.body, {'json': 'input'});
    });

    test('rejects GET as fallbackMethod', () {
      expect(() => RPCLinkCodec(fallbackMethod: 'GET'), throwsArgumentError);
    });

    group('encodeInput', () {
      test('with method=POST (default)', () async {
        final codec = RPCLinkCodec(url: '/api', serializer: serializer);
        final signal = CancelToken();

        final request = await codec.encodeInput('input', const [
          'ping',
        ], ClientOptions(signal: signal));

        expect(request.url, '/api/ping');
        expect(request.method, 'POST');
        expect(request.headers, isEmpty);
        expect(request.body, {'json': 'input'});
        expect(request.signal, same(signal));
      });

      test(
        'with method=GET serializes input as WHATWG form-encoded query param',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            method: (_, _, _) => 'GET',
            serializer: serializer,
          );
          final signal = CancelToken();

          final request = await codec.encodeInput(
            {'message': 'a b*c~d', 'at': DateTime.utc(1970)},
            const ['ping'],
            ClientOptions(signal: signal),
          );

          expect(request.method, 'GET');
          expect(request.body, undefined);
          expect(request.signal, same(signal));

          // Space -> `+`, `*` unencoded, `~` -> `%7E` matching JS URLSearchParams.
          final expectedJson = jsonEncode({
            'json': {'message': 'a b*c~d', 'at': '1970-01-01T00:00:00.000Z'},
            'meta': [
              ['date', 'at'],
            ],
          });
          expect(request.url, startsWith('/api/ping?data='));
          final rawData = request.url.substring('/api/ping?data='.length);
          expect(rawData, contains('a+b*c%7Ed'));
          expect(
            Uri.decodeComponent(rawData.replaceAll('+', ' ')),
            expectedJson,
          );
        },
      );

      test(
        'with method=GET uses empty data param when input is undefined',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            method: (_, _, _) => 'GET',
            serializer: serializer,
          );

          final request = await codec.encodeInput(undefined, const [
            'ping',
          ], const ClientOptions());

          expect(request.method, 'GET');
          expect(request.body, undefined);
          expect(request.url, '/api/ping?data=');
        },
      );

      test('with method=PUT sends body', () async {
        final codec = RPCLinkCodec(
          url: '/api',
          method: (_, _, _) => 'PUT',
          serializer: serializer,
        );

        final request = await codec.encodeInput(
          const {'data': 123},
          const ['test'],
          const ClientOptions(),
        );

        expect(request.method, 'PUT');
        expect(request.body, {
          'json': {'data': 123},
        });
        expect(request.url, '/api/test');
      });

      test(
        'falls back to fallbackMethod when GET url exceeds maxUrlLength',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            method: (_, _, _) => 'GET',
            maxUrlLength: 10,
            fallbackMethod: 'PATCH',
            serializer: serializer,
          );

          final request = await codec.encodeInput('input', const [
            'ping',
          ], const ClientOptions());

          expect(request.method, 'PATCH');
          expect(request.body, {'json': 'input'});
          expect(request.url, '/api/ping');
        },
      );

      test(
        'falls back to QUERY with a body when GET url exceeds maxUrlLength',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            method: (_, _, _) => 'GET',
            maxUrlLength: 10,
            fallbackMethod: 'QUERY',
            serializer: serializer,
          );

          final request = await codec.encodeInput('input', const [
            'ping',
          ], const ClientOptions());

          expect(request.method, 'QUERY');
          expect(request.body, {'json': 'input'});
          expect(request.url, '/api/ping');
        },
      );

      test(
        'falls back to POST by default when GET url exceeds maxUrlLength',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            method: (_, _, _) => 'GET',
            maxUrlLength: 10,
            serializer: serializer,
          );

          final request = await codec.encodeInput('input', const [
            'ping',
          ], const ClientOptions());

          expect(request.method, 'POST');
          expect(request.body, {'json': 'input'});
          expect(request.url, '/api/ping');
        },
      );

      test('uses GET when url length equals maxUrlLength exactly', () async {
        final baseCodec = RPCLinkCodec(
          url: '/api',
          method: (_, _, _) => 'GET',
          maxUrlLength: 1000,
          serializer: serializer,
        );
        final probe = await baseCodec.encodeInput('hi', const [
          'ping',
        ], const ClientOptions());

        final exactCodec = RPCLinkCodec(
          url: '/api',
          method: (_, _, _) => 'GET',
          maxUrlLength: probe.url.length,
          serializer: serializer,
        );
        final exact = await exactCodec.encodeInput('hi', const [
          'ping',
        ], const ClientOptions());
        expect(exact.method, 'GET');

        final overCodec = RPCLinkCodec(
          url: '/api',
          method: (_, _, _) => 'GET',
          maxUrlLength: probe.url.length - 1,
          serializer: serializer,
        );
        final over = await overCodec.encodeInput('hi', const [
          'ping',
        ], const ClientOptions());
        expect(over.method, 'POST');
        expect(over.url, '/api/ping');
      });

      test('falls back to POST when GET with AsyncIteratorObject', () async {
        final codec = RPCLinkCodec(
          url: '/api',
          method: (_, _, _) => 'GET',
          serializer: serializer,
        );
        final iterator = AsyncIteratorClass<Object?, Object?>(
          () async => const IteratorDone(),
          (_) {},
        );

        final request = await codec.encodeInput(iterator, const [
          'test',
        ], const ClientOptions());

        expect(request.method, 'POST');
        expect(request.body, isA<AsyncIteratorObject<Object?, Object?>>());
      });

      test(
        'merges last-event-id header when present including empty string',
        () async {
          final codec = RPCLinkCodec(
            url: '/api',
            headers: (_, _, _) => const {
              'X-Custom': ['value'],
            },
            serializer: serializer,
          );

          final request = await codec.encodeInput('input', const [
            'ping',
          ], const ClientOptions(lastEventId: ''));

          expect(request.headers, {
            'x-custom': ['value'],
            'last-event-id': [''],
          });
        },
      );

      test('does not merge last-event-id when absent', () async {
        final codec = RPCLinkCodec(
          url: '/api',
          headers: (_, _, _) => const {
            'x-custom': ['value'],
          },
          serializer: serializer,
        );

        final request = await codec.encodeInput('input', const [
          'ping',
        ], const ClientOptions());

        expect(request.headers, {
          'x-custom': ['value'],
        });
      });

      test(
        'passes options, path, and input to headers, url, method, and maxUrlLength resolvers',
        () async {
          const options = ClientOptions(lastEventId: '1');
          final seen = <String>[];

          final codec = RPCLinkCodec(
            resolveUrl: (o, p, i) {
              expect(o, options);
              expect(p, const ['ping']);
              expect(i, 'input');
              seen.add('url');
              return '/dynamic';
            },
            headers: (o, p, i) {
              expect(o, options);
              expect(p, const ['ping']);
              expect(i, 'input');
              seen.add('headers');
              return const {
                'x-dynamic': ['yes'],
              };
            },
            method: (o, p, i) {
              expect(o, options);
              expect(p, const ['ping']);
              expect(i, 'input');
              seen.add('method');
              return 'GET';
            },
            resolveMaxUrlLength: (o, p, i) {
              expect(o, options);
              expect(p, const ['ping']);
              expect(i, 'input');
              seen.add('maxUrlLength');
              return 10;
            },
            fallbackMethod: 'PATCH',
            serializer: serializer,
          );

          final request = await codec.encodeInput('input', const [
            'ping',
          ], options);

          expect(seen, ['headers', 'method', 'url', 'maxUrlLength']);
          expect(request.url, '/dynamic/ping');
          expect(request.method, 'PATCH');
          expect(request.headers, {
            'x-dynamic': ['yes'],
            'last-event-id': ['1'],
          });
        },
      );

      test('strips trailing slash from base url', () async {
        final codec = RPCLinkCodec(url: '/prefix/', serializer: serializer);
        final request = await codec.encodeInput('input', const [
          'test',
        ], const ClientOptions());

        expect(request.url, '/prefix/test');
      });

      test('appends data param to existing query string on GET', () async {
        final codec = RPCLinkCodec(
          url: '/prefix?existing=1',
          method: (_, _, _) => 'GET',
          serializer: serializer,
        );
        final request = await codec.encodeInput('input', const [
          'test',
        ], const ClientOptions());

        expect(request.url, startsWith('/prefix/test?existing=1&data='));
      });

      test('preserves hash in url', () async {
        final codec = RPCLinkCodec(url: '/prefix#frag', serializer: serializer);
        final request = await codec.encodeInput('input', const [
          'test',
        ], const ClientOptions());

        expect(request.url, '/prefix/test#frag');
      });

      test('handles nested paths and encodes path segments', () async {
        final codec = RPCLinkCodec(url: '/api', serializer: serializer);

        final nested = await codec.encodeInput('input', const [
          'nested',
          'path',
          'here',
        ], const ClientOptions());
        expect(nested.url, '/api/nested/path/here');

        final encoded = await codec.encodeInput('input', const [
          'with/slash',
        ], const ClientOptions());
        expect(encoded.url, '/api/with%2Fslash');
      });
    });

    group('decodeResponse', () {
      final codec = RPCLinkCodec(url: '/api', serializer: serializer);

      for (final status in [100, 199, 200, 204]) {
        test('treats status $status as success', () async {
          final serialized = serializer.serialize({'data': 'hello'});
          final result = await codec.decodeResponse(
            StandardLazyResponse(
              status: status,
              headers: const {},
              resolveBody: ([_]) async => serialized,
            ),
            const ['test'],
            const ClientOptions(),
          );

          expect(result, isA<StandardLinkCodecOutput>());
          expect((result as StandardLinkCodecOutput).output, {'data': 'hello'});
        });
      }

      for (final status in [300, 301, 302, 304, 307, 308, 399]) {
        test(
          'throws MalformedResponseError on unfollowed 3xx status $status',
          () async {
            final serialized = serializer.serialize({'data': 'sneaky'});
            Object? caught;
            try {
              await codec.decodeResponse(
                StandardLazyResponse(
                  status: status,
                  headers: const {
                    'location': ['/login'],
                  },
                  resolveBody: ([_]) async => serialized,
                ),
                const ['test'],
                const ClientOptions(),
              );
            } on Object catch (e) {
              caught = e;
            }

            expect(caught, isA<MalformedResponseError>());
            final error = caught! as MalformedResponseError;
            expect(error.response.status, status);
            expect(error.response.headers, const {
              'location': ['/login'],
            });
          },
        );
      }

      for (final status in [400, 401, 403, 404, 500, 599, 600]) {
        test('treats status $status with ORPCError body as error', () async {
          final error = ORPCError('BAD_REQUEST');
          final serialized = serializer.serialize(error.toJson());

          final result = await codec.decodeResponse(
            StandardLazyResponse(
              status: status,
              headers: const {},
              resolveBody: ([_]) async => serialized,
            ),
            const ['test'],
            const ClientOptions(),
          );

          expect(result, isA<StandardLinkCodecError>());
        });
      }

      test('decodes ORPCError JSON with ResponseError cause', () async {
        final error = ORPCError(
          'NOT_FOUND',
          message: 'Resource not found',
          data: {'id': '123', 'at': DateTime.utc(1970)},
        );
        final serialized = serializer.serialize(error.toJson());

        final result = await codec.decodeResponse(
          StandardLazyResponse(
            status: 404,
            headers: const {
              'x-request-id': ['abc'],
            },
            resolveBody: ([_]) async => serialized,
          ),
          const ['test'],
          const ClientOptions(),
        );

        expect(result, isA<StandardLinkCodecError>());
        final decodedError =
            (result as StandardLinkCodecError).error as ORPCError;
        expect(decodedError.code, 'NOT_FOUND');
        expect(decodedError.message, 'Resource not found');
        expect(decodedError.data, {'id': '123', 'at': DateTime.utc(1970)});
        expect(decodedError.cause, isA<ResponseError>());
        expect(decodedError.cause, isNot(isA<MalformedResponseError>()));

        final cause = decodedError.cause! as ResponseError;
        expect(cause.message, 'Received a 404 response.');
        expect(cause.response.status, 404);
        expect(cause.response.headers, const {
          'x-request-id': ['abc'],
        });
        expect(cause.response.body, serialized);
      });

      test(
        'throws MalformedResponseError on non-ORPCError error response',
        () async {
          final serialized = serializer.serialize({'something': 'unexpected'});
          Object? caught;
          try {
            await codec.decodeResponse(
              StandardLazyResponse(
                status: 403,
                headers: const {
                  'x-header': ['value'],
                },
                resolveBody: ([_]) async => serialized,
              ),
              const ['test'],
              const ClientOptions(),
            );
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<MalformedResponseError>());
          final error = caught! as MalformedResponseError;
          expect(error.message, 'Forbidden');
          expect(error.response.status, 403);
          expect(error.response.headers, const {
            'x-header': ['value'],
          });
          expect(error.response.body, serialized);
        },
      );

      test(
        'throws MalformedResponseError on invalid RPC response format',
        () async {
          Object? caught;
          try {
            await codec.decodeResponse(
              StandardLazyResponse(
                status: 200,
                headers: const {},
                resolveBody: ([_]) async => {'meta': 123},
              ),
              const ['test'],
              const ClientOptions(),
            );
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<MalformedResponseError>());
          final error = caught! as MalformedResponseError;
          expect(error.message, 'Invalid RPC response format.');
          expect(error.response.status, 200);
          expect(error.response.body, {'meta': 123});
          expect(error.cause, isA<FormatException>());
        },
      );

      test(
        'wraps FormatException from resolveBody as MalformedResponseError',
        () async {
          Object? caught;
          try {
            await codec.decodeResponse(
              StandardLazyResponse(
                status: 200,
                headers: const {
                  'content-type': ['application/json'],
                },
                resolveBody: ([_]) async =>
                    throw const FormatException('Unexpected token'),
              ),
              const ['test'],
              const ClientOptions(),
            );
          } on Object catch (e) {
            caught = e;
          }

          expect(caught, isA<MalformedResponseError>());
          final error = caught! as MalformedResponseError;
          expect(error.message, 'Invalid RPC response format.');
          expect(error.cause, isA<FormatException>());
        },
      );

      final invalidSuccessBodies = <(String, Object?)>[
        ('a string', 'hello'),
        ('an array', [1, 2, 3]),
        ('null', null),
        ('an object with unknown keys', {'status': 'maintenance'}),
      ];

      for (final (label, body) in invalidSuccessBodies) {
        test(
          'throws MalformedResponseError on a 200 body that is $label',
          () async {
            Object? caught;
            try {
              await codec.decodeResponse(
                StandardLazyResponse(
                  status: 200,
                  headers: const {
                    'content-type': ['application/json'],
                  },
                  resolveBody: ([_]) async => body,
                ),
                const ['test'],
                const ClientOptions(),
              );
            } on Object catch (e) {
              caught = e;
            }

            expect(caught, isA<MalformedResponseError>());
            final error = caught! as MalformedResponseError;
            expect(error.message, 'Invalid RPC response format.');
            expect(error.response.body, body);
            expect(error.cause, isA<FormatException>());
          },
        );
      }

      test(
        'decodes empty envelope, null json, and undefined body as null',
        () async {
          for (final body in [
            <String, Object?>{},
            {'json': null},
            undefined,
          ]) {
            final result = await codec.decodeResponse(
              StandardLazyResponse(
                status: 200,
                headers: const {},
                resolveBody: ([_]) async => body,
              ),
              const ['test'],
              const ClientOptions(),
            );
            expect(result, const StandardLinkCodecOutput(null));
          }
        },
      );

      test('infers message of a non-envelope error body', () async {
        Object? caught;
        try {
          await codec.decodeResponse(
            StandardLazyResponse(
              status: 502,
              headers: const {
                'content-type': ['text/plain'],
              },
              resolveBody: ([_]) async => 'Upstream is down',
            ),
            const ['test'],
            const ClientOptions(),
          );
        } on Object catch (e) {
          caught = e;
        }

        expect(caught, isA<MalformedResponseError>());
        final error = caught! as MalformedResponseError;
        expect(error.message, 'Upstream is down');
        expect(error.response.status, 502);
        expect(error.response.body, 'Upstream is down');
        expect(error.cause, isA<FormatException>());
      });

      test(
        'cancels an event-stream body when status is 3xx or >= 400',
        () async {
          for (final status in [302, 500]) {
            var cancelled = false;
            final iterator = AsyncIteratorClass<Object?, Object?>(
              () async => const IteratorDone(),
              (_) => cancelled = true,
            );

            await expectLater(
              codec.decodeResponse(
                StandardLazyResponse(
                  status: status,
                  headers: const {
                    'content-type': ['text/event-stream'],
                  },
                  resolveBody: ([_]) async => iterator,
                ),
                const ['test'],
                const ClientOptions(),
              ),
              throwsA(isA<MalformedResponseError>()),
            );

            expect(cancelled, isTrue, reason: 'status $status');
          }
        },
      );
    });
  });
}
