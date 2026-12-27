# ReOrpc conformance server

A real `@orpc/server` (`2.0.0-beta.55`) that the Dart client and the generated
example client are tested against.

## Running it

It needs Node 24 or later. From this directory:

```sh
pnpm install
node server.ts
```

The server listens on a free port of `127.0.0.1`, prints `{"port": 54321}` and
runs until you stop it. The oRPC router is at `/rpc`, plain HTTP routes at
`/plain/*`. The Dart tests start the server themselves.

## What it proves

| Tests | Proves |
|---|---|
| `test/conformance.test.ts` (`pnpm test`) | The server is right by itself: the official `@orpc/client` gets the expected answers, and `spec.json` matches the router. |
| `packages/re_orpc/test/conformance/` | The untyped Dart client speaks the same wire protocol. |
| `packages/re_orpc/example/test/conformance_test.dart` | The generated client sends and decodes the right types. |
| `packages/re_orpc/example/test/spec_test.dart` | The example's copy of `spec.json` and its `api.g.dart` are current. |

In a Dart package, `dart test -t conformance` runs only the tests that start the
server, and `dart test -x conformance` leaves them out.

## Adding a case

1. Add the procedure to `router.ts`, or a plain HTTP route to `server.ts`. Shared
   state, such as counters, belongs in `state.ts`.
2. After a router change, refresh the document and the example's client:

   ```sh
   node spec.ts > spec.json
   cp spec.json ../packages/re_orpc/example/orpc/spec.json
   (cd ../packages/re_orpc/example && dart run build_runner build)
   ```

3. Cover it in `test/conformance.test.ts` and in the Dart tests above.

## What may surprise you

- **GET works only for the procedures in `GET_ALLOWED_PATHS`** (`server.ts`). Any
  other answers 404.
- **Retry counters belong to the caller's `key`.** Use a new key in every test.
  `streams.resumable` breaks only the first connection of a key.
- **`schemas.optionalOut` is meant to fail in Dart.** With `present: false` it
  returns nothing, which the document cannot express, so the generated client
  throws a `FormatException`.
- **`live.changes` yields `['*']` at once**, before any change.
- **`/plain/open-streams` counts the open event streams.** Use it to check that a
  cancelled stream is really closed.
- **`/plain/cut-stream` ends in the middle of its second event.** `?mode=eof` ends
  it cleanly after the first, `?mode=drop` drops the connection.
