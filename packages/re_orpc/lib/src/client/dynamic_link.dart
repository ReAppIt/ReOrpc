import 'dart:async';

import 'package:re_orpc/src/client/types.dart';

/// Callback that selects a [ClientLink] for one call.
typedef DynamicLinkResolver =
    FutureOr<ClientLink> Function(
      ClientOptions options,
      List<String> path,
      Object? input,
    );

/// A [ClientLink] that resolves and delegates each call to another link dynamically.
class DynamicLink implements ClientLink {
  /// Creates a dynamic link backed by [_linkResolver].
  const DynamicLink(this._linkResolver);

  final DynamicLinkResolver _linkResolver;

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) async {
    final resolvedLink = await _linkResolver(options, path, input);
    return resolvedLink.call(path, input, options);
  }
}
