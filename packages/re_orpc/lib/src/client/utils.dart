import 'package:re_orpc/src/client/error.dart';
import 'package:re_orpc/src/client/error_utils.dart';

/// Outcome of [safe], splitting defined [ORPCError]s from other failures.
typedef SafeResult<T> = ({
  Object? error,
  T? data,
  ORPCError? definedError,
  bool isSuccess,
});

/// Awaits [call] and captures success or failure in a [SafeResult] without throwing.
///
/// Sets `definedError` only when the thrown error satisfies [isDefinedError].
Future<SafeResult<T>> safe<T>(Future<T> call) async {
  try {
    final output = await call;
    return (error: null, data: output, definedError: null, isSuccess: true);
  } on Object catch (error) {
    if (isDefinedError(error)) {
      final defined = error as ORPCError;
      return (
        error: defined,
        data: null,
        definedError: defined,
        isSuccess: false,
      );
    }

    return (error: error, data: null, definedError: null, isSuccess: false);
  }
}
