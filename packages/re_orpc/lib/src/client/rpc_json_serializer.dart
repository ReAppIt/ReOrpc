import 'dart:typed_data';

import 'package:re_orpc/src/rpc_map.dart';
import 'package:re_orpc/src/undefined.dart';

const int _maxSafeInteger = 9007199254740991;
const int _minSafeInteger = -9007199254740991;
const int _defaultMaxBigIntDigits = 4300;

final RegExp _integerRegex = RegExp(r'^-?(?:0|[1-9]\d*)$');
final RegExp _nonNegativeIntegerRegex = RegExp(r'^(?:0|[1-9]\d*)$');

/// Serialized JSON tree paired with optional wire type metadata.
final class RPCJsonSerialization {
  /// Creates a serialized payload from [json] and optional [meta] entries.
  const RPCJsonSerialization(this.json, [this.meta]);

  /// The JSON-ready value tree.
  final Object? json;

  /// Type restoration entries (`[type, ...path]`), or `null` when empty.
  final List<List<Object>>? meta;

  /// Encodes this payload as the wire envelope, omitting `meta` when `null`.
  Map<String, Object?> toJson() => {
    'json': json,
    if (meta != null) 'meta': meta,
  };
}

/// Custom or overridden type handler for [RPCJsonSerializer].
final class RPCJsonSerializerHandler {
  /// Creates a handler for one wire type.
  const RPCJsonSerializerHandler({
    required this.condition,
    required this.serialize,
    required this.deserialize,
    this.isTerminal = false,
  });

  /// Returns whether this handler owns a value.
  final bool Function(Object? value) condition;

  /// Converts a matching value into its wire representation.
  final Object? Function(Object? value) serialize;

  /// Restores a wire value, throwing on a type or shape mismatch.
  final Object? Function(Object? serialized) deserialize;

  /// When `true`, [serialize]'s result is final and not walked further.
  final bool isTerminal;
}

/// Serializes and deserializes rich Dart values to and from the oRPC wire
/// `{json, meta}` format.
class RPCJsonSerializer {
  /// Creates a serializer with optional custom [handlers] and undefined
  /// property handling.
  RPCJsonSerializer({
    Map<String, RPCJsonSerializerHandler?> handlers = const {},
    bool omitUndefinedProperties = true,
  }) : _omitUndefinedProperties = omitUndefinedProperties {
    final merged = <String, RPCJsonSerializerHandler?>{..._defaultHandlers};
    var inlineBuiltIn = true;
    final entries = <(String, RPCJsonSerializerHandler)>[];

    for (final entry in handlers.entries) {
      final key = entry.key;
      final handler = entry.value;
      merged[key] = handler;

      if (inlineBuiltIn && _defaultHandlers.containsKey(key)) {
        inlineBuiltIn = false;
      }

      if (inlineBuiltIn && handler != null) {
        entries.add((key, handler));
      }
    }

    if (!inlineBuiltIn) {
      entries.clear();
      for (final entry in merged.entries) {
        final handler = entry.value;
        if (handler != null) {
          entries.add((entry.key, handler));
        }
      }
    }

    _handlers = merged;
    _inlineBuiltInHandlers = inlineBuiltIn;
    _handlerEntries = entries.isEmpty ? null : entries;
  }

  late final Map<String, RPCJsonSerializerHandler?> _handlers;
  late final bool _inlineBuiltInHandlers;
  late final List<(String, RPCJsonSerializerHandler)>? _handlerEntries;
  final bool _omitUndefinedProperties;

  /// Converts [data] to a JSON-ready tree plus metadata for non-JSON types.
  RPCJsonSerialization serializeJson(Object? data) {
    final meta = <List<Object>>[];
    final json = _serializeValue(data, <Object>[], meta);
    return RPCJsonSerialization(json, meta.isEmpty ? null : meta);
  }

  /// Restores rich Dart values from [serialized] without mutating its input.
  Object? deserializeJson(RPCJsonSerialization serialized) {
    final meta = serialized.meta;
    if (meta == null || meta.isEmpty) {
      return serialized.json;
    }

    final ref = <String, Object?>{'json': serialized.json};
    final originalRoot = <String, Object?>{'json': serialized.json};
    final copied = Set<Object>.identity();
    Set<Object>? restored;

    // Reused path prefix above the previous target, so none can be restored.
    final chain = meta.length == 1
        ? null
        : <({Object segment, Object container, Object? original})>[];
    var chainDepth = 0;

    for (final item in meta) {
      if (item.isEmpty) {
        throw _invalidSerializedData('meta entry is empty.');
      }

      final type = item[0];
      final handler = type is String ? _handlers[type] : null;
      if (handler == null) {
        continue;
      }

      final depth = item.length - 1;
      final shared = depth < chainDepth ? depth : chainDepth;
      var d = 0;
      Object? original = originalRoot;
      Object currentRef = ref;
      Object preSegment = 'json';

      if (chain != null && shared > 0) {
        d = 1;
        while (d < shared && chain[d].segment == item[d]) {
          d++;
        }

        final step = chain[d - 1];
        currentRef = step.container;
        original = step.original;
        preSegment = item[d];

        if (!_hasSegment(currentRef, preSegment)) {
          throw _invalidSerializedData('segment "$preSegment" does not exist.');
        }
      }

      while (d < depth) {
        original = _tryGetChild(original, preSegment);
        currentRef = _walkInto(
          currentRef,
          preSegment,
          original,
          copied,
          restored,
        );

        if (chain != null) {
          final step = (
            segment: preSegment,
            container: currentRef,
            original: original,
          );
          if (d < chain.length) {
            chain[d] = step;
          } else {
            chain.add(step);
          }
        }

        preSegment = item[++d];

        if (!_hasSegment(currentRef, preSegment)) {
          throw _invalidSerializedData('segment "$preSegment" does not exist.');
        }
      }

      chainDepth = depth;

      final value = handler.deserialize(_getChild(currentRef, preSegment));
      _setChild(currentRef, preSegment, value);

      if (_isPlainObjectOrArray(value)) {
        (restored ??= Set<Object>.identity()).add(value!);
      }
    }

    return ref['json'];
  }

  // `segments` is mutated in place while walking and copied into `meta`.
  Object? _serializeValue(
    Object? data,
    List<Object> segments,
    List<List<Object>> meta,
  ) {
    final handlerEntries = _handlerEntries;

    if (_inlineBuiltInHandlers) {
      if (data == null || data is String || data is bool) {
        if (handlerEntries == null) {
          return data;
        }
      } else if (data is int) {
        if (handlerEntries == null) {
          _checkSafeInteger(data);
          return data;
        }
      } else if (data is double) {
        if (data.isNaN) {
          meta.add(['nan', ...segments]);
          return null;
        }
        if (data.isInfinite) {
          meta.add(['infinity', ...segments]);
          return data > 0 ? 'Infinity' : '-Infinity';
        }
        if (handlerEntries == null) {
          return data;
        }
      } else if (data == undefined) {
        meta.add(['undefined', ...segments]);
        return null;
      } else if (data is BigInt) {
        meta.add(['bigint', ...segments]);
        return data.toString();
      } else if (data is DateTime) {
        meta.add(['date', ...segments]);
        return _formatDate(data);
      } else if (data is Uri) {
        meta.add(['url', ...segments]);
        return data.toString();
      } else if (data is Set<Object?>) {
        final result = _serializeValue(data.toList(), segments, meta);
        meta.add(['set', ...segments]);
        return result;
      } else if (data is RPCMap<Object?, Object?>) {
        final entries = <Object?>[
          for (final entry in data.entries) <Object?>[entry.key, entry.value],
        ];
        final result = _serializeValue(entries, segments, meta);
        meta.add(['map', ...segments]);
        return result;
      }
    }

    if (handlerEntries != null) {
      for (var i = 0; i < handlerEntries.length; i++) {
        final (type, handler) = handlerEntries[i];
        if (handler.condition(data)) {
          final serialized = handler.serialize(data);
          if (handler.isTerminal) {
            meta.add([type, ...segments]);
            return serialized;
          }
          final result = _serializeValue(serialized, segments, meta);
          meta.add([type, ...segments]);
          return result;
        }
      }
    }

    if (data is int) {
      _checkSafeInteger(data);
      return data;
    }

    if (data == null || data is String || data is bool || data is double) {
      return data;
    }

    if (_isPlainList(data)) {
      final list = data as List<Object?>;
      final json = <Object?>[];
      for (var i = 0; i < list.length; i++) {
        segments.add(i);
        json.add(_serializeValue(list[i], segments, meta));
        segments.removeLast();
      }
      return json;
    }

    if (_isPlainMap(data)) {
      final map = data as Map<Object?, Object?>;
      final json = <String, Object?>{};
      for (final entry in map.entries) {
        final k = entry.key;
        if (k is! String) {
          throw ArgumentError.value(
            k,
            'data',
            'Plain Map keys must be String; use RPCMap for non-String keys.',
          );
        }

        final v = entry.value;
        if (v == undefined && _omitUndefinedProperties) {
          continue;
        }

        segments.add(k);
        json[k] = _serializeValue(v, segments, meta);
        segments.removeLast();
      }
      return json;
    }

    return data;
  }
}

final Map<String, RPCJsonSerializerHandler> _defaultHandlers = {
  'undefined': RPCJsonSerializerHandler(
    condition: (data) => data == undefined,
    serialize: (_) => null,
    deserialize: (serialized) {
      _assertSerializedType(serialized == null, 'undefined', 'null');
      return null;
    },
    isTerminal: true,
  ),
  'bigint': RPCJsonSerializerHandler(
    condition: (data) => data is BigInt,
    serialize: (data) => (data! as BigInt).toString(),
    deserialize: (serialized) {
      _assertSerializedType(serialized is String, 'bigint', 'a string');
      final value = _parseBigIntString(
        serialized as String,
        _defaultMaxBigIntDigits,
      );
      if (value == null) {
        throw _invalidSerializedData(
          'type "bigint" expects a decimal integer string of at most '
          '$_defaultMaxBigIntDigits digits.',
        );
      }
      return value;
    },
    isTerminal: true,
  ),
  'date': RPCJsonSerializerHandler(
    condition: (data) => data is DateTime,
    serialize: (data) => _formatDate(data! as DateTime),
    deserialize: (serialized) {
      _assertSerializedType(
        serialized is String || serialized == null,
        'date',
        'a string or null',
      );
      return serialized == null ? null : _parseDate(serialized as String);
    },
    isTerminal: true,
  ),
  'nan': RPCJsonSerializerHandler(
    condition: (data) => data is double && data.isNaN,
    serialize: (_) => null,
    deserialize: (serialized) {
      _assertSerializedType(serialized == null, 'nan', 'null');
      return double.nan;
    },
    isTerminal: true,
  ),
  'infinity': RPCJsonSerializerHandler(
    condition: (data) => data is double && data.isInfinite,
    serialize: (data) => (data! as double) > 0 ? 'Infinity' : '-Infinity',
    deserialize: (serialized) {
      _assertSerializedType(
        serialized == 'Infinity' || serialized == '-Infinity',
        'infinity',
        '"Infinity" or "-Infinity"',
      );
      return serialized == 'Infinity'
          ? double.infinity
          : double.negativeInfinity;
    },
    isTerminal: true,
  ),
  'url': RPCJsonSerializerHandler(
    condition: (data) => data is Uri,
    serialize: (data) => (data! as Uri).toString(),
    deserialize: (serialized) {
      _assertSerializedType(serialized is String, 'url', 'a string');
      final uri = Uri.tryParse(serialized as String);
      if (uri == null || !uri.hasScheme) {
        throw _invalidSerializedData('type "url" expects an absolute URL.');
      }
      return uri;
    },
    isTerminal: true,
  ),
  'set': RPCJsonSerializerHandler(
    condition: (data) => data is Set<Object?>,
    serialize: (data) => (data! as Set<Object?>).toList(),
    deserialize: (serialized) {
      _assertSerializedType(serialized is List<Object?>, 'set', 'an array');
      return Set<Object?>.of(serialized as List<Object?>);
    },
  ),
  'map': RPCJsonSerializerHandler(
    condition: (data) => data is RPCMap<Object?, Object?>,
    serialize: (data) => <Object?>[
      for (final entry in (data! as RPCMap<Object?, Object?>).entries)
        <Object?>[entry.key, entry.value],
    ],
    deserialize: (serialized) {
      _assertSerializedType(serialized is List<Object?>, 'map', 'an array');
      final map = <Object?, Object?>{};
      for (final entry in serialized as List<Object?>) {
        if (entry is! List<Object?> || entry.length != 2) {
          throw _invalidSerializedData(
            'type "map" expects an array of [key, value] pairs.',
          );
        }
        map[entry[0]] = entry[1];
      }
      return RPCMap<Object?, Object?>(map);
    },
  ),
};

FormatException _invalidSerializedData(String detail) =>
    FormatException('Invalid RPC serialized data: $detail');

void _assertSerializedType(bool ok, String type, String expected) {
  if (!ok) {
    throw _invalidSerializedData('type "$type" expects $expected.');
  }
}

void _checkSafeInteger(int value) {
  if (value > _maxSafeInteger || value < _minSafeInteger) {
    throw ArgumentError.value(
      value,
      'data',
      'Integer exceeds JavaScript safe integer range (±(2^53 - 1)); '
          'use BigInt instead.',
    );
  }
}

// JavaScript's `toISOString`: six signed year digits outside 0 to 9999.
String _formatDate(DateTime date) {
  final utc = date.toUtc();
  final year = utc.year;
  final yearText = year >= 0 && year <= 9999
      ? _pad(year, 4)
      : '${year < 0 ? '-' : '+'}${_pad(year.abs(), 6)}';
  return '$yearText-${_pad(utc.month, 2)}-${_pad(utc.day, 2)}'
      'T${_pad(utc.hour, 2)}:${_pad(utc.minute, 2)}:${_pad(utc.second, 2)}'
      '.${_pad(utc.millisecond, 3)}Z';
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');

DateTime? _parseDate(String text) {
  final parsed = DateTime.tryParse(text);
  if (parsed == null || parsed.isUtc) {
    return parsed;
  }
  // JavaScript reads a date without a time as UTC, and Dart as local time.
  if (!text.contains('T') && !text.contains(' ')) {
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }
  return parsed.toUtc();
}

BigInt? _parseBigIntString(String value, int maxDigits) {
  final digits = value.startsWith('-') ? value.length - 1 : value.length;
  if (digits > maxDigits || !_integerRegex.hasMatch(value)) {
    return null;
  }
  return BigInt.parse(value);
}

bool _isPlainList(Object? value) =>
    value is List<Object?> && value is! TypedData;

bool _isPlainMap(Object? value) =>
    value is Map<Object?, Object?> && value is! RPCMap<Object?, Object?>;

bool _isPlainObjectOrArray(Object? value) =>
    _isPlainList(value) || _isPlainMap(value);

int? _resolveListIndex(List<Object?> list, Object segment) {
  final int index;
  if (segment is int) {
    index = segment;
  } else if (segment is String && _nonNegativeIntegerRegex.hasMatch(segment)) {
    final parsed = int.tryParse(segment);
    if (parsed == null) {
      return null;
    }
    index = parsed;
  } else {
    return null;
  }
  return index >= 0 && index < list.length ? index : null;
}

bool _hasSegment(Object container, Object segment) {
  if (container is List<Object?>) {
    return _resolveListIndex(container, segment) != null;
  }
  if (container is Map<Object?, Object?>) {
    if (container.containsKey(segment)) {
      return true;
    }
    if (segment is int && container.containsKey(segment.toString())) {
      return true;
    }
    return false;
  }
  return false;
}

Object? _tryGetChild(Object? container, Object segment) {
  if (container is List<Object?>) {
    final index = _resolveListIndex(container, segment);
    return index == null ? null : container[index];
  }
  if (container is Map<Object?, Object?>) {
    if (container.containsKey(segment)) {
      return container[segment];
    }
    if (segment is int) {
      final key = segment.toString();
      if (container.containsKey(key)) {
        return container[key];
      }
    }
  }
  return null;
}

Object? _getChild(Object container, Object segment) {
  if (container is List<Object?>) {
    final index = _resolveListIndex(container, segment);
    if (index == null) {
      throw _invalidSerializedData('segment "$segment" does not exist.');
    }
    return container[index];
  }
  if (container is Map<Object?, Object?>) {
    if (container.containsKey(segment)) {
      return container[segment];
    }
    if (segment is int) {
      final key = segment.toString();
      if (container.containsKey(key)) {
        return container[key];
      }
    }
    throw _invalidSerializedData('segment "$segment" does not exist.');
  }
  throw _invalidSerializedData('segment "$segment" cannot be walked into.');
}

void _setChild(Object container, Object segment, Object? value) {
  if (container is List<Object?>) {
    final index = _resolveListIndex(container, segment);
    if (index == null) {
      throw _invalidSerializedData('segment "$segment" does not exist.');
    }
    container[index] = value;
    return;
  }
  if (container is Map<Object?, Object?>) {
    if (container.containsKey(segment)) {
      container[segment] = value;
      return;
    }
    if (segment is int) {
      final key = segment.toString();
      if (container.containsKey(key)) {
        container[key] = value;
        return;
      }
    }
  }
  throw _invalidSerializedData('segment "$segment" does not exist.');
}

Object _copyContainer(Object value) {
  if (value is List<Object?>) {
    return List<Object?>.of(value);
  }
  final map = value as Map<Object?, Object?>;
  if (map is Map<String, Object?>) {
    return Map<String, Object?>.of(map);
  }
  if (map.keys.every((k) => k is String)) {
    return <String, Object?>{
      for (final entry in map.entries) entry.key! as String: entry.value,
    };
  }
  return Map<Object?, Object?>.of(map);
}

Object _walkInto(
  Object parent,
  Object key,
  Object? original,
  Set<Object> copied,
  Set<Object>? restored,
) {
  final value = _getChild(parent, key);

  if (!_isPlainObjectOrArray(value) ||
      (restored != null && restored.contains(value))) {
    throw _invalidSerializedData('segment "$key" cannot be walked into.');
  }

  final container = value!;
  if (!identical(container, original)) {
    return container;
  }

  if (copied.contains(container)) {
    throw _invalidSerializedData('segment "$key" cannot be walked into.');
  }

  copied.add(container);
  final copy = _copyContainer(container);
  _setChild(parent, key, copy);
  return copy;
}
