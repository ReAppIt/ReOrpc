# re_orpc

> [!NOTE]
> **AI-written, human-reviewed.** Every line of this package was written by AI
> as a port of the official
> [`oRPC`](https://github.com/middleapi/orpc/tree/v2.0.0-beta.55) 2 client
> (`2.0.0-beta.55`) and
> [`@standard-server/*`](https://github.com/middleapi/standard-server/tree/v0.16.0)
> (`0.16.0`), and reviewed by a human. It is not affiliated with oRPC.

A pure-Dart client for [oRPC](https://orpc.dev) 2 over
[`dio`](https://pub.dev/packages/dio) 5: typed procedure calls and errors,
native wire types, server event streams, interceptors, retry and timeout
plugins, and live queries. It works in Flutter and plain Dart with no native
bridge.

| JavaScript (`@orpc/client`) | Dart (`re_orpc`) |
|---|---|
| `fetch` | `dio` 5 (`RPCLink`, `DioLinkTransport`) |
| `AbortSignal` | `CancelToken` (re-exported from `dio`) |
| `AsyncIteratorObject` | `ORPCStream<TYield, TReturn>` |
| `Date`, `bigint`, `URL`, `Set`, `Map` | `DateTime`, `BigInt`, `Uri`, `Set`, `RPCMap` |
| `createORPCClient` proxy | [`re_orpc_generator`](https://pub.dev/packages/re_orpc_generator) (`Api`) |

`re_orpc` speaks the wire protocol of oRPC `2.0.0-beta.55`
(`@standard-server/*` `0.16.0`). It is not compatible with oRPC 1.

## Installation

```bash
dart pub add re_orpc dev:re_orpc_generator dev:build_runner
```

In a Flutter app, run `flutter pub add` with the same package names.

## Backend setup

`re_orpc_generator` reads the OpenAPI document written by oRPC's
`OpenAPIGenerator` (see the
[oRPC OpenAPI specification docs](https://orpc.dev/docs/openapi/specification);
leave the OpenAPI version at oRPC's default, 3.2). oRPC ships no CLI command to
write the file, so run a small script in your backend (Node 24 executes `.ts`
files directly with `node spec.ts`):

```ts
import { writeFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'

import { OpenAPIGenerator } from '@orpc/experimental-openapi-inference'
import { ZodToJsonSchemaConverter } from '@orpc/zod'

import { router } from './router.ts'

const generator = new OpenAPIGenerator({ converters: [new ZodToJsonSchemaConverter()] })
const spec = await generator.generate(router, {
  source: { file: fileURLToPath(new URL('./router.ts', import.meta.url)), export: 'router' },
})

await writeFile('orpc/spec.json', `${JSON.stringify(spec, null, 2)}\n`)
```

- `@orpc/experimental-openapi-inference` reads the types TypeScript infers from
  the router's source file (`source.file`, `source.export`), so a procedure
  needs no `.output()` to produce a typed Dart result. It brings its own
  `typescript`; oRPC calls it experimental.
- The plain generator works too: import `OpenAPIGenerator` from `@orpc/openapi`
  with the same constructor and call `await generator.generate(router)` without
  `source`. A procedure without `.output()` then has an untyped `Future<Object?>`
  result in Dart.
- `@orpc/zod` converts Zod schemas. Keep all `@orpc/*` packages on one version.
- Commit the generated file in your Dart or Flutter app at `orpc/spec.json`,
  list it under `sources` in `build.yaml`, annotate a library with
  `@ORPCApi('orpc/spec.json')`, and run `dart run build_runner build` to
  generate `api.g.dart`.

### Router rules

Because `re_orpc_generator` reads oRPC's plain OpenAPI document, keep these
rules in mind when defining procedures:

- **Default route:** a procedure is generated when it stays on its default
  route: `POST`, no path, query, or header parameters, `200` as its only success
  status, and no response headers. A procedure given a custom route for the
  OpenAPI handler (`openapi()` metadata with a method, a path, an
  `operationId`, another success status, or a `detailed` input or output
  structure with parameters or headers) is skipped with a build warning naming
  it; the rest of the client is still generated. A router prefix is fine.
- **No input or untyped input:** a procedure without input and one whose input
  takes any value (`z.any()`, `z.unknown()`) both emit no request body. Both
  generate a named, untyped `input` defaulting to `undefined`:
  `api.values.ping()` or `api.values.echo(input: value)`.
- **Untyped or empty output:** a result with no schema in the document (a
  handler returning nothing, `any`, or `unknown`, or the output schemas
  `z.void()`, `z.undefined()`, `z.any()`, `z.unknown()`) generates
  `Future<Object?>`. An output schema of only `null` generates `Future<void>`.
- **Optional output:** `.output(X.optional())` is written as plain `X` in the
  document, so when such a procedure returns nothing the Dart call throws a
  `FormatException` naming the procedure. Use `.output(X.nullable())`, or omit
  `.output()` and return `X | undefined` with
  `@orpc/experimental-openapi-inference`; both generate `Future<X?>`.
- **Undetectable routes:** two cases cannot be detected from the document and
  silently produce wrong types: a `detailed` input or output structure that
  only has a `body`, and a custom `operationId` that equals a custom path.

See the [`re_orpc_generator` README](https://pub.dev/packages/re_orpc_generator)
for `build.yaml`, `@ORPCApi` options, and the full schema mapping, and
[example](example) for a complete generated client tested against a real oRPC 2
server.

## Usage

The samples below use the generated `Api` from [example](example).

### Typed calls

```dart
import 'package:re_orpc/re_orpc.dart';
import 'package:re_orpc_example/api.dart';

final link = RPCLink(origin: 'https://api.example.com', url: '/rpc');
final api = Api(link);

final profile = await api.schemas.profile(
  SchemasProfileInput(id: 'user-42'),
);
print('${profile.name} (${profile.role})');

// Close the internal Dio client when the link is no longer needed.
link.close();
```

If a response does not match the generated schema, the call throws a
`FormatException` prefixed with the dotted procedure path (for example
`schemas.profile: ...`), never a `TypeError`.

Without code generation, call procedures directly with `ORPCClient`:

```dart
final client = ORPCClient(link);
final raw = await client.child('schemas').child('profile').call({
  'id': 'user-42',
});
```

### Typed errors

Every procedure with defined errors gets a `<Procedure>Error` extension type
over `ORPCError`:

```dart
try {
  await api.errors.defined(
    ErrorsDefinedInput(code: ErrorsDefinedInputCode.notFound, id: 'item-1'),
  );
} on ORPCError catch (error) {
  final defined = ErrorsDefinedError(error);
  if (defined.isNotFound) {
    final data = defined.notFoundData!;
    print('missing ${data.id} at ${data.when} (score ${data.score})');
  }
}
```

`isNotFound` and `notFoundData` check `error.defined` first, so an undefined
`ORPCError` that happens to share the code `'NOT_FOUND'` returns `false` and
`null`.

`safe` catches any failure and returns a record that separates defined errors
from everything else:

```dart
final result = await safe(
  api.errors.defined(
    ErrorsDefinedInput(code: ErrorsDefinedInputCode.notFound, id: 'item-1'),
  ),
);

if (result.isSuccess) {
  print(result.data!.ok);
} else if (result.definedError case final error?) {
  final defined = ErrorsDefinedError(error);
  print(defined.notFoundData?.id);
} else {
  print('unexpected failure: ${result.error}');
}
```

Unfollowed 3xx responses, HTML pages from proxies or captive portals, and
invalid wire envelopes throw `MalformedResponseError` (a subclass of
`ResponseError`), never a decoded result. A failed connection, including one
lost while the response is read, throws a `DioException`.

### Native types

`RPCJsonSerializer` preserves oRPC's native wire types across JSON:

```dart
final natives = await api.values.natives(
  ValuesNativesInput(
    count: BigInt.parse('9007199254740993'),
    when: DateTime.utc(2026, 1, 2, 3, 4, 5),
    tags: {'dart', 'orpc'},
    lookup: {'launch': DateTime.utc(2026, 6, 1)},
  ),
);
print('${natives.count} ${natives.url} ${natives.nan.isNaN}');
```

- `DateTime` is sent in UTC truncated to milliseconds and returns as UTC
  `DateTime`. An invalid JavaScript `Date` arrives as `null`.
- `BigInt` maps to JavaScript `bigint`. Sending a Dart `int` outside
  ±(2^53 − 1) throws `ArgumentError`; use `BigInt` instead.
- `Set` preserves iteration order; `Uri` maps to JavaScript `URL`; `double.nan`
  and `double.infinity` / `double.negativeInfinity` round-trip.
- Plain Dart `Map<String, Object?>` is a JavaScript object (non-`String` keys
  throw `ArgumentError`). `RPCMap<K, V>` is a JavaScript `Map`. Generated
  inputs wrap `x-native-type: "map"` fields in `RPCMap` automatically; pass
  `RPCMap` directly in untyped calls.
- `undefined` (from `package:re_orpc/re_orpc.dart`) represents JavaScript
  `undefined` on output: omitted procedure input, or an object property to omit
  when serializing. Incoming `undefined` arrives as `null`.

```dart
final echoedMap = await api.values.echo(
  input: RPCMap<Object?, Object?>({
    BigInt.two: Uri.parse('https://example.com'),
  }),
);
final echoedObj = await api.values.echo(
  input: <String, Object?>{'kept': null, 'omitted': undefined},
);
```

On generated objects, fields that are both optional and nullable have type
`({T? value})?`: `null` means the key was absent, while `(value: null)` means
the server sent an explicit `null`.

### Event streams

Streaming procedures return an `ORPCStream<TYield, TReturn>`. The HTTP request
opens when you listen, not when you call the method:

```dart
final ticks = api.streams.ticks(
  input: StreamsTicksInput(count: 3),
);

String? lastId;
await for (final event in ticks) {
  lastId = getEventMeta(event)?.id;
  print('#$lastId: n=${event.n} at ${event.at}');
}
final summary = await ticks.returnValue;
print('total: ${summary.total}');
```

- `ORPCStream` is single-subscription. Breaking out of `await for` or calling
  `sub.cancel()` closes the underlying HTTP connection.
- `returnValue` completes with the `event: close` payload. If the stream is
  cancelled or errors, `returnValue` fails (with `StateError` on cancel, or
  the stream's error); unhandled errors on `returnValue` are suppressed if you
  never await it.
- `getEventMeta` reads `id`, `retry`, and `comments` attached via `Expando`.
  Dart primitives (`String`, `num`, `bool`) and records cannot carry metadata,
  so `getEventMeta` returns `null` for them.
- Pass `ClientOptions(lastEventId: lastId)` to send `last-event-id` and resume:

```dart
final resumed = api.streams.ticks(
  input: StreamsTicksInput(count: 2),
  options: ClientOptions(lastEventId: lastId),
);
```

A stream that ends without `event: close` or `event: error` fails with
`EventStreamDecoderError`, and one whose connection is lost fails with a
`DioException`. `RetryLinkPlugin` can reopen both.

### Headers and authentication

Pass a `headers` callback to `RPCLink`. It runs before every call (and every
retry) and may return synchronously or asynchronously:

```dart
final authLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  headers: (options, path, input) async => {
    'authorization': 'Bearer ${await loadToken()}',
  },
);
```

### GET requests

Supply a `method` callback on `RPCLink` to send chosen procedures over `GET`:

```dart
final getLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  method: (_, path, _) => path.first == 'http' ? 'GET' : 'POST',
);
```

The server procedure must explicitly allow `GET` (otherwise oRPC responds with
404). When the `?data=<json>` URL exceeds `maxUrlLength` (default `2083`), the
link falls back to `fallbackMethod` (default `'POST'`; `'GET'` is rejected as
`fallbackMethod`).

### Cancellation

Pass a `CancelToken` in `ClientOptions.signal` (`CancelToken` is re-exported by
`package:re_orpc/re_orpc.dart`):

```dart
final token = CancelToken();
final call = api.retry.slow(
  RetrySlowInput(delayMs: 5000),
  options: ClientOptions(signal: token),
);

token.cancel('user left screen');
```

Cancelling aborts an in-flight call (throwing a `DioException` with
`DioExceptionType.cancel`), aborts a retry wait, or closes an open `ORPCStream`
connection.

### Timeouts

Pass your own `Dio` to configure connection, send, and receive timeouts for
normal calls:

```dart
import 'package:dio/dio.dart';

final dio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
  ),
);
final link = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  dio: dio,
  eventStreamIdleTimeout: const Duration(seconds: 45),
);
```

Normal calls keep the timeouts of the `Dio` passed to `RPCLink`; an
`ORPCStream` turns Dio's `receiveTimeout` off and enforces
`eventStreamIdleTimeout` (default 45 s) instead, because Dio's receive timer
keeps running while a stream listener is paused whereas
`eventStreamIdleTimeout` pauses with the listener and resets on every byte
received (including keep-alive comments). Pass `eventStreamIdleTimeout: null`
for a server that does not send keep-alive comments. When you supply `dio`,
`link.close()` leaves it open so you control its lifecycle.

### Interceptors

Interceptors attach at three levels, each with its own typed alias (raw
`Interceptor` is hidden from the barrel because `dio` exports a class of the
same name):

- `ORPCClientInterceptor` on `Api(link, interceptors: [...])` or `ORPCClient`
- `StandardLinkInterceptor` on `RPCLink(interceptors: [...])` (wraps encode,
  transport, and decode)
- `StandardLinkTransportInterceptor` on `RPCLink(transportInterceptors: [...])`
  (runs after encoding, around `transport.send`, before decoding)

Each interceptor takes `(options, next)`. Call `next()` to forward unchanged,
or `next(options.copyWith(...))` to replace options. Helper factories `onStart`,
`onSuccess`, `onError`, `onFinish`, and `onAsyncIteratorObjectError` build
single-purpose interceptors:

```dart
final loggedLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  interceptors: [
    onStart((options) => print('-> ${options.path.join('.')}')),
    onError((error, options) => print('!! ${options.path.join('.')}: $error')),
    (options, next) async {
      final started = DateTime.now();
      final result = await next();
      print('${options.path.join('.')} took ${DateTime.now().difference(started)}');
      return result;
    },
  ],
);
```

### Plugins

Attach link plugins through `RPCLink(plugins: [...])`:

```dart
final resilientLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  plugins: [
    const RetryLinkPlugin(
      defaults: RetryContext(retry: 2),
    ),
    const RetryAfterLinkPlugin(),
    const TimeoutLinkPlugin(timeout: Duration(seconds: 15)),
  ],
);
```

- **`RetryLinkPlugin({RetryContext defaults})`**: retries failed calls and
  reopens broken event streams with the last received `lastEventId`.
  - Defaults: `retry: 0` (disabled unless set in `defaults` or per call),
    `retryDelay`: the server's latest SSE `retry:` delay or `2 s`,
    `shouldRetry`: `isRetryableError` (retries everything except 4xx responses
    other than `408` and `429`).
  - Dynamic callbacks `resolveRetry`, `resolveRetryDelay`, and
    `resolveShouldRetry` can be passed instead of the static fields (not both).
    Set `retry: double.infinity` for unlimited retries; `onRetry` runs before
    each retry and may return a `void Function(bool isSuccess)` cleanup hook.
  - Override per call through `ClientContext`:

```dart
final result = await api.retry.failThenSucceed(
  RetryFailThenSucceedInput(key: 'job-1', failCount: 2),
  options: ClientOptions(
    context: ClientContext([
      RetryContext(
        retry: 3,
        resolveRetryDelay: (attempt) =>
            Duration(milliseconds: 200 * attempt.attempt),
      ),
    ]),
  ),
);
```

- **`RetryAfterLinkPlugin`**: transport-level plugin that honours the server's
  `retry-after` header (delay-seconds or HTTP-date).
  - Defaults: retries HTTP `429` and `503` (`shouldRetry` /
    `resolveShouldRetry`), up to `maxAttempts: 3` total attempts
    (`resolveMaxAttempts`), within `timeout: Duration(minutes: 5)` elapsed time
    (`resolveTimeout`).
- **`TimeoutLinkPlugin({Duration? timeout, TimeoutResolver? resolveTimeout})`**:
  aborts calls exceeding the duration with `TimeoutError` (`null` disables it).
  It declares `after: ['~retry']`, so its interceptor wraps `RetryLinkPlugin`
  and bounds the whole call across retries until it returns (it does not bound
  events after a stream opens).

### Live queries

oRPC does not push query results, so the server streams invalidated namespace
names and `LiveQueries` refetches matching watchers:

```dart
final live = LiveQueries(
  changes: () => api.live.changes().map((event) => event.namespaces),
);

final counterStream = live.watch(
  ['widgets'],
  () => api.live.getCounter(LiveGetCounterInput(name: 'widgets')),
);

final sub = counterStream.listen((counter) {
  print('${counter.name}: ${counter.value}');
});

// App moved to background / foreground:
live.pause();
live.resume();

await sub.cancel();
await live.close();
```

- `watch` returns a single-subscription stream, fetches on listen, refetches
  when any of its namespaces (or `allNamespaces`, default `'*'`) changes, and
  emits only when the result differs from the last one
  (`DeepCollectionEquality`).
- One fetch runs at a time per watcher; changes arriving mid-fetch queue one
  follow-up fetch so the last emitted value is never older than the last change.
- One shared `changes` stream opens with the first watcher, closes with the
  last, and reconnects after failure with a growing, capped delay (customize
  with `reconnectDelay:`).
- Have the server yield once immediately after subscribing. The first event on
  every connection refetches all watchers regardless of its namespaces, which
  covers changes missed before the subscription or while reconnecting. Without
  that event, nothing refetches after a reconnect until the next change.
- A failed fetch emits an error event and does not end the stream.
- `pause()` closes the changes stream and abandons any fetch in flight;
  `resume()` reopens it and refetches every watcher at once, even if an
  abandoned fetch still hangs. A watcher whose own subscription is paused
  fetches nothing until it resumes, then at most once.

## Not in 0.1

- Files and binary bodies (`Blob`, `File`, `FormData`, `Uint8List` payloads)
- Streams sent by the client
- WebSocket and MessagePort links
- Batch, dedupe, compression, cookie jar, and tracing plugins
- OpenAPI link and server-side code
- Dart web

## Differences from the JavaScript client

The client keeps oRPC 2's wire format and link architecture with idiomatic Dart
types: `CancelToken` replaces `AbortSignal`, times are `Duration`s,
`ClientContext` is a typed value list read by type, static fields plus
`resolve…` callbacks replace value-or-function unions, `ORPCClient` and the
generated `Api` replace the JS `Proxy`, `ORPCStream` wraps pull iterators as a
Dart `Stream` with `returnValue`, `Expando` replaces the `EventMeta` proxy, and
`RPCMap` / `undefined` / `({T? value})?` bridge JavaScript's `Map` and
`undefined`. [PORTING.md](PORTING.md) maps every file to its upstream source
and lists every difference.

## License

MIT. The ported code keeps the MIT notices of oRPC and Standard Server; see
[LICENSE](LICENSE).
