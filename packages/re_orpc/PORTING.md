# Porting notes

`re_orpc` is a port, so reviewing it means comparing each Dart file with its
upstream source. This file is the map.

## Upstream pins

| Project | Version | Source |
|---|---|---|
| oRPC (`@orpc/client`, `@orpc/shared`) | `2.0.0-beta.55` | [`packages`](https://github.com/middleapi/orpc/tree/v2.0.0-beta.55/packages) |
| Standard Server (`@standard-server/core`, `fetch`, `shared`) | `0.16.0` | [`packages`](https://github.com/middleapi/standard-server/tree/v0.16.0/packages) |

`re_orpc` speaks the oRPC 2 wire format of these versions and is not compatible
with oRPC 1.

## File map

Dart paths are under `lib/src/`. Upstream paths are relative to `packages/` in
`middleapi/orpc` (`orpc:`) or `middleapi/standard-server` (`ss:`).

| Dart | Upstream |
|---|---|
| `undefined.dart` | new: `Undefined` enum and `undefined` sentinel |
| `rpc_map.dart` | new: `RPCMap<K, V>` representing a JavaScript `Map` |
| `orpc_api.dart` | new: `@ORPCApi` annotation read by `re_orpc_generator` |
| `shared/http.dart` | `orpc:shared/src/http.ts` (`pathToHttpPath`, `mergeHttpPath`) and `ss:shared/src/uri.ts` (`safeEncodeURIComponent`, `safeDecodeURIComponent`) |
| `shared/interceptor.dart` | `orpc:shared/src/interceptor.ts` (without `onReadableStreamError`) |
| `shared/iterator.dart` | `ss:shared/src/iterator.ts` (`AsyncIteratorClass`) and `orpc:shared/src/iterator.ts` (`wrapAsyncIterator`) |
| `shared/plugin.dart` | `orpc:shared/src/plugin.ts` |
| `shared/signal.dart` | `orpc:shared/src/signal.ts` (`anyAbortSignal`, as `forwardCancel`) and `ss:shared/src/time.ts` (`sleep`) (internal, not exported) |
| `standard_server/types.dart` | `ss:core/src/types.ts` (client-side types, without `StandardLazyRequest`) |
| `standard_server/utils.dart` | `ss:core/src/utils.ts` |
| `standard_server/event_stream/types.dart` | `ss:core/src/event-stream/types.ts` |
| `standard_server/event_stream/error.dart` | `ss:core/src/event-stream/error.ts` |
| `standard_server/event_stream/meta.dart` | `ss:core/src/event-stream/meta.ts` and field validators from `encoder.ts` |
| `standard_server/event_stream/decoder.dart` | `ss:core/src/event-stream/decoder.ts` (without `EventStreamDecoderStream`) |
| `client/error.dart` | `orpc:client/src/error.ts` (without `ConnectionClosedError` and multi-graph `Symbol.hasInstance`) |
| `client/error_utils.dart` | `orpc:client/src/error-utils.ts` (without `cloneORPCError`) |
| `client/types.dart` | `orpc:client/src/types.ts` |
| `client/utils.dart` | `orpc:client/src/utils.ts` (`safe`, `SafeResult`) |
| `client/client.dart` | `orpc:client/src/client.ts` |
| `client/dynamic_link.dart` | `orpc:client/src/dynamic-link.ts` |
| `client/async_iterator_object.dart` | `orpc:client/src/async-iterator-object.ts` |
| `client/rpc_json_serializer.dart` | `orpc:client/src/rpc-json-serializer.ts` and `orpc:shared/src/bigint.ts` |
| `client/rpc_serializer.dart` | `orpc:client/src/rpc-serializer.ts` (without `Blob`, `ReadableStream`, `FormData`) |
| `client/orpc_stream.dart` | new: `ORPCStream<TYield, TReturn>` adapting `AsyncIteratorObject` to a Dart `Stream` |
| `client/procedure.dart` | new: `callProcedure` and `streamProcedure` called by generated code |
| `client/adapters/standard/codec.dart` | `orpc:client/src/adapters/standard/codec.ts` |
| `client/adapters/standard/link.dart` | `orpc:client/src/adapters/standard/link.ts` (without OpenTelemetry tracing) |
| `client/adapters/standard/plugin.dart` | `orpc:client/src/adapters/standard/plugin.ts` |
| `client/adapters/standard/rpc_link_codec.dart` | `orpc:client/src/adapters/standard/rpc-link-codec.ts` |
| `client/adapters/standard/transport.dart` | `orpc:client/src/adapters/standard/transport.ts` |
| `client/adapters/dio/rpc_link.dart` | `orpc:client/src/adapters/fetch/rpc-link.ts`, over Dio |
| `client/adapters/dio/transport.dart` | `orpc:client/src/adapters/fetch/transport.ts`, over Dio |
| `client/adapters/dio/body.dart` | `ss:fetch/src/body.ts`, over Dio (internal, not exported) |
| `client/adapters/dio/event_stream.dart` | `ss:fetch/src/event-stream.ts` (`toAsyncIteratorObject`) and `ss:shared/src/json.ts` (`parseEmptyableJSON`) (internal, not exported) |
| `client/adapters/dio/headers.dart` | `ss:fetch/src/headers.ts`, over Dio (internal, not exported) |
| `client/adapters/dio/response.dart` | `ss:fetch/src/response.ts` (`toStandardLazyResponse`) (internal, not exported) |
| `client/plugins/retry.dart` | `orpc:client/src/plugins/retry.ts` |
| `client/plugins/retry_after.dart` | `orpc:client/src/plugins/retry-after.ts` |
| `client/plugins/timeout.dart` | `orpc:client/src/plugins/timeout.ts` |
| `live/live_queries.dart` | new: namespace-based invalidation and refetching (`LiveQueries`) |

`lib/re_orpc.dart` exports the public API, re-exports `CancelToken` from `dio`,
hides raw `Interceptor` (which collides with Dio's `Interceptor`; callers use
`ORPCClientInterceptor`, `StandardLinkInterceptor`, or
`StandardLinkTransportInterceptor`), and keeps
`client/adapters/dio/{body,event_stream,headers,response}.dart` internal.

Unit tests mirror `lib/src/` under `test/`, porting the upstream `*.test.ts`
suites beside each source file. Conformance tests under `test/conformance/` run
against the real `@orpc/server` `2.0.0-beta.55` in `conformance/`.

## Intended differences from upstream

### Values and wire serialization

- **`undefined` and `null`.** Dart has no `undefined`, so `undefined`
  (`Undefined.instance`) marks an omitted input or an object property to drop
  during serialization (`omitUndefinedProperties: true` by default). Incoming
  `undefined` deserializes to `null`.
- **`Map` vs object.** Plain Dart `Map` encodes as a JavaScript object and
  requires `String` keys (non-`String` keys throw `ArgumentError`). `RPCMap`
  encodes and decodes as a JavaScript `Map` (`"map"` in `meta`).
- **Integers.** An `int` outside JavaScript's safe integer range ±(2^53 − 1)
  throws `ArgumentError` directing the caller to `BigInt`, because JavaScript
  would round it. Incoming `bigint` values enforce upstream's 4300-digit cap.
- **Dates.** `DateTime` serializes in UTC truncated to milliseconds (with
  6-digit signed years outside 0000–9999, matching `Date.prototype.toISOString`).
  Incoming dates deserialize as UTC `DateTime`; an invalid date (`null` payload)
  deserializes to `null` because Dart's `DateTime` cannot represent NaN.
- **No binary serialization.** `Blob`, `File`, `FormData`, `maps`, and `blobs`
  in `RPCJsonSerialization` and `RPCSerializer` are not ported in 0.1.
- **Validation errors.** `RPCJsonSerializer` and `RPCSerializer` throw
  `FormatException` (upstream throws `TypeError`). `RPCSerializer` validates
  each `meta` entry's shape (`[String, ...(String | int)]`) before passing it
  to `RPCJsonSerializer`.

### Client, context and interceptors

- **No `Proxy` client.** `ORPCClient` exposes `.child(key)` and
  `.call([input, options])` instead of `createORPCClient`'s recursive `Proxy`,
  and omits per-procedure `scoped` interceptors. Typed access comes from
  `re_orpc_generator` (`Api`), which calls `callProcedure` and `streamProcedure`
  and turns decoder mismatches into `FormatException` prefixed with the dotted
  procedure path.
- **`ClientContext`** is a typed value list (`ClientContext([values])`,
  `context.get<T>()`, `context.withValue(...)`) rather than a free-form object.
- **Cancellation.** `CancelToken` from `dio` replaces `AbortSignal` in
  `ClientOptions`, `StandardRequest`, and plugins.
- **Interceptors.** `Interceptor<O, R>` takes `(options, next)` as two
  parameters instead of putting `next` on `options`. Option types provide
  `copyWith` and `clientOptions`.
- **`safe`.** `safe<T>(Future<T>)` returns a named record
  `({Object? error, T? data, ORPCError? definedError, bool isSuccess})` rather
  than JavaScript's hybrid tuple-and-object.
- **Errors.** `ORPCError`, `ResponseError`, `MalformedResponseError`,
  `EventStreamEncoderError`, `EventStreamDecoderError`, `EventStreamErrorEvent`,
  and `TimeoutError` implement `Exception`.

### Event streams and metadata

- **`ORPCStream`.** Streaming procedures return `ORPCStream<TYield, TReturn>`
  (a single-subscription `Stream` with `Future<TReturn> get returnValue`)
  instead of exposing the raw `AsyncIteratorObject`. It opens lazily on listen,
  cancels the HTTP connection on cancel, fails `returnValue` on cancel or error
  without unhandled async errors, and propagates listener pause state to the
  transport.
- **Pull iterator.** `AsyncIteratorObject` has `next()` and `cancel()` (replacing
  JavaScript's `return()` and `Symbol.asyncDispose`; `throw()` is omitted).
  `IteratorResult` is a sealed hierarchy (`IteratorYield`, `IteratorDone`).
- **`EventMeta`.** Metadata is stored in an `Expando<EventMeta>` rather than a
  `Proxy` with symbols, so values keep their original identity and type.
  `withEventMeta` throws `ArgumentError` on primitives (`String`, `num`, `bool`)
  and `Record`s; callers check `isEventMetaTarget` first.
- **Idle timeout and BOM.** `toAsyncIteratorObject` strips a leading UTF-8 BOM
  and enforces `eventStreamIdleTimeout` (default 45 s, paused while the stream
  listener is paused), failing with
  `EventStreamDecoderError('Event Stream idle timeout')`.

### HTTP transport and Dio

- **Dio 5 replaces Fetch.** `RPCLink` and `DioLinkTransport` take a required
  `origin` (and optional `Dio`), request `ResponseType.stream` with
  `validateStatus: (_) => true`, and expose `close({bool force = false})` to
  close a `Dio` instance the link created.
- **Timeouts.** Regular calls keep the `Dio` instance's own timeouts. An
  `ORPCStream` disables Dio's `receiveTimeout` (passing `Duration.zero`) and
  applies `eventStreamIdleTimeout` from request start through each awaited
  event pull.
- **Redirects and malformed responses.** `RPCLinkCodec` treats any unfollowed
  3xx status (300–399) as a `MalformedResponseError`, catches `FormatException`
  from `resolveBody()`, and cancels unconsumed stream bodies before throwing.
  `fallbackMethod` rejects `'GET'` with `ArgumentError`.
- **`StandardHeaders`** always maps lower-cased names to `List<String>` rather
  than `string | string[] | undefined`. `toDioHeaders` flattens `content-type`
  to a single `String` for Dio's `Options.compose` and drops HTTP/2
  pseudo-headers and empty lists.
- **Request and response bodies.** `toDioBody` encodes only empty (`undefined`)
  or JSON bodies. `toStandardBody` reads `text/*` non-JSON responses as UTF-8
  strings (for `MalformedResponseError` message inference) and other non-JSON
  responses as `Uint8List`, throwing `StateError` if a body stream is read
  twice. A body sent without any body hint is returned as `Uint8List` (upstream
  ignores it), so a proxy page fails as a `MalformedResponseError` instead of
  reading as an empty result. JSON with invalid UTF-8 is malformed too, where
  `fetch` substitutes U+FFFD.
- **Lost connections.** `toStandardLazyResponse` reports any stream error while
  reading a body as a `DioException`, so callers never see `dart:io` errors.

### Plugins

- **Types and time.** Durations use `Duration` (not millisecond numbers), time
  uses `package:clock` and `Timer` (testable with `fake_async`), and
  `RetryAfterLinkPlugin` parses HTTP-date headers with `package:http_parser`.
- **Static vs dynamic parameters.** Options that accept either a value or a
  function upstream are split into a static parameter and a `resolve…` callback
  (`retry`/`resolveRetry`, `retryDelay`/`resolveRetryDelay`,
  `shouldRetry`/`resolveShouldRetry`, `maxAttempts`/`resolveMaxAttempts`,
  `timeout`/`resolveTimeout`), checked mutually exclusive by assertions.
- **`RetryLinkPlugin`** reads `RetryContext` from `options.context.get<RetryContext>()`
  with defaults passed as `RetryLinkPlugin(defaults: ...)`. Cancelling an
  active stream iterator aborts any pending retry sleep and cancels any
  in-flight reconnect request. Reconnecting to a non-iterator throws
  `FormatException` instead of `TypeError`.
- **`TimeoutLinkPlugin`** combines an internal `CancelToken` with the caller's
  `signal` and rethrows `TimeoutError` even when Dio surfaces a cancel
  `DioException`.

### Not ported in 0.1

- Files and binary bodies (`Blob`, `File`, `FormData`, `URLSearchParams`,
  `ReadableStream`), client-to-server event streams, `toEventStream` and
  `EventStreamDecoderStream`.
- WebSocket and MessagePort links, OpenAPI link, server code, OpenTelemetry
  tracing (`runWithSpan`, `traceAsyncIterator`, `traceReadableStream`).
- Batch, dedupe, request/response compression, and cookie jar plugins.
- `replicateAsyncIterator`, `consumeAsyncIterator`, `onReadableStreamError`,
  `ConnectionClosedError`, `cloneORPCError`.
- Dart web.

## Updating to a new upstream release

1. Diff the upstream files in the map between the pinned tags and the target
   release, checking the wire serializer, `RPCLinkCodec`, and event-stream
   decoder first.
2. Apply matching changes to the Dart files and their unit tests.
3. Bump `@orpc/*` (`@orpc/client`, `@orpc/server`, `@orpc/zod`, and
   `@orpc/experimental-openapi-inference`) in `conformance/package.json`, run
   `pnpm install`, regenerate `conformance/spec.json` with
   `node spec.ts > spec.json` in `conformance/`, copy it to
   `packages/re_orpc/example/orpc/spec.json`, rebuild
   `packages/re_orpc/example/`, and run the conformance suite.
4. Update the pins above, the README version notes, and the changelogs.
