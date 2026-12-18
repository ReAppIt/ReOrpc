# ReOrpc

> [!NOTE]
> **AI-written, human-reviewed.** Every line of these packages was written by
> AI as a port of the official
> [`oRPC`](https://github.com/middleapi/orpc/tree/v2.0.0-beta.55) 2 client
> (`2.0.0-beta.55`) and
> [`@standard-server/*`](https://github.com/middleapi/standard-server/tree/v0.16.0)
> (`0.16.0`), and reviewed by a human. It is not affiliated with oRPC.

[oRPC](https://orpc.dev) 2 for Dart and Flutter, in pure Dart over Dio.

| Directory | What it is |
|---|---|
| [`packages/re_orpc`](packages/re_orpc) | Pure-Dart port of the official oRPC 2 client over Dio 5: typed calls and errors, native types, server event streams, interceptors, retry and timeout plugins, and live queries. |
| [`packages/re_orpc_generator`](packages/re_orpc_generator) | A `build_runner` generator that turns the OpenAPI 3.2 JSON written by oRPC's `OpenAPIGenerator` into a typed Dart `Api`. |
| [`conformance`](conformance) | A real Node `@orpc/server` (`2.0.0-beta.55`) and its OpenAPI spec (`spec.ts` / `spec.json`) used by the Dart conformance tests and example. |

Start with the [re_orpc README](packages/re_orpc/README.md).
[`packages/re_orpc/PORTING.md`](packages/re_orpc/PORTING.md) maps every ported
file to its upstream source.

## Development

This repository is a Dart pub workspace using the Dart SDK bundled with the
Flutter version pinned in `.fvmrc`, and a pnpm workspace (`conformance`)
requiring Node 24+ and pnpm 12.

Install dependencies and check `conformance`:

```bash
pnpm install --frozen-lockfile
pnpm -r run check-types
pnpm -r test
```

Check the Dart packages (prefix with `fvm` if you manage Flutter with FVM):

```bash
dart pub get
git ls-files -z '*.dart' ':!:*.g.dart' | xargs -0 dart format --output=none --set-exit-if-changed
dart analyze
(cd packages/re_orpc && dart test)
(cd packages/re_orpc_generator && dart test)
(cd packages/re_orpc/example && dart run build_runner build --only-check && dart test)
```

`dart test` in `packages/re_orpc` and `packages/re_orpc/example` includes the
conformance suite, which spawns `node server.ts` from `conformance/` (a real
`@orpc/server` `2.0.0-beta.55`). Run only the conformance tests with `-t` or
skip them with `-x`:

```bash
(cd packages/re_orpc && dart test -t conformance)
(cd packages/re_orpc/example && dart test -t conformance)
(cd packages/re_orpc && dart test -x conformance)
```

To verify that `conformance/spec.json` and the example copy match
`conformance/router.ts`:

```bash
(cd conformance && node spec.ts | diff -u spec.json -)
cmp conformance/spec.json packages/re_orpc/example/orpc/spec.json
```

To refresh them after editing `conformance/router.ts`:

```bash
(cd conformance && node spec.ts > spec.json)
cp conformance/spec.json packages/re_orpc/example/orpc/spec.json
```

## License

MIT, with the notices of the ported code; see [LICENSE](LICENSE).
