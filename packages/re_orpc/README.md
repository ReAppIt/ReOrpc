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

1. Run [`re-orpc-spec`](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc_spec)
   against your TypeScript router or contract:
   `re-orpc-spec src/router.ts#router --out ../app/orpc/spec.json`
2. Commit `orpc/spec.json` in your Dart package, list it under `sources` in
   `build.yaml`, and annotate a library with `@ORPCApi('orpc/spec.json')`.
3. Run `dart run build_runner build` to generate `api.g.dart`.

See the [`re-orpc-spec` README](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc_spec)
for backend installation and options, the
[`re_orpc_generator` README](https://pub.dev/packages/re_orpc_generator) for
`build.yaml` and the schema mapping, and [example](example) for a complete
generated client tested against a real oRPC 2 server.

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
`ResponseError`), never a decoded result.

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
  RPCMap<Object?, Object?>({BigInt.two: Uri.parse('https://example.com')}),
);
final echoedObj = await api.values.echo(<String, Object?>{
  'kept': null,
  'omitted': undefined,
});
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

A stream that closes without `event: close` or `event: error` fails with
`EventStreamDecoderError`.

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
  with `reconnectDelay:`). Every reconnect refetches all watchers.
- Have the server yield once immediately after subscribing: the first event on
  every connection refetches all watchers regardless of its namespaces, closing
  the gap between initial fetch and subscription.
- A failed fetch emits an error event and does not end the stream.
- `pause()` closes the changes stream and drops the result of a fetch in
  flight; `resume()` reopens it and refetches every watcher. A watcher whose own
  subscription is paused fetches nothing until it resumes, then at most once.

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
