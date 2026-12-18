import 'package:re_orpc/src/client/dynamic_link.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:test/test.dart';

final class _FakeLink implements ClientLink {
  final List<(List<String>, Object?, ClientOptions)> calls = [];

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) async {
    calls.add((path, input, options));
    return '__mocked__';
  }
}

final class _BatchFlag {
  const _BatchFlag(this.enabled);
  final bool enabled;
}

void main() {
  test('DynamicLink resolves and delegates asynchronously', () async {
    final target = _FakeLink();
    final resolvedArgs = <(ClientOptions, List<String>, Object?)>[];

    final link = DynamicLink((options, path, input) async {
      resolvedArgs.add((options, path, input));
      return target;
    });

    const path = ['users', 'getProfile'];
    const input = {'id': 123};
    const options = ClientOptions(context: ClientContext([_BatchFlag(true)]));

    expect(await link.call(path, input, options), '__mocked__');

    expect(resolvedArgs, hasLength(1));
    expect(resolvedArgs[0].$1, options);
    expect(resolvedArgs[0].$2, path);
    expect(resolvedArgs[0].$3, input);

    expect(target.calls, hasLength(1));
    expect(target.calls[0].$1, path);
    expect(target.calls[0].$2, input);
    expect(target.calls[0].$3, options);
  });

  test('DynamicLink supports synchronous resolver', () async {
    final target = _FakeLink();
    final link = DynamicLink((_, _, _) => target);

    expect(
      await link.call(['ping'], null, const ClientOptions()),
      '__mocked__',
    );
    expect(target.calls, hasLength(1));
  });
}
