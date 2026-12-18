import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/undefined.dart';
import 'package:test/test.dart';

final class _RecordingLink implements ClientLink {
  final List<(List<String>, Object?, ClientOptions)> calls = [];
  Object? result = '__mocked__';

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) async {
    calls.add((path, input, options));
    return result;
  }
}

final class _RequestId {
  const _RequestId(this.value);
  final String value;
}

final class _UserId {
  const _UserId(this.value);
  final String value;
}

final class _TraceId {
  const _TraceId(this.value);
  final String value;
}

void main() {
  group('ORPCClient', () {
    late _RecordingLink link;

    setUp(() {
      link = _RecordingLink();
    });

    test('calls link with nested path segments and input', () async {
      final client = ORPCClient(link);

      expect(await client.child('ping').call({'value': 'hello'}), '__mocked__');
      expect(link.calls, hasLength(1));
      expect(link.calls[0].$1, ['ping']);
      expect(link.calls[0].$2, {'value': 'hello'});
      expect(link.calls[0].$3, const ClientOptions());

      link.calls.clear();
      expect(
        await client.child('nested').child('pong').call({'value': 'hello'}),
        '__mocked__',
      );
      expect(link.calls, hasLength(1));
      expect(link.calls[0].$1, ['nested', 'pong']);
      expect(link.calls[0].$2, {'value': 'hello'});
      expect(link.calls[0].$3, const ClientOptions());
    });

    test('defaults input to undefined when omitted', () async {
      final client = ORPCClient(link);

      await client.child('ping').call();

      expect(link.calls, hasLength(1));
      expect(link.calls[0].$2, undefined);
    });

    test('forwards signal, lastEventId, and context', () async {
      final signal = CancelToken();
      const context = ClientContext([_UserId('123')]);
      final client = ORPCClient(link);

      expect(
        await client.child('ping').call(
          {'value': 'hello'},
          ClientOptions(signal: signal, lastEventId: 'evt-9', context: context),
        ),
        '__mocked__',
      );

      expect(link.calls, hasLength(1));
      expect(link.calls[0].$3.signal, same(signal));
      expect(link.calls[0].$3.lastEventId, 'evt-9');
      expect(link.calls[0].$3.context.get<_UserId>()?.value, '123');
    });

    test('prepends base path', () async {
      final client = ORPCClient(link, path: const ['base']);

      expect(await client.child('ping').call({'value': 'hello'}), '__mocked__');
      expect(link.calls, hasLength(1));
      expect(link.calls[0].$1, ['base', 'ping']);
      expect(link.calls[0].$2, {'value': 'hello'});
    });

    test('runs interceptors in order and propagates modifications', () async {
      final signal = CancelToken();
      final order = <String>[];

      Future<Object?> firstInterceptor(
        ORPCClientInterceptorOptions options,
        Future<Object?> Function([ORPCClientInterceptorOptions?]) next,
      ) async {
        order.add('first:before');
        expect(options.path, ['ping']);
        expect(options.input, {'value': 'hello'});
        expect(options.context.get<_RequestId>()?.value, 'request_1');
        expect(options.signal, same(signal));

        final result = await next(
          options.copyWith(
            context: options.context.withValue(const _UserId('123')),
          ),
        );
        order.add('first:after');
        return result;
      }

      Future<Object?> secondInterceptor(
        ORPCClientInterceptorOptions options,
        Future<Object?> Function([ORPCClientInterceptorOptions?]) next,
      ) async {
        order.add('second:before');
        expect(options.path, ['ping']);
        expect(options.input, {'value': 'hello'});
        expect(options.context.get<_RequestId>()?.value, 'request_1');
        expect(options.context.get<_UserId>()?.value, '123');
        expect(options.signal, same(signal));

        final result = await next(
          options.copyWith(
            input: {'value': 'intercepted'},
            context: options.context.withValue(const _TraceId('trace_1')),
          ),
        );
        order.add('second:after');
        return result;
      }

      final client = ORPCClient(
        link,
        interceptors: [firstInterceptor, secondInterceptor],
      );

      expect(
        await client.child('ping').call(
          {'value': 'hello'},
          ClientOptions(
            signal: signal,
            context: const ClientContext([_RequestId('request_1')]),
          ),
        ),
        '__mocked__',
      );

      expect(order, [
        'first:before',
        'second:before',
        'second:after',
        'first:after',
      ]);
      expect(link.calls, hasLength(1));
      expect(link.calls[0].$1, ['ping']);
      expect(link.calls[0].$2, {'value': 'intercepted'});
      expect(link.calls[0].$3.signal, same(signal));
      expect(link.calls[0].$3.context.get<_RequestId>()?.value, 'request_1');
      expect(link.calls[0].$3.context.get<_UserId>()?.value, '123');
      expect(link.calls[0].$3.context.get<_TraceId>()?.value, 'trace_1');
    });

    test('returns identical child client on repeated access', () {
      final client = ORPCClient(link);

      expect(client.child('ping'), same(client.child('ping')));
      expect(client.child('nested'), same(client.child('nested')));
      expect(
        client.child('nested').child('pong'),
        same(client.child('nested').child('pong')),
      );
      expect(
        client.child('nested').child('pong'),
        isNot(same(client.child('ping'))),
      );
      expect(ORPCClient(link), isNot(same(client)));
    });
  });
}
