import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;

/// Cancels [target] with the reason of [source] once [source] is cancelled.
void forwardCancel(CancelToken source, CancelToken target) {
  void forward(Object? reason) {
    if (!target.isCancelled) {
      target.cancel(reason);
    }
  }

  if (source.isCancelled) {
    forward(source.cancelError?.error);
  } else {
    unawaited(source.whenCancel.then((error) => forward(error.error)));
  }
}

/// Waits for [duration]; fails with the cancel error of [signal] if that is
/// cancelled first.
///
/// [registerWake] receives a callback that ends the wait early.
Future<void> sleep(
  Duration duration, {
  CancelToken? signal,
  void Function(void Function() wake)? registerWake,
}) {
  if (signal != null && signal.isCancelled) {
    return Future<void>.error(signal.cancelError!);
  }

  final completer = Completer<void>();
  void wake() {
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  final timer = Timer(duration.isNegative ? Duration.zero : duration, wake);
  if (signal != null) {
    unawaited(
      signal.whenCancel.then((error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
        }
      }),
    );
  }
  registerWake?.call(wake);

  return completer.future.whenComplete(timer.cancel);
}
