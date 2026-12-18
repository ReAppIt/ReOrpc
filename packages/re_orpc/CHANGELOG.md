## 0.1.0

- Initial release: pure-Dart port of the official oRPC `2.0.0-beta.55` client
  and `@standard-server/*` `0.16.0` over Dio 5.
  - `RPCLink`, `ORPCClient`, `DynamicLink`, `StandardLink`, `RPCLinkCodec`,
    and `DioLinkTransport`.
  - Wire serialization (`RPCSerializer`, `RPCJsonSerializer`) for `DateTime`,
    `BigInt`, `Uri`, `Set`, `RPCMap`, `NaN`, `±Infinity`, and `undefined`.
  - `ORPCError`, `ResponseError`, `MalformedResponseError`, `isDefinedError`,
    `toORPCError`, and `safe`.
  - GET requests with `maxUrlLength` fallback to `POST`, per-call `headers`
    resolution, `CancelToken` cancellation, and `eventStreamIdleTimeout`.
  - Server-sent event streams (`ORPCStream`, `EventStreamDecoder`, `EventMeta`,
    `getEventMeta`, `withEventMeta`, `returnValue`, and `lastEventId`).
  - Client, link, and transport interceptors with `onStart`, `onSuccess`,
    `onError`, `onFinish`, and `onAsyncIteratorObjectError`.
  - `RetryLinkPlugin` (with `RetryContext` and stream resume),
    `RetryAfterLinkPlugin`, and `TimeoutLinkPlugin` (`TimeoutError`).
  - `LiveQueries` for namespace-based invalidation and refetching over an
    invalidation stream.
  - `@ORPCApi`, `callProcedure`, and `streamProcedure` for `re_orpc_generator`.
