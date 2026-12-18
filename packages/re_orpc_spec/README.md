# re-orpc-spec

> [!NOTE]
> **AI-written, human-reviewed.** Every line of this package was written by AI
> and reviewed by a human. It is not affiliated with oRPC.

Generates the OpenAPI 3.2 JSON specification of an oRPC 2 (`2.0.0-beta.55`)
TypeScript router or contract for
[`re_orpc_generator`](https://pub.dev/packages/re_orpc_generator).

Requires Node 24+ and `zod` `^4.0.0` in the backend project.

## Installation

`re-orpc-spec` is not published on npm yet. Install it in your backend as a
pnpm git dependency pointing at this subdirectory:

```bash
pnpm add -D "re-orpc-spec@github:ReAppIt/ReOrpc#re_orpc-v0.1.0&path:/packages/re_orpc_spec"
```

Or in `package.json`:

```json
{
  "devDependencies": {
    "re-orpc-spec": "github:ReAppIt/ReOrpc#re_orpc-v0.1.0&path:/packages/re_orpc_spec"
  }
}
```

`re-orpc-spec` shares the release tags of `re_orpc` (`re_orpc-v<version>`). The
tag `re_orpc-v0.1.0` does not exist until `re_orpc` 0.1.0 is released.

## Usage

```bash
re-orpc-spec <file>#<export> [--out <file>] [--tsconfig <file>] [--no-infer]
```

`re-orpc-spec` loads the TypeScript router file directly through `tsx`, so the
backend needs no build step and no script file of its own. Add one script to
your backend's `package.json`:

```json
{
  "scripts": {
    "orpc:spec": "re-orpc-spec src/router.ts#router --out ../app/orpc/spec.json"
  }
}
```

Lazy routers (`Lazy`) are unwrapped automatically. Output is deterministic,
2-space-indented OpenAPI 3.2 JSON ending with a newline.

## Options

- `--out <file>` (or `--out=<file>`): write the spec to `<file>`, creating
  parent directories. Omit to print to stdout.
- `--tsconfig <file>` (or `--tsconfig=<file>`): path to the backend's
  `tsconfig.json` or its directory. Defaults to the nearest `tsconfig.json`
  above `<file>`.
- `--no-infer`: use `@orpc/openapi` directly instead of
  `@orpc/experimental-openapi-inference`. Fails listing every procedure that
  omits `.output()`.
- `--help`, `-h`: print usage and exit.

## Type inference and `x-re-orpc` marks

By default, `re-orpc-spec` runs `OpenAPIGenerator` from
`@orpc/experimental-openapi-inference` (`2.0.0-beta.55`) with
`ZodToJsonSchemaConverter` (`@orpc/zod`). Where a procedure defines a Zod
schema, that schema is used; where `.output()` is omitted, the TypeScript 7
compiler infers the return type from the backend's sources:

- Declared TypeScript interfaces, classes, and type aliases become named
  `components.schemas` entries.
- `T | undefined` becomes nullable (`T` or `null`).
- A JSDoc `/** @type integer */` tag emits `type: "integer"`; every other
  TypeScript `number` emits `type: "number"` (mapped to `double` in Dart).
- A handler returning nothing, `any`, or `unknown` produces an empty `content`.

Because OpenAPI erases several schema distinctions, `re-orpc-spec` tests
procedure schemas and attaches `x-re-orpc` on the operation object when needed:

- `x-re-orpc: {"input": "any"}` when an input schema accepts any value
  (`z.any()`, `z.unknown()`) and emits no `requestBody`.
- `x-re-orpc: {"output": "void" | "any" | "optional"}` for non-stream output
  schemas: `z.void()` and `z.undefined()` emit `"void"`, `z.any()` and
  `z.unknown()` emit `"any"`, and `.optional()`/`.nullish()` emit `"optional"`.

## Validation

`re-orpc-spec` exits with status `1` and lists every offending procedure (with
no stack trace) if any procedure defines:

- a custom `openapi()` `method` (anything other than `POST`), `path`, `prefix`,
  or dynamic path parameter;
- `inputStructure` or `outputStructure` other than `'compact'`;
- `successStatus` other than `200`;
- a custom `openapi()` `spec` override;
- an `operationId` that differs from the procedure's dotted path;
- no `.output()` schema when `--no-infer` is set.

Documentation-only `openapi()` fields (`summary`, `description`, `tags`) are
allowed and preserved in the output.

## License

MIT; see [LICENSE](LICENSE).
