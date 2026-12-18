import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'conformance_server.dart';

void main() {
  test('orpc/spec.json is byte-identical to conformance/spec.json', () async {
    final exampleDir = await resolveExampleDir();
    final conformanceDir = await resolveConformanceDir();

    final exampleBytes = File(
      p.join(exampleDir, 'orpc', 'spec.json'),
    ).readAsBytesSync();
    final conformanceBytes = File(
      p.join(conformanceDir, 'spec.json'),
    ).readAsBytesSync();

    expect(exampleBytes, orderedEquals(conformanceBytes));
  });

  test('lib/api.g.dart is up to date with orpc/spec.json', () async {
    final exampleDir = await resolveExampleDir();
    final result = await Process.run(Platform.resolvedExecutable, const [
      'run',
      'build_runner',
      'build',
      '--only-check',
    ], workingDirectory: exampleDir);

    expect(
      result.exitCode,
      0,
      reason:
          'lib/api.g.dart is out of date with orpc/spec.json. '
          'Run `dart run build_runner build` in packages/re_orpc/example.\n'
          'stdout:\n${result.stdout}\n'
          'stderr:\n${result.stderr}',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
