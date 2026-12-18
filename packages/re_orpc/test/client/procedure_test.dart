import 'dart:async';

import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/procedure.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _FakeLink implements ClientLink {
  _FakeLink(this._handler);

  final Future<Object?> Function(
    List<String> path,
    Object? input,
    ClientOptions options,
  )
  _handler;

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) => _handler(path, input, options);
}

void main() {
  group('callProcedure', () {
    test(
      'routes path, forwards input and options, and decodes output',
      () async {
        List<String>? seenPath;
        Object? seenInput;
        ClientOptions? seenOptions;

        final client = ORPCClient(
          _FakeLink((path, input, options) async {
            seenPath = path;
            seenInput = input;
            seenOptions = options;
            return {'id': 'u1'};
          }),
          path: const ['v1'],
        );

        const options = ClientOptions(lastEventId: 'evt-1');
        final id = await callProcedure<String>(
          client,
          const ['users', 'get'],
          const {'id': 'u1'},
          (raw) => (raw! as Map<String, Object?>)['id']! as String,
          options,
        );

        expect(id, 'u1');
        expect(seenPath, const ['v1', 'users', 'get']);
        expect(seenInput, const {'id': 'u1'});
        expect(seenOptions, options);
      },
    );

    test('supports void output and undefined input', () async {
      Object? seenInput;
      final client = ORPCClient(
        _FakeLink((_, input, _) async {
          seenInput = input;
          return null;
        }),
      );

      await callProcedure<void>(
        client,
        const ['values', 'nothing'],
        undefined,
        (_) {},
        null,
      );
      expect(seenInput, undefined);
    });

    test(
      'prefixes FormatException from decoder with dotted procedure path',
      () async {
        final client = ORPCClient(_FakeLink((_, _, _) async => {'id': 42}));

        await expectLater(
          callProcedure<String>(
            client,
            const ['users', 'get'],
            undefined,
            (_) => throw const FormatException(
              'Expected String at User.id',
              'src',
              5,
            ),
            null,
          ),
          throwsA(
            isA<FormatException>()
                .having(
                  (e) => e.message,
                  'message',
                  'users.get: Expected String at User.id',
                )
                .having((e) => e.source, 'source', 'src')
                .having((e) => e.offset, 'offset', 5),
          ),
        );
      },
    );

    test(
      'turns TypeError from decoder into FormatException prefixed with procedure path',
      () async {
        final client = ORPCClient(_FakeLink((_, _, _) async => {'id': 42}));

        await expectLater(
          callProcedure<String>(
            client,
            const ['users', 'get'],
            undefined,
            (raw) => (raw! as Map<String, Object?>)['id'] as String,
            null,
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('users.get: '),
            ),
          ),
        );
      },
    );

    test('propagates link errors untouched', () async {
      final error = ORPCError('NOT_FOUND');
      final client = ORPCClient(_FakeLink((_, _, _) async => throw error));

      await expectLater(
        callProcedure<String>(
          client,
          const ['users', 'get'],
          undefined,
          (raw) => raw! as String,
          null,
        ),
        throwsA(same(error)),
      );
    });
  });

  group('streamProcedure', () {
    test(
      'opens lazily, decodes events and return value, and preserves EventMeta',
      () async {
        var opened = false;
        final client = ORPCClient(
          _FakeLink((path, input, options) async {
            opened = true;
            expect(path, const ['streams', 'ticks']);
            expect(input, const {'count': 1});
            expect(options.lastEventId, '0');
            var step = 0;
            return AsyncIteratorClass<Object?, Object?>(() async {
              if (step++ == 0) {
                return IteratorYield(
                  withEventMeta(<String, Object?>{
                    'n': 1,
                  }, const EventMeta(id: '1', retry: 250)),
                );
              }
              return const IteratorDone({'total': 1});
            }, (_) {});
          }),
        );

        final stream = streamProcedure<Map<String, Object?>, int>(
          client,
          const ['streams', 'ticks'],
          const {'count': 1},
          (raw) => raw! as Map<String, Object?>,
          (raw) => (raw! as Map<String, Object?>)['total']! as int,
          const ClientOptions(lastEventId: '0'),
        );

        expect(opened, isFalse);
        final events = await stream.toList();
        expect(opened, isTrue);
        expect(events, [
          {'n': 1},
        ]);
        expect(
          getEventMeta(events.single),
          const EventMeta(id: '1', retry: 250),
        );
        expect(await stream.returnValue, 1);
      },
    );

    test(
      'prefixes FormatException and TypeError from decodeEvent and cancels iterator',
      () async {
        var cancelled = false;
        final client = ORPCClient(
          _FakeLink((_, _, _) async {
            return AsyncIteratorClass<Object?, Object?>(
              () async => const IteratorYield({'n': 'bad'}),
              (_) => cancelled = true,
            );
          }),
        );

        final stream = streamProcedure<int, void>(
          client,
          const ['streams', 'ticks'],
          undefined,
          (raw) => (raw! as Map<String, Object?>)['n'] as int,
          (_) {},
          null,
        );

        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          (_) {},
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(cancelled, isTrue);
        expect(errors, [
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('streams.ticks: '),
          ),
        ]);
        await expectLater(
          stream.returnValue,
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('streams.ticks: '),
            ),
          ),
        );
      },
    );

    test(
      'prefixes FormatException from decodeReturn with procedure path',
      () async {
        final client = ORPCClient(
          _FakeLink((_, _, _) async {
            return AsyncIteratorClass<Object?, Object?>(
              () async => const IteratorDone({'total': 'bad'}),
              (_) {},
            );
          }),
        );

        final stream = streamProcedure<int, int>(
          client,
          const ['streams', 'ticks'],
          undefined,
          (raw) => raw! as int,
          (_) => throw const FormatException('Expected int at total'),
          null,
        );

        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          (_) {},
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(errors, [
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'streams.ticks: Expected int at total',
          ),
        ]);
        await expectLater(
          stream.returnValue,
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'streams.ticks: Expected int at total',
            ),
          ),
        );
      },
    );

    test(
      'throws FormatException naming procedure when link returns non-stream',
      () async {
        final client = ORPCClient(
          _FakeLink((_, _, _) async => {'not': 'a stream'}),
        );

        final stream = streamProcedure<Object?, void>(
          client,
          const ['streams', 'ticks'],
          undefined,
          (v) => v,
          (_) {},
          null,
        );

        final errors = <Object>[];
        final done = Completer<void>();
        final sub = stream.listen(
          (_) {},
          onError: errors.add,
          onDone: done.complete,
        );
        await done.future;
        await sub.cancel();

        expect(errors, [
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'streams.ticks: Expected an event stream.',
          ),
        ]);
      },
    );
  });
}
