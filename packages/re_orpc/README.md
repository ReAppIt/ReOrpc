# re_orpc

> [!NOTE]
> **AI-written, human-reviewed.** AI wrote every line of this package as a port
> of the official
> [`oRPC`](https://github.com/middleapi/orpc/tree/v2.0.0-beta.55) 2 client
> (`2.0.0-beta.55`) and
> [`@standard-server/*`](https://github.com/middleapi/standard-server/tree/v0.16.0)
> (`0.16.0`), and a human reviewed it. It is not affiliated with oRPC.

A pure-Dart client for [oRPC](https://orpc.dev) 2 over
[`dio`](https://pub.dev/packages/dio) 5, for Flutter and plain Dart. It has typed
calls and errors, native types, event streams, interceptors, retry and timeout
plugins, and live queries.

It speaks the wire protocol of oRPC `2.0.0-beta.55` and does not work with
oRPC 1. It runs on Android, iOS, Linux, macOS and Windows, not on the web.

## Installation

The packages are not on pub.dev yet, so install them from GitHub. The
[generator](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc_generator)
turns your router into a typed Dart `Api`:

```bash
dart pub add \
  're_orpc:{"git":{"url":"https://github.com/ReAppIt/ReOrpc.git","path":"packages/re_orpc"}}' \
  'dev:re_orpc_generator:{"git":{"url":"https://github.com/ReAppIt/ReOrpc.git","path":"packages/re_orpc_generator"}}' \
  dev:build_runner
```

In a Flutter app, use `flutter pub add` with the same arguments.

## Backend setup

The generator reads the OpenAPI document that oRPC's
[`OpenAPIGenerator`](https://orpc.dev/docs/openapi/specification) writes. Leave
its OpenAPI version at the default, 3.2. oRPC has no command that writes the
file, so add a small script to your backend and run it with `node spec.ts`
(Node 24 or later):

```ts
// spec.ts
import { writeFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'

import { OpenAPIGenerator } from '@orpc/experimental-openapi-inference'
import { ZodToJsonSchemaConverter } from '@orpc/zod'

import { router } from './router.ts'

const generator = new OpenAPIGenerator({ converters: [new ZodToJsonSchemaConverter()] })
const spec = await generator.generate(router, {
  source: { file: fileURLToPath(new URL('./router.ts', import.meta.url)), export: 'router' },
})

await writeFile('spec.json', `${JSON.stringify(spec, null, 2)}\n`)
```

- `@orpc/experimental-openapi-inference` reads the types TypeScript infers, so a
  procedure gets a typed Dart result without `.output()`. oRPC calls it
  experimental.
- To use the stable generator, import `OpenAPIGenerator` from `@orpc/openapi` and
  leave out `source`. A procedure without `.output()` then returns
  `Future<Object?>`.
- Keep all `@orpc/*` packages on one 2.x version. oRPC 2 is still a beta on npm,
  so name the version when you install: a plain `npm install` gets oRPC 1.

Commit the file in your Dart package as `orpc/spec.json`, then follow the
[generator README](https://github.com/ReAppIt/ReOrpc/blob/main/packages/re_orpc_generator/README.md)
to generate `api.g.dart`. The [example](example) is a complete generated client.

### Router rules

- **Keep the default route.** The generator reads only `POST` procedures without
  path, query or header parameters, with `200` as the only success status and no
  response headers. It skips a procedure that `openapi()` metadata moves off that
  route, with a build warning. A router prefix is fine.
- **Two custom routes go unnoticed** and give wrong types: a `detailed` input or
  output structure that has only a `body`, and a custom `operationId` that equals
  a custom path.
- **Input:** a procedure without input, or with `z.any()` or `z.unknown()`, takes
  a named, untyped `input`: `api.values.ping()` or
  `api.values.echo(input: value)`.
- **Empty output:** a handler that returns nothing, `any` or `unknown`, and the
  output schemas `z.void()`, `z.undefined()`, `z.any()` and `z.unknown()`, give
  `Future<Object?>`. `z.null()` gives `Future<void>`.
- **Optional output:** avoid `.output(X.optional())`. The document shows it as
  plain `X`, so an empty result throws a `FormatException` in Dart. Use
  `.output(X.nullable())`, or let the inference generator read a handler that
  returns `X | undefined`. Both give `Future<X?>`.

## Usage

The samples use the generated `Api` of the [example](example).

### Calls

```dart
import 'package:re_orpc/re_orpc.dart';
import 'package:re_orpc_example/api.dart';

final link = RPCLink(origin: 'https://api.example.com', url: '/rpc');
final api = Api(link);

final profile = await api.schemas.profile(
  SchemasProfileInput(id: 'user-42'),
);
print('${profile.name} (${profile.role})');

// When you no longer need the link:
link.close();
```

A response that does not match the generated schema throws a `FormatException`
that names the procedure.

Without generated code, call procedures by path:

```dart
final client = ORPCClient(link);
final raw = await client.child('schemas').child('profile').call({
  'id': 'user-42',
});
```

To choose a link for each call, pass
`DynamicLink((options, path, input) => ...)` instead of an `RPCLink`.

### Errors

A procedure with defined errors gets a typed `<Procedure>Error` view of
`ORPCError`:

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

`isNotFound` is true only for the error the procedure defines, not for another
`ORPCError` with the same code.

`safe` returns the failure instead of throwing it:

```dart
final result = await safe(
  api.errors.defined(
    ErrorsDefinedInput(code: ErrorsDefinedInputCode.notFound, id: 'item-1'),
  ),
);

if (result.isSuccess) {
  print(result.data!.ok);
} else if (result.definedError case final error?) {
  print(ErrorsDefinedError(error).notFoundData?.id);
} else {
  print('unexpected failure: ${result.error}');
}
```

Other failures:

| Thrown | When |
|---|---|
| `MalformedResponseError` | The response is not from oRPC, such as a redirect or the HTML page of a proxy or captive portal. |
| `DioException` | The connection failed or was lost, or the call was cancelled. |
| `EventStreamDecoderError` | An event stream ended without its closing event. |
| `TimeoutError` | `TimeoutLinkPlugin` stopped the call. |

### Native types

| JavaScript | Dart |
|---|---|
| `Date` | `DateTime`, sent and received in UTC with milliseconds. An invalid `Date` arrives as `null`. |
| `bigint` | `BigInt`. An `int` outside ±(2^53 − 1) throws an `ArgumentError`; send a `BigInt`. |
| `URL`, `Set` | `Uri`, `Set` |
| `NaN`, `Infinity` | `double.nan`, `double.infinity` |
| object | `Map<String, Object?>`. Other key types throw an `ArgumentError`. |
| `Map` | `RPCMap<K, V>`. Generated inputs wrap a plain `Map` for you. |
| `undefined` | `undefined` when sending. It arrives as `null`. |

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

// Untyped calls: wrap a JavaScript Map yourself, and omit a property with undefined.
await api.values.echo(
  input: RPCMap<Object?, Object?>({
    BigInt.two: Uri.parse('https://example.com'),
  }),
);
await api.values.echo(
  input: <String, Object?>{'kept': null, 'omitted': undefined},
);
```

A generated field that is both optional and nullable has the type
`({T? value})?`: `null` means the key was absent, `(value: null)` means the
server sent `null`.

If your server registers custom serializer handlers, pass the same ones as
`serializer: RPCSerializer(handlers: {...})` on `RPCLink`.

### Event streams

A streaming procedure returns an `ORPCStream<TYield, TReturn>`, a
single-subscription `Stream`. The request opens when you listen, and cancelling
the subscription closes it.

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

// Resume after the last event you received.
final resumed = api.streams.ticks(
  input: StreamsTicksInput(count: 2),
  options: ClientOptions(lastEventId: lastId),
);
```

- `returnValue` completes with what the server's handler returns. It fails if the
  stream fails or you cancel it, silently if you never await it.
- `getEventMeta` reads an event's `id`, `retry` and `comments`. It returns `null`
  for a `String`, `num`, `bool` or record, which cannot carry metadata.
- [`RetryLinkPlugin`](#plugins) reopens a broken stream.

### Headers and authentication

The `headers` callback runs before every call and again on each
`RetryLinkPlugin` retry:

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

The `method` callback picks the HTTP method of each call:

```dart
final getLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  method: (_, path, _) => path.first == 'http' ? 'GET' : 'POST',
);
```

The server must allow `GET` for the procedure, or it answers 404. A URL longer
than `maxUrlLength` (default 2083) is sent with `fallbackMethod` (default
`'POST'`) instead.

### Cancellation

```dart
final token = CancelToken();
final call = api.retry.slow(
  RetrySlowInput(delayMs: 5000),
  options: ClientOptions(signal: token),
);

token.cancel('user left screen');
```

The call throws a `DioException` of type `DioExceptionType.cancel`. A token also
stops a retry wait and closes an open stream.

### Timeouts

Set timeouts on your own `Dio`:

```dart
import 'package:dio/dio.dart';

final link = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  dio: Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ),
  ),
  eventStreamIdleTimeout: const Duration(seconds: 45),
);
```

- Event streams ignore `receiveTimeout`. They use `eventStreamIdleTimeout`, the
  longest silence allowed (default 45 seconds). Every byte resets it, keep-alive
  comments included. Pass `null` if your server sends no keep-alive comments.
- `link.close()` leaves a `Dio` you passed open.
- To limit a whole call, retries included, use
  [`TimeoutLinkPlugin`](#plugins).

### Interceptors

An interceptor takes `(options, next)`. Call `next()` to go on, or
`next(options.copyWith(...))` to change the options first. `onStart`,
`onSuccess`, `onError`, `onFinish` and `onAsyncIteratorObjectError` build
single-purpose ones:

```dart
final loggedLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  interceptors: [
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

| Where | Type | Wraps |
|---|---|---|
| `Api(link, interceptors: [...])`, `ORPCClient` | `ORPCClientInterceptor` | The whole call |
| `RPCLink(interceptors: [...])` | `StandardLinkInterceptor` | Encoding, the request and decoding |
| `RPCLink(transportInterceptors: [...])` | `StandardLinkTransportInterceptor` | The HTTP request only |

### Plugins

```dart
final resilientLink = RPCLink(
  origin: 'https://api.example.com',
  url: '/rpc',
  plugins: [
    const RetryLinkPlugin(defaults: RetryContext(retry: 2)),
    const RetryAfterLinkPlugin(),
    const TimeoutLinkPlugin(timeout: Duration(seconds: 15)),
  ],
);
```

**`RetryLinkPlugin`** retries failed calls and reopens broken event streams from
the last event. `defaults` takes a `RetryContext`:

| Field | Default | Meaning |
|---|---|---|
| `retry` | `0` | Retries after the first attempt. `double.infinity` never stops. |
| `retryDelay` | the stream's last `retry:` value, or 2 seconds | Wait before each retry. |
| `shouldRetry` | `isRetryableError` | Retries everything except 4xx responses other than 408 and 429. |
| `onRetry` | none | Runs before each retry. It may return a callback that gets whether the retry succeeded. |

To compute a value, use `resolveRetry`, `resolveRetryDelay` or
`resolveShouldRetry` instead of the plain field. To override the defaults for one
call, pass a `RetryContext` in its `ClientContext`:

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

**`RetryAfterLinkPlugin`** waits as long as the server's `retry-after` header says
and sends the request again. It handles 429 and 503, up to `maxAttempts` (3,
the first one included) within `timeout` (5 minutes).

**`TimeoutLinkPlugin`** throws a `TimeoutError` when a call, with all its retries,
takes longer than `timeout`. It does not limit an event stream that has opened.

### Live queries

`LiveQueries` refetches a query when the server says its data changed. Your
server provides a stream of the changed namespaces:

```dart
final live = LiveQueries(
  changes: () => api.live.changes().map((event) => event.namespaces),
);

final sub = live
    .watch(
      ['widgets'],
      () => api.live.getCounter(LiveGetCounterInput(name: 'widgets')),
    )
    .listen((counter) => print('${counter.name}: ${counter.value}'));

// When the app goes to the background, and when it returns:
live.pause();
live.resume();

await sub.cancel();
await live.close();
```

- A watcher fetches when you listen and when one of its namespaces, or `'*'`
  (`allNamespaces`), changes. It emits only a result that differs from the last.
- A watcher runs one fetch at a time. Changes during a fetch queue one more.
- A failed fetch emits an error and does not end the stream.
- All watchers share one `changes` stream. After a failure it reconnects in 1
  second, doubling up to 30 (`reconnectDelay`).
- **Have the server yield one event right after subscribing.** The first event of
  each connection refetches every watcher, which covers changes missed while
  disconnected.
- `pause()` closes the `changes` stream and drops running fetches. `resume()`
  reopens it and refetches every watcher.

## Not supported yet

- Files and binary bodies (`Blob`, `File`, `FormData`, `Uint8List`)
- Streams sent by the client
- WebSocket and MessagePort links, and the OpenAPI link
- Batch, dedupe, compression, cookie and tracing plugins
- Dart web

## Coming from the JavaScript client

| JavaScript (`@orpc/client`) | Dart |
|---|---|
| `fetch` | `dio` 5 |
| `AbortSignal` | `CancelToken`, exported by this package |
| `AsyncIteratorObject` | `ORPCStream` |
| `createORPCClient` | the generated `Api`, or `ORPCClient` |
| times in milliseconds | `Duration` |
| an option that is a value or a function | a field and its `resolve…` callback |

[PORTING.md](PORTING.md) maps every file to its upstream source and lists every
difference.

## License

MIT. The ported code keeps the MIT notices of oRPC and Standard Server; see
[LICENSE](LICENSE).
