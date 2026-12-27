# ReOrpc

> [!NOTE]
> **AI-written, human-reviewed.** AI wrote every line of these packages as a port
> of the official [`oRPC`](https://github.com/middleapi/orpc/tree/v2.0.0-beta.55)
> 2 client (`2.0.0-beta.55`), and a human reviewed them. They are not affiliated
> with oRPC.

[oRPC](https://orpc.dev) 2 for Dart and Flutter. Start with the
[re_orpc README](packages/re_orpc/README.md).

| Directory | What it is |
|---|---|
| [`packages/re_orpc`](packages/re_orpc) | The client, in pure Dart over Dio 5. |
| [`packages/re_orpc_generator`](packages/re_orpc_generator) | A `build_runner` generator that writes a typed Dart `Api` from your router's OpenAPI document. |
| [`packages/re_orpc/example`](packages/re_orpc/example) | A generated client that calls a real server. |
| [`conformance`](conformance) | The real oRPC server that the Dart packages are tested against. |

[PORTING.md](packages/re_orpc/PORTING.md) maps every ported file to its upstream
source.

## Development

You need the Flutter version pinned in `.fvmrc` (its Dart SDK runs everything),
Node 24 or later and pnpm 12. The Dart tests start the conformance server, so
install both workspaces:

```bash
pnpm install --frozen-lockfile
dart pub get
```

Run the checks:

```bash
pnpm -r run check-types
pnpm -r test
git ls-files -z '*.dart' ':!:*.g.dart' | xargs -0 dart format --output=none --set-exit-if-changed
dart analyze
(cd packages/re_orpc && dart test)
(cd packages/re_orpc_generator && dart test)
(cd packages/re_orpc/example && dart run build_runner build --only-check && dart test)
```

If you change the conformance router, follow
[Adding a case](conformance/README.md#adding-a-case).

## License

MIT, with the notices of the ported code; see [LICENSE](LICENSE).
