import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// Resolves the `packages/re_orpc/example` package directory from any cwd.
Future<String> resolveExampleDir() async {
  final uri = await Isolate.resolvePackageUri(
    Uri.parse('package:re_orpc_example/api.dart'),
  );
  if (uri == null) {
    throw StateError('Could not resolve package:re_orpc_example/api.dart');
  }
  return p.dirname(p.dirname(uri.toFilePath()));
}

/// Resolves the repository's `conformance/` directory.
Future<String> resolveConformanceDir() async {
  final exampleDir = await resolveExampleDir();
  return p.normalize(p.join(exampleDir, '..', '..', '..', 'conformance'));
}

/// Manages a running `node server.ts` conformance server child process.
final class ConformanceServer {
  ConformanceServer._(this._process, this.port);

  final Process _process;

  /// TCP port bound by the server on `127.0.0.1`.
  final int port;

  /// Base HTTP origin, e.g. `http://127.0.0.1:54321`.
  String get origin => 'http://127.0.0.1:$port';

  /// Starts `node server.ts` in `conformance/` and waits for `{"port": N}`.
  static Future<ConformanceServer> start() async {
    final dir = await resolveConformanceDir();
    final process = await Process.start('node', const [
      'server.ts',
    ], workingDirectory: dir);

    final stderrLines = <String>[];
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(stderrLines.add);

    final portCompleter = Completer<int>();
    final stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (portCompleter.isCompleted || line.trim().isEmpty) return;
            try {
              final decoded = jsonDecode(line);
              if (decoded is Map<String, Object?> && decoded['port'] is int) {
                portCompleter.complete(decoded['port']! as int);
              }
            } on Object catch (error, stackTrace) {
              portCompleter.completeError(error, stackTrace);
            }
          },
          onDone: () {
            if (!portCompleter.isCompleted) {
              portCompleter.completeError(
                StateError(
                  'Conformance server exited before reporting a port.\n'
                  'stderr:\n${stderrLines.join('\n')}',
                ),
              );
            }
          },
        );

    try {
      final port = await portCompleter.future.timeout(
        const Duration(seconds: 15),
      );
      return ConformanceServer._(process, port);
    } on Object {
      await stdoutSub.cancel();
      process.kill(ProcessSignal.sigkill);
      rethrow;
    }
  }

  /// Queries `/plain/open-streams` and returns the server's open stream count.
  Future<int> openStreams() async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(
        Uri.parse('$origin/plain/open-streams'),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, Object?>;
      return decoded['count']! as int;
    } finally {
      client.close(force: true);
    }
  }

  /// Polls [openStreams] until it reaches [expected] or [timeout] expires.
  Future<int> waitForOpenStreams(
    int expected, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final deadline = DateTime.now().add(timeout);
    var count = await openStreams();
    while (count != expected && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      count = await openStreams();
    }
    return count;
  }

  /// Stops the server process and waits for it to exit.
  Future<void> close() async {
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
