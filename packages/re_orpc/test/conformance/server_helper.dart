import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:re_orpc/src/rpc_map.dart';
import 'package:test/test.dart';

/// Running instance of the Node conformance server (`conformance/server.ts`).
final class ConformanceServer {
  ConformanceServer._(this._process, this.port, this._dio);

  final Process _process;

  /// Bound localhost TCP port.
  final int port;

  final Dio _dio;

  /// Server origin (`http://127.0.0.1:<port>`).
  String get origin => 'http://127.0.0.1:$port';

  /// Starts `node server.ts` in the repository's `conformance/` directory.
  static Future<ConformanceServer> start() async {
    final conformanceDir = _findConformanceDir();
    final process = await Process.start('node', const [
      'server.ts',
    ], workingDirectory: conformanceDir);

    final stderrLines = <String>[];
    final stderrSub = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(stderrLines.add);

    final firstLineCompleter = Completer<String>();
    final stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!firstLineCompleter.isCompleted) {
              firstLineCompleter.complete(line);
            }
          },
          onDone: () {
            if (!firstLineCompleter.isCompleted) {
              firstLineCompleter.completeError(
                StateError(
                  'Conformance server exited before printing port. '
                  'stderr: ${stderrLines.join('\n')}',
                ),
              );
            }
          },
        );

    try {
      final line = await firstLineCompleter.future.timeout(
        const Duration(seconds: 15),
      );
      final parsed = jsonDecode(line) as Map<String, Object?>;
      final port = parsed['port']! as int;
      return ConformanceServer._(process, port, Dio());
    } on Object {
      process.kill(ProcessSignal.sigterm);
      await stdoutSub.cancel();
      await stderrSub.cancel();
      rethrow;
    }
  }

  /// Reads `/plain/open-streams` and returns the count of active streams.
  Future<int> openStreamsCount() async {
    final response = await _dio.get<Map<String, Object?>>(
      '$origin/plain/open-streams',
    );
    return response.data!['count']! as int;
  }

  /// Polls `/plain/open-streams` briefly until it reaches [expected].
  Future<int> waitForOpenStreams(
    int expected, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final deadline = DateTime.now().add(timeout);
    var last = await openStreamsCount();
    while (last != expected && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      last = await openStreamsCount();
    }
    return last;
  }

  /// Stops the server process with SIGTERM.
  Future<void> stop() async {
    _dio.close(force: true);
    _process.kill(ProcessSignal.sigterm);
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return _process.exitCode;
      },
    );
  }
}

/// Deep equality assertion supporting `NaN`, UTC `DateTime`, `Set` order, and [RPCMap].
void expectDeepEqual(Object? actual, Object? expected) {
  if (expected is double && expected.isNaN) {
    expect(actual, isA<double>().having((d) => d.isNaN, 'isNaN', isTrue));
    return;
  }
  if (expected is DateTime) {
    expect(actual, isA<DateTime>());
    final date = actual! as DateTime;
    expect(date.isUtc, expected.isUtc);
    expect(date, expected);
    return;
  }
  if (expected is RPCMap<Object?, Object?>) {
    expect(actual, isA<RPCMap<Object?, Object?>>());
    final actualEntries = (actual! as RPCMap<Object?, Object?>).entries
        .toList();
    final expectedEntries = expected.entries.toList();
    expect(actualEntries.length, expectedEntries.length);
    for (var i = 0; i < expectedEntries.length; i++) {
      expectDeepEqual(actualEntries[i].key, expectedEntries[i].key);
      expectDeepEqual(actualEntries[i].value, expectedEntries[i].value);
    }
    return;
  }
  if (expected is Map<Object?, Object?>) {
    expect(actual, isA<Map<String, Object?>>());
    expect(actual, isNot(isA<RPCMap<Object?, Object?>>()));
    final actualMap = actual! as Map<String, Object?>;
    expect(actualMap.keys.toList(), expected.keys.toList());
    for (final key in expected.keys) {
      expectDeepEqual(actualMap[key], expected[key]);
    }
    return;
  }
  if (expected is Set<Object?>) {
    expect(actual, isA<Set<Object?>>());
    final actualList = (actual! as Set<Object?>).toList();
    final expectedList = expected.toList();
    expect(actualList.length, expectedList.length);
    for (var i = 0; i < expectedList.length; i++) {
      expectDeepEqual(actualList[i], expectedList[i]);
    }
    return;
  }
  if (expected is List<Object?>) {
    expect(actual, isA<List<Object?>>());
    final actualList = actual! as List<Object?>;
    expect(actualList.length, expected.length);
    for (var i = 0; i < expected.length; i++) {
      expectDeepEqual(actualList[i], expected[i]);
    }
    return;
  }
  expect(actual, equals(expected));
}

String _findConformanceDir() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 6; i++) {
    final candidate = Directory(p.join(dir.path, 'conformance'));
    if (File(p.join(candidate.path, 'server.ts')).existsSync()) {
      return candidate.path;
    }
    if (dir.parent.path == dir.path) {
      break;
    }
    dir = dir.parent;
  }
  throw StateError(
    'Could not locate conformance/server.ts from ${Directory.current.path}.',
  );
}
