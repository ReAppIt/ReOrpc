import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:fake_async/fake_async.dart';
import 'package:re_orpc/src/shared/signal.dart';
import 'package:test/test.dart';

void main() {
  group('forwardCancel', () {
    test('forwards a past or future cancel with its reason', () async {
      final source = CancelToken();
      final before = CancelToken();
      forwardCancel(source, before);
      expect(before.isCancelled, isFalse);

      source.cancel('left screen');
      final after = CancelToken();
      forwardCancel(source, after);
      await Future<void>.delayed(Duration.zero);

      expect(before.cancelError?.error, 'left screen');
      expect(after.cancelError?.error, 'left screen');
    });

    test('keeps the reason of a target cancelled first', () async {
      final source = CancelToken();
      final target = CancelToken();
      forwardCancel(source, target);
      target.cancel('first');
      source.cancel('second');
      await Future<void>.delayed(Duration.zero);

      expect(target.cancelError?.error, 'first');
    });
  });

  group('sleep', () {
    test('completes after the duration', () {
      fakeAsync((async) {
        var isDone = false;
        unawaited(sleep(const Duration(seconds: 1)).then((_) => isDone = true));
        async.elapse(const Duration(milliseconds: 999));
        expect(isDone, isFalse);
        async.elapse(const Duration(milliseconds: 1));
        expect(isDone, isTrue);
      });
    });

    test('ends early on wake and clears its timer', () {
      fakeAsync((async) {
        var isDone = false;
        late void Function() wakeUp;
        unawaited(
          sleep(
            const Duration(seconds: 1),
            registerWake: (wake) => wakeUp = wake,
          ).then((_) => isDone = true),
        );
        wakeUp();
        async.flushMicrotasks();
        expect(isDone, isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('fails with the cancel error and clears its timer', () {
      fakeAsync((async) {
        final signal = CancelToken();
        final errors = <Object>[];
        sleep(
          const Duration(seconds: 1),
          signal: signal,
        ).then<void>((_) {}, onError: errors.add).ignore();
        signal.cancel('stop');
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);

        sleep(
          const Duration(seconds: 1),
          signal: signal,
        ).then<void>((_) {}, onError: errors.add).ignore();
        async.flushMicrotasks();
        expect(errors, [signal.cancelError, signal.cancelError]);
      });
    });
  });
}
