import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/interceptor.dart';
import 'package:re_orpc/src/undefined.dart';

const _keep = Object();

/// Options passed to an [ORPCClientInterceptor] for one client call.
final class ORPCClientInterceptorOptions {
  /// Creates client interceptor options.
  const ORPCClientInterceptorOptions({
    required this.path,
    required this.input,
    this.signal,
    this.lastEventId,
    this.context = const ClientContext(),
  });

  /// Procedure path segments for the call.
  final List<String> path;

  /// Procedure input value, or [undefined] when omitted.
  final Object? input;

  /// Optional cancellation token for aborting the call.
  final CancelToken? signal;

  /// Optional event identifier sent as `last-event-id`.
  final String? lastEventId;

  /// Per-call context values.
  final ClientContext context;

  /// Extracts the [ClientOptions] forwarded to the link.
  ClientOptions get clientOptions =>
      ClientOptions(signal: signal, lastEventId: lastEventId, context: context);

  /// Returns a copy with the specified fields replaced.
  ORPCClientInterceptorOptions copyWith({
    List<String>? path,
    Object? input = _keep,
    CancelToken? signal,
    String? lastEventId,
    ClientContext? context,
  }) => ORPCClientInterceptorOptions(
    path: path ?? this.path,
    input: identical(input, _keep) ? this.input : input,
    signal: signal ?? this.signal,
    lastEventId: lastEventId ?? this.lastEventId,
    context: context ?? this.context,
  );
}

/// Interceptor wrapping an [ORPCClient] call.
typedef ORPCClientInterceptor =
    Interceptor<ORPCClientInterceptorOptions, Object?>;

/// Client that invokes procedures on a [ClientLink] along a base [path].
final class ORPCClient {
  /// Creates a client bound to [link] with optional base [path] and [interceptors].
  ORPCClient(
    this.link, {
    List<String> path = const [],
    List<ORPCClientInterceptor> interceptors = const [],
  }) : path = List<String>.unmodifiable(path),
       interceptors = List<ORPCClientInterceptor>.unmodifiable(interceptors);

  /// Underlying link that executes calls.
  final ClientLink link;

  /// Base procedure path segments prepended to calls.
  final List<String> path;

  /// Interceptors wrapping every call made through this client.
  final List<ORPCClientInterceptor> interceptors;

  final Map<String, ORPCClient> _children = {};

  /// Returns a cached child client with [key] appended to [path].
  ORPCClient child(String key) {
    return _children.putIfAbsent(
      key,
      () => ORPCClient(link, path: [...path, key], interceptors: interceptors),
    );
  }

  /// Invokes the procedure at [path] with [input] and [options].
  Future<Object?> call([
    Object? input = undefined,
    ClientOptions options = const ClientOptions(),
  ]) {
    return intercept<ORPCClientInterceptorOptions, Object?>(
      interceptors,
      ORPCClientInterceptorOptions(
        path: path,
        input: input,
        signal: options.signal,
        lastEventId: options.lastEventId,
        context: options.context,
      ),
      (current) =>
          link.call(current.path, current.input, current.clientOptions),
    );
  }
}
