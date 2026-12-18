## 0.1.0

- Initial release: `build_runner` generator for `@ORPCApi` that turns the
  OpenAPI 3.2 JSON from `re-orpc-spec` into a typed Dart client for `re_orpc`.
  - Generates the root client class (`Api` by default), nested router classes,
    procedure methods (`callProcedure`, `streamProcedure`), and per-procedure
    `<Procedure>Error` wrappers.
  - Maps primitives, `DateTime`, `BigInt`, `Uri`, `Set`, `Map` (`RPCMap`),
    lists, records, named and recursive `$ref` components, open string enums,
    discriminated unions, optional-nullable `({T? value})?` fields, and
    `x-re-orpc` input/output marks.
  - Emits eager validation decoders throwing `FormatException` with the
    procedure path, skips file/binary and client-stream procedures with a
    warning, and fails the build on unsupported schemas.
