## 0.1.0

- Initial release: `re-orpc-spec` CLI reading an oRPC `2.0.0-beta.55`
  TypeScript router or contract through `tsx` and writing stable, indented
  OpenAPI 3.2 JSON for `re_orpc_generator`.
  - Uses `@orpc/experimental-openapi-inference` with
    `ZodToJsonSchemaConverter` (`@orpc/zod`), plus `--no-infer` fallback to
    `@orpc/openapi`, `--out`, and `--tsconfig`.
  - Annotates operations with `x-re-orpc` marks (`input: "any"`,
    `output: "void" | "any" | "optional"`) and rejects custom `openapi()`
    routes or mismatched `operationId`s.
