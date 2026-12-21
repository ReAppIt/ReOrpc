import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show ResponseBody;
import 'package:re_orpc/src/client/adapters/dio/body.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

ResponseBody _responseFromChunks(List<List<int>> chunks) {
  return ResponseBody(
    Stream<Uint8List>.fromIterable(chunks.map(Uint8List.fromList)),
    200,
  );
}

void main() {
  group('toDioBody', () {
    const baseHeaders = <String, List<String>>{
      'x-custom-header': ['custom-value'],
    };

    test('undefined drops content-type and standard-server headers', () {
      final (body, headers) = toDioBody(undefined, {
        ...baseHeaders,
        'content-type': ['text/html'],
        'standard-server': ['file'],
        'content-length': ['10'],
      });

      expect(body, isNull);
      expect(headers, {
        'x-custom-header': ['custom-value'],
      });
    });

    test('the last of two names that differ only by case wins', () {
      final (_, headers) = toDioBody(undefined, {
        'authorization': ['old'],
        'Authorization': ['new'],
      });

      expect(headers, {
        'authorization': ['new'],
      });
    });

    test('json encodes payload and sets application/json', () {
      final (body, headers) = toDioBody({'foo': 'bar'}, baseHeaders);

      expect(body, '{"foo":"bar"}');
      expect(headers, {
        'x-custom-header': ['custom-value'],
        'content-type': ['application/json'],
      });
    });

    test(
      'keeps a given content-type and sets standard-server hint when needed',
      () {
        final (_, jsonCharsetHeaders) = toDioBody(
          {'foo': 'bar'},
          {
            'content-type': ['application/json; charset=utf-8'],
            'standard-server': ['file'],
          },
        );
        expect(jsonCharsetHeaders, {
          'content-type': ['application/json; charset=utf-8'],
        });

        final (_, problemJsonHeaders) = toDioBody(
          {'foo': 'bar'},
          {
            'content-type': ['application/problem+json'],
            'standard-server': ['file'],
          },
        );
        expect(problemJsonHeaders, {
          'content-type': ['application/problem+json'],
          'standard-server': ['json'],
        });

        final (_, removedContentTypeHeaders) = toDioBody(
          {'foo': 'bar'},
          {
            'content-type': [],
            'standard-server': ['file'],
          },
        );
        expect(removedContentTypeHeaders, {
          'content-type': <String>[],
          'standard-server': ['json'],
        });
      },
    );
  });

  group('toStandardBody', () {
    test('returns undefined for empty json body', () async {
      final body = ResponseBody.fromString('', 200);
      expect(
        await toStandardBody(body, const {
          'content-type': ['application/json'],
        }),
        undefined,
      );
    });

    test('returns undefined when the declared hint is none', () async {
      final body = ResponseBody.fromString('ignored', 200);
      expect(
        await toStandardBody(body, const {
          'standard-server': ['none'],
        }),
        undefined,
      );
    });

    test('returns the bytes of a body sent without a content type', () async {
      expect(
        await toStandardBody(ResponseBody.fromString('', 200), const {}),
        undefined,
      );
      expect(
        await toStandardBody(ResponseBody.fromString('<h1>', 200), const {}),
        utf8.encode('<h1>'),
      );
    });

    test('parses json and strips leading UTF-8 BOM', () async {
      final body = ResponseBody.fromString('\uFEFF{"foo":"bar"}', 200);
      expect(
        await toStandardBody(body, const {
          'standard-server': ['json'],
        }),
        {'foo': 'bar'},
      );
    });

    test('decodes multi-byte UTF-8 JSON split across byte chunks', () async {
      final full = utf8.encode('{"text":"héllo € 🎉"}');
      final chunks = <List<int>>[
        for (var i = 0; i < full.length; i++) [full[i]],
      ];

      expect(
        await toStandardBody(_responseFromChunks(chunks), const {
          'content-type': ['application/json'],
        }),
        {'text': 'héllo € 🎉'},
      );
    });

    test('returns AsyncIteratorObject for event-stream', () async {
      final body = ResponseBody.fromString(
        'event: message\ndata: 123\n\nevent: close\ndata: 456\n\n',
        200,
      );

      final result = await toStandardBody(body, const {
        'standard-server': ['event-stream'],
      });

      expect(result, isA<AsyncIteratorObject<Object?, Object?>>());
      final iterator = result! as AsyncIteratorObject<Object?, Object?>;
      expect(await iterator.next(), const IteratorYield<Object?, Object?>(123));
      expect(await iterator.next(), const IteratorDone<Object?, Object?>(456));
    });

    test(
      'returns String for text/* bodies and Uint8List for binary bodies',
      () async {
        final html = ResponseBody.fromString('<h1>Captive Portal</h1>', 200);
        expect(
          await toStandardBody(html, const {
            'content-type': ['text/html; charset=utf-8'],
            'content-length': ['23'],
          }),
          '<h1>Captive Portal</h1>',
        );

        final binary = ResponseBody.fromBytes([0x00, 0xff, 0x01], 200);
        expect(
          await toStandardBody(binary, const {
            'content-type': ['application/octet-stream'],
          }),
          Uint8List.fromList([0x00, 0xff, 0x01]),
        );
      },
    );

    test('throws on reading body more than once except hint=none', () async {
      final body = ResponseBody.fromString('{"foo":"bar"}', 200);
      const headers = {
        'content-type': ['application/json'],
      };

      expect(await toStandardBody(body, headers), {'foo': 'bar'});
      await expectLater(
        toStandardBody(body, headers),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Failed to read body: body stream already read',
          ),
        ),
      );
      expect(
        await toStandardBody(body, headers, hint: StandardBodyHint.none),
        undefined,
      );
    });

    test('prefers explicit hint over standard-server header', () async {
      final body = ResponseBody.fromString('raw data', 200);
      final result = await toStandardBody(body, const {
        'standard-server': ['json'],
      }, hint: StandardBodyHint.octetStream);
      expect(result, Uint8List.fromList(utf8.encode('raw data')));
    });
  });
}
