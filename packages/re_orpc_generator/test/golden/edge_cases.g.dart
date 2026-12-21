// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'edge_cases.dart';

// coverage:ignore-file
// ignore_for_file: type=lint
// generated_from: edge_cases.json

/// The typed oRPC client.
final class EdgeApi {
  /// Creates a client backed by [link].
  EdgeApi(
    ClientLink link, {
    List<ORPCClientInterceptor> interceptors = const [],
  }) : _client = ORPCClient(link, interceptors: interceptors);

  /// Creates a client backed by an existing [ORPCClient].
  const EdgeApi.client(this._client);

  final ORPCClient _client;

  /// The `2fa` router.
  EdgeApi$2fa get $2fa => EdgeApi$2fa._(_client);

  /// The `a` router.
  EdgeApiA get a => EdgeApiA._(_client);

  /// The `a.b` router.
  EdgeApiAB get aB => EdgeApiAB._(_client);

  /// The `b` router.
  EdgeApiB get b => EdgeApiB._(_client);

  /// The `c` router.
  EdgeApiC get c => EdgeApiC._(_client);

  /// The `caf` router.
  EdgeApiCaf get caf => EdgeApiCaf._(_client);

  /// The `café` router.
  EdgeApiCafU00e9 get cafU00e9 => EdgeApiCafU00e9._(_client);

  /// The `d` router.
  EdgeApiD get d => EdgeApiD._(_client);

  /// The `e` router.
  EdgeApiE get e => EdgeApiE._(_client);

  /// The `names` router.
  EdgeApiNames get names => EdgeApiNames._(_client);

  /// The `u` router.
  EdgeApiU get u => EdgeApiU._(_client);

  /// The `x-y` router.
  EdgeApiXY get xY => EdgeApiXY._(_client);
}

/// The `2fa` router.
final class EdgeApi$2fa {
  const EdgeApi$2fa._(this._client);

  final ORPCClient _client;

  /// Calls `2fa.verify`.
  Future<Object?> verify({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['2fa', 'verify'],
        input,
        _$asAny,
        options,
      );
}

/// The `a` router.
final class EdgeApiA {
  const EdgeApiA._(this._client);

  final ORPCClient _client;

  /// Calls `a.circle`.
  Future<Circle> circle({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Circle>(
        _client,
        const <String>['a', 'circle'],
        input,
        _$decodeCircle,
        options,
      );
}

/// The `a.b` router.
final class EdgeApiAB {
  const EdgeApiAB._(this._client);

  final ORPCClient _client;

  /// Calls `a.b.c`.
  Future<Object?> c({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['a.b', 'c'],
        input,
        _$asAny,
        options,
      );
}

/// The `b` router.
final class EdgeApiB {
  const EdgeApiB._(this._client);

  final ORPCClient _client;

  /// Calls `b.shape`.
  Future<Shape> shape(Shape input, {ClientOptions? options}) =>
      callProcedure<Shape>(
        _client,
        const <String>['b', 'shape'],
        input,
        _$decodeShape,
        options,
      );

  /// Calls `b.trickyUnion`.
  Future<BTrickyUnionOutput> trickyUnion({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<BTrickyUnionOutput>(
    _client,
    const <String>['b', 'trickyUnion'],
    input,
    _$decodeBTrickyUnionOutput,
    options,
  );
}

/// The `c` router.
final class EdgeApiC {
  const EdgeApiC._(this._client);

  final ORPCClient _client;

  /// Calls `c.alwaysThrows`.
  Future<void> alwaysThrows({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<void>(
    _client,
    const <String>['c', 'alwaysThrows'],
    input,
    _$asVoid,
    options,
  );

  /// Calls `c.anonCircle`.
  Future<CAnonCircleOutput> anonCircle({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<CAnonCircleOutput>(
    _client,
    const <String>['c', 'anonCircle'],
    input,
    _$decodeCircle,
    options,
  );

  /// Calls `c.nullReturnStream`.
  ORPCStream<CNullReturnStreamEvent, void> nullReturnStream({
    Object? input = undefined,
    ClientOptions? options,
  }) => streamProcedure<CNullReturnStreamEvent, void>(
    _client,
    const <String>['c', 'nullReturnStream'],
    input,
    _$decodeCNullReturnStreamEvent,
    _$asVoid,
    options,
  );

  /// Calls `c.optNullableInput`.
  Future<String> optNullableInput({
    ({String? value})? input,
    ClientOptions? options,
  }) => callProcedure<String>(
    _client,
    const <String>['c', 'optNullableInput'],
    input == null ? _$undefined : input.value,
    _$decodeCOptNullableInputOutput,
    options,
  );

  /// Calls `c.optNullableMapInput`.
  Future<void> optNullableMapInput({
    ({Map<String, DateTime>? value})? input,
    ClientOptions? options,
  }) => callProcedure<void>(
    _client,
    const <String>['c', 'optNullableMapInput'],
    input == null
        ? _$undefined
        : switch (input.value) {
            final v? => RPCMap(v),
            null => null,
          },
    _$asVoid,
    options,
  );
}

/// The `caf` router.
final class EdgeApiCaf {
  const EdgeApiCaf._(this._client);

  final ORPCClient _client;

  /// Calls `caf.get`.
  Future<Object?> get({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['caf', 'get'],
        input,
        _$asAny,
        options,
      );
}

/// The `café` router.
final class EdgeApiCafU00e9 {
  const EdgeApiCafU00e9._(this._client);

  final ORPCClient _client;

  /// Calls `café.get`.
  Future<Object?> get({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['café', 'get'],
        input,
        _$asAny,
        options,
      );
}

/// The `d` router.
final class EdgeApiD {
  const EdgeApiD._(this._client);

  final ORPCClient _client;

  /// Calls `d.firstEnum`.
  Future<DFirstEnumOutput> firstEnum({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<DFirstEnumOutput>(
    _client,
    const <String>['d', 'firstEnum'],
    input,
    _$decodeDFirstEnumOutput,
    options,
  );

  /// Calls `d.secondEnum`.
  Future<DSecondEnumOutput> secondEnum({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<DSecondEnumOutput>(
    _client,
    const <String>['d', 'secondEnum'],
    input,
    _$decodeDSecondEnumOutput,
    options,
  );
}

/// The `e` router.
final class EdgeApiE {
  const EdgeApiE._(this._client);

  final ORPCClient _client;

  /// Calls `e.collections`.
  Future<ECollectionsOutput> collections({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<ECollectionsOutput>(
    _client,
    const <String>['e', 'collections'],
    input,
    _$decodeECollectionsOutput,
    options,
  );
}

/// The `names` router.
final class EdgeApiNames {
  const EdgeApiNames._(this._client);

  final ORPCClient _client;

  /// Calls `names.bool`.
  Future<bool> bool_({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<bool>(
        _client,
        const <String>['names', 'bool'],
        input,
        _$decodeNamesBoolOutput,
        options,
      );

  /// Calls `names.int`.
  Future<NamesIntOutput> int_({
    Object? input = undefined,
    ClientOptions? options,
  }) => callProcedure<NamesIntOutput>(
    _client,
    const <String>['names', 'int'],
    input,
    _$decodeNamesIntOutput,
    options,
  );
}

/// The `u` router.
final class EdgeApiU {
  const EdgeApiU._(this._client);

  final ORPCClient _client;

  /// Calls `u.ping`.
  Future<Object?> ping({
    Object? input = Undefined.instance,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['u', 'ping'],
    input,
    _$asAny,
    options,
  );

  /// Calls `u.undefined`.
  Future<Object?> undefined({
    Object? input = Undefined.instance,
    ClientOptions? options,
  }) => callProcedure<Object?>(
    _client,
    const <String>['u', 'undefined'],
    input,
    _$asAny,
    options,
  );
}

/// The `x-y` router.
final class EdgeApiXY {
  const EdgeApiXY._(this._client);

  final ORPCClient _client;

  /// Calls `x-y.get`.
  Future<Object?> get({Object? input = undefined, ClientOptions? options}) =>
      callProcedure<Object?>(
        _client,
        const <String>['x-y', 'get'],
        input,
        _$asAny,
        options,
      );
}

/// Typed errors for `e.collections`.
extension type const ECollectionsError(ORPCError error) implements ORPCError {
  /// Whether this error has code `BAD_STATE`.
  bool get isBadState => error.defined && error.code == 'BAD_STATE';

  /// The `BAD_STATE` error data, or `null` if this is another error.
  ECollectionsBadStateErrorData? get badStateData =>
      isBadState ? _$decodeCircle(error.data) : null;
}

/// `Circle` payload.
extension type Circle.fromValue(Map<String, Object?> json) {
  /// Creates a [Circle].
  Circle({required double radius})
    : json = <String, Object?>{'kind': 'circle', 'radius': radius};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `radius` field.
  double get radius => (json['radius'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Discriminated union `Shape`, tagged by `kind`.
///
/// A tag added by a newer backend leaves every `as` getter `null`.
extension type Shape.fromValue(Map<String, Object?> json) {
  /// Creates a `circle` [Shape].
  Shape.circle(Circle value) : json = value.json;

  /// Creates a `square` [Shape].
  Shape.square(Square value) : json = value.json;

  /// The `kind` tag that tells the variants apart.
  String get kind => json['kind'] as String;

  /// This value as a `circle` variant, or `null`.
  Circle? get asCircle =>
      json['kind'] == 'circle' ? Circle.fromValue(json) : null;

  /// This value as a `square` variant, or `null`.
  Square? get asSquare =>
      json['kind'] == 'square' ? Square.fromValue(json) : null;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `Square` payload.
extension type Square.fromValue(Map<String, Object?> json) implements Shape {
  /// Creates a [Square].
  Square({required double side})
    : json = <String, Object?>{'kind': 'square', 'side': side};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `side` field.
  double get side => (json['side'] as num).toDouble();

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Discriminated union `BTrickyUnionOutput`, tagged by `kind`.
///
/// A tag added by a newer backend leaves every `as` getter `null`.
extension type BTrickyUnionOutput.fromValue(Map<String, Object?> json) {
  /// Creates a `kind` [BTrickyUnionOutput].
  BTrickyUnionOutput.$kind(BTrickyUnionOutputKind value) : json = value.json;

  /// Creates a `default` [BTrickyUnionOutput].
  BTrickyUnionOutput.default_(BTrickyUnionOutputDefault value)
    : json = value.json;

  /// The `kind` tag that tells the variants apart.
  String get kind => json['kind'] as String;

  /// This value as a `kind` variant, or `null`.
  BTrickyUnionOutputKind? get asKind =>
      json['kind'] == 'kind' ? BTrickyUnionOutputKind.fromValue(json) : null;

  /// This value as a `default` variant, or `null`.
  BTrickyUnionOutputDefault? get asDefault => json['kind'] == 'default'
      ? BTrickyUnionOutputDefault.fromValue(json)
      : null;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `BTrickyUnionOutputKind` payload.
extension type BTrickyUnionOutputKind.fromValue(Map<String, Object?> json)
    implements BTrickyUnionOutput {
  /// Creates a [BTrickyUnionOutputKind].
  BTrickyUnionOutputKind({required String x})
    : json = <String, Object?>{'kind': 'kind', 'x': x};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `x` field.
  String get x => json['x'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// `BTrickyUnionOutputDefault` payload.
extension type BTrickyUnionOutputDefault.fromValue(Map<String, Object?> json)
    implements BTrickyUnionOutput {
  /// Creates a [BTrickyUnionOutputDefault].
  BTrickyUnionOutputDefault({required int y})
    : json = <String, Object?>{'kind': 'default', 'y': y};

  /// The `kind` field.
  String get kind => json['kind'] as String;

  /// The `y` field.
  int get y => json['y'] as int;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [Circle].
typedef CAnonCircleOutput = Circle;

/// `CNullReturnStreamEvent` payload.
extension type CNullReturnStreamEvent.fromValue(Map<String, Object?> json) {
  /// Creates a [CNullReturnStreamEvent].
  CNullReturnStreamEvent({required String label})
    : json = <String, Object?>{'label': label};

  /// The `label` field.
  String get label => json['label'] as String;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Open string enum `DFirstEnumOutput`.
extension type const DFirstEnumOutput._(String value) implements String {
  /// The `open` value.
  static const open = DFirstEnumOutput._('open');

  /// The `closed` value.
  static const closed = DFirstEnumOutput._('closed');

  /// The values this version of the API knows.
  static const values = <DFirstEnumOutput>[open, closed];
}

/// Alias for [DFirstEnumOutput].
typedef DSecondEnumOutput = DFirstEnumOutput;

/// Alias for [DFirstEnumOutput].
typedef ECollectionsOutputStatusesItem = DFirstEnumOutput;

/// `ECollectionsOutput` payload.
extension type ECollectionsOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [ECollectionsOutput].
  ECollectionsOutput({
    required List<List<String>> nestedStrings,
    required List<List<double>> nestedDoubles,
    required List<String?> nullableStrings,
    required List<double?> nullableDoubles,
    required List<Circle?> nullableCircles,
    required List<ECollectionsOutputStatusesItem> statuses,
    required Set<double> doubleSet,
    required Map<String, Circle> circleMap,
    required Map<String, List<String>> listMap,
    required Map<BigInt, double> doubleRpcMap,
    required Map<Object?, Object?> anyRpcMap,
    required List<String>? nullableList,
    ({List<String>? value})? optNullableList,
    ({Map<String, DateTime>? value})? optNullableMap,
  }) : json = <String, Object?>{
         'nestedStrings': nestedStrings,
         'nestedDoubles': nestedDoubles,
         'nullableStrings': nullableStrings,
         'nullableDoubles': nullableDoubles,
         'nullableCircles': nullableCircles,
         'statuses': statuses,
         'doubleSet': doubleSet,
         'circleMap': circleMap,
         'listMap': listMap,
         'doubleRpcMap': RPCMap(doubleRpcMap),
         'anyRpcMap': RPCMap(anyRpcMap),
         'nullableList': nullableList,
         if (optNullableList != null) 'optNullableList': optNullableList.value,
         if (optNullableMap != null)
           'optNullableMap': switch (optNullableMap.value) {
             final v? => RPCMap(v),
             null => null,
           },
       };

  /// The `nestedStrings` field.
  List<List<String>> get nestedStrings => <List<String>>[
    for (final e0 in json['nestedStrings'] as List<Object?>)
      (e0 as List<Object?>).cast<String>(),
  ];

  /// The `nestedDoubles` field.
  List<List<double>> get nestedDoubles => <List<double>>[
    for (final e0 in json['nestedDoubles'] as List<Object?>)
      <double>[for (final e1 in e0 as List<Object?>) (e1 as num).toDouble()],
  ];

  /// The `nullableStrings` field.
  List<String?> get nullableStrings =>
      (json['nullableStrings'] as List<Object?>).cast<String?>();

  /// The `nullableDoubles` field.
  List<double?> get nullableDoubles => <double?>[
    for (final e0 in json['nullableDoubles'] as List<Object?>)
      (e0 as num?)?.toDouble(),
  ];

  /// The `nullableCircles` field.
  List<Circle?> get nullableCircles =>
      (json['nullableCircles'] as List<Object?>).cast<Circle?>();

  /// The `statuses` field.
  List<ECollectionsOutputStatusesItem> get statuses =>
      (json['statuses'] as List<Object?>)
          .cast<ECollectionsOutputStatusesItem>();

  /// The `doubleSet` field.
  Set<double> get doubleSet => <double>{
    for (final e0 in json['doubleSet'] as Set<Object?>) (e0 as num).toDouble(),
  };

  /// The `circleMap` field.
  Map<String, Circle> get circleMap =>
      (json['circleMap'] as Map<String, Object?>).cast<String, Circle>();

  /// The `listMap` field.
  Map<String, List<String>> get listMap => <String, List<String>>{
    for (final MapEntry(key: k0, value: v0)
        in (json['listMap'] as Map<String, Object?>).entries)
      k0: (v0 as List<Object?>).cast<String>(),
  };

  /// The `doubleRpcMap` field.
  Map<BigInt, double> get doubleRpcMap => <BigInt, double>{
    for (final MapEntry(key: k0, value: v0)
        in (json['doubleRpcMap'] as RPCMap<Object?, Object?>).entries)
      k0 as BigInt: (v0 as num).toDouble(),
  };

  /// The `anyRpcMap` field.
  Map<Object?, Object?> get anyRpcMap =>
      (json['anyRpcMap'] as RPCMap<Object?, Object?>).cast<Object?, Object?>();

  /// The `nullableList` field.
  List<String>? get nullableList => switch (json['nullableList']) {
    final n0? => (n0 as List<Object?>).cast<String>(),
    null => null,
  };

  /// The `optNullableList` field.
  ({List<String>? value})? get optNullableList =>
      json.containsKey('optNullableList')
      ? (
          value: switch (json['optNullableList']) {
            final n0? => (n0 as List<Object?>).cast<String>(),
            null => null,
          },
        )
      : null;

  /// The `optNullableMap` field.
  ({Map<String, DateTime>? value})? get optNullableMap =>
      json.containsKey('optNullableMap')
      ? (
          value: switch (json['optNullableMap']) {
            final n0? =>
              (n0 as RPCMap<Object?, Object?>).cast<String, DateTime>(),
            null => null,
          },
        )
      : null;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

/// Alias for [Circle].
typedef ECollectionsBadStateErrorData = Circle;

/// Open string enum `NamesIntOutputLineBreak`.
extension type const NamesIntOutputLineBreak._(String value) implements String {
  /// The `,` value.
  static const $ = NamesIntOutputLineBreak._(',');

  /// The `\n` value.
  static const $$ = NamesIntOutputLineBreak._('\n');

  /// The values this version of the API knows.
  static const values = <NamesIntOutputLineBreak>[$, $$];
}

/// `NamesIntOutput` payload.
extension type NamesIntOutput.fromValue(Map<String, Object?> json) {
  /// Creates a [NamesIntOutput].
  NamesIntOutput({
    required bool bool_,
    required int int_,
    required double double_,
    required double num_,
    required NamesIntOutputLineBreak lineBreak,
  }) : json = <String, Object?>{
         'bool': bool_,
         'int': int_,
         'double': double_,
         'num': num_,
         'line\nbreak': lineBreak,
       };

  /// The `bool` field.
  bool get bool_ => json['bool'] as bool;

  /// The `int` field.
  int get int_ => json['int'] as int;

  /// The `double` field.
  double get double_ => (json['double'] as num).toDouble();

  /// The `num` field.
  double get num_ => (json['num'] as num).toDouble();

  /// The `line\nbreak` field.
  NamesIntOutputLineBreak get lineBreak =>
      json['line\nbreak'] as NamesIntOutputLineBreak;

  /// Any field of the raw object.
  Object? operator [](String key) => json[key];
}

const Object _$undefined = undefined;

String _$decodeCOptNullableInputOutput(Object? value) =>
    _$asString(value, 'c.optNullableInput');

DFirstEnumOutput _$decodeDFirstEnumOutput(Object? value) =>
    DFirstEnumOutput._(_$asString(value, 'd.firstEnum'));

DSecondEnumOutput _$decodeDSecondEnumOutput(Object? value) =>
    DFirstEnumOutput._(_$asString(value, 'd.secondEnum'));

bool _$decodeNamesBoolOutput(Object? value) => _$asBool(value, 'names.bool');

Circle _$decodeCircle(Object? value) {
  final map = _$asMap(value, 'Circle');
  if (_$asString(map['kind'], 'Circle.kind') != 'circle') {
    throw const FormatException('Expected \'circle\' at Circle.kind');
  }
  _$asDouble(map['radius'], 'Circle.radius');
  return Circle.fromValue(map);
}

Shape _$decodeShape(Object? value) {
  final map = _$asMap(value, 'Shape');
  switch (_$asString(map['kind'], 'Shape.kind')) {
    case 'circle':
      _$decodeCircle(map);
    case 'square':
      _$decodeSquare(map);
  }
  return Shape.fromValue(map);
}

BTrickyUnionOutput _$decodeBTrickyUnionOutput(Object? value) {
  final map = _$asMap(value, 'BTrickyUnionOutput');
  switch (_$asString(map['kind'], 'BTrickyUnionOutput.kind')) {
    case 'kind':
      _$decodeBTrickyUnionOutputKind(map);
    case 'default':
      _$decodeBTrickyUnionOutputDefault(map);
  }
  return BTrickyUnionOutput.fromValue(map);
}

CNullReturnStreamEvent _$decodeCNullReturnStreamEvent(Object? value) {
  final map = _$asMap(value, 'CNullReturnStreamEvent');
  _$asString(map['label'], 'CNullReturnStreamEvent.label');
  return CNullReturnStreamEvent.fromValue(map);
}

ECollectionsOutput _$decodeECollectionsOutput(Object? value) {
  final map = _$asMap(value, 'ECollectionsOutput');
  for (final e0 in _$asList(
    map['nestedStrings'],
    'ECollectionsOutput.nestedStrings',
  )) {
    for (final e1 in _$asList(e0, 'ECollectionsOutput.nestedStrings[]')) {
      _$asString(e1, 'ECollectionsOutput.nestedStrings[][]');
    }
  }
  for (final e0 in _$asList(
    map['nestedDoubles'],
    'ECollectionsOutput.nestedDoubles',
  )) {
    for (final e1 in _$asList(e0, 'ECollectionsOutput.nestedDoubles[]')) {
      _$asDouble(e1, 'ECollectionsOutput.nestedDoubles[][]');
    }
  }
  for (final e0 in _$asList(
    map['nullableStrings'],
    'ECollectionsOutput.nullableStrings',
  )) {
    if (e0 != null) {
      _$asString(e0, 'ECollectionsOutput.nullableStrings[]');
    }
  }
  for (final e0 in _$asList(
    map['nullableDoubles'],
    'ECollectionsOutput.nullableDoubles',
  )) {
    if (e0 != null) {
      _$asDouble(e0, 'ECollectionsOutput.nullableDoubles[]');
    }
  }
  for (final e0 in _$asList(
    map['nullableCircles'],
    'ECollectionsOutput.nullableCircles',
  )) {
    if (e0 != null) {
      _$decodeCircle(e0);
    }
  }
  for (final e0 in _$asList(map['statuses'], 'ECollectionsOutput.statuses')) {
    _$asString(e0, 'ECollectionsOutput.statuses[]');
  }
  for (final e0 in _$asSet(map['doubleSet'], 'ECollectionsOutput.doubleSet')) {
    _$asDouble(e0, 'ECollectionsOutput.doubleSet[]');
  }
  for (final MapEntry(value: v0) in _$asMap(
    map['circleMap'],
    'ECollectionsOutput.circleMap',
  ).entries) {
    _$decodeCircle(v0);
  }
  for (final MapEntry(value: v0) in _$asMap(
    map['listMap'],
    'ECollectionsOutput.listMap',
  ).entries) {
    for (final e1 in _$asList(v0, 'ECollectionsOutput.listMap.*')) {
      _$asString(e1, 'ECollectionsOutput.listMap.*[]');
    }
  }
  for (final MapEntry(key: k0, value: v0) in _$asRpcMap(
    map['doubleRpcMap'],
    'ECollectionsOutput.doubleRpcMap',
  ).entries) {
    _$asBigInt(k0, 'ECollectionsOutput.doubleRpcMap.key');
    _$asDouble(v0, 'ECollectionsOutput.doubleRpcMap.value');
  }
  _$asRpcMap(map['anyRpcMap'], 'ECollectionsOutput.anyRpcMap');
  if (map['nullableList'] case final n0?) {
    for (final e1 in _$asList(n0, 'ECollectionsOutput.nullableList')) {
      _$asString(e1, 'ECollectionsOutput.nullableList[]');
    }
  }
  if (map['optNullableList'] case final n0?) {
    for (final e1 in _$asList(n0, 'ECollectionsOutput.optNullableList')) {
      _$asString(e1, 'ECollectionsOutput.optNullableList[]');
    }
  }
  if (map['optNullableMap'] case final n0?) {
    for (final MapEntry(key: k1, value: v1) in _$asRpcMap(
      n0,
      'ECollectionsOutput.optNullableMap',
    ).entries) {
      _$asString(k1, 'ECollectionsOutput.optNullableMap.key');
      _$asDateTime(v1, 'ECollectionsOutput.optNullableMap.value');
    }
  }
  return ECollectionsOutput.fromValue(map);
}

NamesIntOutput _$decodeNamesIntOutput(Object? value) {
  final map = _$asMap(value, 'NamesIntOutput');
  _$asBool(map['bool'], 'NamesIntOutput.bool');
  _$asInt(map['int'], 'NamesIntOutput.int');
  _$asDouble(map['double'], 'NamesIntOutput.double');
  _$asDouble(map['num'], 'NamesIntOutput.num');
  _$asString(map['line\nbreak'], 'NamesIntOutput.line\nbreak');
  return NamesIntOutput.fromValue(map);
}

Square _$decodeSquare(Object? value) {
  final map = _$asMap(value, 'Square');
  if (_$asString(map['kind'], 'Square.kind') != 'square') {
    throw const FormatException('Expected \'square\' at Square.kind');
  }
  _$asDouble(map['side'], 'Square.side');
  return Square.fromValue(map);
}

BTrickyUnionOutputKind _$decodeBTrickyUnionOutputKind(Object? value) {
  final map = _$asMap(value, 'BTrickyUnionOutputKind');
  if (_$asString(map['kind'], 'BTrickyUnionOutputKind.kind') != 'kind') {
    throw const FormatException(
      'Expected \'kind\' at BTrickyUnionOutputKind.kind',
    );
  }
  _$asString(map['x'], 'BTrickyUnionOutputKind.x');
  return BTrickyUnionOutputKind.fromValue(map);
}

BTrickyUnionOutputDefault _$decodeBTrickyUnionOutputDefault(Object? value) {
  final map = _$asMap(value, 'BTrickyUnionOutputDefault');
  if (_$asString(map['kind'], 'BTrickyUnionOutputDefault.kind') != 'default') {
    throw const FormatException(
      'Expected \'default\' at BTrickyUnionOutputDefault.kind',
    );
  }
  _$asInt(map['y'], 'BTrickyUnionOutputDefault.y');
  return BTrickyUnionOutputDefault.fromValue(map);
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
