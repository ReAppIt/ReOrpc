import 'dart:async';

import 'package:re_orpc/src/shared/iterator.dart';

/// Wraps a call with [options] and a [next] continuation.
///
/// Calling [next] without an argument forwards [options]; passing a value
/// replaces them for downstream interceptors and the main handler.
typedef Interceptor<TOptions, TResult> =
    Future<TResult> Function(
      TOptions options,
      Future<TResult> Function([TOptions? options]) next,
    );

/// Outcome passed to an [onFinish] callback.
typedef OnFinishState<TResult> = ({
  Object? error,
  TResult? data,
  bool isSuccess,
});

/// Runs [interceptors] around [main] in order, passing [options] down the chain.
Future<R> intercept<O, R>(
  List<Interceptor<O, R>> interceptors,
  O options,
  Future<R> Function(O options) main,
) {
  if (interceptors.isEmpty) {
    return main(options);
  }

  Future<R> dispatch(O currentOptions, int index) {
    if (index >= interceptors.length) {
      return main(currentOptions);
    }

    final interceptor = interceptors[index];
    return interceptor(
      currentOptions,
      ([O? newOptions]) => dispatch(newOptions ?? currentOptions, index + 1),
    );
  }

  return dispatch(options, 0);
}

/// Creates an interceptor that invokes [callback] before forwarding to `next`.
Interceptor<O, R> onStart<O, R>(FutureOr<void> Function(O options) callback) {
  return (options, next) async {
    await callback(options);
    return next();
  };
}

/// Creates an interceptor that invokes [callback] after `next` succeeds.
Interceptor<O, R> onSuccess<O, R>(
  FutureOr<void> Function(R result, O options) callback,
) {
  return (options, next) async {
    final result = await next();
    await callback(result, options);
    return result;
  };
}

/// Creates an interceptor that invokes [callback] when `next` throws, then rethrows.
Interceptor<O, R> onError<O, R>(
  FutureOr<void> Function(Object error, O options) callback,
) {
  return (options, next) async {
    try {
      return await next();
    } on Object catch (error) {
      await callback(error, options);
      rethrow;
    }
  };
}

/// Creates an interceptor that invokes [callback] whether `next` succeeds or throws.
Interceptor<O, R> onFinish<O, R>(
  FutureOr<void> Function(OnFinishState<R> state, O options) callback,
) {
  return (options, next) async {
    late OnFinishState<R> state;

    try {
      final result = await next();
      state = (error: null, data: result, isSuccess: true);
      return result;
    } on Object catch (error) {
      state = (error: error, data: null, isSuccess: false);
      rethrow;
    } finally {
      await callback(state, options);
    }
  };
}

/// Creates an interceptor that invokes [callback] if a returned [AsyncIteratorObject]
/// throws while being consumed.
///
/// Errors during the initial `next` call are not reported here; pair with [onError].
Interceptor<O, R> onAsyncIteratorObjectError<O, R>(
  FutureOr<void> Function(Object error, O options) callback,
) {
  return (options, next) async {
    final output = await next();

    if (output is AsyncIteratorClass<Object?, Object?>) {
      return output.wrapOnError((error) => callback(error, options)) as R;
    }

    if (output is AsyncIteratorObject<Object?, Object?>) {
      return wrapAsyncIterator<Object?, Object?, Object?, Object?>(
            output,
            onError: (error) => callback(error, options),
          )
          as R;
    }

    return output;
  };
}
