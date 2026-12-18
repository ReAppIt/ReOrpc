# re_orpc_example

End-to-end example showing how `re_orpc` and `re_orpc_generator` call a real
oRPC 2 server (the repository's `conformance/` server) through a generated
typed `Api`.

## Run the tour

Start the conformance server from `conformance/`:

```sh
cd ../../../conformance
node server.ts
```

It prints `{"port": <port>}` on stdout. Pass that origin to `bin/main.dart`
from this directory:

```sh
dart run bin/main.dart http://127.0.0.1:<port>
```

## Regenerate the spec and client

`orpc/spec.json` is a copy of `conformance/spec.json`. From `conformance/`:

```sh
node spec.ts > spec.json
cp spec.json ../packages/re_orpc/example/orpc/spec.json
```

Then from this directory:

```sh
dart run build_runner build
```

## Tests

```sh
dart test
```
