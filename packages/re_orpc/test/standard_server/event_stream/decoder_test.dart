import 'package:re_orpc/src/standard_server/event_stream/decoder.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:test/test.dart';

List<EventStreamMessage> _feedAll(List<String> chunks) {
  final events = <EventStreamMessage>[];
  final decoder = EventStreamDecoder(events.add);

  for (final chunk in chunks) {
    decoder.feed(chunk);
  }

  decoder.end();
  return events;
}

void main() {
  group('decodeEventStreamMessage', () {
    test('decodes an empty message', () {
      expect(decodeEventStreamMessage('\n'), const EventStreamMessage());
    });

    test('decodes event, data, id, and retry fields', () {
      expect(
        decodeEventStreamMessage('event: message\n\n'),
        const EventStreamMessage(event: 'message'),
      );

      expect(
        decodeEventStreamMessage(
          'event: message\ndata: hello\ndata: world\nid: 123\nretry: 10000\n\n',
        ),
        const EventStreamMessage(
          event: 'message',
          data: 'hello\nworld',
          id: '123',
          retry: 10000,
        ),
      );
    });

    test('joins multi-line data with newlines', () {
      expect(
        decodeEventStreamMessage(
          'event: message\ndata: hello\ndata: world\n\n',
        ),
        const EventStreamMessage(event: 'message', data: 'hello\nworld'),
      );
    });

    test('collects comments', () {
      expect(
        decodeEventStreamMessage(
          ': hi\n: hello\nevent: message\ndata: hello\ndata: world\n\n',
        ),
        const EventStreamMessage(
          event: 'message',
          data: 'hello\nworld',
          comments: ['hi', 'hello'],
        ),
      );
    });

    test('strips a single leading space from values', () {
      expect(
        decodeEventStreamMessage(
          ':hi\nevent:message\ndata:hello\ndata:world\n\n',
        ),
        const EventStreamMessage(
          event: 'message',
          data: 'hello\nworld',
          comments: ['hi'],
        ),
      );

      expect(
        decodeEventStreamMessage(
          ':  hi\nevent:  message\ndata:  hello\ndata:  world\n\n',
        ),
        const EventStreamMessage(
          event: ' message',
          data: ' hello\n world',
          comments: [' hi'],
        ),
      );

      expect(
        decodeEventStreamMessage('data:\thello\n\n'),
        const EventStreamMessage(event: 'message', data: '\thello'),
      );
    });

    test('supports LF, CR, and CRLF line endings', () {
      expect(
        decodeEventStreamMessage(
          'event: message\rdata: hello\r\ndata: world\rid: 123\r\nretry: 10000\r\r\n',
        ),
        const EventStreamMessage(
          event: 'message',
          data: 'hello\nworld',
          id: '123',
          retry: 10000,
        ),
      );
    });

    test('treats lines without a colon as fields with empty values', () {
      expect(
        decodeEventStreamMessage('data\n\n'),
        const EventStreamMessage(event: 'message', data: ''),
      );
      expect(
        decodeEventStreamMessage('data:\n\n'),
        const EventStreamMessage(event: 'message', data: ''),
      );
      expect(
        decodeEventStreamMessage('data: a\ndata:\ndata: b\n\n'),
        const EventStreamMessage(event: 'message', data: 'a\n\nb'),
      );
      expect(
        decodeEventStreamMessage('event\ndata: x\n\n'),
        const EventStreamMessage(event: 'message', data: 'x'),
      );
    });

    test('defaults event type of unnamed message with data to message', () {
      expect(
        decodeEventStreamMessage('data: x\n\n'),
        const EventStreamMessage(event: 'message', data: 'x'),
      );
      expect(
        decodeEventStreamMessage('event:\ndata: x\n\n'),
        const EventStreamMessage(event: 'message', data: 'x'),
      );
      expect(
        decodeEventStreamMessage('event: a\nevent:\ndata: x\n\n'),
        const EventStreamMessage(event: 'message', data: 'x'),
      );
      expect(
        decodeEventStreamMessage('data:\n\n'),
        const EventStreamMessage(event: 'message', data: ''),
      );
      expect(
        decodeEventStreamMessage('event:\ndata:\n\n'),
        const EventStreamMessage(event: 'message', data: ''),
      );
      expect(
        decodeEventStreamMessage('event: close\n\n'),
        const EventStreamMessage(event: 'close'),
      );
      expect(
        decodeEventStreamMessage('event: message\n\n'),
        const EventStreamMessage(event: 'message'),
      );
      expect(
        decodeEventStreamMessage(': ping\n\n'),
        const EventStreamMessage(comments: ['ping']),
      );
      expect(
        decodeEventStreamMessage('id: 1\nretry: 10\n\n'),
        const EventStreamMessage(id: '1', retry: 10),
      );
      expect(
        decodeEventStreamMessage('event:\nid: 1\n\n'),
        const EventStreamMessage(id: '1'),
      );
    });

    test('ignores unknown and case-mismatched keys', () {
      expect(
        decodeEventStreamMessage('foo: bar\n\n'),
        const EventStreamMessage(),
      );
      expect(
        decodeEventStreamMessage('Data: x\nEVENT: y\n\n'),
        const EventStreamMessage(),
      );
    });

    test('last duplicate key wins', () {
      expect(
        decodeEventStreamMessage('id: 123\nid: 456\n\n'),
        const EventStreamMessage(id: '456'),
      );
    });

    test('ignores ids containing U+0000 NULL', () {
      expect(
        decodeEventStreamMessage('id: \x00\n\n'),
        const EventStreamMessage(),
      );
      expect(
        decodeEventStreamMessage('id: a\x00b\n\n'),
        const EventStreamMessage(),
      );
      expect(
        decodeEventStreamMessage('id: abc\x00\n\n'),
        const EventStreamMessage(),
      );
      expect(
        decodeEventStreamMessage('id: 123\nid: a\x00b\n\n'),
        const EventStreamMessage(id: '123'),
      );
      expect(
        decodeEventStreamMessage('id: a\x00b\nid: 456\n\n'),
        const EventStreamMessage(id: '456'),
      );
      expect(
        decodeEventStreamMessage(': a\x00b\nevent: a\x00b\ndata: a\x00b\n\n'),
        const EventStreamMessage(
          event: 'a\x00b',
          data: 'a\x00b',
          comments: ['a\x00b'],
        ),
      );
    });

    test('accepts retry values made only of ASCII digits', () {
      expect(
        decodeEventStreamMessage('retry: 0\n\n'),
        const EventStreamMessage(retry: 0),
      );
      expect(
        decodeEventStreamMessage('retry: 000\n\n'),
        const EventStreamMessage(retry: 0),
      );
      expect(
        decodeEventStreamMessage('retry: 010\n\n'),
        const EventStreamMessage(retry: 10),
      );
      expect(
        decodeEventStreamMessage('retry: ${'0' * 400}7\n\n'),
        const EventStreamMessage(retry: 7),
      );

      for (final value in [
        '',
        'hello',
        '1.5',
        '-1',
        '+10',
        '1abc',
        '1e3',
        '0x10',
        'Infinity',
        '\u0661\u0660',
        '10 ',
        ' 10',
      ]) {
        expect(
          decodeEventStreamMessage('retry: $value\n\n'),
          const EventStreamMessage(),
          reason: 'retry value "$value"',
        );
      }

      expect(
        decodeEventStreamMessage('retry: 10\nretry: 1.5\n\n'),
        const EventStreamMessage(retry: 10),
      );
    });

    test('ignores retry values too large to parse', () {
      expect(
        decodeEventStreamMessage('retry: ${'9' * 400}\n\n'),
        const EventStreamMessage(),
      );
    });
  });

  group('EventStreamDecoder', () {
    group('feeding', () {
      test('decodes a single message in a single feed', () {
        expect(_feedAll(['event: message\ndata: hello\n\n']), const [
          EventStreamMessage(event: 'message', data: 'hello'),
        ]);
      });

      test('decodes messages split across feeds and multiple per feed', () {
        final events = _feedAll([
          'event: message\n',
          'data: hello1\n',
          'data: world\n\n',
          'event: message\ndata: hello2\ndata: world\n\n',
          'event: message\ndata: hello3\ndata: world\n\nevent: message\ndata: hello4\n',
          'data: world\nid: 123\nretry: 10000\n\nevent: done\ndata: hello5\ndata: world\nid: 123\nretry: 10000\n',
          '\n',
        ]);

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'hello1\nworld'),
          EventStreamMessage(event: 'message', data: 'hello2\nworld'),
          EventStreamMessage(event: 'message', data: 'hello3\nworld'),
          EventStreamMessage(
            event: 'message',
            data: 'hello4\nworld',
            id: '123',
            retry: 10000,
          ),
          EventStreamMessage(
            event: 'done',
            data: 'hello5\nworld',
            id: '123',
            retry: 10000,
          ),
        ]);
      });

      test('ignores empty chunks', () {
        expect(_feedAll(['', 'data: hello', '', '\n\n', '']), const [
          EventStreamMessage(event: 'message', data: 'hello'),
        ]);
      });

      test('emits the same events regardless of chunk size', () {
        const stream =
            '\n\nevent: a\r\ndata: 1\r\n\r\n\r\n: comment\ndata: 2\ndata: 3\n\n\n\nid: 9\rretry: 50\rdata: 4\r\r\revent: done\ndata: bye\n\n\r\n';

        final expected = _feedAll([stream]);
        expect(expected, hasLength(4));

        for (final size in [1, 2, 3, 4, 5, 7, 11]) {
          final chunks = <String>[];
          for (var i = 0; i < stream.length; i += size) {
            final end = i + size > stream.length ? stream.length : i + size;
            chunks.add(stream.substring(i, end));
          }

          expect(_feedAll(chunks), expected, reason: 'chunk size $size');
        }
      });

      test('emits nothing for a stream of only blank lines', () {
        expect(_feedAll(['\n\n\n']), isEmpty);
        expect(_feedAll(['\r', '\n', '\r\r\n', '', '\n']), isEmpty);
      });

      test('emits comment-only messages surrounded by extra blank lines', () {
        expect(_feedAll(['\n\n: ping\n\n\n', ': ', 'pong\r\n\r\n\r\n']), const [
          EventStreamMessage(comments: ['ping']),
          EventStreamMessage(comments: ['pong']),
        ]);
      });

      test('decodes a large message fed in many small chunks', () {
        final value = 'x' * (64 * 1024);
        final stream = 'event: big\ndata: $value\ndata: $value\n\n';

        final chunks = <String>[];
        for (var i = 0; i < stream.length; i += 251) {
          final end = i + 251 > stream.length ? stream.length : i + 251;
          chunks.add(stream.substring(i, end));
        }

        expect(_feedAll(chunks), [
          EventStreamMessage(event: 'big', data: '$value\n$value'),
        ]);
      });
    });

    group('delimiters across chunk boundaries', () {
      test('handles every delimiter split at every position', () {
        for (final delimiter in [
          '\n\n',
          '\r\r',
          '\n\r',
          '\n\r\n',
          '\r\n\n',
          '\r\n\r\n',
          '\n\n\n',
          '\r\r\r',
          '\r\n\r\n\r\n',
          '\n\r\n\r\n',
        ]) {
          final stream =
              '${delimiter}data: first${delimiter}data: second$delimiter';

          for (var split = 1; split < stream.length; split++) {
            final events = _feedAll([
              stream.substring(0, split),
              stream.substring(split),
            ]);

            expect(events, const [
              EventStreamMessage(event: 'message', data: 'first'),
              EventStreamMessage(event: 'message', data: 'second'),
            ], reason: 'delimiter split at $split');
          }
        }
      });

      test('handles CR and CRLF delimiters', () {
        final events = _feedAll([
          'event: message\rdata: hello\r\ndata: world\r',
          '\r\nevent: done\r',
          'data: bye\r\n\r',
        ]);

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'hello\nworld'),
          EventStreamMessage(event: 'done', data: 'bye'),
        ]);
      });

      test('handles CRLF line endings split across chunks', () {
        final events = _feedAll([
          'event: message\r',
          '\ndata: hello\r',
          '\ndata: world\r',
          '\n\r',
          '\n',
          'event: done\rdata: bye\r\r',
        ]);

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'hello\nworld'),
          EventStreamMessage(event: 'done', data: 'bye'),
        ]);
      });

      test('ignores blank lines after a delimiter across an empty chunk', () {
        final events = _feedAll([
          'data: first\n\r',
          '',
          '\n\ndata: second\n\n',
        ]);

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'first'),
          EventStreamMessage(event: 'message', data: 'second'),
        ]);
      });

      test('handles a CRLF+LF delimiter split between CR and LF', () {
        final events = _feedAll(['data: first\r', '\n\ndata: second\n\n']);

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'first'),
          EventStreamMessage(event: 'message', data: 'second'),
        ]);
      });

      test('does not join line endings across a chunk without any', () {
        for (final eol in ['\n', '\r', '\r\n']) {
          final events = _feedAll(['data: a$eol', 'data: b', '$eol$eol']);
          expect(events, const [
            EventStreamMessage(event: 'message', data: 'a\nb'),
          ]);
        }
      });
    });

    group('end', () {
      test(
        'does not throw when nothing was fed or stream completed cleanly',
        () {
          final decoder = EventStreamDecoder((_) {});
          expect(decoder.end, returnsNormally);

          decoder.feed('data: hello\n\n');
          expect(decoder.end, returnsNormally);
        },
      );

      test('throws when the stream ends with an incomplete message', () {
        final events = <EventStreamMessage>[];
        final decoder = EventStreamDecoder(events.add);

        decoder.feed('event: message\ndata: hello1\ndata: world\n\n');
        decoder.feed(
          'event: message\ndata: hello2\ndata: world\nid: 123\nretry: 10000\n',
        );

        expect(
          decoder.end,
          throwsA(
            isA<EventStreamDecoderError>().having(
              (e) => e.message,
              'message',
              'Event Stream ended before complete',
            ),
          ),
        );

        expect(events, const [
          EventStreamMessage(event: 'message', data: 'hello1\nworld'),
        ]);
      });

      test(
        'throws when extra blank lines are followed by incomplete message',
        () {
          final events = <EventStreamMessage>[];
          final decoder = EventStreamDecoder(events.add);

          decoder.feed('data: hello\n\n\n\r');
          decoder.feed('\n\rdata: incomplete\n');

          expect(
            decoder.end,
            throwsA(
              isA<EventStreamDecoderError>().having(
                (e) => e.message,
                'message',
                'Event Stream ended before complete',
              ),
            ),
          );

          expect(events, const [
            EventStreamMessage(event: 'message', data: 'hello'),
          ]);
        },
      );
    });
  });
}
