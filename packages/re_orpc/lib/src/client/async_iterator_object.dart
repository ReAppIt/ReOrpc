import 'dart:async';

import 'package:re_orpc/src/shared/iterator.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';

/// Wraps [iterator] like [wrapAsyncIterator] while preserving attached metadata
/// on mapped results and mapped errors that can carry event metadata.
AsyncIteratorClass<TMappedYield, TMappedReturn>
wrapAsyncIteratorPreservingEventMeta<
  TYield,
  TReturn,
  TMappedYield,
  TMappedReturn
>(
  AsyncIteratorObject<TYield, TReturn> iterator, {
  FutureOr<T> Function<T>(Future<T> Function() run)? runWith,
  FutureOr<IteratorResult<TMappedYield, TMappedReturn>> Function(
    IteratorResult<TYield, TReturn> result,
  )?
  mapResult,
  FutureOr<Object> Function(Object error)? mapError,
  FutureOr<void> Function(Object error)? onError,
  FutureOr<void> Function()? onFinish,
}) {
  return wrapAsyncIterator<TYield, TReturn, TMappedYield, TMappedReturn>(
    iterator,
    runWith: runWith,
    onError: onError,
    onFinish: onFinish,
    mapResult: mapResult == null
        ? null
        : (result) async {
            final mapped = await mapResult(result);
            final Object? originalValue = switch (result) {
              IteratorYield(:final value) => value,
              IteratorDone(:final value) => value,
            };
            final Object? mappedValue = switch (mapped) {
              IteratorYield(:final value) => value,
              IteratorDone(:final value) => value,
            };

            if (!identical(mappedValue, originalValue)) {
              final meta = getEventMeta(originalValue);
              if (meta != null && isEventMetaTarget(mappedValue)) {
                withEventMeta(mappedValue!, meta);
              }
            }

            return mapped;
          },
    mapError: mapError == null
        ? null
        : (error) async {
            final mapped = await mapError(error);

            if (!identical(mapped, error)) {
              final meta = getEventMeta(error);
              if (meta != null && isEventMetaTarget(mapped)) {
                return withEventMeta(mapped, meta);
              }
            }

            return mapped;
          },
  );
}
