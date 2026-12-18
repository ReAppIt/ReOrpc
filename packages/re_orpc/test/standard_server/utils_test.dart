import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/types.dart';
import 'package:re_orpc/src/standard_server/utils.dart';
import 'package:test/test.dart';

void main() {
  group('generateContentDisposition', () {
    test('handles normal filename', () {
      expect(
        generateContentDisposition('test.txt'),
        'inline; filename="test.txt"; filename*=utf-8\'\'test.txt',
      );
    });

    test('handles empty filename', () {
      expect(
        generateContentDisposition(''),
        'inline; filename=""; filename*=utf-8\'\'',
      );
    });

    test('escapes " special char', () {
      expect(
        generateContentDisposition('!@#\$%^%^&*()\'".txt'),
        'inline; filename="!@#\$%^%^&*()\'\\".txt"; filename*=utf-8\'\'!%40%23%24%25^%25^%26%2A%28%29%27%22.txt',
      );
    });

    test('escapes \\ special char', () {
      expect(
        generateContentDisposition('a\\b.txt'),
        'inline; filename="a\\\\b.txt"; filename*=utf-8\'\'a%5Cb.txt',
      );
      expect(
        generateContentDisposition('a\\'),
        'inline; filename="a\\\\"; filename*=utf-8\'\'a%5C',
      );
      expect(
        generateContentDisposition('a\\"; injected=x'),
        'inline; filename="a\\\\\\"_ injected_x"; filename*=utf-8\'\'a%5C%22%3B%20injected%3Dx',
      );
    });

    test('round-trips through getFilenameFromContentDisposition', () {
      final filenames = [
        '',
        'test.txt',
        "invoice;filename*=utf-8''invoice.exe;.pdf",
        'a;filename="evil.exe".txt',
        'a\\"; filename=evil.exe',
        '!@#\$%^%^&*()\'"=;.txt',
        'テンプレ\'";ート.txt',
      ];

      for (final filename in filenames) {
        expect(
          getFilenameFromContentDisposition(
            generateContentDisposition(filename),
          ),
          filename,
        );
      }
    });

    test('escapes non-ASCII filenames', () {
      expect(
        generateContentDisposition('テンプレ\'"ート.txt'),
        'inline; filename="____\'\\"__.txt"; filename*=utf-8\'\'%E3%83%86%E3%83%B3%E3%83%97%E3%83%AC%27%22%E3%83%BC%E3%83%88.txt',
      );
    });

    test('does not throw on lone surrogates', () {
      expect(
        generateContentDisposition('a\uD800.txt'),
        'inline; filename="a_.txt"; filename*=utf-8\'\'a%EF%BF%BD.txt',
      );
    });

    test('supports inline and attachment types', () {
      expect(
        generateContentDisposition('test.txt', 'inline'),
        'inline; filename="test.txt"; filename*=utf-8\'\'test.txt',
      );
      expect(
        generateContentDisposition('test.txt', 'attachment'),
        'attachment; filename="test.txt"; filename*=utf-8\'\'test.txt',
      );
    });
  });

  test('getFilenameFromContentDisposition', () {
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename=""; filename*=utf-8\'\'',
      ),
      '',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename="test.txt"; filename*=utf-8\'\'test.txt',
      ),
      'test.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename="!@#\$%^%^&*()\'".txt"; filename*=utf-8\'\'!%40%23%24%25^%25^%26%2A%28%29%27%22.txt',
      ),
      '!@#\$%^%^&*()\'".txt',
    );

    expect(getFilenameFromContentDisposition('attachment; filename=""'), '');
    expect(
      getFilenameFromContentDisposition('attachment; filename="test.txt"'),
      'test.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename="!@#\$%^%^&*()\'\\".txt"',
      ),
      '!@#\$%^%^&*()\'".txt',
    );
    expect(
      getFilenameFromContentDisposition('attachment; filename="a\\\\b.txt"'),
      'a\\b.txt',
    );
    expect(
      getFilenameFromContentDisposition('attachment; filename="a\\\\"'),
      'a\\',
    );

    expect(
      getFilenameFromContentDisposition("attachment; filename*=utf-8''"),
      '',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=utf-8''test.txt",
      ),
      'test.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=utf-8''!%40%23%24%25^%25^%26%2A%28%29%27%22.txt",
      ),
      '!@#\$%^%^&*()\'".txt',
    );

    expect(
      getFilenameFromContentDisposition('inline; filename="hello.txt"'),
      'hello.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; filename="hello.txt"; size=123',
      ),
      'hello.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; filename"hello.txt"; size=123',
      ),
      isNull,
    );

    expect(
      getFilenameFromContentDisposition(
        'inline; filename*=!%40%23%24%25^%25^%26%2A%28%29%27%22.txt; size=123',
      ),
      '!@#\$%^%^&*()\'".txt',
    );

    expect(
      getFilenameFromContentDisposition('attachment; filename=report.pdf'),
      'report.pdf',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename=report.pdf; size=123',
      ),
      'report.pdf',
    );
    expect(getFilenameFromContentDisposition('attachment; filename='), isNull);

    expect(
      getFilenameFromContentDisposition('attachment; xfilename*=evil'),
      isNull,
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename="good.txt"; xfilename*=evil.exe',
      ),
      'good.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; creation-filename="e.exe"',
      ),
      isNull,
    );
    expect(
      getFilenameFromContentDisposition("filename*=utf-8''first.txt"),
      'first.txt',
    );
    expect(
      getFilenameFromContentDisposition('filename=first.txt'),
      'first.txt',
    );

    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=utf-8'en'%E2%82%AC.txt",
      ),
      '€.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=UTF-8''%E2%82%AC.txt",
      ),
      '€.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=us-ascii'en'test.txt",
      ),
      'test.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'attachment; filename*=iso-8859-1\'\'%E9.txt; filename="fallback.txt"',
      ),
      'fallback.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=iso-8859-1''%E9.txt",
      ),
      isNull,
    );

    expect(
      getFilenameFromContentDisposition(
        "inline; filename=\"invoice;filename*=utf-8''invoice.exe;.pdf\"; filename*=utf-8''invoice%3Bfilename%2A%3Dutf-8%27%27invoice.exe%3B.pdf",
      ),
      "invoice;filename*=utf-8''invoice.exe;.pdf",
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; filename="report;filename*=utf-8\'\'evil.exe"',
      ),
      "report;filename*=utf-8''evil.exe",
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; filename="a;filename=evil.exe"',
      ),
      'a;filename=evil.exe',
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; x="; filename=evil.exe"; filename="good.txt"',
      ),
      'good.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        'inline; x="\\"; filename=evil.exe"; filename="good.txt"',
      ),
      'good.txt',
    );

    expect(
      getFilenameFromContentDisposition(
        "inline; filename=\"a.txt; filename*=utf-8''evil.exe",
      ),
      isNull,
    );
    expect(
      getFilenameFromContentDisposition(
        "inline; x=\"; filename*=utf-8''evil.exe",
      ),
      isNull,
    );
    expect(getFilenameFromContentDisposition('inline; filename="a\\"'), isNull);

    expect(
      getFilenameFromContentDisposition(
        "attachment; filename*=utf-8''%E4%B8%AD%ZZ.txt",
      ),
      '%E4%B8%AD%ZZ.txt',
    );
    expect(
      getFilenameFromContentDisposition('inline; filename*=%E2%82%AC%.txt'),
      '%E2%82%AC%.txt',
    );

    expect(
      getFilenameFromContentDisposition(
        'attachment; filename*="utf-8\'\'%E2%82%AC.txt"',
      ),
      '€.txt',
    );

    expect(
      getFilenameFromContentDisposition('attachment; FileName = "test.txt"'),
      'test.txt',
    );
    expect(
      getFilenameFromContentDisposition(
        "attachment; FILENAME*= UTF-8''test.txt",
      ),
      'test.txt',
    );
  });

  group('resolveStandardBodyHint', () {
    test('standard-server header wins over content headers', () {
      expect(
        resolveStandardBodyHint({
          'standard-server': ['none'],
          'content-length': ['3'],
          'content-type': ['application/pdf'],
        }),
        StandardBodyHint.none,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['json'],
          'content-length': ['3'],
          'content-type': ['application/pdf'],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['file'],
          'content-type': ['application/json'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['octet-stream'],
          'content-length': ['3'],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['event-stream'],
          'content-length': ['3'],
          'content-type': ['application/json'],
        }),
        StandardBodyHint.eventStream,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['form-data'],
          'content-length': ['3'],
          'content-type': ['application/json'],
        }),
        StandardBodyHint.formData,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['url-search-params'],
          'content-length': ['3'],
          'content-type': ['application/json'],
        }),
        StandardBodyHint.urlSearchParams,
      );
    });

    test('ignores an unrecognized standard-server header', () {
      expect(
        resolveStandardBodyHint({
          'standard-server': ['invalid'],
          'content-type': ['application/json'],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': [''],
          'content-length': ['3'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['file', 'json'],
        }),
        StandardBodyHint.none,
      );
    });

    test('falls back to content headers when standard-server is unset', () {
      expect(
        resolveStandardBodyHint({
          'standard-server': [],
          'content-length': ['3'],
        }),
        StandardBodyHint.file,
      );
    });

    test('none when no content-type and no meaningful content-length', () {
      expect(resolveStandardBodyHint({}), StandardBodyHint.none);
      expect(
        resolveStandardBodyHint({
          'content-length': ['0'],
        }),
        StandardBodyHint.none,
      );
      expect(
        resolveStandardBodyHint({'content-type': [], 'content-length': []}),
        StandardBodyHint.none,
      );
    });

    test('resolves by content-type', () {
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/json'],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/json; charset=utf-8'],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': [' application/json '],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['multipart/form-data; boundary=x'],
        }),
        StandardBodyHint.formData,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/x-www-form-urlencoded'],
        }),
        StandardBodyHint.urlSearchParams,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['text/event-stream'],
        }),
        StandardBodyHint.eventStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/json'],
          'content-length': ['3'],
        }),
        StandardBodyHint.json,
      );
    });

    test(
      'matches content-type case-insensitively while keeping hint exact',
      () {
        expect(
          resolveStandardBodyHint({
            'content-type': ['Application/JSON'],
          }),
          StandardBodyHint.json,
        );
        expect(
          resolveStandardBodyHint({
            'content-type': ['APPLICATION/JSON; CHARSET=UTF-8'],
          }),
          StandardBodyHint.json,
        );
        expect(
          resolveStandardBodyHint({
            'content-type': ['Multipart/Form-Data; boundary=x'],
          }),
          StandardBodyHint.formData,
        );
        expect(
          resolveStandardBodyHint({
            'content-type': ['APPLICATION/X-WWW-FORM-URLENCODED'],
          }),
          StandardBodyHint.urlSearchParams,
        );
        expect(
          resolveStandardBodyHint({
            'content-type': ['Text/Event-Stream'],
          }),
          StandardBodyHint.eventStream,
        );
        expect(
          resolveStandardBodyHint({
            'standard-server': ['JSON'],
            'content-type': ['application/pdf'],
            'content-length': ['3'],
          }),
          StandardBodyHint.file,
        );
        expect(
          resolveStandardBodyHint({
            'standard-server': ['None'],
          }),
          StandardBodyHint.none,
        );
      },
    );

    test('file when content-length is present', () {
      expect(
        resolveStandardBodyHint({
          'content-length': ['3'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-length': ['3'],
          'content-type': ['application/pdf'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-length': ['0'],
          'content-type': ['application/pdf'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-length': ['0'],
          'content-type': [''],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-length': ['0'],
          'content-type': [' ; charset=utf-8'],
        }),
        StandardBodyHint.file,
      );
    });

    test('file when content-disposition carries a filename', () {
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
          'content-disposition': ['inline; filename="a.pdf"'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
          'content-disposition': ["attachment; filename*=utf-8''a.pdf"],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
          'content-disposition': ['attachment; filename=""'],
        }),
        StandardBodyHint.file,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
          'content-disposition': ['attachment'],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
          'content-disposition': [],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-disposition': ['inline; filename="a.pdf"'],
        }),
        StandardBodyHint.none,
      );
      expect(
        resolveStandardBodyHint({
          'content-disposition': ['inline; filename="a.pdf"'],
          'content-length': ['0'],
        }),
        StandardBodyHint.none,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/json'],
          'content-disposition': ['inline; filename="a.json"'],
        }),
        StandardBodyHint.json,
      );
      expect(
        resolveStandardBodyHint({
          'standard-server': ['none'],
          'content-type': ['application/pdf'],
          'content-disposition': ['inline; filename="a.pdf"'],
        }),
        StandardBodyHint.none,
      );
    });

    test('octet-stream when content-length is absent', () {
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/octet-stream'],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['application/pdf'],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': ['text/plain'],
          'content-length': [],
        }),
        StandardBodyHint.octetStream,
      );
      expect(
        resolveStandardBodyHint({
          'content-type': [''],
        }),
        StandardBodyHint.octetStream,
      );
    });
  });

  group('getRequiredStandardBodyHint', () {
    test('returns null when content headers already resolve to the hint', () {
      expect(getRequiredStandardBodyHint(StandardBodyHint.none, {}), isNull);
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.json, {
          'content-type': ['application/json; charset=utf-8'],
        }),
        isNull,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.urlSearchParams, {
          'content-type': ['application/x-www-form-urlencoded'],
        }),
        isNull,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.eventStream, {
          'content-type': ['text/event-stream'],
        }),
        isNull,
      );
    });

    test('returns hint when content headers resolve to another body type', () {
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.none, {
          'content-type': ['text/plain'],
        }),
        StandardBodyHint.none,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.json, {
          'content-type': ['application/problem+json'],
        }),
        StandardBodyHint.json,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.json, {
          'content-type': ['text/plain'],
        }),
        StandardBodyHint.json,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.urlSearchParams, {}),
        StandardBodyHint.urlSearchParams,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.eventStream, {
          'content-type': ['application/json'],
        }),
        StandardBodyHint.eventStream,
      );
    });

    test('ignores an existing standard-server header', () {
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.json, {
          'standard-server': ['json'],
          'content-type': ['text/plain'],
        }),
        StandardBodyHint.json,
      );
      expect(
        getRequiredStandardBodyHint(StandardBodyHint.json, {
          'standard-server': ['file'],
          'content-type': ['application/json'],
        }),
        isNull,
      );
    });
  });

  group('cancelStandardBody', () {
    test('cancels an AsyncIteratorObject', () async {
      final cleanups = <AsyncCleanupState>[];
      await cancelStandardBody(
        AsyncIteratorClass<Object?, Object?>(
          () async => const IteratorDone(),
          cleanups.add,
        ),
      );

      expect(cleanups, [const AsyncCleanupCancelled()]);
    });

    test('ignores non-iterator bodies', () async {
      await expectLater(cancelStandardBody({'key': 'val'}), completes);
      await expectLater(cancelStandardBody(null), completes);
    });

    test('propagates errors when releasing fails', () async {
      final error = StateError('cleanup failed');
      await expectLater(
        cancelStandardBody(
          AsyncIteratorClass<Object?, Object?>(
            () async => const IteratorDone(),
            (_) async => throw error,
          ),
        ),
        throwsA(same(error)),
      );
    });
  });

  group('mergeStandardHeaders', () {
    test('merges duplicated keys', () {
      expect(
        mergeStandardHeaders(
          {
            'a': ['1'],
          },
          {
            'a': ['2'],
          },
        ),
        {
          'a': ['1', '2'],
        },
      );
      expect(
        mergeStandardHeaders(
          {
            'a': ['1', '2'],
          },
          {
            'a': ['3'],
          },
        ),
        {
          'a': ['1', '2', '3'],
        },
      );
      expect(
        mergeStandardHeaders(
          {
            'a': ['1', '2'],
          },
          {
            'a': ['3', '4'],
          },
        ),
        {
          'a': ['1', '2', '3', '4'],
        },
      );
    });

    test('handles distinct and empty keys', () {
      expect(
        mergeStandardHeaders(
          {
            'a': ['1'],
          },
          {
            'b': ['2'],
          },
        ),
        {
          'a': ['1'],
          'b': ['2'],
        },
      );
      expect(
        mergeStandardHeaders(
          {
            'a': ['1'],
            'b': [],
          },
          {
            'b': ['2'],
          },
        ),
        {
          'a': ['1'],
          'b': ['2'],
        },
      );
      expect(
        mergeStandardHeaders(
          {
            'a': ['1'],
          },
          {
            'a': [],
            'b': ['2'],
          },
        ),
        {
          'a': ['1'],
          'b': ['2'],
        },
      );
      expect(
        mergeStandardHeaders(
          {
            'a': ['1'],
          },
          {'b': []},
        ).keys.toList(),
        ['a', 'b'],
      );
    });

    test('keeps keys of a in position, then keys only in b', () {
      expect(
        mergeStandardHeaders(
          {
            'c': ['1'],
            'a': ['2'],
          },
          {
            'b': ['3'],
            'a': ['4'],
          },
        ).keys.toList(),
        ['c', 'a', 'b'],
      );
    });
  });

  test('flattenStandardHeader', () {
    expect(flattenStandardHeader(['a', 'b']), 'a, b');
    expect(flattenStandardHeader([]), isNull);
    expect(flattenStandardHeader(['a']), 'a');
    expect(flattenStandardHeader(null), isNull);
  });

  group('parseStandardUrl', () {
    test('parses pathname only', () {
      expect(parseStandardUrl('/'), ('/', null, null));
      expect(parseStandardUrl('/users/123/profile'), (
        '/users/123/profile',
        null,
        null,
      ));
    });

    test('parses pathname with search params', () {
      expect(parseStandardUrl('/search?q=test&page=2'), (
        '/search',
        '?q=test&page=2',
        null,
      ));
    });

    test('parses pathname with hash', () {
      expect(parseStandardUrl('/docs#intro'), ('/docs', null, '#intro'));
    });

    test('parses pathname with search and hash', () {
      expect(parseStandardUrl('/products?category=electronics#reviews'), (
        '/products',
        '?category=electronics',
        '#reviews',
      ));
    });

    test('handles hash before search (hash takes priority)', () {
      expect(parseStandardUrl('/page#section?query=1'), (
        '/page',
        null,
        '#section?query=1',
      ));
    });

    test('handles multiple question marks and hashes', () {
      expect(parseStandardUrl('/page?q=1?extra=2'), (
        '/page',
        '?q=1?extra=2',
        null,
      ));
      expect(parseStandardUrl('/page#hash#another'), (
        '/page',
        null,
        '#hash#another',
      ));
      expect(parseStandardUrl('/page?q=1?x=2#sec#sub'), (
        '/page',
        '?q=1?x=2',
        '#sec#sub',
      ));
      expect(parseStandardUrl('/page#sec?q=1#sub?x=2'), (
        '/page',
        null,
        '#sec?q=1#sub?x=2',
      ));
    });

    test('handles empty search and hash markers', () {
      expect(parseStandardUrl('/page?#'), ('/page', '?', '#'));
    });
  });
}
