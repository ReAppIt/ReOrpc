import 'package:re_orpc_generator/src/api.dart';
import 'package:re_orpc_generator/src/common.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';

/// Emits the generated part source for [spec], read from [specPath], with
/// root client class [apiName].
String emitApi({
  required OpenApiSpec spec,
  required String apiName,
  required String specPath,
}) => '${header(specPath)}\n${apiCodegen(spec, apiName)}\n';
