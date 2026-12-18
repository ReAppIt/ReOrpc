import 'package:dio/dio.dart' show CancelToken;
import 'package:re_orpc/src/client/adapters/standard/codec.dart';
import 'package:re_orpc/src/client/adapters/standard/plugin.dart';
import 'package:re_orpc/src/client/adapters/standard/transport.dart';
import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/shared/interceptor.dart';
import 'package:re_orpc/src/standard_server/types.dart';

const _keep = Object();

/// Options passed to a [StandardLinkInterceptor] wrapping an entire link call.
final class StandardLinkInterceptorOptions {
  /// Creates call-level link interceptor options.
  const StandardLinkInterceptorOptions({
    required this.path,
    required this.input,
    this.signal,
    this.lastEventId,
    this.context = const ClientContext(),
  });

  /// Procedure path segments.
  final List<String> path;

  /// Procedure input value.
  final Object? input;

  /// Optional cancellation token for aborting the call.
  final CancelToken? signal;

  /// Optional event identifier sent as `last-event-id`.
  final String? lastEventId;

  /// Per-call context values.
  final ClientContext context;

  /// Extracts the [ClientOptions] for downstream codec and transport calls.
  ClientOptions get clientOptions =>
      ClientOptions(signal: signal, lastEventId: lastEventId, context: context);

  /// Returns a copy with the specified fields replaced.
  StandardLinkInterceptorOptions copyWith({
    List<String>? path,
    Object? input = _keep,
    CancelToken? signal,
    String? lastEventId,
    ClientContext? context,
  }) => StandardLinkInterceptorOptions(
    path: path ?? this.path,
    input: identical(input, _keep) ? this.input : input,
    signal: signal ?? this.signal,
    lastEventId: lastEventId ?? this.lastEventId,
    context: context ?? this.context,
  );
}

/// Interceptor wrapping the full [StandardLink.call] lifecycle.
typedef StandardLinkInterceptor =
    Interceptor<StandardLinkInterceptorOptions, Object?>;

/// Options passed to a [StandardLinkTransportInterceptor] around transport send.
final class StandardLinkTransportInterceptorOptions {
  /// Creates transport-level link interceptor options.
  const StandardLinkTransportInterceptorOptions({
    required this.path,
    required this.request,
    this.signal,
    this.lastEventId,
    this.context = const ClientContext(),
  });

  /// Procedure path segments.
  final List<String> path;

  /// Encoded [StandardRequest] about to be sent.
  final StandardRequest request;

  /// Optional cancellation token for aborting the request.
  final CancelToken? signal;

  /// Optional event identifier sent as `last-event-id`.
  final String? lastEventId;

  /// Per-call context values.
  final ClientContext context;

  /// Extracts the [ClientOptions] forwarded to the transport.
  ClientOptions get clientOptions =>
      ClientOptions(signal: signal, lastEventId: lastEventId, context: context);

  /// Returns a copy with the specified fields replaced.
  StandardLinkTransportInterceptorOptions copyWith({
    List<String>? path,
    StandardRequest? request,
    CancelToken? signal,
    String? lastEventId,
    ClientContext? context,
  }) => StandardLinkTransportInterceptorOptions(
    path: path ?? this.path,
    request: request ?? this.request,
    signal: signal ?? this.signal,
    lastEventId: lastEventId ?? this.lastEventId,
    context: context ?? this.context,
  );
}

/// Interceptor wrapping [StandardLinkTransport.send] after encoding and before decoding.
typedef StandardLinkTransportInterceptor =
    Interceptor<StandardLinkTransportInterceptorOptions, StandardLazyResponse>;

/// Configuration options for [StandardLink], transformed by [StandardLinkPlugin]s.
final class StandardLinkOptions {
  /// Creates link options with optional interceptors and [plugins].
  const StandardLinkOptions({
    this.interceptors = const [],
    this.transportInterceptors = const [],
    this.plugins = const [],
  });

  /// Interceptors wrapping the full call (encoding, transport, and decoding).
  final List<StandardLinkInterceptor> interceptors;

  /// Interceptors wrapping only the transport send step.
  final List<StandardLinkTransportInterceptor> transportInterceptors;

  /// Plugins initialized during [StandardLink] construction.
  final List<StandardLinkPlugin> plugins;

  /// Returns a copy with the specified lists replaced.
  StandardLinkOptions copyWith({
    List<StandardLinkInterceptor>? interceptors,
    List<StandardLinkTransportInterceptor>? transportInterceptors,
    List<StandardLinkPlugin>? plugins,
  }) => StandardLinkOptions(
    interceptors: interceptors ?? this.interceptors,
    transportInterceptors: transportInterceptors ?? this.transportInterceptors,
    plugins: plugins ?? this.plugins,
  );
}

/// [ClientLink] composing a [StandardLinkCodec], a [StandardLinkTransport],
/// interceptors, and plugins.
class StandardLink implements ClientLink {
  /// Creates a standard link using [_codec], [transport], and optional [options].
  StandardLink(
    this._codec,
    this.transport, {
    StandardLinkOptions options = const StandardLinkOptions(),
  }) {
    final initialized = CompositeStandardLinkPlugin(
      options.plugins,
    ).init(options);
    _interceptors = List<StandardLinkInterceptor>.unmodifiable(
      initialized.interceptors,
    );
    _transportInterceptors =
        List<StandardLinkTransportInterceptor>.unmodifiable(
          initialized.transportInterceptors,
        );
  }

  final StandardLinkCodec _codec;

  /// Transport used to execute encoded requests.
  final StandardLinkTransport transport;
  late final List<StandardLinkInterceptor> _interceptors;
  late final List<StandardLinkTransportInterceptor> _transportInterceptors;

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) {
    return intercept<StandardLinkInterceptorOptions, Object?>(
      _interceptors,
      StandardLinkInterceptorOptions(
        path: path,
        input: input,
        signal: options.signal,
        lastEventId: options.lastEventId,
        context: options.context,
      ),
      (current) async {
        final currentOptions = current.clientOptions;
        final request = await _codec.encodeInput(
          current.input,
          current.path,
          currentOptions,
        );

        final response =
            await intercept<
              StandardLinkTransportInterceptorOptions,
              StandardLazyResponse
            >(
              _transportInterceptors,
              StandardLinkTransportInterceptorOptions(
                path: current.path,
                request: request,
                signal: current.signal,
                lastEventId: current.lastEventId,
                context: current.context,
              ),
              (transportCurrent) => transport.send(
                transportCurrent.request,
                transportCurrent.path,
                transportCurrent.clientOptions,
              ),
            );

        final decoded = await _codec.decodeResponse(
          response,
          current.path,
          currentOptions,
        );

        return switch (decoded) {
          StandardLinkCodecOutput(:final output) => output,
          StandardLinkCodecError(:final error) => throw error,
        };
      },
    );
  }
}
