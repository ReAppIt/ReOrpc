import 'dart:io';

import 'package:re_orpc/re_orpc.dart';
import 'package:re_orpc_example/api.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run bin/main.dart <origin>');
    exitCode = 64;
    return;
  }

  final link = RPCLink(origin: args.first, url: '/rpc');
  final api = Api(link);

  try {
    // Native types round-trip with their Dart types.
    final natives = await api.values.natives(
      ValuesNativesInput(
        count: BigInt.parse('9007199254740993'),
        when: DateTime.utc(2026, 1, 2, 3, 4, 5),
        tags: {'dart', 'orpc'},
        lookup: {'launch': DateTime.utc(2026, 6, 1)},
      ),
    );
    stdout.writeln(
      'natives: count=${natives.count}, when=${natives.when}, '
      'tags=${natives.tags}, lookup=${natives.lookup}, url=${natives.url}',
    );

    // Typed error handling through the generated error wrapper.
    try {
      await api.errors.defined(
        ErrorsDefinedInput(code: ErrorsDefinedInputCode.notFound, id: 'item-1'),
      );
    } on ORPCError catch (error) {
      final defined = ErrorsDefinedError(error);
      if (defined.isNotFound) {
        final data = defined.notFoundData!;
        stdout.writeln(
          'NOT_FOUND: id=${data.id}, when=${data.when}, score=${data.score}',
        );
      }
    }

    // Event stream with typed events, metadata, and return value.
    final ticks = api.streams.ticks(
      input: StreamsTicksInput(count: 3, delayMs: 10),
    );
    await for (final event in ticks) {
      final id = getEventMeta(event)?.id;
      stdout.writeln('tick #$id: n=${event.n}, at=${event.at}');
    }
    final summary = await ticks.returnValue;
    stdout.writeln('ticks done: total=${summary.total}');

    // Breaking out of `await for` cancels the stream and closes the connection.
    final endless = api.streams.endless(
      input: StreamsEndlessInput(intervalMs: 20),
    );
    await for (final event in endless) {
      stdout.writeln('endless: seq=${event.seq}');
      if (event.seq >= 2) break;
    }
    stdout.writeln('endless stream cancelled');
  } finally {
    link.close();
  }
}
