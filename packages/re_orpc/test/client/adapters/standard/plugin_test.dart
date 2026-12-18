import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:test/test.dart';

final class _RecordingPlugin extends StandardLinkPlugin {
  _RecordingPlugin({
    required this.name,
    this.before = const [],
    this.after = const [],
    required this.log,
    required this.mark,
  });

  @override
  final String name;

  @override
  final List<String> before;

  @override
  final List<String> after;

  final List<String> log;
  final String mark;

  @override
  StandardLinkOptions init(StandardLinkOptions options) {
    log.add('$mark:${options.interceptors.length}');
    return options.copyWith(
      interceptors: [...options.interceptors, (opts, next) => next(opts)],
    );
  }
}

void main() {
  group('CompositeStandardLinkPlugin', () {
    test('sorts plugins by before/after and forwards transformed options', () {
      final log = <String>[];

      final plugin1 = _RecordingPlugin(
        name: 'plugin-1',
        after: const ['plugin-2'],
        log: log,
        mark: '1',
      );
      final plugin2 = _RecordingPlugin(name: 'plugin-2', log: log, mark: '2');
      final plugin3 = _RecordingPlugin(
        name: 'plugin-3',
        before: const ['plugin-2'],
        log: log,
        mark: '3',
      );

      final composite = CompositeStandardLinkPlugin([
        plugin1,
        plugin2,
        plugin3,
      ]);
      final result = composite.init(const StandardLinkOptions());

      expect(log, ['3:0', '2:1', '1:2']);
      expect(result.interceptors, hasLength(3));
    });
  });
}
