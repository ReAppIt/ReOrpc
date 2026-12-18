import 'package:meta/meta_meta.dart';

/// Generates the typed client of this library from the file that
/// `re-orpc-spec` writes.
///
/// [spec] is relative to the package root; list it under `sources`.
@Target({TargetKind.library})
class ORPCApi {
  /// Creates the annotation.
  const ORPCApi(this.spec, {this.name = 'Api'});

  /// The path of the OpenAPI JSON file.
  final String spec;

  /// The name of the generated root class.
  final String name;
}
