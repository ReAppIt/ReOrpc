import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show CancelToken;

/// Values for one call, found by type: `context.get<RetryContext>()`.
final class ClientContext {
  /// Creates a context holding [values]; later entries take precedence in [get].
  const ClientContext([List<Object> values = const []]) : _values = values;

  final List<Object> _values;

  /// Read-only view of all values stored in this context.
  List<Object> get values => List<Object>.unmodifiable(_values);

  /// Returns the last value assignable to [T], or `null` if none is present.
  T? get<T extends Object>() {
    for (var i = _values.length - 1; i >= 0; i--) {
      final value = _values[i];
      if (value is T) {
        return value;
      }
    }
    return null;
  }

  /// Returns a new context with [value] appended so it wins in future [get] calls.
  ClientContext withValue(Object value) => ClientContext([..._values, value]);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClientContext &&
          const ListEquality<Object>().equals(_values, other._values);

  @override
  int get hashCode => const ListEquality<Object>().hash(_values);

  @override
  String toString() => 'ClientContext($_values)';
}

/// Per-call options forwarded through a client and [ClientLink].
final class ClientOptions {
  /// Creates call options with optional [signal], [lastEventId], and [context].
  const ClientOptions({
    this.signal,
    this.lastEventId,
    this.context = const ClientContext(),
  });

  /// Optional cancellation token for aborting the call or stream.
  final CancelToken? signal;

  /// Optional event identifier sent as `last-event-id` to resume an event stream.
  final String? lastEventId;

  /// Per-call context values read by links, interceptors, and plugins.
  final ClientContext context;

  /// Returns a copy with the specified fields replaced.
  ClientOptions copyWith({
    CancelToken? signal,
    String? lastEventId,
    ClientContext? context,
  }) => ClientOptions(
    signal: signal ?? this.signal,
    lastEventId: lastEventId ?? this.lastEventId,
    context: context ?? this.context,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClientOptions &&
          signal == other.signal &&
          lastEventId == other.lastEventId &&
          context == other.context;

  @override
  int get hashCode => Object.hash(signal, lastEventId, context);

  @override
  String toString() =>
      'ClientOptions(signal: $signal, lastEventId: $lastEventId, context: $context)';
}

/// Executes encoded procedure calls against a transport or downstream link.
abstract interface class ClientLink {
  /// Invokes the procedure at [path] with [input] and [options].
  Future<Object?> call(List<String> path, Object? input, ClientOptions options);
}
