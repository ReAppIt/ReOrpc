import 'dart:async';

import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/types.dart';

/// Outcome of decoding a [StandardLazyResponse] in a [StandardLinkCodec].
sealed class StandardLinkCodecDecodedResponse {
  const StandardLinkCodecDecodedResponse();
}

/// Decoded procedure output returned to the caller.
final class StandardLinkCodecOutput extends StandardLinkCodecDecodedResponse {
  /// Creates an output result holding [output].
  const StandardLinkCodecOutput(this.output);

  /// The decoded output value or stream iterator.
  final Object? output;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StandardLinkCodecOutput && output == other.output;

  @override
  int get hashCode => Object.hash(StandardLinkCodecOutput, output);

  @override
  String toString() => 'StandardLinkCodecOutput($output)';
}

/// Decoded error response thrown by a link.
final class StandardLinkCodecError extends StandardLinkCodecDecodedResponse {
  /// Creates an error result holding [error].
  const StandardLinkCodecError(this.error);

  /// The decoded exception (typically an `ORPCError`) to throw.
  final Exception error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StandardLinkCodecError && error == other.error;

  @override
  int get hashCode => Object.hash(StandardLinkCodecError, error);

  @override
  String toString() => 'StandardLinkCodecError($error)';
}

/// Encodes procedure inputs into [StandardRequest]s and decodes responses.
abstract interface class StandardLinkCodec {
  /// Encodes [input] for procedure [path] with [options].
  FutureOr<StandardRequest> encodeInput(
    Object? input,
    List<String> path,
    ClientOptions options,
  );

  /// Decodes [response] for procedure [path] with [options].
  FutureOr<StandardLinkCodecDecodedResponse> decodeResponse(
    StandardLazyResponse response,
    List<String> path,
    ClientOptions options,
  );
}
