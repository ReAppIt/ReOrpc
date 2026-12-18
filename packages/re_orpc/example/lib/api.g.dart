// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api.dart';

// **************************************************************************
// ORPCApiGenerator
// **************************************************************************

// coverage:ignore-file
// ignore_for_file: type=lint
// generated_from: orpc/spec.json

/// The typed oRPC client.
final class Api {
  /// Creates a client backed by [link].
  Api(ClientLink link, {List<ORPCClientInterceptor> interceptors = const []})
    : _client = ORPCClient(link, interceptors: interceptors);

  /// Creates a client backed by an existing [ORPCClient].
  const Api.client(this._client);

  final ORPCClient _client;

  /// The `errors` router.
  ApiErrors get errors => ApiErrors._(_client);

  /// The `http` router.
  ApiHttp get http => ApiHttp._(_client);

  /// The `inferred` router.
  ApiInferred get inferred => ApiInferred._(_client);

  /// The `live` router.
  ApiLive get live => ApiLive._(_client);

  /// The `retry` router.
  ApiRetry get retry => ApiRetry._(_client);

  /// The `schemas` router.
  ApiSchemas get schemas => ApiSchemas._(_client);

  /// The `streams` router.
  ApiStreams get streams => ApiStreams._(_client);

  /// The `values` router.
  ApiValues get values => ApiValues._(_client);
}

/// The `errors` router.
final class ApiErrors {
  const ApiErrors._(this._client);

  final ORPCClient _client;

  /// Calls `errors.defined`.
  Future<ErrorsDefinedOutput> defined(
    ErrorsDefinedInput input, {
    ClientOptions? options,
  }) => callProcedure<ErrorsDefinedOutput>(
    _client,
    const <String>['errors', 'defined'],
    input,
    _$decodeErrorsDefinedOutput,
    options,
  );

  /// Calls `errors.undefinedError`.
  Future<ErrorsUndefinedErrorOutput> undefinedError(
    ErrorsUndefinedErrorInput input, {
    ClientOptions? options,
  }) => callProcedure<ErrorsUndefinedErrorOutput>(
    _client,
    const <String>['errors', 'undefinedError'],
    input,
    _$decodeErrorsDefinedOutput,
    options,
  );
}

/// The `http` router.
final class ApiHttp {
  const ApiHttp._(this._client);

  final ORPCClient _client;

  /// Calls `http.getAllowed`.
  Future<HttpGetAllowedOutput> getAllowed({
    HttpGetAllowedInput? input,
    ClientOptions? options,
  }) => callProcedure<HttpGetAllowedOutput>(
    _client,
    const <String>['http', 'getAllowed'],
    input ?? _$undefined,
    _$decodeHttpGetAllowedOutput,
    options,
  );

  /// Calls `http.inspect`.
  Future<HttpInspectOutput> inspect({
    HttpInspectInput? input,
    ClientOptions? options,
  }) => callProcedure<HttpInspectOutput>(
    _client,
    const <String>['http', 'inspect'],
    input ?? _$undefined,
    _$decodeHttpInspectOutput,
    options,
  );

  /// Calls `http.postOnly`.
  Future<HttpPostOnlyOutput> postOnly(
    HttpPostOnlyInput input, {
    ClientOptions? options,
  }) => callProcedure<HttpPostOnlyOutput>(
    _client,
    const <String>['http', 'postOnly'],
    input,
    _$decodeErrorsDefinedOutput,
    options,
  );
}

/// The `inferred` router.
final class ApiInferred {
  const ApiInferred._(this._client);

  final ORPCClient _client;

  /// Calls `inferred.asyncNothing`.
  Future<Object?> asyncNothing({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['inferred', 'asyncNothing'],
    input,
    _$asAny,
    options,
  );

  /// Calls `inferred.list`.
  Future<List<TaskRecord>> list({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<List<TaskRecord>>(
    _client,
    const <String>['inferred', 'list'],
    input,
    _$decodeInferredListOutput,
    options,
  );

  /// Calls `inferred.maybeRecord`.
  Future<TaskRecord?> maybeRecord(
    InferredMaybeRecordInput input, {
    ClientOptions? options,
  }) => callProcedure<TaskRecord?>(
    _client,
    const <String>['inferred', 'maybeRecord'],
    input,
    _$decodeInferredMaybeRecordOutput,
    options,
  );

  /// Calls `inferred.money`.
  Future<Money> money(InferredMoneyInput input, {ClientOptions? options}) =>
      callProcedure<Money>(
        _client,
        const <String>['inferred', 'money'],
        input,
        _$decodeMoney,
        options,
      );

  /// Calls `inferred.record`.
  Future<TaskRecord> record({
    InferredRecordInput? input,
    ClientOptions? options,
  }) => callProcedure<TaskRecord>(
    _client,
    const <String>['inferred', 'record'],
    input ?? _$undefined,
    _$decodeTaskRecord,
    options,
  );

  /// Calls `inferred.shape`.
  Future<InferredShapeOutput> shape(
    InferredShapeInput input, {
    ClientOptions? options,
  }) => callProcedure<InferredShapeOutput>(
    _client,
    const <String>['inferred', 'shape'],
    input,
    _$decodeInferredShapeOutput,
    options,
  );

  /// Calls `inferred.unionOther`.
  Future<Object> unionOther(
    InferredUnionOtherInput input, {
    ClientOptions? options,
  }) => callProcedure<Object>(
    _client,
    const <String>['inferred', 'unionOther'],
    input,
    _$decodeInferredUnionOtherOutput,
    options,
  );

  /// Calls `inferred.unknownOut`.
  Future<Object?> unknownOut({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['inferred', 'unknownOut'],
    input,
    _$asAny,
    options,
  );
}

/// The `live` router.
final class ApiLive {
  const ApiLive._(this._client);

  final ORPCClient _client;

  /// Calls `live.bumpCounter`.
  Future<LiveBumpCounterOutput> bumpCounter(
    LiveBumpCounterInput input, {
    ClientOptions? options,
  }) => callProcedure<LiveBumpCounterOutput>(
    _client,
    const <String>['live', 'bumpCounter'],
    input,
    _$decodeLiveBumpCounterOutput,
    options,
  );

  /// Calls `live.changes`.
  ORPCStream<LiveChangesEvent, void> changes({
    Object? input = undefined,
    ClientOptions? options,
  }) => streamProcedure<LiveChangesEvent, void>(
    _client,
    const <String>['live', 'changes'],
    input,
    _$decodeLiveChangesEvent,
    _$asVoid,
    options,
  );

  /// Calls `live.getCounter`.
  Future<LiveGetCounterOutput> getCounter(
    LiveGetCounterInput input, {
    ClientOptions? options,
  }) => callProcedure<LiveGetCounterOutput>(
    _client,
    const <String>['live', 'getCounter'],
    input,
    _$decodeLiveBumpCounterOutput,
    options,
  );

  /// Calls `live.notify`.
  Future<LiveNotifyOutput> notify(
    LiveNotifyInput input, {
    ClientOptions? options,
  }) => callProcedure<LiveNotifyOutput>(
    _client,
    const <String>['live', 'notify'],
    input,
    _$decodeLiveNotifyOutput,
    options,
  );
}

/// The `retry` router.
final class ApiRetry {
  const ApiRetry._(this._client);

  final ORPCClient _client;

  /// Calls `retry.failThenSucceed`.
  Future<RetryFailThenSucceedOutput> failThenSucceed(
    RetryFailThenSucceedInput input, {
    ClientOptions? options,
  }) => callProcedure<RetryFailThenSucceedOutput>(
    _client,
    const <String>['retry', 'failThenSucceed'],
    input,
    _$decodeRetryFailThenSucceedOutput,
    options,
  );

  /// Calls `retry.retryAfter`.
  Future<RetryRetryAfterOutput> retryAfter(
    RetryRetryAfterInput input, {
    ClientOptions? options,
  }) => callProcedure<RetryRetryAfterOutput>(
    _client,
    const <String>['retry', 'retryAfter'],
    input,
    _$decodeRetryFailThenSucceedOutput,
    options,
  );

  /// Calls `retry.slow`.
  Future<RetrySlowOutput> slow(
    RetrySlowInput input, {
    ClientOptions? options,
  }) => callProcedure<RetrySlowOutput>(
    _client,
    const <String>['retry', 'slow'],
    input,
    _$decodeRetrySlowOutput,
    options,
  );
}

/// The `schemas` router.
final class ApiSchemas {
  const ApiSchemas._(this._client);

  final ORPCClient _client;

  /// Calls `schemas.anyOut`.
  Future<Object?> anyOut({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['schemas', 'anyOut'],
        input,
        _$asAny,
        options,
      );

  /// Calls `schemas.nullOut`.
  Future<void> nullOut({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<void>(
        _client,
        const <String>['schemas', 'nullOut'],
        input,
        _$asVoid,
        options,
      );

  /// Calls `schemas.nullableOut`.
  Future<Profile?> nullableOut(
    SchemasNullableOutInput input, {
    ClientOptions? options,
  }) => callProcedure<Profile?>(
    _client,
    const <String>['schemas', 'nullableOut'],
    input,
    _$decodeSchemasNullableOutOutput,
    options,
  );

  /// Calls `schemas.optionalInput`.
  Future<String> optionalInput({
    SchemasOptionalInputInput? input,
    ClientOptions? options,
  }) => callProcedure<String>(
    _client,
    const <String>['schemas', 'optionalInput'],
    input ?? _$undefined,
    _$decodeSchemasOptionalInputOutput,
    options,
  );

  /// Calls `schemas.optionalOut`.
  Future<Profile> optionalOut(
    SchemasOptionalOutInput input, {
    ClientOptions? options,
  }) => callProcedure<Profile>(
    _client,
    const <String>['schemas', 'optionalOut'],
    input,
    _$decodeProfile,
    options,
  );

  /// Calls `schemas.profile`.
  Future<Profile> profile(
    SchemasProfileInput input, {
    ClientOptions? options,
  }) => callProcedure<Profile>(
    _client,
    const <String>['schemas', 'profile'],
    input,
    _$decodeProfile,
    options,
  );

  /// Calls `schemas.tree`.
  Future<TreeNodeOutput> tree(TreeNode input, {ClientOptions? options}) =>
      callProcedure<TreeNodeOutput>(
        _client,
        const <String>['schemas', 'tree'],
        input,
        _$decodeTreeNodeOutput,
        options,
      );

  /// Calls `schemas.tupleAndRecord`.
  Future<SchemasTupleAndRecordOutput> tupleAndRecord({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<SchemasTupleAndRecordOutput>(
    _client,
    const <String>['schemas', 'tupleAndRecord'],
    input,
    _$decodeSchemasTupleAndRecordOutput,
    options,
  );

  /// Calls `schemas.undefinedOut`.
  Future<Object?> undefinedOut({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['schemas', 'undefinedOut'],
    input,
    _$asAny,
    options,
  );

  /// Calls `schemas.union`.
  Future<SchemasUnionOutput> union(
    SchemasUnionInput input, {
    ClientOptions? options,
  }) => callProcedure<SchemasUnionOutput>(
    _client,
    const <String>['schemas', 'union'],
    input,
    _$decodeSchemasUnionInput,
    options,
  );

  /// Calls `schemas.voidOut`.
  Future<Object?> voidOut({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['schemas', 'voidOut'],
    input,
    _$asAny,
    options,
  );
}

/// The `streams` router.
final class ApiStreams {
  const ApiStreams._(this._client);

  final ORPCClient _client;

  /// Calls `streams.endless`.
  ORPCStream<StreamsEndlessEvent, void> endless({
    StreamsEndlessInput? input,
    ClientOptions? options,
  }) => streamProcedure<StreamsEndlessEvent, void>(
    _client,
    const <String>['streams', 'endless'],
    input ?? _$undefined,
    _$decodeStreamsEndlessEvent,
    _$asVoid,
    options,
  );

  /// Calls `streams.resumable`.
  ORPCStream<StreamTick, StreamsResumableReturn> resumable(
    StreamsResumableInput input, {
    ClientOptions? options,
  }) => streamProcedure<StreamTick, StreamsResumableReturn>(
    _client,
    const <String>['streams', 'resumable'],
    input,
    _$decodeStreamTick,
    _$decodeStreamsResumableReturn,
    options,
  );

  /// Calls `streams.ticks`.
  ORPCStream<StreamsTicksEvent, StreamsTicksReturn> ticks({
    StreamsTicksInput? input,
    ClientOptions? options,
  }) => streamProcedure<StreamsTicksEvent, StreamsTicksReturn>(
    _client,
    const <String>['streams', 'ticks'],
    input ?? _$undefined,
    _$decodeStreamsTicksEvent,
    _$decodeStreamsTicksReturn,
    options,
  );

  /// Calls `streams.withError`.
  ORPCStream<StreamsWithErrorEvent, Object?> withError({
    StreamsWithErrorInput? input,
    ClientOptions? options,
  }) => streamProcedure<StreamsWithErrorEvent, Object?>(
    _client,
    const <String>['streams', 'withError'],
    input ?? _$undefined,
    _$decodeStreamsWithErrorEvent,
    _$asAny,
    options,
  );
}

/// The `values` router.
final class ApiValues {
  const ApiValues._(this._client);

  final ORPCClient _client;

  /// Calls `values.echo`.
  Future<Object?> echo({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['values', 'echo'],
        input,
        _$asAny,
        options,
      );

  /// Calls `values.natives`.
  Future<ValuesNativesOutput> natives(
    ValuesNativesInput input, {
    ClientOptions? options,
  }) => callProcedure<ValuesNativesOutput>(
    _client,
    const <String>['values', 'natives'],
    input,
    _$decodeValuesNativesOutput,
    options,
  );

  /// Calls `values.nothing`.
  Future<Object?> nothing({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['values', 'nothing'],
    input,
    _$asAny,
    options,
  );

  /// Calls `values.ping`.
  Future<Object?> ping({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['values', 'ping'],
        input,
        _$asAny,
        options,
      );
}

/// Typed errors for `errors.defined`.
extension type const ErrorsDefinedError(ORPCError error) implements ORPCError {
  /// Whether this error has code `CONFLICT`.
  bool get isConflict => error.defined && error.code == 'CONFLICT';

  /// The `CONFLICT` error data, or `null` if this is another error.
  ConflictData? get conflictData =>
      isConflict ? _$decodeConflictData(error.data) : null;

  /// Whether this error has code `FORBIDDEN`.
  bool get isForbidden => error.defined && error.code == 'FORBIDDEN';

  /// The `FORBIDDEN` error data, or `null`.
  Object? get forbiddenData => isForbidden ? error.data : null;

  /// Whether this error has code `NOT_FOUND`.
  bool get isNotFound => error.defined && error.code == 'NOT_FOUND';

  /// The `NOT_FOUND` error data, or `null` if this is another error.
  NotFoundData? get notFoundData =>
      isNotFound ? _$decodeNotFoundData(error.data) : null;
}

/// Open string enum `ErrorsDefinedInputCode`.
extension type const ErrorsDefinedInputCode._(String value) implements String {
  /// The `NOT_FOUND` value.
  static const notFound = ErrorsDefinedInputCode._('NOT_FOUND');

  /// The `FORBIDDEN` value.
  static const forbidden = ErrorsDefinedInputCode._('FORBIDDEN');

  /// The `CONFLICT` value.
  static const conflict = ErrorsDefinedInputCode._('CONFLICT');

  /// The `OK` value.
  static const ok = ErrorsDefinedInputCode._('OK');

  /// The values this version of the API knows.
  static const values = <ErrorsDefinedInputCode>[
    notFound,
    forbidden,
    conflict,
    ok,
  ];
}

/// `ErrorsDefinedInput` payload.
extension type ErrorsDefinedInput.fromValue(Map<String, Object?> json) {
  /// Creates a [ErrorsDefinedInput].
  ErrorsDefinedInput({required ErrorsDefinedInputCode code, String? id})
    : json = <String, Object?>{'code': code, 'id': ?id};

  /// The `code` field.
  ErrorsDefinedInputCode get code => json['code'] as ErrorsDefinedInputCode;

  /// The `id` field.
  String? get id => json['id'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ErrorsDefinedOutput` payload.
extension type ErrorsDefinedOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [ErrorsDefinedOutput].
  ErrorsDefinedOutput({required bool ok}) : json = <String, Object?>{'ok': ok};

  /// The `ok` field.
  bool get ok => json['ok'] as bool;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ConflictData` payload.
extension type ConflictData.fromValue(Map<String, Object?> json) {
  /// Creates a [ConflictData].
  ConflictData({required DateTime at, required Set<String> keys})
    : json = <String, Object?>{'at': at, 'keys': keys};

  /// The `at` field.
  DateTime get at => json['at'] as DateTime;

  /// The `keys` field.
  Set<String> get keys => (json['keys'] as Set<Object?>).cast<String>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `NotFoundData` payload.
extension type NotFoundData.fromValue(Map<String, Object?> json) {
  /// Creates a [NotFoundData].
  NotFoundData({
    required String id,
    required DateTime when,
    required BigInt score,
  }) : json = <String, Object?>{'id': id, 'when': when, 'score': score};

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `when` field.
  DateTime get when => json['when'] as DateTime;

  /// The `score` field.
  BigInt get score => json['score'] as BigInt;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ErrorsUndefinedErrorInput` payload.
extension type ErrorsUndefinedErrorInput.fromValue(Map<String, Object?> json) {
  /// Creates a [ErrorsUndefinedErrorInput].
  ErrorsUndefinedErrorInput({
    String? code,
    String? message,
    bool? includeNatives,
    bool? throwError,
  }) : json = <String, Object?>{
         'code': ?code,
         'message': ?message,
         'includeNatives': ?includeNatives,
         'throwError': ?throwError,
       };

  /// The `code` field.
  String? get code => json['code'] as String?;

  /// The `message` field.
  String? get message => json['message'] as String?;

  /// The `includeNatives` field.
  bool? get includeNatives => json['includeNatives'] as bool?;

  /// The `throwError` field.
  bool? get throwError => json['throwError'] as bool?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [ErrorsDefinedOutput].
typedef ErrorsUndefinedErrorOutput = ErrorsDefinedOutput;

/// `HttpGetAllowedInput` payload.
extension type HttpGetAllowedInput.fromValue(Map<String, Object?> json) {
  /// Creates a [HttpGetAllowedInput].
  HttpGetAllowedInput({required String message, DateTime? at})
    : json = <String, Object?>{'message': message, 'at': ?at};

  /// The `message` field.
  String get message => json['message'] as String;

  /// The `at` field.
  DateTime? get at => json['at'] as DateTime?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `HttpGetAllowedOutput` payload.
extension type HttpGetAllowedOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [HttpGetAllowedOutput].
  HttpGetAllowedOutput({
    required String method,
    required String message,
    required DateTime? at,
  }) : json = <String, Object?>{'method': method, 'message': message, 'at': at};

  /// The `method` field.
  String get method => json['method'] as String;

  /// The `message` field.
  String get message => json['message'] as String;

  /// The `at` field.
  DateTime? get at => json['at'] as DateTime?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `HttpInspectInput` payload.
extension type HttpInspectInput.fromValue(Map<String, Object?> json) {
  /// Creates a [HttpInspectInput].
  HttpInspectInput({required String tag})
    : json = <String, Object?>{'tag': tag};

  /// The `tag` field.
  String get tag => json['tag'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `HttpInspectOutput` payload.
extension type HttpInspectOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [HttpInspectOutput].
  HttpInspectOutput({
    required String method,
    required Map<String, String> headers,
    required String? tag,
  }) : json = <String, Object?>{
         'method': method,
         'headers': headers,
         'tag': tag,
       };

  /// The `method` field.
  String get method => json['method'] as String;

  /// The `headers` field.
  Map<String, String> get headers =>
      (json['headers'] as Map<String, Object?>).cast<String, String>();

  /// The `tag` field.
  String? get tag => json['tag'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [ErrorsDefinedOutput].
typedef HttpPostOnlyInput = ErrorsDefinedOutput;

/// Alias for [ErrorsDefinedOutput].
typedef HttpPostOnlyOutput = ErrorsDefinedOutput;

/// Open string enum `TaskRecordStatus`.
extension type const TaskRecordStatus._(String value) implements String {
  /// The `closed` value.
  static const closed = TaskRecordStatus._('closed');

  /// The `open` value.
  static const open = TaskRecordStatus._('open');

  /// The values this version of the API knows.
  static const values = <TaskRecordStatus>[closed, open];
}

/// `TaskRecordOwner` payload.
extension type TaskRecordOwner.fromValue(Map<String, Object?> json) {
  /// Creates a [TaskRecordOwner].
  TaskRecordOwner({required String id, required String name})
    : json = <String, Object?>{'id': id, 'name': name};

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `name` field.
  String get name => json['name'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `TaskRecord` payload.
extension type TaskRecord.fromValue(Map<String, Object?> json) {
  /// Creates a [TaskRecord].
  TaskRecord({
    required String id,
    required int position,
    required double weight,
    required bool done,
    required DateTime? due,
    String? note,
    ({String? value})? maybe,
    required List<String> tags,
    required Map<String, double> extra,
    required TaskRecordStatus status,
    required List<Object?> pair,
    required Uri homepage,
    required TaskRecordOwner owner,
  }) : json = <String, Object?>{
         'id': id,
         'position': position,
         'weight': weight,
         'done': done,
         'due': due,
         'note': ?note,
         if (maybe != null) 'maybe': maybe.value,
         'tags': tags,
         'extra': extra,
         'status': status,
         'pair': pair,
         'homepage': homepage,
         'owner': owner,
       };

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `position` field.
  int get position => json['position'] as int;

  /// The `weight` field.
  double get weight => (json['weight'] as num).toDouble();

  /// The `done` field.
  bool get done => json['done'] as bool;

  /// The `due` field.
  DateTime? get due => json['due'] as DateTime?;

  /// The `note` field.
  String? get note => json['note'] as String?;

  /// The `maybe` field.
  ({String? value})? get maybe =>
      json.containsKey('maybe') ? (value: json['maybe'] as String?) : null;

  /// The `tags` field.
  List<String> get tags => (json['tags'] as List<Object?>).cast<String>();

  /// The `extra` field.
  Map<String, double> get extra => <String, double>{
    for (final MapEntry(key: k0, value: v0)
        in (json['extra'] as Map<String, Object?>).entries)
      k0: (v0 as num).toDouble(),
  };

  /// The `status` field.
  TaskRecordStatus get status => json['status'] as TaskRecordStatus;

  /// The `pair` field.
  List<Object?> get pair => json['pair'] as List<Object?>;

  /// The `homepage` field.
  Uri get homepage => json['homepage'] as Uri;

  /// The `owner` field.
  TaskRecordOwner get owner =>
      TaskRecordOwner.fromValue(json['owner'] as Map<String, Object?>);

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `InferredMaybeRecordInput` payload.
extension type InferredMaybeRecordInput.fromValue(Map<String, Object?> json) {
  /// Creates a [InferredMaybeRecordInput].
  InferredMaybeRecordInput({required bool found})
    : json = <String, Object?>{'found': found};

  /// The `found` field.
  bool get found => json['found'] as bool;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `Money` payload.
extension type Money.fromValue(Map<String, Object?> json) {
  /// Creates a [Money].
  Money({required int cents, required String currency})
    : json = <String, Object?>{'cents': cents, 'currency': currency};

  /// The `cents` field.
  int get cents => json['cents'] as int;

  /// The `currency` field.
  String get currency => json['currency'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [Money].
typedef InferredMoneyInput = Money;

/// `InferredRecordInput` payload.
extension type InferredRecordInput.fromValue(Map<String, Object?> json) {
  /// Creates a [InferredRecordInput].
  InferredRecordInput({String? id}) : json = <String, Object?>{'id': ?id};

  /// The `id` field.
  String? get id => json['id'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Open string enum `InferredShapeInputKind`.
extension type const InferredShapeInputKind._(String value) implements String {
  /// The `circle` value.
  static const circle = InferredShapeInputKind._('circle');

  /// The `square` value.
  static const square = InferredShapeInputKind._('square');

  /// The values this version of the API knows.
  static const values = <InferredShapeInputKind>[circle, square];
}

/// `InferredShapeInput` payload.
extension type InferredShapeInput.fromValue(Map<String, Object?> json) {
  /// Creates a [InferredShapeInput].
  InferredShapeInput({required InferredShapeInputKind kind})
    : json = <String, Object?>{'kind': kind};

  /// The `kind` field.
  InferredShapeInputKind get kind => json['kind'] as InferredShapeInputKind;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Discriminated union `InferredShapeOutput`, tagged by `kind`.
extension type InferredShapeOutput.fromValue(Map<String, Object?> json) {
  /// Creates a `circle` [InferredShapeOutput].
  InferredShapeOutput.circle(InferredShapeOutputCircle value)
    : json = value.json;

  /// Creates a `square` [InferredShapeOutput].
  InferredShapeOutput.square(InferredShapeOutputSquare value)
    : json = value.json;

  /// The `kind` tag that tells the variants apart.
  String get kind => json['kind'] as String;

  /// This value as a `circle` variant, or `null`.
  InferredShapeOutputCircle? get asCircle => json['kind'] == 'circle'
      ? InferredShapeOutputCircle.fromValue(json)
      : null;

  /// This value as a `square` variant, or `null`.
  InferredShapeOutputSquare? get asSquare => json['kind'] == 'square'
      ? InferredShapeOutputSquare.fromValue(json)
      : null;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `InferredShapeOutputCircle` payload.
extension type InferredShapeOutputCircle.fromValue(Map<String, Object?> json)
    implements InferredShapeOutput {
  /// Creates a [InferredShapeOutputCircle].
  InferredShapeOutputCircle({required double radius})
    : json = <String, Object?>{'kind': 'circle', 'radius': radius};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `radius` field.
  double get radius => (json['radius'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `InferredShapeOutputSquare` payload.
extension type InferredShapeOutputSquare.fromValue(Map<String, Object?> json)
    implements InferredShapeOutput {
  /// Creates a [InferredShapeOutputSquare].
  InferredShapeOutputSquare({required double side})
    : json = <String, Object?>{'kind': 'square', 'side': side};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `side` field.
  double get side => (json['side'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `InferredUnionOtherInput` payload.
extension type InferredUnionOtherInput.fromValue(Map<String, Object?> json) {
  /// Creates a [InferredUnionOtherInput].
  InferredUnionOtherInput({required bool asNumber})
    : json = <String, Object?>{'asNumber': asNumber};

  /// The `asNumber` field.
  bool get asNumber => json['asNumber'] as bool;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `LiveBumpCounterInput` payload.
extension type LiveBumpCounterInput.fromValue(Map<String, Object?> json) {
  /// Creates a [LiveBumpCounterInput].
  LiveBumpCounterInput({required String name, int? delta, bool? notify})
    : json = <String, Object?>{
        'name': name,
        'delta': ?delta,
        'notify': ?notify,
      };

  /// The `name` field.
  String get name => json['name'] as String;

  /// The `delta` field.
  int? get delta => json['delta'] as int?;

  /// The `notify` field.
  bool? get notify => json['notify'] as bool?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `LiveBumpCounterOutput` payload.
extension type LiveBumpCounterOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [LiveBumpCounterOutput].
  LiveBumpCounterOutput({required String name, required double value})
    : json = <String, Object?>{'name': name, 'value': value};

  /// The `name` field.
  String get name => json['name'] as String;

  /// The `value` field.
  double get value => (json['value'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `LiveChangesEvent` payload.
extension type LiveChangesEvent.fromValue(Map<String, Object?> json) {
  /// Creates a [LiveChangesEvent].
  LiveChangesEvent({required List<String> namespaces})
    : json = <String, Object?>{'namespaces': namespaces};

  /// The `namespaces` field.
  List<String> get namespaces =>
      (json['namespaces'] as List<Object?>).cast<String>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `LiveGetCounterInput` payload.
extension type LiveGetCounterInput.fromValue(Map<String, Object?> json) {
  /// Creates a [LiveGetCounterInput].
  LiveGetCounterInput({required String name})
    : json = <String, Object?>{'name': name};

  /// The `name` field.
  String get name => json['name'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [LiveBumpCounterOutput].
typedef LiveGetCounterOutput = LiveBumpCounterOutput;

/// Alias for [LiveChangesEvent].
typedef LiveNotifyInput = LiveChangesEvent;

/// `LiveNotifyOutput` payload.
extension type LiveNotifyOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [LiveNotifyOutput].
  LiveNotifyOutput({required int listeners})
    : json = <String, Object?>{'listeners': listeners};

  /// The `listeners` field.
  int get listeners => json['listeners'] as int;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `RetryFailThenSucceedInput` payload.
extension type RetryFailThenSucceedInput.fromValue(Map<String, Object?> json) {
  /// Creates a [RetryFailThenSucceedInput].
  RetryFailThenSucceedInput({
    required String key,
    required int failCount,
    String? code,
  }) : json = <String, Object?>{
         'key': key,
         'failCount': failCount,
         'code': ?code,
       };

  /// The `key` field.
  String get key => json['key'] as String;

  /// The `failCount` field.
  int get failCount => json['failCount'] as int;

  /// The `code` field.
  String? get code => json['code'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `RetryFailThenSucceedOutput` payload.
extension type RetryFailThenSucceedOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [RetryFailThenSucceedOutput].
  RetryFailThenSucceedOutput({required String key, required double attempts})
    : json = <String, Object?>{'key': key, 'attempts': attempts};

  /// The `key` field.
  String get key => json['key'] as String;

  /// The `attempts` field.
  double get attempts => (json['attempts'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Open string enum `RetryRetryAfterInputStatus`.
extension type const RetryRetryAfterInputStatus._(String value)
    implements String {
  /// The `TOO_MANY_REQUESTS` value.
  static const tooManyRequests = RetryRetryAfterInputStatus._(
    'TOO_MANY_REQUESTS',
  );

  /// The `SERVICE_UNAVAILABLE` value.
  static const serviceUnavailable = RetryRetryAfterInputStatus._(
    'SERVICE_UNAVAILABLE',
  );

  /// The `INTERNAL_SERVER_ERROR` value.
  static const internalServerError = RetryRetryAfterInputStatus._(
    'INTERNAL_SERVER_ERROR',
  );

  /// The values this version of the API knows.
  static const values = <RetryRetryAfterInputStatus>[
    tooManyRequests,
    serviceUnavailable,
    internalServerError,
  ];
}

/// `RetryRetryAfterInput` payload.
extension type RetryRetryAfterInput.fromValue(Map<String, Object?> json) {
  /// Creates a [RetryRetryAfterInput].
  RetryRetryAfterInput({
    required String key,
    int? failCount,
    RetryRetryAfterInputStatus? status,
    String? retryAfter,
  }) : json = <String, Object?>{
         'key': key,
         'failCount': ?failCount,
         'status': ?status,
         'retryAfter': ?retryAfter,
       };

  /// The `key` field.
  String get key => json['key'] as String;

  /// The `failCount` field.
  int? get failCount => json['failCount'] as int?;

  /// The `status` field.
  RetryRetryAfterInputStatus? get status =>
      json['status'] as RetryRetryAfterInputStatus?;

  /// The `retryAfter` field.
  String? get retryAfter => json['retryAfter'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [RetryFailThenSucceedOutput].
typedef RetryRetryAfterOutput = RetryFailThenSucceedOutput;

/// `RetrySlowInput` payload.
extension type RetrySlowInput.fromValue(Map<String, Object?> json) {
  /// Creates a [RetrySlowInput].
  RetrySlowInput({required int delayMs})
    : json = <String, Object?>{'delayMs': delayMs};

  /// The `delayMs` field.
  int get delayMs => json['delayMs'] as int;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `RetrySlowOutput` payload.
extension type RetrySlowOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [RetrySlowOutput].
  RetrySlowOutput({required double waitedMs})
    : json = <String, Object?>{'waitedMs': waitedMs};

  /// The `waitedMs` field.
  double get waitedMs => (json['waitedMs'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `SchemasNullableOutInput` payload.
extension type SchemasNullableOutInput.fromValue(Map<String, Object?> json) {
  /// Creates a [SchemasNullableOutInput].
  SchemasNullableOutInput({required bool present})
    : json = <String, Object?>{'present': present};

  /// The `present` field.
  bool get present => json['present'] as bool;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Open string enum `ProfileRole`.
extension type const ProfileRole._(String value) implements String {
  /// The `admin` value.
  static const admin = ProfileRole._('admin');

  /// The `member` value.
  static const member = ProfileRole._('member');

  /// The values this version of the API knows.
  static const values = <ProfileRole>[admin, member];
}

/// `Profile` payload.
extension type Profile.fromValue(Map<String, Object?> json) {
  /// Creates a [Profile].
  Profile({
    required String id,
    required String name,
    required ProfileRole role,
    required DateTime createdAt,
    required BigInt score,
    required Set<String> tags,
    ({String? value})? nick,
    required double rating,
    required int age,
    required bool active,
    required Map<String, double> weights,
    required Map<String, DateTime> milestones,
  }) : json = <String, Object?>{
         'id': id,
         'name': name,
         'role': role,
         'createdAt': createdAt,
         'score': score,
         'tags': tags,
         if (nick != null) 'nick': nick.value,
         'rating': rating,
         'age': age,
         'active': active,
         'weights': weights,
         'milestones': RPCMap(milestones),
       };

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `name` field.
  String get name => json['name'] as String;

  /// The `role` field.
  ProfileRole get role => json['role'] as ProfileRole;

  /// The `createdAt` field.
  DateTime get createdAt => json['createdAt'] as DateTime;

  /// The `score` field.
  BigInt get score => json['score'] as BigInt;

  /// The `tags` field.
  Set<String> get tags => (json['tags'] as Set<Object?>).cast<String>();

  /// The `nick` field.
  ({String? value})? get nick =>
      json.containsKey('nick') ? (value: json['nick'] as String?) : null;

  /// The `rating` field.
  double get rating => (json['rating'] as num).toDouble();

  /// The `age` field.
  int get age => json['age'] as int;

  /// The `active` field.
  bool get active => json['active'] as bool;

  /// The `weights` field.
  Map<String, double> get weights => <String, double>{
    for (final MapEntry(key: k0, value: v0)
        in (json['weights'] as Map<String, Object?>).entries)
      k0: (v0 as num).toDouble(),
  };

  /// The `milestones` field.
  Map<String, DateTime> get milestones =>
      (json['milestones'] as RPCMap<Object?, Object?>).cast<String, DateTime>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `SchemasOptionalInputInput` payload.
extension type SchemasOptionalInputInput.fromValue(Map<String, Object?> json) {
  /// Creates a [SchemasOptionalInputInput].
  SchemasOptionalInputInput({required String label})
    : json = <String, Object?>{'label': label};

  /// The `label` field.
  String get label => json['label'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [SchemasNullableOutInput].
typedef SchemasOptionalOutInput = SchemasNullableOutInput;

/// `SchemasProfileInput` payload.
extension type SchemasProfileInput.fromValue(Map<String, Object?> json) {
  /// Creates a [SchemasProfileInput].
  SchemasProfileInput({required String id, DateTime? since})
    : json = <String, Object?>{'id': id, 'since': ?since};

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `since` field.
  DateTime? get since => json['since'] as DateTime?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `TreeNode` payload.
extension type TreeNode.fromValue(Map<String, Object?> json) {
  /// Creates a [TreeNode].
  TreeNode({required String id, required List<TreeNode> children})
    : json = <String, Object?>{'id': id, 'children': children};

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `children` field.
  List<TreeNode> get children =>
      (json['children'] as List<Object?>).cast<TreeNode>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `TreeNodeOutput` payload.
extension type TreeNodeOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [TreeNodeOutput].
  TreeNodeOutput({required String id, required List<TreeNodeOutput> children})
    : json = <String, Object?>{'id': id, 'children': children};

  /// The `id` field.
  String get id => json['id'] as String;

  /// The `children` field.
  List<TreeNodeOutput> get children =>
      (json['children'] as List<Object?>).cast<TreeNodeOutput>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `SchemasTupleAndRecordOutput` payload.
extension type SchemasTupleAndRecordOutput.fromValue(
  Map<String, Object?> json
) {
  /// Creates a [SchemasTupleAndRecordOutput].
  SchemasTupleAndRecordOutput({
    required List<Object?> pair,
    required Map<String, double> scores,
    required List<double> values,
  }) : json = <String, Object?>{
         'pair': pair,
         'scores': scores,
         'values': values,
       };

  /// The `pair` field.
  List<Object?> get pair => json['pair'] as List<Object?>;

  /// The `scores` field.
  Map<String, double> get scores => <String, double>{
    for (final MapEntry(key: k0, value: v0)
        in (json['scores'] as Map<String, Object?>).entries)
      k0: (v0 as num).toDouble(),
  };

  /// The `values` field.
  List<double> get values => <double>[
    for (final e0 in json['values'] as List<Object?>) (e0 as num).toDouble(),
  ];

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Discriminated union `SchemasUnionInput`, tagged by `kind`.
extension type SchemasUnionInput.fromValue(Map<String, Object?> json) {
  /// Creates a `text` [SchemasUnionInput].
  SchemasUnionInput.text(SchemasUnionInputText value) : json = value.json;

  /// Creates a `metric` [SchemasUnionInput].
  SchemasUnionInput.metric(SchemasUnionInputMetric value) : json = value.json;

  /// The `kind` tag that tells the variants apart.
  String get kind => json['kind'] as String;

  /// This value as a `text` variant, or `null`.
  SchemasUnionInputText? get asText =>
      json['kind'] == 'text' ? SchemasUnionInputText.fromValue(json) : null;

  /// This value as a `metric` variant, or `null`.
  SchemasUnionInputMetric? get asMetric =>
      json['kind'] == 'metric' ? SchemasUnionInputMetric.fromValue(json) : null;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `SchemasUnionInputText` payload.
extension type SchemasUnionInputText.fromValue(Map<String, Object?> json)
    implements SchemasUnionInput {
  /// Creates a [SchemasUnionInputText].
  SchemasUnionInputText({required String body})
    : json = <String, Object?>{'kind': 'text', 'body': body};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `body` field.
  String get body => json['body'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `SchemasUnionInputMetric` payload.
extension type SchemasUnionInputMetric.fromValue(Map<String, Object?> json)
    implements SchemasUnionInput {
  /// Creates a [SchemasUnionInputMetric].
  SchemasUnionInputMetric({required double value})
    : json = <String, Object?>{'kind': 'metric', 'value': value};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `value` field.
  double get value => (json['value'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [SchemasUnionInput].
typedef SchemasUnionOutput = SchemasUnionInput;

/// `StreamsEndlessInput` payload.
extension type StreamsEndlessInput.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsEndlessInput].
  StreamsEndlessInput({int? intervalMs})
    : json = <String, Object?>{'intervalMs': ?intervalMs};

  /// The `intervalMs` field.
  int? get intervalMs => json['intervalMs'] as int?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsEndlessEvent` payload.
extension type StreamsEndlessEvent.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsEndlessEvent].
  StreamsEndlessEvent({required double seq})
    : json = <String, Object?>{'seq': seq};

  /// The `seq` field.
  double get seq => (json['seq'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsResumableInput` payload.
extension type StreamsResumableInput.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsResumableInput].
  StreamsResumableInput({
    required String key,
    int? total,
    int? failAfter,
    int? retryMs,
  }) : json = <String, Object?>{
         'key': key,
         'total': ?total,
         'failAfter': ?failAfter,
         'retryMs': ?retryMs,
       };

  /// The `key` field.
  String get key => json['key'] as String;

  /// The `total` field.
  int? get total => json['total'] as int?;

  /// The `failAfter` field.
  int? get failAfter => json['failAfter'] as int?;

  /// The `retryMs` field.
  int? get retryMs => json['retryMs'] as int?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamTick` payload.
extension type StreamTick.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamTick].
  StreamTick({required int seq, required DateTime at})
    : json = <String, Object?>{'seq': seq, 'at': at};

  /// The `seq` field.
  int get seq => json['seq'] as int;

  /// The `at` field.
  DateTime get at => json['at'] as DateTime;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsResumableReturn` payload.
extension type StreamsResumableReturn.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsResumableReturn].
  StreamsResumableReturn({
    required String? resumedFrom,
    required double delivered,
  }) : json = <String, Object?>{
         'resumedFrom': resumedFrom,
         'delivered': delivered,
       };

  /// The `resumedFrom` field.
  String? get resumedFrom => json['resumedFrom'] as String?;

  /// The `delivered` field.
  double get delivered => (json['delivered'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsTicksInput` payload.
extension type StreamsTicksInput.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsTicksInput].
  StreamsTicksInput({int? count, int? delayMs, int? retryMs})
    : json = <String, Object?>{
        'count': ?count,
        'delayMs': ?delayMs,
        'retryMs': ?retryMs,
      };

  /// The `count` field.
  int? get count => json['count'] as int?;

  /// The `delayMs` field.
  int? get delayMs => json['delayMs'] as int?;

  /// The `retryMs` field.
  int? get retryMs => json['retryMs'] as int?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsTicksEvent` payload.
extension type StreamsTicksEvent.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsTicksEvent].
  StreamsTicksEvent({required int n, required DateTime at})
    : json = <String, Object?>{'n': n, 'at': at};

  /// The `n` field.
  int get n => json['n'] as int;

  /// The `at` field.
  DateTime get at => json['at'] as DateTime;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsTicksReturn` payload.
extension type StreamsTicksReturn.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsTicksReturn].
  StreamsTicksReturn({required int total})
    : json = <String, Object?>{'total': total};

  /// The `total` field.
  int get total => json['total'] as int;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsWithErrorInput` payload.
extension type StreamsWithErrorInput.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsWithErrorInput].
  StreamsWithErrorInput({int? yieldBeforeError, String? code})
    : json = <String, Object?>{
        'yieldBeforeError': ?yieldBeforeError,
        'code': ?code,
      };

  /// The `yieldBeforeError` field.
  int? get yieldBeforeError => json['yieldBeforeError'] as int?;

  /// The `code` field.
  String? get code => json['code'] as String?;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `StreamsWithErrorEvent` payload.
extension type StreamsWithErrorEvent.fromValue(Map<String, Object?> json) {
  /// Creates a [StreamsWithErrorEvent].
  StreamsWithErrorEvent({required int n}) : json = <String, Object?>{'n': n};

  /// The `n` field.
  int get n => json['n'] as int;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ValuesNativesInput` payload.
extension type ValuesNativesInput.fromValue(Map<String, Object?> json) {
  /// Creates a [ValuesNativesInput].
  ValuesNativesInput({
    required BigInt count,
    required DateTime when,
    required Set<String> tags,
    required Map<String, DateTime> lookup,
  }) : json = <String, Object?>{
         'count': count,
         'when': when,
         'tags': tags,
         'lookup': RPCMap(lookup),
       };

  /// The `count` field.
  BigInt get count => json['count'] as BigInt;

  /// The `when` field.
  DateTime get when => json['when'] as DateTime;

  /// The `tags` field.
  Set<String> get tags => (json['tags'] as Set<Object?>).cast<String>();

  /// The `lookup` field.
  Map<String, DateTime> get lookup =>
      (json['lookup'] as RPCMap<Object?, Object?>).cast<String, DateTime>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ValuesNativesOutputNested` payload.
extension type ValuesNativesOutputNested.fromValue(Map<String, Object?> json) {
  /// Creates a [ValuesNativesOutputNested].
  ValuesNativesOutputNested({
    required Set<DateTime> dates,
    required Map<BigInt, Uri> byId,
  }) : json = <String, Object?>{'dates': dates, 'byId': RPCMap(byId)};

  /// The `dates` field.
  Set<DateTime> get dates => (json['dates'] as Set<Object?>).cast<DateTime>();

  /// The `byId` field.
  Map<BigInt, Uri> get byId =>
      (json['byId'] as RPCMap<Object?, Object?>).cast<BigInt, Uri>();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `ValuesNativesOutput` payload.
extension type ValuesNativesOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [ValuesNativesOutput].
  ValuesNativesOutput({
    required BigInt count,
    required DateTime when,
    required Set<String> tags,
    required Map<String, DateTime> lookup,
    required Uri url,
    required double nan,
    required double inf,
    required double negInf,
    required ValuesNativesOutputNested nested,
  }) : json = <String, Object?>{
         'count': count,
         'when': when,
         'tags': tags,
         'lookup': RPCMap(lookup),
         'url': url,
         'nan': nan,
         'inf': inf,
         'negInf': negInf,
         'nested': nested,
       };

  /// The `count` field.
  BigInt get count => json['count'] as BigInt;

  /// The `when` field.
  DateTime get when => json['when'] as DateTime;

  /// The `tags` field.
  Set<String> get tags => (json['tags'] as Set<Object?>).cast<String>();

  /// The `lookup` field.
  Map<String, DateTime> get lookup =>
      (json['lookup'] as RPCMap<Object?, Object?>).cast<String, DateTime>();

  /// The `url` field.
  Uri get url => json['url'] as Uri;

  /// The `nan` field.
  double get nan => (json['nan'] as num).toDouble();

  /// The `inf` field.
  double get inf => (json['inf'] as num).toDouble();

  /// The `negInf` field.
  double get negInf => (json['negInf'] as num).toDouble();

  /// The `nested` field.
  ValuesNativesOutputNested get nested => ValuesNativesOutputNested.fromValue(
    json['nested'] as Map<String, Object?>,
  );

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

const Object _$undefined = undefined;

List<TaskRecord> _$decodeInferredListOutput(Object? value) => <TaskRecord>[
  for (final e0 in _$asList(value, 'inferred.list')) _$decodeTaskRecord(e0),
];

TaskRecord? _$decodeInferredMaybeRecordOutput(Object? value) =>
    value == null ? null : _$decodeTaskRecord(value);

Object _$decodeInferredUnionOtherOutput(Object? value) =>
    _$asObject(value, 'inferred.unionOther');

Profile? _$decodeSchemasNullableOutOutput(Object? value) =>
    value == null ? null : _$decodeProfile(value);

String _$decodeSchemasOptionalInputOutput(Object? value) =>
    _$asString(value, 'schemas.optionalInput');

ErrorsDefinedOutput _$decodeErrorsDefinedOutput(Object? value) {
  final map = _$asMap(value, 'ErrorsDefinedOutput');
  _$asBool(map['ok'], 'ErrorsDefinedOutput.ok');
  return ErrorsDefinedOutput.fromValue(map);
}

ConflictData _$decodeConflictData(Object? value) {
  final map = _$asMap(value, 'ConflictData');
  _$asDateTime(map['at'], 'ConflictData.at');
  for (final e0 in _$asSet(map['keys'], 'ConflictData.keys')) {
    _$asString(e0, 'ConflictData.keys[]');
  }
  return ConflictData.fromValue(map);
}

NotFoundData _$decodeNotFoundData(Object? value) {
  final map = _$asMap(value, 'NotFoundData');
  _$asString(map['id'], 'NotFoundData.id');
  _$asDateTime(map['when'], 'NotFoundData.when');
  _$asBigInt(map['score'], 'NotFoundData.score');
  return NotFoundData.fromValue(map);
}

HttpGetAllowedOutput _$decodeHttpGetAllowedOutput(Object? value) {
  final map = _$asMap(value, 'HttpGetAllowedOutput');
  _$asString(map['method'], 'HttpGetAllowedOutput.method');
  _$asString(map['message'], 'HttpGetAllowedOutput.message');
  if (map['at'] case final n0?) {
    _$asDateTime(n0, 'HttpGetAllowedOutput.at');
  }
  return HttpGetAllowedOutput.fromValue(map);
}

HttpInspectOutput _$decodeHttpInspectOutput(Object? value) {
  final map = _$asMap(value, 'HttpInspectOutput');
  _$asString(map['method'], 'HttpInspectOutput.method');
  for (final MapEntry(value: v0) in _$asMap(
    map['headers'],
    'HttpInspectOutput.headers',
  ).entries) {
    _$asString(v0, 'HttpInspectOutput.headers.*');
  }
  if (map['tag'] case final n0?) {
    _$asString(n0, 'HttpInspectOutput.tag');
  }
  return HttpInspectOutput.fromValue(map);
}

TaskRecord _$decodeTaskRecord(Object? value) {
  final map = _$asMap(value, 'TaskRecord');
  _$asString(map['id'], 'TaskRecord.id');
  _$asInt(map['position'], 'TaskRecord.position');
  _$asDouble(map['weight'], 'TaskRecord.weight');
  _$asBool(map['done'], 'TaskRecord.done');
  if (map['due'] case final n0?) {
    _$asDateTime(n0, 'TaskRecord.due');
  }
  if (map['note'] case final n0?) {
    _$asString(n0, 'TaskRecord.note');
  }
  if (map['maybe'] case final n0?) {
    _$asString(n0, 'TaskRecord.maybe');
  }
  for (final e0 in _$asList(map['tags'], 'TaskRecord.tags')) {
    _$asString(e0, 'TaskRecord.tags[]');
  }
  for (final MapEntry(value: v0) in _$asMap(
    map['extra'],
    'TaskRecord.extra',
  ).entries) {
    _$asDouble(v0, 'TaskRecord.extra.*');
  }
  _$asString(map['status'], 'TaskRecord.status');
  _$asList(map['pair'], 'TaskRecord.pair');
  _$asUri(map['homepage'], 'TaskRecord.homepage');
  _$decodeTaskRecordOwner(map['owner']);
  return TaskRecord.fromValue(map);
}

Money _$decodeMoney(Object? value) {
  final map = _$asMap(value, 'Money');
  _$asInt(map['cents'], 'Money.cents');
  _$asString(map['currency'], 'Money.currency');
  return Money.fromValue(map);
}

InferredShapeOutput _$decodeInferredShapeOutput(Object? value) {
  final map = _$asMap(value, 'InferredShapeOutput');
  final tag = _$asString(map['kind'], 'InferredShapeOutput.kind');
  switch (tag) {
    case 'circle':
      _$decodeInferredShapeOutputCircle(map);
    case 'square':
      _$decodeInferredShapeOutputSquare(map);
    default:
      throw FormatException('Unexpected InferredShapeOutput.kind: $tag');
  }
  return InferredShapeOutput.fromValue(map);
}

LiveBumpCounterOutput _$decodeLiveBumpCounterOutput(Object? value) {
  final map = _$asMap(value, 'LiveBumpCounterOutput');
  _$asString(map['name'], 'LiveBumpCounterOutput.name');
  _$asDouble(map['value'], 'LiveBumpCounterOutput.value');
  return LiveBumpCounterOutput.fromValue(map);
}

LiveChangesEvent _$decodeLiveChangesEvent(Object? value) {
  final map = _$asMap(value, 'LiveChangesEvent');
  for (final e0 in _$asList(map['namespaces'], 'LiveChangesEvent.namespaces')) {
    _$asString(e0, 'LiveChangesEvent.namespaces[]');
  }
  return LiveChangesEvent.fromValue(map);
}

LiveNotifyOutput _$decodeLiveNotifyOutput(Object? value) {
  final map = _$asMap(value, 'LiveNotifyOutput');
  _$asInt(map['listeners'], 'LiveNotifyOutput.listeners');
  return LiveNotifyOutput.fromValue(map);
}

RetryFailThenSucceedOutput _$decodeRetryFailThenSucceedOutput(Object? value) {
  final map = _$asMap(value, 'RetryFailThenSucceedOutput');
  _$asString(map['key'], 'RetryFailThenSucceedOutput.key');
  _$asDouble(map['attempts'], 'RetryFailThenSucceedOutput.attempts');
  return RetryFailThenSucceedOutput.fromValue(map);
}

RetrySlowOutput _$decodeRetrySlowOutput(Object? value) {
  final map = _$asMap(value, 'RetrySlowOutput');
  _$asDouble(map['waitedMs'], 'RetrySlowOutput.waitedMs');
  return RetrySlowOutput.fromValue(map);
}

Profile _$decodeProfile(Object? value) {
  final map = _$asMap(value, 'Profile');
  _$asString(map['id'], 'Profile.id');
  _$asString(map['name'], 'Profile.name');
  _$asString(map['role'], 'Profile.role');
  _$asDateTime(map['createdAt'], 'Profile.createdAt');
  _$asBigInt(map['score'], 'Profile.score');
  for (final e0 in _$asSet(map['tags'], 'Profile.tags')) {
    _$asString(e0, 'Profile.tags[]');
  }
  if (map['nick'] case final n0?) {
    _$asString(n0, 'Profile.nick');
  }
  _$asDouble(map['rating'], 'Profile.rating');
  _$asInt(map['age'], 'Profile.age');
  _$asBool(map['active'], 'Profile.active');
  for (final MapEntry(value: v0) in _$asMap(
    map['weights'],
    'Profile.weights',
  ).entries) {
    _$asDouble(v0, 'Profile.weights.*');
  }
  for (final MapEntry(key: k0, value: v0) in _$asRpcMap(
    map['milestones'],
    'Profile.milestones',
  ).entries) {
    _$asString(k0, 'Profile.milestones.key');
    _$asDateTime(v0, 'Profile.milestones.value');
  }
  return Profile.fromValue(map);
}

TreeNodeOutput _$decodeTreeNodeOutput(Object? value) {
  final map = _$asMap(value, 'TreeNodeOutput');
  _$asString(map['id'], 'TreeNodeOutput.id');
  for (final e0 in _$asList(map['children'], 'TreeNodeOutput.children')) {
    _$decodeTreeNodeOutput(e0);
  }
  return TreeNodeOutput.fromValue(map);
}

SchemasTupleAndRecordOutput _$decodeSchemasTupleAndRecordOutput(Object? value) {
  final map = _$asMap(value, 'SchemasTupleAndRecordOutput');
  _$asList(map['pair'], 'SchemasTupleAndRecordOutput.pair');
  for (final MapEntry(value: v0) in _$asMap(
    map['scores'],
    'SchemasTupleAndRecordOutput.scores',
  ).entries) {
    _$asDouble(v0, 'SchemasTupleAndRecordOutput.scores.*');
  }
  for (final e0 in _$asList(
    map['values'],
    'SchemasTupleAndRecordOutput.values',
  )) {
    _$asDouble(e0, 'SchemasTupleAndRecordOutput.values[]');
  }
  return SchemasTupleAndRecordOutput.fromValue(map);
}

SchemasUnionInput _$decodeSchemasUnionInput(Object? value) {
  final map = _$asMap(value, 'SchemasUnionInput');
  final tag = _$asString(map['kind'], 'SchemasUnionInput.kind');
  switch (tag) {
    case 'text':
      _$decodeSchemasUnionInputText(map);
    case 'metric':
      _$decodeSchemasUnionInputMetric(map);
    default:
      throw FormatException('Unexpected SchemasUnionInput.kind: $tag');
  }
  return SchemasUnionInput.fromValue(map);
}

StreamsEndlessEvent _$decodeStreamsEndlessEvent(Object? value) {
  final map = _$asMap(value, 'StreamsEndlessEvent');
  _$asDouble(map['seq'], 'StreamsEndlessEvent.seq');
  return StreamsEndlessEvent.fromValue(map);
}

StreamTick _$decodeStreamTick(Object? value) {
  final map = _$asMap(value, 'StreamTick');
  _$asInt(map['seq'], 'StreamTick.seq');
  _$asDateTime(map['at'], 'StreamTick.at');
  return StreamTick.fromValue(map);
}

StreamsResumableReturn _$decodeStreamsResumableReturn(Object? value) {
  final map = _$asMap(value, 'StreamsResumableReturn');
  if (map['resumedFrom'] case final n0?) {
    _$asString(n0, 'StreamsResumableReturn.resumedFrom');
  }
  _$asDouble(map['delivered'], 'StreamsResumableReturn.delivered');
  return StreamsResumableReturn.fromValue(map);
}

StreamsTicksEvent _$decodeStreamsTicksEvent(Object? value) {
  final map = _$asMap(value, 'StreamsTicksEvent');
  _$asInt(map['n'], 'StreamsTicksEvent.n');
  _$asDateTime(map['at'], 'StreamsTicksEvent.at');
  return StreamsTicksEvent.fromValue(map);
}

StreamsTicksReturn _$decodeStreamsTicksReturn(Object? value) {
  final map = _$asMap(value, 'StreamsTicksReturn');
  _$asInt(map['total'], 'StreamsTicksReturn.total');
  return StreamsTicksReturn.fromValue(map);
}

StreamsWithErrorEvent _$decodeStreamsWithErrorEvent(Object? value) {
  final map = _$asMap(value, 'StreamsWithErrorEvent');
  _$asInt(map['n'], 'StreamsWithErrorEvent.n');
  return StreamsWithErrorEvent.fromValue(map);
}

ValuesNativesOutput _$decodeValuesNativesOutput(Object? value) {
  final map = _$asMap(value, 'ValuesNativesOutput');
  _$asBigInt(map['count'], 'ValuesNativesOutput.count');
  _$asDateTime(map['when'], 'ValuesNativesOutput.when');
  for (final e0 in _$asSet(map['tags'], 'ValuesNativesOutput.tags')) {
    _$asString(e0, 'ValuesNativesOutput.tags[]');
  }
  for (final MapEntry(key: k0, value: v0) in _$asRpcMap(
    map['lookup'],
    'ValuesNativesOutput.lookup',
  ).entries) {
    _$asString(k0, 'ValuesNativesOutput.lookup.key');
    _$asDateTime(v0, 'ValuesNativesOutput.lookup.value');
  }
  _$asUri(map['url'], 'ValuesNativesOutput.url');
  _$asDouble(map['nan'], 'ValuesNativesOutput.nan');
  _$asDouble(map['inf'], 'ValuesNativesOutput.inf');
  _$asDouble(map['negInf'], 'ValuesNativesOutput.negInf');
  _$decodeValuesNativesOutputNested(map['nested']);
  return ValuesNativesOutput.fromValue(map);
}

TaskRecordOwner _$decodeTaskRecordOwner(Object? value) {
  final map = _$asMap(value, 'TaskRecordOwner');
  _$asString(map['id'], 'TaskRecordOwner.id');
  _$asString(map['name'], 'TaskRecordOwner.name');
  return TaskRecordOwner.fromValue(map);
}

InferredShapeOutputCircle _$decodeInferredShapeOutputCircle(Object? value) {
  final map = _$asMap(value, 'InferredShapeOutputCircle');
  if (_$asString(map['kind'], 'InferredShapeOutputCircle.kind') != 'circle') {
    throw const FormatException(
      'Expected \'circle\' at InferredShapeOutputCircle.kind',
    );
  }
  _$asDouble(map['radius'], 'InferredShapeOutputCircle.radius');
  return InferredShapeOutputCircle.fromValue(map);
}

InferredShapeOutputSquare _$decodeInferredShapeOutputSquare(Object? value) {
  final map = _$asMap(value, 'InferredShapeOutputSquare');
  if (_$asString(map['kind'], 'InferredShapeOutputSquare.kind') != 'square') {
    throw const FormatException(
      'Expected \'square\' at InferredShapeOutputSquare.kind',
    );
  }
  _$asDouble(map['side'], 'InferredShapeOutputSquare.side');
  return InferredShapeOutputSquare.fromValue(map);
}

SchemasUnionInputText _$decodeSchemasUnionInputText(Object? value) {
  final map = _$asMap(value, 'SchemasUnionInputText');
  if (_$asString(map['kind'], 'SchemasUnionInputText.kind') != 'text') {
    throw const FormatException(
      'Expected \'text\' at SchemasUnionInputText.kind',
    );
  }
  _$asString(map['body'], 'SchemasUnionInputText.body');
  return SchemasUnionInputText.fromValue(map);
}

SchemasUnionInputMetric _$decodeSchemasUnionInputMetric(Object? value) {
  final map = _$asMap(value, 'SchemasUnionInputMetric');
  if (_$asString(map['kind'], 'SchemasUnionInputMetric.kind') != 'metric') {
    throw const FormatException(
      'Expected \'metric\' at SchemasUnionInputMetric.kind',
    );
  }
  _$asDouble(map['value'], 'SchemasUnionInputMetric.value');
  return SchemasUnionInputMetric.fromValue(map);
}

ValuesNativesOutputNested _$decodeValuesNativesOutputNested(Object? value) {
  final map = _$asMap(value, 'ValuesNativesOutputNested');
  for (final e0 in _$asSet(map['dates'], 'ValuesNativesOutputNested.dates')) {
    _$asDateTime(e0, 'ValuesNativesOutputNested.dates[]');
  }
  for (final MapEntry(key: k0, value: v0) in _$asRpcMap(
    map['byId'],
    'ValuesNativesOutputNested.byId',
  ).entries) {
    _$asBigInt(k0, 'ValuesNativesOutputNested.byId.key');
    _$asUri(v0, 'ValuesNativesOutputNested.byId.value');
  }
  return ValuesNativesOutputNested.fromValue(map);
}

Object? _$asAny(Object? value) => value;

void _$asVoid(Object? _) {}

String _$asString(Object? value, String path) =>
    value is String ? value : throw FormatException('Expected String at $path');

bool _$asBool(Object? value, String path) =>
    value is bool ? value : throw FormatException('Expected bool at $path');

int _$asInt(Object? value, String path) =>
    value is int ? value : throw FormatException('Expected int at $path');

double _$asDouble(Object? value, String path) => value is num
    ? value.toDouble()
    : throw FormatException('Expected double at $path');

DateTime _$asDateTime(Object? value, String path) => value is DateTime
    ? value
    : throw FormatException('Expected DateTime at $path');

BigInt _$asBigInt(Object? value, String path) =>
    value is BigInt ? value : throw FormatException('Expected BigInt at $path');

Uri _$asUri(Object? value, String path) =>
    value is Uri ? value : throw FormatException('Expected Uri at $path');

Object _$asObject(Object? value, String path) =>
    value != null ? value : throw FormatException('Expected Object at $path');

List<Object?> _$asList(Object? value, String path) => value is List<Object?>
    ? value
    : throw FormatException('Expected List at $path');

Set<Object?> _$asSet(Object? value, String path) => value is Set<Object?>
    ? value
    : throw FormatException('Expected Set at $path');

Map<String, Object?> _$asMap(Object? value, String path) =>
    value is Map<String, Object?>
    ? value
    : throw FormatException('Expected Map at $path');

RPCMap<Object?, Object?> _$asRpcMap(Object? value, String path) =>
    value is RPCMap<Object?, Object?>
    ? value
    : throw FormatException('Expected RPCMap at $path');
