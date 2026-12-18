# re_orpc_generator

> [!NOTE]
> **AI-written, human-reviewed.** Every line of this package was written by AI
> and reviewed by a human. It is not affiliated with oRPC.

Generates a typed Dart client for [`re_orpc`](https://pub.dev/packages/re_orpc)
from the OpenAPI 3.2 JSON written by
[`re-orpc-spec`](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc_spec),
using [`source_gen`](https://pub.dev/packages/source_gen) and `build_runner`.

## Setup

Add the packages to your Dart or Flutter project:

```bash
dart pub add re_orpc dev:re_orpc_generator dev:build_runner
```

In your backend, generate the spec file inside your Dart package (see the
[`re-orpc-spec` README](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc_spec)
for backend installation):

```bash
pnpm exec re-orpc-spec src/router.ts#router --out ../app/orpc/spec.json
```

List the spec file under `sources` in `build.yaml` so `build_runner` tracks it
and rebuilds when it changes:

```yaml
# build.yaml
targets:
  $default:
    sources:
      - $package$
      - lib/**
      - orpc/spec.json
```

If you leave the spec out of `sources`, the generator still reads it from disk
with a warning, but editing the file will not trigger a rebuild.

Annotate a library with `@ORPCApi` (passing the path relative to the package
root) and add a `part`:

```dart
// lib/api.dart
@ORPCApi('orpc/spec.json')
library;

import 'package:re_orpc/re_orpc.dart';

part 'api.g.dart';
```

Pass `name:` to rename the generated root class (default `'Api'`):

```dart
@ORPCApi('orpc/spec.json', name: 'BackendApi')
library;
```

Run code generation, and repeat whenever the spec changes:

```bash
dart run build_runner build
```

## What it reads

- Operations under `paths`, keyed by their dotted `operationId` (the OpenAPI
  URL path and HTTP method are ignored; `re_orpc` derives the RPC URL from the
  path segments).
- `components.schemas` referenced through `$ref`, including recursive types.
- `x-native-type` markers (`date`, `bigint`, `url`, `set`, `map`).
- `x-re-orpc` operation marks emitted by `re-orpc-spec` (`input`: `"any"`;
  `output`: `"void"`, `"any"`, `"optional"`).
- `text/event-stream` responses with `message` and `close` variants.
- `4xx` and `5xx` defined error schemas (`defined: true`, `code`, `data`).

## What it generates

The generator emits a root client class `Api(ClientLink link, {interceptors})`
(and `Api.client(ORPCClient)`), one router class per path prefix, and one
method per procedure calling `callProcedure` or `streamProcedure`.

Procedure inputs take one of four forms:

- No input: `({ClientOptions? options})`
- Required input (or `x-re-orpc.input: "any"`): `(MyInput input, {ClientOptions? options})`
- Optional input: `({MyInput? input, ClientOptions? options})` — omitting or passing `null` sends `undefined`
- Optional and nullable input: `({({MyInput? value})? input, ClientOptions? options})` — `null` omits the input, `(value: null)` sends `null`

### Schema mapping

| OpenAPI schema | Generated Dart |
|---|---|
| `string`, `boolean`, `integer` | `String`, `bool`, `int` |
| `number` | `double`, decoded with `(x as num).toDouble()` (in lists, sets, and maps too) |
| `x-native-type`: `date`, `bigint`, `url`, `set`, `map` | `DateTime`, `BigInt`, `Uri`, `Set<T>`, `Map<K, V>` (wrapped in `RPCMap` on input) |
| `array`, `additionalProperties` | `List<T>`, `Map<String, T>` |
| `object` with `properties` (or `allOf` of objects) | extension type over `Map<String, Object?>` with constructor, getters, and `operator []` |
| `$ref` to `components.schemas` | one type named after the component (recursive `$ref` included) |
| `enum` of strings (or union of string `const`s) | open extension type over `String` with `static const` members and `values` |
| `oneOf`/`anyOf` of objects tagged by a required string `const` field | base extension type with a constructor per variant (`Shape.circle(...)`) and `as<Variant>` getters |
| `T` or `null` | `T?` |
| optional property (not in `required`) | `T?`, omitted from the map when `null` |
| optional and nullable property | `({T? value})?` (`null` when omitted, `(value: null)` when `null`) |
| `prefixItems` tuple | `List<Object?>` |
| other union | common type (`double` for `int \| double`, `String` for strings/enums), or `Object` |
| empty schema `{}` | `Object?` |
| output marked `void`, null-only, or never (`{"not": {}}` / `false`) | `Future<void>` (or `ORPCStream<E, void>` for stream return) |
| output marked `any`, or empty `content` with no mark | `Future<Object?>` |
| output marked `optional` | `Future<T?>` |
| `text/event-stream` | `ORPCStream<Event, Return>` |
| procedure's `4xx`/`5xx` defined errors | `<Procedure>Error(ORPCError)` with `is<Code>` and `<codeCamel>Data` |

### Naming, deduplication and decoding

- Open string enums accept values not listed in `values`, so a client keeps
  decoding if a newer backend adds a value.
- Anonymous shapes are named after the procedure and field (`UsersGetOutput`,
  `TasksListOutputItem`). Equal anonymous shapes share one declared type and
  decoder, while every other site gets a `typedef` alias so signatures keep
  their own names and unrelated backend changes rename nothing in callers.
  Named `$ref` components keep their component name everywhere.
- Dart reserved words get a `_` suffix (`default_`), leading underscores on
  object keys are stripped so getters stay public, and leading digits get a `$`
  prefix.
- Every procedure output, event, return value, and typed error payload is
  validated eagerly in a generated decoder that throws `FormatException`
  prefixed with the dotted procedure path instead of letting `TypeError` escape
  on later field access.
- List, set, and map getters return `.cast` views when elements need no
  conversion, and allocate a new collection only when conversion is required
  (such as `double` or nested collections).

## Skipped procedures and build errors

- Procedures with file or binary request/response bodies (non-`application/json`
  media types, `format: binary`, `contentEncoding: binary`, unencoded
  `contentMediaType`) or client-sent `text/event-stream` bodies are skipped
  with a build warning naming the procedure.
- Unsupported JSON Schema keywords (`not` outside never outputs, `if`/`then`/`else`,
  `$dynamicRef`, `patternProperties`, `dependentSchemas`,
  `unevaluatedProperties`, `unevaluatedItems`), unknown `x-native-type` values,
  unresolved `$ref`s, and colliding member names fail the build with the
  procedure and schema path.

## License

MIT; see [LICENSE](LICENSE).
