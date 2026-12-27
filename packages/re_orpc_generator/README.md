# re_orpc_generator

> [!NOTE]
> **AI-written, human-reviewed.** AI wrote every line of this package and a human
> reviewed it. It is not affiliated with oRPC.

A `build_runner` generator that writes a typed Dart client for
[`re_orpc`](https://github.com/ReAppIt/ReOrpc/tree/main/packages/re_orpc) from
the OpenAPI 3.2 JSON of an [oRPC](https://orpc.dev) 2 router.

## Setup

1. Add the packages, as shown in the
   [`re_orpc` installation](https://github.com/ReAppIt/ReOrpc/blob/main/packages/re_orpc/README.md#installation).

2. Write the OpenAPI document of your router and commit it in your Dart package,
   for example as `orpc/spec.json`.
   [Backend setup](https://github.com/ReAppIt/ReOrpc/blob/main/packages/re_orpc/README.md#backend-setup)
   has the script and the rules your router must follow.

3. List the file under `sources` in `build.yaml`. Without this, editing it does
   not trigger a rebuild.

   ```yaml
   # build.yaml
   targets:
     $default:
       sources:
         - $package$
         - lib/**
         - orpc/spec.json
   ```

4. Annotate a library with the path of the file, relative to the package root:

   ```dart
   // lib/api.dart
   @ORPCApi('orpc/spec.json')
   library;

   import 'package:re_orpc/re_orpc.dart';

   part 'api.g.dart';
   ```

   The generated class is `Api`. Rename it with
   `@ORPCApi('orpc/spec.json', name: 'BackendApi')`.

5. Generate the client, and again whenever the document changes:

   ```bash
   dart run build_runner build
   ```

## What it generates

A root class, `Api(ClientLink link, {interceptors})` or `Api.client(ORPCClient)`,
with one router class per path prefix and one method per procedure. See the
[`re_orpc` usage](https://github.com/ReAppIt/ReOrpc/blob/main/packages/re_orpc/README.md#usage)
for calls, errors and streams.

### Inputs

| Procedure input | Method parameters | Notes |
|---|---|---|
| none, or any value | `({Object? input = undefined, ClientOptions? options})` | Sends `undefined` when omitted, and `null` as `null`. |
| required | `(MyInput input, {ClientOptions? options})` | |
| optional | `({MyInput? input, ClientOptions? options})` | `null` sends `undefined`. |
| optional and nullable | `({({MyInput? value})? input, ClientOptions? options})` | `null` omits the input, `(value: null)` sends `null`. |

### Outputs

| Procedure output | Return type |
|---|---|
| a schema | `Future<T>` |
| nothing, `void`, `undefined`, `any` or `unknown` | `Future<Object?>` |
| only `null`, or never | `Future<void>` |
| an event stream | `ORPCStream<Event, Return>` |

A procedure with defined errors also gets a `<Procedure>Error` view of
`ORPCError`, with getters such as `isNotFound` and `notFoundData`.

### Schemas

| OpenAPI schema | Dart |
|---|---|
| `string`, `boolean`, `integer`, `number` | `String`, `bool`, `int`, `double` |
| `x-native-type`: `date`, `bigint`, `url`, `set`, `map` | `DateTime`, `BigInt`, `Uri`, `Set<T>`, `Map<K, V>` |
| `array`, `additionalProperties` | `List<T>`, `Map<String, T>` |
| `object` with `properties`, or `allOf` of objects | extension type over `Map<String, Object?>` with a constructor, getters and `operator []` |
| `$ref` to `components.schemas`, recursive or not | one type named after the component |
| `enum` of strings, or a union of string `const`s | extension type over `String` with constants and `values` |
| `oneOf` or `anyOf` of objects tagged by a string `const` | extension type with a constructor per variant (`Shape.circle(...)`) and `as<Variant>` getters |
| `T` or `null` | `T?` |
| optional property | `T?`, left out of the map when `null` |
| optional and nullable property | `({T? value})?` |
| `prefixItems` tuple | `List<Object?>` |
| other union | the common type, such as `double` for `int \| double`, or `Object` |
| empty schema `{}` | `Object?` |

### Behaviour to know

- **New enum values and union tags do not break old apps.** An enum accepts
  values that are not in `values`. For an unknown tag every `as<Variant>` getter
  is `null`, and the tag getter and `operator []` still work.
- **Responses are checked when they arrive.** Data that does not match the schema
  throws a `FormatException` that names the procedure.
- **Anonymous shapes** are named after the procedure and field, such as
  `UsersGetOutput` and `TasksListOutputItem`. Equal shapes share one type through
  a `typedef`, so an unrelated backend change does not rename your types.
- **Names that clash with Dart** get a `_` suffix (`default_`, `int_`,
  `toString_`). Leading underscores are removed, and a leading digit gets a `$`
  prefix.

## Skipped procedures and build errors

The generator skips a procedure, names it in a build warning and generates the
rest when the procedure:

- is off oRPC's default route (see the
  [router rules](https://github.com/ReAppIt/ReOrpc/blob/main/packages/re_orpc/README.md#router-rules))
- sends or returns a file or binary body
- takes an event stream from the client

The build fails, naming the procedure and the schema path, on:

- a duplicate `operationId`, an unresolved `$ref` or colliding member names
- an unknown `x-native-type`
- an unsupported JSON Schema keyword: `not` (except for a "never" output),
  `if`/`then`/`else`, `$dynamicRef`, `patternProperties`, `dependentSchemas`,
  `unevaluatedProperties` or `unevaluatedItems`

## License

MIT; see [LICENSE](LICENSE).
