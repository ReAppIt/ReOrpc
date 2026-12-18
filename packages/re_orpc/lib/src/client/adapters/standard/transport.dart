import 'package:re_orpc/src/client/types.dart';
import 'package:re_orpc/src/standard_server/types.dart';

/// Sends a [StandardRequest] over an underlying transport and returns a lazy response.
abstract interface class StandardLinkTransport {
  /// Sends [request] for procedure [path] with [options].
  Future<StandardLazyResponse> send(
    StandardRequest request,
    List<String> path,
    ClientOptions options,
  );
}
