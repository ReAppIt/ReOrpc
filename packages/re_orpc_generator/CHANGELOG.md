## 0.1.0

- Initial release: `build_runner` generator for `@ORPCApi` that turns the
  OpenAPI 3.2 JSON written by the `OpenAPIGenerator` of oRPC `2.0.1` or later
  into a typed Dart client for `re_orpc`.
  - Generates the root client class (`Api` by default), nested router classes,
    procedure methods (`callProcedure`, `streamProcedure`), and per-procedure
    `<Procedure>Error` wrappers.
  - Maps primitives, `DateTime`, `BigInt`, `Uri`, `Set`, `Map` (`RPCMap`),
    lists, records, named and recursive `$ref` components, open string enums,
    discriminated unions, optional-nullable `({T? value})?` fields, empty
    outputs (`Future<Object?>`), and no-body inputs (`Object? input = undefined`).
  - Emits eager validation decoders throwing `FormatException` with the
    procedure path, skips non-default-route, file/binary, and client-stream
    operations with a warning, and fails the build on unsupported schemas.
