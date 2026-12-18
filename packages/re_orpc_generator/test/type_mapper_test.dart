import 'package:re_orpc_generator/src/dart_type.dart';
import 'package:re_orpc_generator/src/openapi_spec.dart';
import 'package:re_orpc_generator/src/type_mapper.dart';
import 'package:test/test.dart';

void main() {
  group('TypeMapper', () {
    late TypeMapper types;
    late DecodeTracker tracker;

    setUp(() {
      types = TypeMapper(components: const {});
      tracker = DecodeTracker();
    });

    test('maps primitives, numbers, and native types', () {
      expect(types.map(const StringSchema(), 'Ctx').code, 'String');
      expect(types.map(const BoolSchema(), 'Ctx').code, 'bool');
      expect(types.map(const IntSchema(), 'Ctx').code, 'int');

      final numType = types.map(const NumberSchema(), 'Ctx');
      expect(numType.code, 'double');
      expect(numType.readField('x'), '(x as num).toDouble()');
      expect(numType.decodeExpr('x', 'p', tracker), "_\$asDouble(x, 'p')");

      expect(types.map(const DateSchema(), 'Ctx').code, 'DateTime');
      expect(types.map(const BigIntSchema(), 'Ctx').code, 'BigInt');
      expect(types.map(const UriSchema(), 'Ctx').code, 'Uri');

      final setType = types.map(const SetSchema(NumberSchema()), 'Ctx');
      expect(setType.code, 'Set<double>');
      expect(setType.readField('x'), contains('(e0 as num).toDouble()'));
      expect(
        setType.decodeExpr('x', 'p', tracker),
        contains("_\$asDouble(e0, 'p[]')"),
      );

      final rpcMap = types.map(
        const RpcMapSchema(StringSchema(), NumberSchema()),
        'Ctx',
      );
      expect(rpcMap.code, 'Map<String, double>');
      expect(rpcMap.needsEncode, isTrue);
      expect(rpcMap.encode('m'), 'RPCMap(m)');
      expect(rpcMap.readField('x'), contains('(v0 as num).toDouble()'));
      expect(
        rpcMap.decodeExpr('x', 'p', tracker),
        contains("_\$asRpcMap(x, 'p')"),
      );
    });

    test('maps arrays, records, tuples, empty schemas, and unions', () {
      final listNum = types.map(const ArraySchema(NumberSchema()), 'Ctx');
      expect(listNum.code, 'List<double>');
      expect(listNum.readField('x'), contains('(e0 as num).toDouble()'));
      expect(
        listNum.decodeExpr('x', 'p', tracker),
        contains("_\$asDouble(e0, 'p[]')"),
      );

      final recordNum = types.map(const RecordSchema(NumberSchema()), 'Ctx');
      expect(recordNum.code, 'Map<String, double>');
      expect(recordNum.readField('x'), contains('(v0 as num).toDouble()'));

      expect(
        types.map(const TupleSchema([StringSchema(), IntSchema()]), 'Ctx').code,
        'List<Object?>',
      );
      expect(types.map(const AnySchema(), 'Ctx').code, 'Object?');
      expect(types.map(const NullSchema(), 'Ctx').code, 'Null');

      expect(
        types
            .map(const UnionSchema([StringSchema(), NullSchema()]), 'Ctx')
            .code,
        'String?',
      );
      expect(
        types.map(const UnionSchema([IntSchema(), NumberSchema()]), 'Ctx').code,
        'double',
      );
      expect(
        types
            .map(
              const UnionSchema([
                StringSchema(),
                StringEnumSchema(['a', 'b']),
              ]),
              'Ctx',
            )
            .code,
        'String',
      );
      expect(
        types.map(const UnionSchema([StringSchema(), IntSchema()]), 'Ctx').code,
        'Object',
      );
      expect(
        types
            .map(
              const UnionSchema([StringSchema(), IntSchema(), NullSchema()]),
              'Ctx',
            )
            .code,
        'Object?',
      );
    });

    test('maps open string enums with escaped constants', () {
      final t = types.map(
        const StringEnumSchema(['a-b', 'value', 'split']),
        'Status',
      );
      expect(t.code, 'Status');
      final decl = types.declarations.single;
      expect(
        decl,
        contains(
          'extension type const Status._(String value) implements String',
        ),
      );
      expect(decl, contains("static const aB = Status._('a-b');"));
      expect(decl, contains("static const value_ = Status._('value');"));
      expect(decl, contains("static const split_ = Status._('split');"));
      expect(
        decl,
        contains('static const values = <Status>[aB, value_, split_];'),
      );
    });

    test(
      'maps objects with required, optional, and optional-nullable fields',
      () {
        final t = types.map(
          const ObjectSchema({
            'req': ObjectField(schema: StringSchema(), required: true),
            'opt': ObjectField(schema: IntSchema(), required: false),
            'optNull': ObjectField(
              schema: UnionSchema([NumberSchema(), NullSchema()]),
              required: false,
            ),
            'nativeMap': ObjectField(
              schema: RpcMapSchema(StringSchema(), DateSchema()),
              required: true,
            ),
            'optNativeMap': ObjectField(
              schema: RpcMapSchema(StringSchema(), IntSchema()),
              required: false,
            ),
          }),
          'Profile',
        );
        expect(t.code, 'Profile');
        final decl = types.declarations.single;
        expect(decl, contains('required String req'));
        expect(decl, contains('int? opt'));
        expect(decl, contains('({double? value})? optNull'));
        expect(decl, contains("'opt': ?opt"));
        expect(decl, contains("if (optNull != null) 'optNull': optNull.value"));
        expect(decl, contains("'nativeMap': RPCMap(nativeMap)"));
        expect(
          decl,
          contains(
            "if (optNativeMap != null) 'optNativeMap': RPCMap(optNativeMap)",
          ),
        );
        expect(decl, contains("json.containsKey('optNull')"));
        expect(decl, contains("(json['optNull'] as num?)?.toDouble()"));

        // Eager decoder is only emitted when referenced.
        expect(types.emitReferencedDecoders(tracker), isEmpty);
        t.decodeExpr('raw', 'root', tracker);
        final decoders = types.emitReferencedDecoders(tracker);
        expect(decoders, hasLength(1));
        expect(decoders.single, contains(r'_$asMap(value,'));
        expect(
          decoders.single,
          contains(r"_$asString(map['req'], 'Profile.req')"),
        );
        expect(decoders.single, contains(r"_$asInt(n0, 'Profile.opt')"));
        expect(decoders.single, contains(r"_$asDouble(n0, 'Profile.optNull')"));
        expect(
          decoders.single,
          contains(r"_$asRpcMap(map['nativeMap'], 'Profile.nativeMap')"),
        );
      },
    );

    test(
      'maps discriminated unions with constructors, base type, and variant getters',
      () {
        final shape = const UnionSchema([
          ObjectSchema({
            'kind': ObjectField(
              schema: LiteralSchema('circle'),
              required: true,
            ),
            'radius': ObjectField(schema: NumberSchema(), required: true),
          }),
          ObjectSchema({
            'kind': ObjectField(
              schema: LiteralSchema('square'),
              required: true,
            ),
            'side': ObjectField(schema: NumberSchema(), required: true),
          }),
        ]);
        final t = types.map(shape, 'Shape');
        expect(t.code, 'Shape');
        expect(types.declarations, hasLength(3));
        expect(
          types.declarations[0],
          contains('extension type Shape.fromValue('),
        );
        expect(
          types.declarations[0],
          contains('Shape.circle(ShapeCircle value) : json = value.json;'),
        );
        expect(
          types.declarations[0],
          contains('Shape.square(ShapeSquare value) : json = value.json;'),
        );
        expect(types.declarations[0], contains('String get kind =>'));
        expect(types.declarations[0], contains('ShapeCircle? get asCircle =>'));
        expect(types.declarations[0], contains('ShapeSquare? get asSquare =>'));
        expect(types.declarations[1], contains('implements Shape {'));
        expect(types.declarations[1], contains("'kind': 'circle'"));

        t.decodeExpr('raw', 'root', tracker);
        final decoders = types.emitReferencedDecoders(tracker);
        expect(decoders, hasLength(3));
        expect(decoders.first, contains("case 'circle':"));
        expect(decoders.first, contains("case 'square':"));
        expect(decoders.first, contains('throw FormatException'));
      },
    );

    test('variant declared before its union gets a union constructor', () {
      final components = <String, SchemaNode>{
        'Circle': const ObjectSchema({
          'kind': ObjectField(schema: LiteralSchema('circle'), required: true),
          'radius': ObjectField(schema: NumberSchema(), required: true),
        }),
        'Square': const ObjectSchema({
          'kind': ObjectField(schema: LiteralSchema('square'), required: true),
          'side': ObjectField(schema: NumberSchema(), required: true),
        }),
        'Shape': const UnionSchema([RefSchema('Circle'), RefSchema('Square')]),
      };
      final mapper = TypeMapper(components: components);
      final circle = mapper.map(const RefSchema('Circle'), 'FirstOut');
      final shape = mapper.map(const RefSchema('Shape'), 'SecondOut');
      expect(circle.code, 'Circle');
      expect(shape.code, 'Shape');
      expect(mapper.declarations[0], isNot(contains('implements Shape')));
      expect(
        mapper.declarations[1],
        contains('Shape.circle(Circle value) : json = value.json;'),
      );
      expect(
        mapper.declarations[1],
        contains('Shape.square(Square value) : json = value.json;'),
      );
      expect(mapper.declarations[2], contains('implements Shape {'));
    });

    test('reuses equal shapes with typedefs and keeps component names', () {
      const point = ObjectSchema({
        'x': ObjectField(schema: NumberSchema(), required: true),
        'y': ObjectField(schema: NumberSchema(), required: true),
      });
      final mapper = TypeMapper(components: {'Point': point, 'Vec2': point});
      final first = mapper.map(point, 'FirstOutput');
      final second = mapper.map(const RefSchema('Point'), 'SecondOutput');
      final third = mapper.map(const RefSchema('Vec2'), 'ThirdOutput');
      final fourth = mapper.map(point, 'FourthOutput');

      expect(first.code, 'FirstOutput');
      expect(second.code, 'Point');
      expect(third.code, 'Vec2');
      expect(fourth.code, 'FourthOutput');
      expect(
        mapper.declarations.where((d) => d.contains('extension type ')),
        hasLength(1),
      );
      expect(
        mapper.declarations.join('\n'),
        contains('typedef FirstOutput = Point;'),
      );
      expect(mapper.declarations.join('\n'), contains('typedef Vec2 = Point;'));
      expect(
        mapper.declarations.join('\n'),
        contains('typedef FourthOutput = Point;'),
      );
      // Decoders stay shared across all aliases.
      expect(
        (first as ObjectType).decoderName,
        (second as ObjectType).decoderName,
      );
      expect((third as ObjectType).decoderName, second.decoderName);
      expect((fourth as ObjectType).decoderName, second.decoderName);
    });

    test(
      'emits typedefs for shared anonymous enums and unions with collision handling',
      () {
        const status = StringEnumSchema(['open', 'closed']);
        final mapper = TypeMapper(
          components: const {},
          reservedNames: const ['TakenStatus'],
        );
        final first = mapper.map(status, 'FirstStatus');
        final second = mapper.map(status, 'TakenStatus');
        expect(first.code, 'FirstStatus');
        expect(second.code, 'TakenStatus2');
        expect(
          mapper.declarations.join('\n'),
          contains('typedef TakenStatus2 = FirstStatus;'),
        );

        const union = UnionSchema([
          ObjectSchema({
            't': ObjectField(schema: LiteralSchema('a'), required: true),
          }),
          ObjectSchema({
            't': ObjectField(schema: LiteralSchema('b'), required: true),
          }),
        ]);
        final u1 = mapper.map(union, 'FirstUnion');
        final u2 = mapper.map(union, 'SecondUnion');
        expect(u1.code, 'FirstUnion');
        expect(u2.code, 'SecondUnion');
        expect(
          mapper.declarations.join('\n'),
          contains('typedef SecondUnion = FirstUnion;'),
        );
        expect((u1 as ObjectType).decoderName, (u2 as ObjectType).decoderName);
      },
    );

    test('collection getters use cast views unless elements need conversion', () {
      final user = types.map(
        const ObjectSchema({
          'id': ObjectField(schema: StringSchema(), required: true),
        }),
        'User',
      );
      final role = types.map(const StringEnumSchema(['a', 'b']), 'Role');

      expect(
        const ListType(PrimitiveType.string).readField('x'),
        '(x as List<Object?>).cast<String>()',
      );
      expect(
        ListType(PrimitiveType.integer.asNullable).readField('x'),
        '(x as List<Object?>).cast<int?>()',
      );
      expect(
        ListType(user).readField('x'),
        '(x as List<Object?>).cast<User>()',
      );
      expect(
        ListType(role.asNullable).readField('x'),
        '(x as List<Object?>).cast<Role?>()',
      );
      expect(
        const SetType(PrimitiveType.dateTime).readField('x'),
        '(x as Set<Object?>).cast<DateTime>()',
      );
      expect(
        const RecordMapType(PrimitiveType.uri).readField('x'),
        '(x as Map<String, Object?>).cast<String, Uri>()',
      );
      expect(
        const RpcMapType(
          PrimitiveType.bigInt,
          PrimitiveType.dateTime,
        ).readField('x'),
        '(x as RPCMap<Object?, Object?>).cast<BigInt, DateTime>()',
      );
      expect(
        const ListType(ListType(PrimitiveType.string)).readField('x'),
        '<List<String>>[for (final e0 in x as List<Object?>) '
        '(e0 as List<Object?>).cast<String>()]',
      );
      expect(
        const ListType(DoubleType()).readField('x'),
        '<double>[for (final e0 in x as List<Object?>) (e0 as num).toDouble()]',
      );
    });

    test('int decode helper requires exact int, not num', () {
      PrimitiveType.integer.decodeExpr('x', 'p', tracker);
      final helpers = emitDecodeHelpers(tracker).join('\n');
      expect(helpers, contains('value is int'));
      expect(helpers, isNot(contains('value is num')));
    });

    test('handles direct and mutual recursive components', () {
      final components = <String, SchemaNode>{
        'TreeNode': const ObjectSchema({
          'id': ObjectField(schema: StringSchema(), required: true),
          'children': ObjectField(
            schema: ArraySchema(RefSchema('TreeNode')),
            required: true,
          ),
          'parent': ObjectField(
            schema: UnionSchema([RefSchema('TreeNode'), NullSchema()]),
            required: false,
          ),
        }),
        'Category': const ObjectSchema({
          'name': ObjectField(schema: StringSchema(), required: true),
          'items': ObjectField(
            schema: ArraySchema(RefSchema('Item')),
            required: true,
          ),
        }),
        'Item': const ObjectSchema({
          'title': ObjectField(schema: StringSchema(), required: true),
          'category': ObjectField(
            schema: UnionSchema([RefSchema('Category'), NullSchema()]),
            required: true,
          ),
        }),
      };
      final mapper = TypeMapper(components: components);
      final node = mapper.map(const RefSchema('TreeNode'), 'Out');
      final cat = mapper.map(const RefSchema('Category'), 'Out2');
      expect(node.code, 'TreeNode');
      expect(cat.code, 'Category');
      expect(mapper.declarations, hasLength(3));

      node.decodeExpr('raw', 'root', tracker);
      cat.decodeExpr('raw', 'root2', tracker);
      final decoders = mapper.emitReferencedDecoders(tracker);
      expect(decoders, hasLength(3));
      expect(decoders[0], contains(r'_$decodeTreeNode(e0)'));
      expect(decoders[1], contains(r'_$decodeItem(e0)'));
      expect(decoders[2], contains(r'_$decodeCategory(n0)'));
    });

    test('handles recursive discriminated union components', () {
      final components = <String, SchemaNode>{
        'Expr': const UnionSchema([
          ObjectSchema({
            'op': ObjectField(schema: LiteralSchema('lit'), required: true),
            'val': ObjectField(schema: IntSchema(), required: true),
          }),
          ObjectSchema({
            'op': ObjectField(schema: LiteralSchema('add'), required: true),
            'left': ObjectField(schema: RefSchema('Expr'), required: true),
            'right': ObjectField(schema: RefSchema('Expr'), required: true),
          }),
        ]),
      };
      final mapper = TypeMapper(components: components);
      final expr = mapper.map(const RefSchema('Expr'), 'Out');
      expect(expr.code, 'Expr');
      expr.decodeExpr('raw', 'root', tracker);
      final decoders = mapper.emitReferencedDecoders(tracker);
      expect(decoders, hasLength(3));
      expect(decoders.join('\n'), contains(r"_$decodeExpr(map['left'])"));
      expect(decoders.join('\n'), contains(r"_$decodeExpr(map['right'])"));
    });

    test('nested RPCMap inside List or RecordMap encodes recursively', () {
      final listOfMaps = types.map(
        const ArraySchema(RpcMapSchema(StringSchema(), IntSchema())),
        'Ctx',
      );
      expect(listOfMaps.needsEncode, isTrue);
      expect(
        listOfMaps.encode('input'),
        '<Object?>[for (final e0 in input) RPCMap(e0)]',
      );

      final mapOfMaps = types.map(
        const RecordSchema(RpcMapSchema(StringSchema(), IntSchema())),
        'Ctx',
      );
      expect(mapOfMaps.needsEncode, isTrue);
      expect(mapOfMaps.encode('input'), contains('RPCMap(v0)'));
    });
  });
}
