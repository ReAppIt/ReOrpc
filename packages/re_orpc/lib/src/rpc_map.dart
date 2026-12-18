import 'dart:collection';

/// A JavaScript `Map`. A plain Dart [Map] is a JavaScript object.
final class RPCMap<K, V> extends MapView<K, V> {
  /// Creates an [RPCMap] backed by [map].
  const RPCMap(super.map);
}
