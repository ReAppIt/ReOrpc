import 'package:re_orpc_generator/src/naming.dart';
import 'package:test/test.dart';

void main() {
  group('naming', () {
    test('lowerCamel handles separators, casing, and reserved words', () {
      expect(lowerCamel('user_settings'), 'userSettings');
      expect(lowerCamel('a-b'), 'aB');
      expect(lowerCamel('a.b'), 'aB');
      expect(lowerCamel('getUser'), 'getUser');
      expect(lowerCamel('NOT_FOUND'), 'notFound');
      expect(lowerCamel('FORBIDDEN'), 'forbidden');
      expect(lowerCamel('void'), 'void_');
      expect(lowerCamel('null'), 'null_');
      expect(lowerCamel('default'), 'default_');
      expect(lowerCamel('list'), 'list');
      expect(lowerCamel('get'), 'get');
      expect(lowerCamel('2fa'), r'$2fa');
      expect(lowerCamel('json'), 'json_');
      expect(lowerCamel('fromValue'), 'fromValue_');
      for (final type in ['bool', 'double', 'int', 'num']) {
        expect(lowerCamel(type), '${type}_');
      }
    });

    test('pascal builds type names including screaming snake case', () {
      expect(pascal('user_profiles'), 'UserProfiles');
      expect(pascal('a-b'), 'AB');
      expect(pascal('a.b'), 'AB');
      expect(pascal('NOT_FOUND'), 'NotFound');
      expect(pascal('FORBIDDEN'), 'Forbidden');
      expect(pascal('getUser'), 'GetUser');
      expect(pascal('2fa'), r'$2fa');
    });

    test('encodes non-ASCII runes into valid distinct Dart identifiers', () {
      expect(lowerCamel('café'), 'cafU00e9');
      expect(lowerCamel('cafè'), 'cafU00e8');
      expect(lowerCamel('caf'), 'caf');
      expect(lowerCamel('CAFÉ'), 'cafU00c9');
      expect(lowerCamel('é'), 'u00e9');
      expect(lowerCamel('日本語'), 'u65e5U672cU8a9e');
      expect(lowerCamel('中文'), 'u4e2dU6587');
      expect(pascal('café'), 'CafU00e9');
      expect(pascal('é'), 'U00e9');
      expect(pascal('日本語'), 'U65e5U672cU8a9e');
    });

    test('fieldName drops leading underscores for public getters', () {
      expect(fieldName('_id'), 'id');
      expect(fieldName('__meta'), 'meta');
      expect(fieldName('a-b'), 'aB');
      expect(fieldName('void'), 'void_');
      expect(fieldName('null'), 'null_');
      expect(fieldName('list'), 'list');
      expect(fieldName('get'), 'get');
    });

    test('memberName escapes runtime helper collisions', () {
      expect(memberName('callProcedure'), 'callProcedure_');
      expect(memberName('streamProcedure'), 'streamProcedure_');
      expect(memberName('undefined'), 'undefined');
      expect(memberName('void'), 'void_');
      expect(memberName('null'), 'null_');
      expect(memberName('list'), 'list');
      expect(memberName('get'), 'get');
      expect(memberName('a-b'), 'aB');
    });

    test('enumConstantName escapes String and enum members', () {
      expect(enumConstantName('a-b'), 'aB');
      expect(enumConstantName('value'), 'value_');
      expect(enumConstantName('values'), 'values_');
      expect(enumConstantName('split'), 'split_');
      expect(enumConstantName('length'), 'length_');
      expect(enumConstantName('null'), 'null_');
    });

    test('stringLiteral escapes Dart string syntax', () {
      expect(stringLiteral(r"it's $x"), r"'it\'s \$x'");
      expect(stringLiteral('a\tb\n\x00c'), r"'a\tb\n\x00c'");
    });

    test('inlineCode keeps text on one line', () {
      expect(inlineCode(r"it's $x"), r"`it's $x`");
      expect(inlineCode('a\r\nb'), r'`a\r\nb`');
    });
  });
}
