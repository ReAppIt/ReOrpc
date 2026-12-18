import 'dart:io';

import 'package:build/build.dart';
import 'package:path/path.dart' as p;
import 'package:re_orpc_generator/src/emit.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';
import 'package:source_gen/source_gen.dart';

/// Emits the typed client for a library whose `library;` directive carries
/// `re_orpc`'s `@ORPCApi`; every other library yields nothing.
final class ORPCApiGenerator extends Generator {
  /// Creates the generator.
  const ORPCApiGenerator();

  static const _checker = TypeChecker.typeNamedLiterally(
    'ORPCApi',
    inPackage: 're_orpc',
  );

  @override
  Future<String?> generate(LibraryReader library, BuildStep buildStep) async {
    final annotation = _checker.firstAnnotationOf(library.element);
    if (annotation == null) return null;
    final reader = ConstantReader(annotation);
    final specPath = reader.read('spec').stringValue;
    final apiName = reader.read('name').stringValue;

    final source = await _read(buildStep, specPath, library);
    try {
      final spec = parseOpenApiSpec(
        source,
        onWarning: (message) => log.warning('$specPath: $message'),
      );
      return emitApi(spec: spec, apiName: apiName, specPath: specPath);
    } on FormatException catch (error) {
      throw InvalidGenerationSourceError(
        '$specPath: ${error.message}',
        element: library.element,
      );
    }
  }

  // Unlisted under `sources`, a file outside lib/ is read untracked.
  Future<String> _read(
    BuildStep buildStep,
    String specPath,
    LibraryReader library,
  ) async {
    final id = AssetId(buildStep.inputId.package, specPath);
    if (await buildStep.canRead(id)) return buildStep.readAsString(id);
    final file = File(p.join(Directory.current.path, specPath));
    if (file.existsSync()) {
      log.warning(
        '$specPath is not a build asset, so editing it will not rebuild the '
        'client; list it under `sources` in build.yaml.',
      );
      return file.readAsString();
    }
    throw InvalidGenerationSourceError(
      "$specPath is missing (write the router's OpenAPI document there with "
      "oRPC's OpenAPIGenerator and list it under `sources` in build.yaml)",
      element: library.element,
    );
  }
}
