# ReOrpc Conformance Server

Real `@orpc/server` (`2.0.0-beta.55`) test server for Dart client conformance tests and the typed example.

## Running

```sh
node server.ts
```

The server binds `127.0.0.1` on an OS-assigned free port, prints one JSON line to stdout:

```json
{"port": 54321}
```

and serves until killed (`SIGINT` / `SIGTERM`).

- oRPC `RPCHandler` prefix: `/rpc`
- Non-oRPC plain HTTP routes: `/plain/*`
- Generated spec: `spec.json` (refresh with `node spec.ts > spec.json`)

## Files

- `router.ts` — oRPC router covering every value, schema, inferred type, HTTP, error, retry, stream, and live-query case.
- `server.ts` — Node HTTP server mounting `RPCHandler` at `/rpc` and plain routes at `/plain/*`.
- `state.ts` — In-memory state for retry counters, live-query subscribers, counters, and open stream tracking.
- `spec.ts` — Generates the router's OpenAPI 3.2 JSON with `@orpc/experimental-openapi-inference` and `@orpc/zod`, printing to stdout.
- `spec.json` — Committed OpenAPI document written by `node spec.ts > spec.json`.
- `test/conformance.test.ts` — Node tests checking spec freshness, server startup, every procedure through `@orpc/client`, and the plain HTTP routes.

## oRPC Procedures (`/rpc/<namespace>/<procedure>`)

Every procedure accepts `POST` (and `PUT`/`PATCH`/`DELETE`). Only `http.getAllowed` and `http.inspect` also allow `GET`.

### `values`

| Procedure | Input | Output | Spec | Purpose |
| --- | --- | --- | --- | --- |
| `values.echo` | `any` (no `requestBody`) | `any` (empty `content`) | schema | Pins the untyped named input (`Object? input = undefined`) and `Future<Object?>` output; echoes any value as-is, alone or nested: `undefined`, `null`, `bool`, `int`, `double`, `NaN`, `±Infinity`, `BigInt`, `Date`, invalid `Date`, `URL`, `Set`, `Map`, objects, arrays. |
| `values.natives` | `{ count: bigint, when: Date, tags: Set<string>, lookup: Map<string, Date> }` | `{ count, when, tags, lookup, url, nan, inf, negInf, nested: { dates: Set<Date>, byId: Map<bigint, URL> } }` | inferred | Typed native values including inferred `URL` (`x-native-type: "url"`), `NaN`, `±Infinity`, and nested `Set`/`Map`. |
| `values.nothing` | none | none (empty `content`) | inferred | No input and no output (empty body; `Future<Object?>` in Dart). |
| `values.ping` | none | `void` (empty `content`) | schema | No input and `z.void()` output (empty `content`; `Future<Object?>` in Dart). |

### `schemas`

| Procedure | Input | Output | Spec | Purpose |
| --- | --- | --- | --- | --- |
| `schemas.voidOut` | none | `void` (empty `content`) | schema | Tests `z.void()` output (empty `content`; `Future<Object?>` in Dart). |
| `schemas.undefinedOut` | none | `undefined` (empty `content`) | schema | Tests `z.undefined()` output (empty `content`; `Future<Object?>` in Dart). |
| `schemas.anyOut` | `any` (no `requestBody`) | `any` (empty `content`) | schema | Pins the untyped named input (`Object? input = undefined`) and `Future<Object?>` output for `z.any()`. |
| `schemas.optionalOut` | `{ present: bool }` | `Profile` (from `Profile.optional()`) | schema | Returns `Profile` when `present` is true, else `undefined`; pins that a missing result of an `.optional()` output fails in the Dart decoder with `FormatException`. |
| `schemas.nullableOut` | `{ present: bool }` | `Profile \| null` | schema | Returns `Profile` when `present` is true, else `null` (`Future<Profile?>` in Dart). |
| `schemas.nullOut` | none | `null` | schema | Returns `null` (`Future<void>` in Dart). |
| `schemas.profile` | `{ id: string, since?: Date }` | `Profile` | schema (`$ref` component) | Named component with `string`, `enum`, `Date`, `BigInt`, `Set`, `nullish`, `number`, `int`, `bool`, `record`, `Map`. |
| `schemas.optionalInput` | `{ label: string }?` | `string` | schema | Optional input; defaults to `'default'`. |
| `schemas.union` | `{ kind: 'text', body: string } \| { kind: 'metric', value: number }` | same | schema (`oneOf`) | Zod discriminated union. |
| `schemas.tree` | `TreeNode` (`{ id: string, children: TreeNode[] }`) | `TreeNode` | schema (recursive `$ref`) | Recursive component (`TreeNode` input / `TreeNodeOutput` output). |
| `schemas.tupleAndRecord` | none | `{ pair: [string, int], scores: Record<string, number>, values: number[] }` | schema | Tuple, `additionalProperties` map of `number`, and list of `number` (doubles). |

### `inferred`

All procedures here omit `.output()` so `@orpc/experimental-openapi-inference` infers their output types from TypeScript.

| Procedure | Input | Output | Purpose |
| --- | --- | --- | --- |
| `inferred.record` | `{ id?: string }?` | `TaskRecord` (interface component) | Interface with JSDoc `@type integer` (`position`), `number`, `bool`, `Date \| null`, optional `note`, optional+nullable `maybe`, `string[]`, `Record<string, number>`, string union `status`, tuple `pair`, `URL`, nested `owner`. |
| `inferred.list` | none | `TaskRecord[]` | Array of inferred component. |
| `inferred.money` | `{ cents: int, currency: string }` | `Money` (class component) | Declared class return value (`cents`, `currency`). |
| `inferred.shape` | `{ kind: 'circle' \| 'square' }` | `Shape` (`anyOf` tagged by `kind`) | Inferred discriminated union. |
| `inferred.maybeRecord` | `{ found: bool }` | `TaskRecord \| null` | Inferred `TaskRecord \| undefined` (serialized as nullable). |
| `inferred.unionOther` | `{ asNumber: bool }` | `string \| number` | Non-tagged union. |
| `inferred.unknownOut` | none | `unknown` (empty `content`) | Returns `{ opaque: true }` with empty OpenAPI content (`Future<Object?>` in Dart). |
| `inferred.asyncNothing` | none | `Promise<void>` (empty `content`) | Async handler returning nothing (`Future<Object?>` in Dart). |

### `http`

| Procedure | Input | Output | GET allowed | Purpose |
| --- | --- | --- | --- | --- |
| `http.getAllowed` | `{ message: string, at?: Date }?` | `{ method: string, message: string, at: Date \| null }` (inferred) | Yes | Tests `GET ?data=...` (including native `Date`) and automatic fallback to `POST` past `maxUrlLength`. |
| `http.postOnly` | `{ ok: bool }` | `{ ok: bool }` (schema) | No | Rejects `GET` (404 unmatched); accepts `POST`. |
| `http.inspect` | `{ tag?: string }?` | `{ method: string, headers: Record<string, string>, tag: string \| null }` (inferred) | Yes | Echoes the HTTP method and lowercased request headers (`RPCLink.headers`, `last-event-id`, etc.). |

### `errors`

| Procedure | Input | Output / Errors | Purpose |
| --- | --- | --- | --- |
| `errors.defined` | `{ code: 'NOT_FOUND' \| 'FORBIDDEN' \| 'CONFLICT' \| 'OK', id?: string }` | `{ ok: bool }` (schema); defined errors: `NOT_FOUND` (`{ id, when: Date, score: bigint }`), `FORBIDDEN` (no data), `CONFLICT` (`{ at: Date, keys: Set<string> }`) | Defined errors with native types in `data` and HTTP status mapping (404, 403, 409). |
| `errors.undefinedError` | `{ code?: string, message?: string, includeNatives?: bool, throwError?: bool }` | `{ ok: bool }` (inferred) | Throws an undefined `ORPCError(code)` (defaults to `INTERNAL_SERVER_ERROR` / 500) with `{ at: Date, count: bigint, url: URL }` in `data`. Pass `throwError: false` to return `{ ok: true }`. |

### `retry`

All retry procedures key their attempt counter on caller-supplied `key` so concurrent tests stay isolated; the counter resets once the call succeeds.

| Procedure | Input | Output | Purpose |
| --- | --- | --- | --- |
| `retry.failThenSucceed` | `{ key: string, failCount: int, code?: string }` | `{ key: string, attempts: number }` (inferred) | Fails `failCount` times with `ORPCError(code)` (default `INTERNAL_SERVER_ERROR` / 500; pass `BAD_REQUEST` / `TIMEOUT` / `TOO_MANY_REQUESTS` to test status filtering), then succeeds. |
| `retry.retryAfter` | `{ key: string, failCount?: int, status?: 'TOO_MANY_REQUESTS' \| 'SERVICE_UNAVAILABLE' \| 'INTERNAL_SERVER_ERROR', retryAfter?: string }` | `{ key: string, attempts: number }` (inferred) | Fails `failCount` times (default 1) with status 429, 503, or 500 and sets `retry-after: retryAfter` when provided, then succeeds. |
| `retry.slow` | `{ delayMs: int }` | `{ waitedMs: number }` (inferred) | Sleeps `delayMs` (abortable via request disconnect) before returning. For `TimeoutLinkPlugin` and `CancelToken`. |

### `streams`

All stream procedures are tracked by `/plain/open-streams`.

| Procedure | Input | Events / Return | Spec | Purpose |
| --- | --- | --- | --- | --- |
| `streams.ticks` | `{ count?: int, delayMs?: int, retryMs?: int }?` | yields `{ n: int, at: Date }` with `id: String(n)` and optional `retry: retryMs`; returns `{ total: int }` | schema (`asyncIteratorObject`) | Event metadata (`id`, `retry`), native `Date`, `event: close` return value, and resuming from `last-event-id` (`start = Number(lastEventId ?? 0) + 1`). |
| `streams.withError` | `{ yieldBeforeError?: int, code?: string }?` | yields `{ n: int }` with `id`, then throws `ORPCError(code, { data: { at: Date } })` | schema (`asyncIteratorObject`) | `event: error` carrying an `ORPCError` with native `Date`. |
| `streams.resumable` | `{ key: string, total?: int, failAfter?: int, retryMs?: int }` | yields `StreamTick` (`{ seq: int, at: Date }`) with `id` and `retry`; returns `{ resumedFrom: string \| null, delivered: number }` | inferred | First connection for `key` yields `failAfter` events then throws `SERVICE_UNAVAILABLE`; reconnect with `last-event-id` yields the remaining events through `total` without gaps. |
| `streams.endless` | `{ intervalMs?: int }?` | yields `{ seq: number }` forever until cancelled; returns `void` | inferred | Cancellation and `/plain/open-streams` leak check. |

### `live`

| Procedure | Input | Output / Stream | Spec | Purpose |
| --- | --- | --- | --- | --- |
| `live.changes` | none | yields `{ namespaces: string[] }` immediately with `['*']`, then every broadcast until cancelled | inferred | Live queries invalidation stream (tracked by `/plain/open-streams`). |
| `live.notify` | `{ namespaces: string[] }` | `{ listeners: int }` | schema | Broadcasts `namespaces` to all open `live.changes` streams. |
| `live.getCounter` | `{ name: string }` | `{ name: string, value: number }` | inferred | Reads a named server counter for `LiveQueries.watch` fetches. |
| `live.bumpCounter` | `{ name: string, delta?: int, notify?: bool }` | `{ name: string, value: number }` | inferred | Increments counter and (by default) broadcasts `[name]` on `live.changes`. |

## Plain HTTP Routes (Non-oRPC)

All `/plain/*` routes accept any HTTP method so they can be called directly or through `RPCLink(url: '/plain')`.

| Route | Status | Content-Type | Behavior |
| --- | --- | --- | --- |
| `/plain/html` | `200` | `text/html; charset=utf-8` | Captive-portal HTML page. Triggers `MalformedResponseError`. |
| `/plain/untyped` | `200` | none | The same kind of page, chunked and without `content-type` or `content-length`. Triggers `MalformedResponseError`. |
| `/plain/redirect` | `302` | `text/plain; charset=utf-8` | Redirect with `location: /plain/html`. Tests unfollowed 3xx handling. |
| `/plain/bad-gateway` | `502` | `text/html; charset=utf-8` | HTML 502 error page. Triggers `MalformedResponseError`. |
| `/plain/cut-stream` | `200` | `text/event-stream; charset=utf-8` | Sends one valid event (`id: 1`, `{"json":{"n":1}}`), then writes an incomplete event (`data: {"json":{"n":2}`) and closes. Pass `?mode=eof` for a clean EOF after event 1 without `event: close`, or `?mode=drop` to drop the connection mid-event. |
| `/plain/silent-stream` | `200` | `text/event-stream; charset=utf-8` | Flushes SSE headers and sends zero bytes until the client disconnects. Counted in `/plain/open-streams`. Tests `eventStreamIdleTimeout` and cancel cleanup. |
| `/plain/open-streams` | `200` | `application/json; charset=utf-8` | Returns `{"count": N}`, the number of currently open oRPC and plain event streams. |
