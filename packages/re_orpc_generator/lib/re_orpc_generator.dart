/// The build_runner builder that generates a typed oRPC client from the
/// OpenAPI JSON written by `re-orpc-spec`.
library;

import 'package:build/build.dart';
import 'package:re_orpc_generator/src/generator.dart';
import 'package:source_gen/source_gen.dart';

/// The builder factory named in `build.yaml`.
Builder orpcApiBuilder(BuilderOptions options) =>
    SharedPartBuilder([const ORPCApiGenerator()], 're_orpc');
