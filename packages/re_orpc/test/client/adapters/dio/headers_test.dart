import 'package:dio/dio.dart' show Headers;
import 'package:re_orpc/src/client/adapters/dio/headers.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:test/test.dart';

void main() {
  group('toStandardHeaders', () {
    test(
      'normalizes header names to lower-case and preserves multi-values',
      () {
        final headers = Headers.fromMap({
          'Content-Type': ['application/json'],
          'X-Custom-Header': ['custom-value'],
          'Set-Cookie': ['foo=bar', 'bar=baz', '3=3'],
        });

        expect(toStandardHeaders(headers), {
          'content-type': ['application/json'],
          'x-custom-header': ['custom-value'],
          'set-cookie': ['foo=bar', 'bar=baz', '3=3'],
        });
      },
    );
  });

  group('toDioHeaders', () {
    test('converts single values to String and preserves multi-values', () {
      const standardHeaders = <String, List<String>>{
        'content-type': ['application/json'],
        'x-custom-header': ['custom-value'],
        'set-cookie': ['foo=bar', 'bar=baz'],
        'empty-header': [],
      };

      expect(toDioHeaders(standardHeaders), {
        'content-type': 'application/json',
        'x-custom-header': 'custom-value',
        'set-cookie': ['foo=bar', 'bar=baz'],
      });
    });

    test(
      'flattens multi-value content-type to String for Dio compatibility',
      () {
        const standardHeaders = <String, List<String>>{
          'content-type': ['application/json', 'charset=utf-8'],
        };

        expect(toDioHeaders(standardHeaders), {
          'content-type': 'application/json, charset=utf-8',
        });
      },
    );

    test('skips HTTP/2 pseudo-headers', () {
      const standardHeaders = <String, List<String>>{
        ':method': ['POST'],
        ':path': ['/hello?foo=bar'],
        ':scheme': ['https'],
        ':authority': ['example.com'],
        'content-type': ['application/json'],
      };

      expect(toDioHeaders(standardHeaders), {
        'content-type': 'application/json',
      });
    });

    test('preserves empty string header values such as last-event-id', () {
      const StandardHeaders standardHeaders = {
        'last-event-id': [''],
      };

      expect(toDioHeaders(standardHeaders), {'last-event-id': ''});
    });
  });
}
