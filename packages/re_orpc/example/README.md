# re_orpc_example

Calls a real oRPC 2 server, the repository's
[conformance server](https://github.com/ReAppIt/ReOrpc/tree/main/conformance),
through a client that `re_orpc_generator` wrote.

Start the server from the repository root. It prints its port:

```sh
pnpm install
node conformance/server.ts
```

Then run the example from this directory:

```sh
dart run bin/main.dart http://127.0.0.1:<port>
```

`dart test` starts a server of its own.

`orpc/spec.json` is a copy of `conformance/spec.json`. To change it, follow
[Adding a case](https://github.com/ReAppIt/ReOrpc/blob/main/conformance/README.md#adding-a-case).
