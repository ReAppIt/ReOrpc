import 'package:re_orpc/src/shared/http.dart';
import 'package:test/test.dart';

void main() {
  group('pathToHttpPath', () {
    test('produces a leading slash', () {
      expect(pathToHttpPath([]), '/');
    });

    test('joins plain segments', () {
      expect(pathToHttpPath(['a', 'b', 'c']), '/a/b/c');
    });

    test('encodes special characters', () {
      expect(
        pathToHttpPath(['hello world', 'foo&bar', '100%']),
        '/hello%20world/foo%26bar/100%25',
      );
    });

    test('encodes slashes inside segments', () {
      expect(pathToHttpPath(['a/b']), '/a%2Fb');
    });
  });

  group('mergeHttpPath', () {
    test('joins two simple paths', () {
      expect(mergeHttpPath('/api', '/users'), '/api/users');
    });

    test('joins root with a path', () {
      expect(mergeHttpPath('/', '/users'), '/users');
    });

    test('joins a path with root', () {
      expect(mergeHttpPath('/api', '/'), '/api/');
    });

    test('strips trailing slash from a before joining', () {
      expect(mergeHttpPath('/api/', '/users'), '/api/users');
    });

    test('only removes one trailing slash', () {
      expect(mergeHttpPath('/api//', '/users'), '/api//users');
    });

    test('handles nested segments in a', () {
      expect(mergeHttpPath('/api/v1', '/users'), '/api/v1/users');
    });

    test('handles nested segments in b', () {
      expect(mergeHttpPath('/api', '/users/123'), '/api/users/123');
    });

    test('handles nested segments in both', () {
      expect(
        mergeHttpPath('/api/v2', '/users/profile'),
        '/api/v2/users/profile',
      );
    });
  });

  group('safeEncodeURIComponent', () {
    test('encodes well-formed input', () {
      expect(safeEncodeURIComponent('test'), 'test');
      expect(safeEncodeURIComponent('test value&=#'), 'test%20value%26%3D%23');
      expect(
        safeEncodeURIComponent('λ世界😀'),
        '%CE%BB%E4%B8%96%E7%95%8C%F0%9F%98%80',
      );
      expect(safeEncodeURIComponent(''), '');
    });

    test('replaces lone surrogates with U+FFFD instead of throwing', () {
      expect(safeEncodeURIComponent('\uD800'), '%EF%BF%BD');
      expect(safeEncodeURIComponent('\uDC00'), '%EF%BF%BD');
      expect(
        safeEncodeURIComponent('a\uD800b\uDFFFc'),
        'a%EF%BF%BDb%EF%BF%BDc',
      );
      expect(safeEncodeURIComponent('\uDC00\uD800'), '%EF%BF%BD%EF%BF%BD');
      expect(safeEncodeURIComponent('😀\uD83D'), '%F0%9F%98%80%EF%BF%BD');
      expect(
        safeEncodeURIComponent('\u{1F600}\uDE00'),
        '%F0%9F%98%80%EF%BF%BD',
      );
      expect(
        safeEncodeURIComponent('\u{10FFFF}\uD800'),
        '%F4%8F%BF%BF%EF%BF%BD',
      );
      expect(
        safeEncodeURIComponent('\uD800\u{10000}\uDFFF'),
        '%EF%BF%BD%F0%90%80%80%EF%BF%BD',
      );
    });
  });

  group('safeDecodeURIComponent', () {
    test('decodes well-formed input', () {
      expect(safeDecodeURIComponent('test'), 'test');
      expect(safeDecodeURIComponent('test%20value'), 'test value');
      expect(safeDecodeURIComponent('%CE%BB%E4%B8%96%E7%95%8C'), 'λ世界');
      expect(safeDecodeURIComponent('%f0%9f%98%80'), '😀');
      expect(safeDecodeURIComponent(''), '');
    });

    test('returns malformed input as-is instead of throwing', () {
      expect(safeDecodeURIComponent('invalid%20value%'), 'invalid%20value%');
      expect(safeDecodeURIComponent('%ZZ'), '%ZZ');
      expect(safeDecodeURIComponent('%E4%B8'), '%E4%B8');
      expect(safeDecodeURIComponent('%C0%AF'), '%C0%AF');
      expect(safeDecodeURIComponent('%ED%A0%80'), '%ED%A0%80');
      expect(safeDecodeURIComponent('%F4%90%80%80'), '%F4%90%80%80');
      expect(safeDecodeURIComponent('%E4%B8%AD%ZZ'), '%E4%B8%AD%ZZ');
      expect(safeDecodeURIComponent('%FF-%E2%82%AC'), '%FF-%E2%82%AC');
    });
  });
}
