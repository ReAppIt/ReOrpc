import 'package:re_orpc/src/client/client.dart';
import 'package:re_orpc/src/client/orpc_stream.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/iterator.dart';

/// Invokes [path] on [client] and decodes the result with [decode].
/// Prefixes [FormatException] and [TypeError] from [decode] with the dotted path.
Future<T> callProcedure<T>(
  ORPCClient client,
  List<String> path,
  Object? input,
  T Function(Object? value) decode,
  ClientOptions? options,
) async {
  final target = _resolveClient(client, path);
  final raw = await target.call(input, options ?? const ClientOptions());
  return _decodeValue(target.path.join('.'), decode, raw);
}

/// Returns a lazy [ORPCStream] for the streaming procedure at [path] on [client].
/// Prefixes [FormatException] and [TypeError] from decoders with the dotted path.
ORPCStream<Y, R> streamProcedure<Y, R>(
  ORPCClient client,
  List<String> path,
  Object? input,
  Y Function(Object? value) decodeEvent,
  R Function(Object? value) decodeReturn,
  ClientOptions? options,
) {
  final target = _resolveClient(client, path);
  final procedurePath = target.path.join('.');

  return ORPCStream<Y, R>.internal(
    open: (callOptions) async {
      final raw = await target.call(input, callOptions);
      if (raw is! AsyncIteratorObject<Object?, Object?>) {
        final message = procedurePath.isEmpty
            ? 'Expected an event stream.'
            : '$procedurePath: Expected an event stream.';
        throw FormatException(message, raw);
      }
      return raw;
    },
    decodeEvent: (value) => _decodeValue(procedurePath, decodeEvent, value),
    decodeReturn: (value) => _decodeValue(procedurePath, decodeReturn, value),
    options: options ?? const ClientOptions(),
  );
}

ORPCClient _resolveClient(ORPCClient client, List<String> path) {
  var target = client;
  for (final segment in path) {
    target = target.child(segment);
  }
  return target;
}

T _decodeValue<T>(
  String procedurePath,
  T Function(Object? value) decode,
  Object? raw,
) {
  try {
    return decode(raw);
  } on FormatException catch (error, stackTrace) {
    final message = procedurePath.isEmpty
        ? error.message
        : '$procedurePath: ${error.message}';
    Error.throwWithStackTrace(
      FormatException(message, error.source, error.offset),
      stackTrace,
    );
  } on TypeError catch (error, stackTrace) {
    final message = procedurePath.isEmpty
        ? error.toString()
        : '$procedurePath: $error';
    Error.throwWithStackTrace(FormatException(message, raw), stackTrace);
  }
}
