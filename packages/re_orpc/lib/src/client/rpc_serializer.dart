import 'package:re_orpc/src/client/async_iterator_object.dart';
import 'package:re_orpc/src/client/error_utils.dart';
import 'package:re_orpc/src/client/rpc_json_serializer.dart';
import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/undefined.dart';

/// Serializes and deserializes oRPC payloads and event-stream iterators.
class RPCSerializer extends RPCJsonSerializer {
  /// Creates a serializer with optional custom [handlers] and undefined handling.
  RPCSerializer({super.handlers, super.omitUndefinedProperties});

  /// Serializes [data] into a wire envelope, passing [undefined] through as-is
  /// and wrapping [AsyncIteratorObject]s element-by-element.
  Object? serialize(Object? data) {
    if (data == undefined) {
      return undefined;
    }

    if (data is AsyncIteratorObject<Object?, Object?>) {
      return wrapAsyncIteratorPreservingEventMeta<
        Object?,
        Object?,
        Object?,
        Object?
      >(
        data,
        mapResult: (result) => switch (result) {
          IteratorYield(:final value) =>
            value == undefined
                ? result
                : IteratorYield<Object?, Object?>(_serializePayload(value)),
          IteratorDone(:final value) =>
            value == undefined
                ? result
                : IteratorDone<Object?, Object?>(_serializePayload(value)),
        },
        mapError: (error) => EventStreamErrorEvent(
          _serializePayload(toORPCError(error).toJson()),
          cause: error,
        ),
      );
    }

    return _serializePayload(data);
  }

  /// Deserializes a wire envelope or [AsyncIteratorObject] into rich Dart values.
  ///
  /// Throws [FormatException] when [data] is not a valid `{json, meta}` envelope.
  Object? deserialize(Object? data) {
    if (data == undefined) {
      return null;
    }

    if (data is AsyncIteratorObject<Object?, Object?>) {
      return wrapAsyncIteratorPreservingEventMeta<
        Object?,
        Object?,
        Object?,
        Object?
      >(
        data,
        mapResult: (result) => switch (result) {
          IteratorYield(:final value) =>
            value == undefined
                ? const IteratorYield<Object?, Object?>(null)
                : IteratorYield<Object?, Object?>(_deserializePayload(value)),
          IteratorDone(:final value) =>
            value == undefined
                ? const IteratorDone<Object?, Object?>(null)
                : IteratorDone<Object?, Object?>(_deserializePayload(value)),
        },
        mapError: (error) {
          if (error is! EventStreamErrorEvent || error.data == undefined) {
            return error;
          }

          final Object? deserialized;
          try {
            deserialized = _deserializePayload(error.data);
          } on Object {
            return error;
          }

          if (isORPCErrorJson(deserialized)) {
            return createORPCErrorFromJson(
              deserialized! as Map<String, Object?>,
              cause: error,
            );
          }

          return EventStreamErrorEvent(deserialized, cause: error);
        },
      );
    }

    return _deserializePayload(data);
  }

  Map<String, Object?> _serializePayload(Object? data) =>
      serializeJson(data).toJson();

  Object? _deserializePayload(Object? data) =>
      deserializeJson(_assertEnvelope(data));
}

FormatException _invalidFormat() =>
    const FormatException('Invalid RPC serialized data format.');

RPCJsonSerialization _assertEnvelope(Object? value) {
  if (value is! Map<Object?, Object?> || value is RPCMap<Object?, Object?>) {
    throw _invalidFormat();
  }

  for (final key in value.keys) {
    if (key != 'json' && key != 'meta') {
      throw _invalidFormat();
    }
  }

  List<List<Object>>? meta;
  if (value.containsKey('meta')) {
    final rawMeta = value['meta'];
    if (rawMeta is! List<Object?>) {
      throw _invalidFormat();
    }

    meta = <List<Object>>[];
    for (final entry in rawMeta) {
      if (entry is! List<Object?> || entry.isEmpty) {
        throw _invalidFormat();
      }

      final type = entry[0];
      if (type is! String) {
        throw _invalidFormat();
      }

      final segments = <Object>[type];
      for (var i = 1; i < entry.length; i++) {
        final segment = entry[i];
        if (segment is! String && segment is! int) {
          throw _invalidFormat();
        }
        segments.add(segment!);
      }
      meta.add(segments);
    }
  }

  return RPCJsonSerialization(value['json'], meta);
}
