# re_orpc_generator

> [!NOTE]
> **AI-written, human-reviewed.** Every line of this package was written by AI
> and reviewed by a human. It is not affiliated with oRPC.

Generates a typed Dart client for [`re_orpc`](https://pub.dev/packages/re_orpc)
from the OpenAPI 3.2 JSON that oRPC's `OpenAPIGenerator` writes for a router,
using [`source_gen`](https://pub.dev/packages/source_gen) and `build_runner`.

## Setup

Add the packages to your Dart or Flutter project:

```bash
dart pub add re_orpc dev:re_orpc_generator dev:build_runner
```

Generate the OpenAPI document from your backend router using oRPC's
`OpenAPIGenerator` (`@orpc/experimental-openapi-inference` or `@orpc/openapi`)
and commit it in your Dart package (for example at `orpc/spec.json`). See
[Backend setup](https://pub.dev/packages/re_orpc#backend-setup) in the
`re_orpc` README for the script and router rules.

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

- `POST` operations under `paths` on their default RPC route: a dotted
  `operationId` matching the percent-decoded URL path segments (or the tail
  after a router prefix, such as `/v1/users/get` with `users.get`), no path,
  query, or header `parameters` on the operation or path item, `200` as the
  only `2xx` response, and no response `headers`.
- `components.schemas` referenced through `$ref`, including recursive types.
- `x-native-type` annotations (`date`, `bigint`, `url`, `set`, `map`).
- `text/event-stream` responses with `message` and `close` variants.
- `4xx` and `5xx` defined error schemas (`defined: true`, `code`, `data`).

## What it generates

The generator emits a root client class `Api(ClientLink link, {interceptors})`
(and `Api.client(ORPCClient)`), one router class per path prefix, and one
method per procedure calling `callProcedure` or `streamProcedure`.

Procedure inputs take one of four forms:

- No `requestBody` (no input, or an input schema accepting any value): `({Object? input = undefined, ClientOptions? options})` — sends `undefined` when omitted, `null` when `null` is passed, or the value as given
- Required input: `(MyInput input, {ClientOptions? options})`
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
| no `requestBody` (no input, or input accepting any value) | named `Object? input = undefined` |
| output that is only `null`, or never (`{"not": {}}` / `false`) | `Future<void>` (or `ORPCStream<E, void>` for stream return) |
| output with empty `content` (no output, `void`, `undefined`, `any`, `unknown`) | `Future<Object?>` |
| `text/event-stream` | `ORPCStream<Event, Return>` |
| procedure's `4xx`/`5xx` defined errors | `<Procedure>Error(ORPCError)` with `is<Code>` and `<codeCamel>Data` |

### Naming, deduplication and decoding

- Open string enums accept values not listed in `values`, so a client keeps
  decoding if a newer backend adds a value. A tagged union
  accepts unknown tags too: every `as<Variant>` getter is then `null`, and the
  tag getter and `operator []` still read the value.
- Anonymous shapes are named after the procedure and field (`UsersGetOutput`,
  `TasksListOutputItem`). Equal anonymous shapes share one declared type and
  decoder, while every other site gets a `typedef` alias so signatures keep
  their own names and unrelated backend changes rename nothing in callers.
  Named `$ref` components keep their component name everywhere.
- Dart reserved words and the type names `bool`, `double`, `int`, and `num`
  get a `_` suffix (`default_`, `int_`), leading underscores on object keys are
  stripped so getters stay public, and leading digits get a `$` prefix.
- Every procedure output, event, return value, and typed error payload is
  validated eagerly in a generated decoder that throws `FormatException`
  prefixed with the dotted procedure path instead of letting `TypeError` escape
  on later field access.
- List, set, and map getters return `.cast` views when elements need no
  conversion, and allocate a new collection only when conversion is required
  (such as `double` or nested collections).

## Skipped procedures and build errors

- Operations off the default RPC route (missing `operationId`, URL path whose
  tail does not match `operationId`, HTTP method other than `POST`,
  path/query/header `parameters`, a `2xx` status other than `200`, or response
  `headers`) are skipped with a build warning naming the operation and the rule
  it broke; the rest of the client is still generated. See
  [Backend setup](https://pub.dev/packages/re_orpc#backend-setup) for router
  rules and edge cases.
- Procedures with file or binary request/response bodies (non-`application/json`
  media types, `format: binary`, `contentEncoding: binary`, unencoded
  `contentMediaType`) or client-sent `text/event-stream` bodies are skipped
  with a build warning naming the procedure.
- Duplicate `operationId`s, unsupported JSON Schema keywords (`not` outside
  never outputs, `if`/`then`/`else`, `$dynamicRef`, `patternProperties`,
  `dependentSchemas`, `unevaluatedProperties`, `unevaluatedItems`), unknown
  `x-native-type` values, unresolved `$ref`s, and colliding member names fail
  the build with the procedure and schema path.

## License

MIT; see [LICENSE](LICENSE).
