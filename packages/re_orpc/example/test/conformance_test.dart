@Tags(['conformance'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:re_orpc/re_orpc.dart';
import 'package:re_orpc_example/api.dart';
import 'package:test/test.dart';

import 'conformance_server.dart';

final class _RedirectLink implements ClientLink {
  const _RedirectLink(this._inner, this._redirects);

  final ClientLink _inner;
  final Map<String, List<String>> _redirects;

  @override
  Future<Object?> call(
    List<String> path,
    Object? input,
    ClientOptions options,
  ) {
    final target = _redirects[path.join('.')] ?? path;
    return _inner.call(target, input, options);
  }
}

Set<String> _specOperationIds(String exampleDir) {
  final raw = File(p.join(exampleDir, 'orpc', 'spec.json')).readAsStringSync();
  final doc = jsonDecode(raw) as Map<String, Object?>;
  final paths = doc['paths']! as Map<String, Object?>;
  final ids = <String>{};
  for (final pathItem in paths.values) {
    final operations = pathItem! as Map<String, Object?>;
    for (final operation in operations.values) {
      if (operation is Map<String, Object?> &&
          operation['operationId'] is String) {
        ids.add(operation['operationId']! as String);
      }
    }
  }
  return ids;
}

void main() {
  late ConformanceServer server;
  late RPCLink link;
  late Api api;
  final calledProcedures = <String>{};
  Object? lastInput;

  Future<Object?> recordProcedure(
    ORPCClientInterceptorOptions options,
    Future<Object?> Function([ORPCClientInterceptorOptions? options]) next,
  ) {
    calledProcedures.add(options.path.join('.'));
    lastInput = options.input;
    return next();
  }

  setUpAll(() async {
    server = await ConformanceServer.start();
    link = RPCLink(origin: server.origin, url: '/rpc');
    api = Api(link, interceptors: [recordProcedure]);
  });

  tearDownAll(() async {
    link.close(force: true);
    await server.close();
  });

  group('values', () {
    test(
      'values.natives round-trips every native type with Dart types',
      () async {
        final count = BigInt.parse('9007199254740993');
        final when = DateTime.utc(2025, 6, 15, 12, 30, 45, 123);
        final launch = DateTime.utc(2025, 1, 1);
        final release = DateTime.utc(2026, 2, 3, 4, 5, 6);

        final result = await api.values.natives(
          ValuesNativesInput(
            count: count,
            when: when,
            tags: {'alpha', 'beta', 'gamma'},
            lookup: {'launch': launch, 'release': release},
          ),
        );

        expect(result.count, isA<BigInt>());
        expect(result.count, count);
        expect(result.when, isA<DateTime>());
        expect(result.when.isUtc, isTrue);
        expect(result.when, when);
        expect(result.tags, isA<Set<String>>());
        expect(result.tags.toList(), ['alpha', 'beta', 'gamma']);
        expect(result.lookup, isA<Map<String, DateTime>>());
        expect(result.lookup, {'launch': launch, 'release': release});
        expect(result.url, isA<Uri>());
        expect(result.url, Uri.parse('https://example.com/native?x=1'));
        expect(result.nan.isNaN, isTrue);
        expect(result.inf, double.infinity);
        expect(result.negInf, double.negativeInfinity);
        expect(result.nested.dates, isA<Set<DateTime>>());
        expect(result.nested.dates, {when});
        expect(result.nested.byId, isA<Map<BigInt, Uri>>());
        expect(result.nested.byId, {
          count: Uri.parse('https://example.com/nested'),
        });
      },
    );

    test(
      'values.echo round-trips natives, nested values, and undefined vs null',
      () async {
        expect(await api.values.echo(), isNull);
        expect(lastInput, same(undefined));
        expect(await api.values.echo(input: undefined), isNull);
        expect(lastInput, same(undefined));
        expect(await api.values.echo(input: null), isNull);
        expect(lastInput, isNull);
        expect(await api.values.echo(input: true), isTrue);
        expect(await api.values.echo(input: 42), 42);
        expect(await api.values.echo(input: 3.5), 3.5);
        expect((await api.values.echo(input: double.nan))! as double, isNaN);
        expect(await api.values.echo(input: double.infinity), double.infinity);
        expect(
          await api.values.echo(input: double.negativeInfinity),
          double.negativeInfinity,
        );

        final big = BigInt.parse('-123456789012345678901234567890');
        final echoedBig = await api.values.echo(input: big);
        expect(echoedBig, isA<BigInt>());
        expect(echoedBig, big);

        final dt = DateTime.utc(2025, 3, 4, 5, 6, 7, 890);
        final echoedDt = await api.values.echo(input: dt);
        expect(echoedDt, isA<DateTime>());
        expect(echoedDt, dt);

        final url = Uri.parse('https://example.com/path?a=1#frag');
        final echoedUrl = await api.values.echo(input: url);
        expect(echoedUrl, isA<Uri>());
        expect(echoedUrl, url);

        final setVal = <Object?>{'one', BigInt.from(2), dt};
        final echoedSet = await api.values.echo(input: setVal);
        expect(echoedSet, isA<Set<Object?>>());
        expect((echoedSet! as Set<Object?>).toList(), [
          'one',
          BigInt.from(2),
          dt,
        ]);

        final mapVal = RPCMap<Object?, Object?>({BigInt.two: url, 'when': dt});
        final echoedMap = await api.values.echo(input: mapVal);
        expect(echoedMap, isA<RPCMap<Object?, Object?>>());
        expect(echoedMap, {BigInt.two: url, 'when': dt});

        // Object properties with `undefined` are omitted while `null` stays.
        final echoedObj =
            await api.values.echo(
                  input: <String, Object?>{
                    'kept': null,
                    'omitted': undefined,
                    'nested': <String, Object?>{
                      'list': <Object?>[undefined, null, 1],
                    },
                  },
                )
                as Map<String, Object?>;
        expect(echoedObj.containsKey('kept'), isTrue);
        expect(echoedObj['kept'], isNull);
        expect(echoedObj.containsKey('omitted'), isFalse);
        expect(echoedObj['nested'], {
          'list': [null, null, 1],
        });
      },
    );

    test(
      'values.nothing and values.ping return Object? for empty content',
      () async {
        final Future<Object?> nothing = api.values.nothing();
        final Future<Object?> ping = api.values.ping();
        expect(await nothing, isNull);
        expect(await ping, isNull);
        expect(lastInput, same(undefined));
      },
    );
  });

  group('schemas', () {
    test(
      'schemas.profile decodes named component, enum, and optional-nullable',
      () async {
        final profile = await api.schemas.profile(
          SchemasProfileInput(id: 'user-42'),
        );
        expect(profile.id, 'user-42');
        expect(profile.name, 'Ada');
        expect(profile.role, ProfileRole.admin);
        expect(profile.createdAt, DateTime.utc(1970, 1, 1));
        expect(profile.createdAt.isUtc, isTrue);
        expect(profile.score, BigInt.parse('9007199254740993'));
        expect(profile.tags, {'alpha', 'beta'});
        // Server returns `nick: undefined`, which is omitted on the wire.
        expect(profile.json.containsKey('nick'), isFalse);
        expect(profile.nick, isNull);
        expect(profile.rating, 4.5);
        expect(profile.age, 30);
        expect(profile.active, isTrue);
        expect(profile.weights, {'a': 1.5, 'b': 2.0});
        expect(profile.weights['b'], isA<double>());
        expect(profile.milestones, {
          'launch': DateTime.utc(1970, 1, 1, 0, 0, 1),
        });

        final withSince = await api.schemas.profile(
          SchemasProfileInput(id: 'user-43', since: DateTime.utc(2025, 1, 1)),
        );
        expect(withSince.id, 'user-43');
      },
    );

    test(
      'void, undefined, null, any, optional, and nullable outputs',
      () async {
        final Future<Object?> voidCall = api.schemas.voidOut();
        final Future<Object?> undefCall = api.schemas.undefinedOut();
        final Future<void> nullCall = api.schemas.nullOut();
        expect(await voidCall, isNull);
        expect(await undefCall, isNull);
        await nullCall;

        expect(await api.schemas.anyOut(), isNull);
        expect(lastInput, same(undefined));
        expect(await api.schemas.anyOut(input: null), isNull);
        expect(lastInput, isNull);
        expect(await api.schemas.anyOut(input: undefined), isNull);
        expect(lastInput, same(undefined));
        expect(await api.schemas.anyOut(input: 'hello'), 'hello');
        expect(
          await api.schemas.anyOut(
            input: <String, Object?>{'n': BigInt.from(9)},
          ),
          {'n': BigInt.from(9)},
        );

        await expectLater(
          api.schemas.optionalOut(SchemasOptionalOutInput(present: false)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('schemas.optionalOut: '),
            ),
          ),
        );
        final Profile optProfile = await api.schemas.optionalOut(
          SchemasOptionalOutInput(present: true),
        );
        expect(optProfile.id, 'u1');
        expect(optProfile.name, 'Ada');

        expect(
          await api.schemas.nullableOut(
            SchemasNullableOutInput(present: false),
          ),
          isNull,
        );
        final Profile? nullableProfile = await api.schemas.nullableOut(
          SchemasNullableOutInput(present: true),
        );
        expect(nullableProfile?.id, 'u1');
        expect(nullableProfile?.role, ProfileRole.admin);
      },
    );

    test('schemas.optionalInput handles omitted and provided input', () async {
      expect(await api.schemas.optionalInput(), 'default');
      expect(
        await api.schemas.optionalInput(
          input: SchemasOptionalInputInput(label: 'custom'),
        ),
        'custom',
      );
    });

    test(
      'schemas.union round-trips variants through constructors and getters',
      () async {
        final textOut = await api.schemas.union(
          SchemasUnionInput.text(SchemasUnionInputText(body: 'hello')),
        );
        expect(textOut.kind, 'text');
        expect(textOut.asText?.body, 'hello');
        expect(textOut.asMetric, isNull);

        final metricOut = await api.schemas.union(
          SchemasUnionInput.metric(SchemasUnionInputMetric(value: 42.5)),
        );
        expect(metricOut.kind, 'metric');
        expect(metricOut.asMetric?.value, 42.5);
        expect(metricOut.asText, isNull);
      },
    );

    test('schemas.tree round-trips recursive component', () async {
      final input = TreeNode(
        id: 'root',
        children: [
          TreeNode(
            id: 'left',
            children: [TreeNode(id: 'leaf', children: const [])],
          ),
          TreeNode(id: 'right', children: const []),
        ],
      );
      final out = await api.schemas.tree(input);
      expect(out.id, 'root');
      expect(out.children.map((c) => c.id), ['left', 'right']);
      expect(out.children.first.children.single.id, 'leaf');
      expect(out.children.last.children, isEmpty);
    });

    test(
      'schemas.tupleAndRecord decodes tuple, record, and double list',
      () async {
        final out = await api.schemas.tupleAndRecord();
        expect(out.pair, ['rank', 1]);
        expect(out.scores, {'first': 1.0, 'second': 2.5});
        expect(out.scores['first'], isA<double>());
        expect(out.values, [1.0, 2.5, 3.0]);
        expect(out.values, everyElement(isA<double>()));
      },
    );
  });

  group('inferred', () {
    test(
      'inferred.record and inferred.list decode TaskRecord interface',
      () async {
        final task = await api.inferred.record();
        expect(task.id, 't1');
        expect(task.position, 1);
        expect(task.position, isA<int>());
        expect(task.weight, 2.5);
        expect(task.done, isFalse);
        expect(task.due, DateTime.utc(1970, 1, 1));
        expect(task.note, 'first');
        // Server sends explicit `maybe: null`, distinct from omitted (`null`).
        expect(task.maybe, (value: null));
        expect(task.tags, ['core']);
        expect(task.extra, {'priority': 1.5});
        expect(task.status, TaskRecordStatus.open);
        expect(task.pair, ['k', 3]);
        expect(task.homepage, Uri.parse('https://example.com/tasks/1'));
        expect(task.owner.id, 'o1');
        expect(task.owner.name, 'Sam');

        final custom = await api.inferred.record(
          input: InferredRecordInput(id: 'custom-9'),
        );
        expect(custom.id, 'custom-9');

        final list = await api.inferred.list();
        expect(list.map((t) => t.id), ['t1', 't2']);
      },
    );

    test('inferred.money decodes inferred class component', () async {
      final money = await api.inferred.money(
        InferredMoneyInput(cents: 1299, currency: 'EUR'),
      );
      expect(money.cents, 1299);
      expect(money.currency, 'EUR');
    });

    test('inferred.shape decodes inferred discriminated union', () async {
      final circle = await api.inferred.shape(
        InferredShapeInput(kind: InferredShapeInputKind.circle),
      );
      expect(circle.kind, 'circle');
      expect(circle.asCircle?.radius, 5.0);
      expect(circle.asSquare, isNull);

      final square = await api.inferred.shape(
        InferredShapeInput(kind: InferredShapeInputKind.square),
      );
      expect(square.kind, 'square');
      expect(square.asSquare?.side, 4.0);
      expect(square.asCircle, isNull);

      final constructed = InferredShapeOutput.circle(
        InferredShapeOutputCircle(radius: 9),
      );
      expect(constructed.asCircle?.radius, 9.0);
    });

    test(
      'inferred.maybeRecord, unionOther, unknownOut, and asyncNothing',
      () async {
        expect(
          await api.inferred.maybeRecord(
            InferredMaybeRecordInput(found: false),
          ),
          isNull,
        );
        final found = await api.inferred.maybeRecord(
          InferredMaybeRecordInput(found: true),
        );
        expect(found?.id, 't1');

        expect(
          await api.inferred.unionOther(
            InferredUnionOtherInput(asNumber: false),
          ),
          'seven',
        );
        expect(
          await api.inferred.unionOther(
            InferredUnionOtherInput(asNumber: true),
          ),
          7,
        );

        expect(await api.inferred.unknownOut(), {'opaque': true});
        expect(await api.inferred.asyncNothing(), isNull);
      },
    );
  });

  group('http', () {
    test(
      'http.getAllowed uses GET with Date and falls back to POST past maxUrlLength',
      () async {
        final getLink = RPCLink(
          origin: server.origin,
          url: '/rpc',
          method: (_, _, _) => 'GET',
        );
        addTearDown(() => getLink.close(force: true));
        final getApi = Api(getLink, interceptors: [recordProcedure]);

        final when = DateTime.utc(2025, 5, 6, 7, 8, 9);
        final withInput = await getApi.http.getAllowed(
          input: HttpGetAllowedInput(message: 'hello', at: when),
        );
        expect(withInput.method, 'GET');
        expect(withInput.message, 'hello');
        expect(withInput.at, when);

        final omitted = await getApi.http.getAllowed();
        expect(omitted.method, 'GET');
        expect(omitted.message, '');
        expect(omitted.at, isNull);

        final longMessage = 'x' * 2500;
        final fallback = await getApi.http.getAllowed(
          input: HttpGetAllowedInput(message: longMessage),
        );
        expect(fallback.method, 'POST');
        expect(fallback.message, longMessage);
        expect(fallback.at, isNull);
      },
    );

    test('http.inspect uses GET and forwards custom headers', () async {
      final getLink = RPCLink(
        origin: server.origin,
        url: '/rpc',
        method: (_, _, _) => 'GET',
        headers: (_, _, _) => {'x-example-header': 'typed-client'},
      );
      addTearDown(() => getLink.close(force: true));
      final getApi = Api(getLink, interceptors: [recordProcedure]);

      final inspected = await getApi.http.inspect(
        input: HttpInspectInput(tag: 'v1'),
      );
      expect(inspected.method, 'GET');
      expect(inspected.tag, 'v1');
      expect(inspected.headers['x-example-header'], 'typed-client');
    });

    test('http.postOnly succeeds over POST and rejects GET', () async {
      final ok = await api.http.postOnly(HttpPostOnlyInput(ok: true));
      expect(ok.ok, isTrue);

      final getLink = RPCLink(
        origin: server.origin,
        url: '/rpc',
        method: (_, _, _) => 'GET',
      );
      addTearDown(() => getLink.close(force: true));
      final getApi = Api(getLink);

      await expectLater(
        getApi.http.postOnly(HttpPostOnlyInput(ok: true)),
        throwsA(
          isA<MalformedResponseError>().having(
            (e) => e.response.status,
            'status',
            404,
          ),
        ),
      );
    });
  });

  group('errors', () {
    test(
      'errors.defined decodes every defined error through ErrorsDefinedError',
      () async {
        final ok = await api.errors.defined(
          ErrorsDefinedInput(code: ErrorsDefinedInputCode.ok),
        );
        expect(ok.ok, isTrue);

        await expectLater(
          api.errors.defined(
            ErrorsDefinedInput(
              code: ErrorsDefinedInputCode.notFound,
              id: 'doc-7',
            ),
          ),
          throwsA(
            isA<ORPCError>().having(
              (error) {
                final wrapped = ErrorsDefinedError(error);
                expect(error.defined, isTrue);
                expect(error.code, 'NOT_FOUND');
                expect(error.message, 'Item not found');
                expect(wrapped.isNotFound, isTrue);
                expect(wrapped.isForbidden, isFalse);
                expect(wrapped.isConflict, isFalse);
                expect(wrapped.forbiddenData, isNull);
                expect(wrapped.conflictData, isNull);
                final data = wrapped.notFoundData!;
                expect(data.id, 'doc-7');
                expect(data.when, DateTime.utc(1970, 1, 1));
                expect(data.score, BigInt.from(42));
                return data.id;
              },
              'notFoundData.id',
              'doc-7',
            ),
          ),
        );

        await expectLater(
          api.errors.defined(
            ErrorsDefinedInput(code: ErrorsDefinedInputCode.forbidden),
          ),
          throwsA(
            isA<ORPCError>().having(
              (error) {
                final wrapped = ErrorsDefinedError(error);
                expect(error.defined, isTrue);
                expect(error.code, 'FORBIDDEN');
                expect(error.message, 'Access denied');
                expect(wrapped.isForbidden, isTrue);
                expect(wrapped.isNotFound, isFalse);
                expect(wrapped.isConflict, isFalse);
                expect(wrapped.forbiddenData, isNull);
                expect(wrapped.notFoundData, isNull);
                expect(wrapped.conflictData, isNull);
                return wrapped.isForbidden;
              },
              'isForbidden',
              isTrue,
            ),
          ),
        );

        await expectLater(
          api.errors.defined(
            ErrorsDefinedInput(code: ErrorsDefinedInputCode.conflict),
          ),
          throwsA(
            isA<ORPCError>().having(
              (error) {
                final wrapped = ErrorsDefinedError(error);
                expect(error.defined, isTrue);
                expect(error.code, 'CONFLICT');
                expect(wrapped.isConflict, isTrue);
                expect(wrapped.isNotFound, isFalse);
                expect(wrapped.isForbidden, isFalse);
                final data = wrapped.conflictData!;
                expect(data.at, DateTime.utc(1970, 1, 1, 0, 0, 1));
                expect(data.keys, {'k1', 'k2'});
                return data.keys;
              },
              'conflictData.keys',
              {'k1', 'k2'},
            ),
          ),
        );
      },
    );

    test(
      'errors.undefinedError returns undefined ORPCError with native data',
      () async {
        final ok = await api.errors.undefinedError(
          ErrorsUndefinedErrorInput(throwError: false),
        );
        expect(ok.ok, isTrue);

        try {
          await api.errors.undefinedError(
            ErrorsUndefinedErrorInput(
              code: 'NOT_FOUND',
              message: 'Unexpected failure',
              includeNatives: true,
              throwError: true,
            ),
          );
          fail('Expected ORPCError');
        } on ORPCError catch (error) {
          expect(error.defined, isFalse);
          expect(error.code, 'NOT_FOUND');
          expect(error.message, 'Unexpected failure');
          final data = error.data! as Map<String, Object?>;
          expect(data['at'], DateTime.utc(1970, 1, 1));
          expect(data['count'], BigInt.from(99));
          expect(data['url'], Uri.parse('https://example.com/error'));

          // An undefined error with the same code is not a defined error.
          final wrapped = ErrorsDefinedError(error);
          expect(wrapped.isNotFound, isFalse);
          expect(wrapped.notFoundData, isNull);
        }
      },
    );

    test(
      'safe distinguishes success, defined error, and undefined error',
      () async {
        final okResult = await safe(
          api.errors.defined(
            ErrorsDefinedInput(code: ErrorsDefinedInputCode.ok),
          ),
        );
        expect(okResult.isSuccess, isTrue);
        expect(okResult.data?.ok, isTrue);
        expect(okResult.error, isNull);
        expect(okResult.definedError, isNull);

        final definedResult = await safe(
          api.errors.defined(
            ErrorsDefinedInput(code: ErrorsDefinedInputCode.notFound, id: 's1'),
          ),
        );
        expect(definedResult.isSuccess, isFalse);
        expect(definedResult.data, isNull);
        expect(definedResult.definedError, isNotNull);
        expect(definedResult.error, same(definedResult.definedError));
        expect(
          ErrorsDefinedError(definedResult.definedError!).notFoundData?.id,
          's1',
        );

        final undefinedResult = await safe(
          api.errors.undefinedError(
            ErrorsUndefinedErrorInput(
              code: 'BAD_REQUEST',
              message: 'Invalid payload',
              includeNatives: false,
              throwError: true,
            ),
          ),
        );
        expect(undefinedResult.isSuccess, isFalse);
        expect(undefinedResult.data, isNull);
        expect(undefinedResult.definedError, isNull);
        expect(
          undefinedResult.error,
          isA<ORPCError>()
              .having((e) => e.defined, 'defined', isFalse)
              .having((e) => e.code, 'code', 'BAD_REQUEST')
              .having((e) => e.message, 'message', 'Invalid payload'),
        );
      },
    );
  });

  group('streams', () {
    test(
      'streams.ticks yields typed events, metadata, and returnValue',
      () async {
        final stream = api.streams.ticks(
          input: StreamsTicksInput(count: 3, retryMs: 250),
        );
        final events = await stream.toList();
        final ret = await stream.returnValue;

        expect(events.map((e) => (e.n, e.at)), [
          (1, DateTime.utc(1970, 1, 1, 0, 0, 1)),
          (2, DateTime.utc(1970, 1, 1, 0, 0, 2)),
          (3, DateTime.utc(1970, 1, 1, 0, 0, 3)),
        ]);
        expect(events.map((e) => getEventMeta(e)?.id), ['1', '2', '3']);
        expect(events.map((e) => getEventMeta(e)?.retry), [250, 250, 250]);
        expect(ret.total, 3);
      },
    );

    test('streams.ticks resumes from lastEventId', () async {
      final stream = api.streams.ticks(
        input: StreamsTicksInput(count: 2),
        options: const ClientOptions(lastEventId: '2'),
      );
      final events = await stream.toList();
      final ret = await stream.returnValue;

      expect(events.map((e) => e.n), [3, 4]);
      expect(events.map((e) => getEventMeta(e)?.id), ['3', '4']);
      expect(ret.total, 2);
    });

    test(
      'streams.withError emits events then fails with typed ORPCError',
      () async {
        final stream = api.streams.withError(
          input: StreamsWithErrorInput(yieldBeforeError: 2, code: 'CONFLICT'),
        );
        final received = <int>[];
        final receivedIds = <String?>[];
        final errorCompleter = Completer<Object>();

        final sub = stream.listen(
          (event) {
            received.add(event.n);
            receivedIds.add(getEventMeta(event)?.id);
          },
          onError: (Object error) {
            if (!errorCompleter.isCompleted) {
              errorCompleter.complete(error);
            }
          },
          cancelOnError: true,
        );
        addTearDown(sub.cancel);

        final streamError = await errorCompleter.future;
        expect(received, [1, 2]);
        expect(receivedIds, ['1', '2']);
        expect(streamError, isA<ORPCError>());
        final orpcError = streamError as ORPCError;
        expect(orpcError.code, 'CONFLICT');
        expect(orpcError.message, 'Stream failed');
        expect(orpcError.data, {'at': DateTime.utc(1970, 1, 1)});

        await expectLater(stream.returnValue, throwsA(same(streamError)));
      },
    );

    test(
      'streams.resumable completes remaining events with lastEventId',
      () async {
        final first = api.streams.resumable(
          StreamsResumableInput(
            key: 'example-resumable',
            total: 4,
            failAfter: 2,
            retryMs: 15,
          ),
        );
        final firstEvents = <StreamTick>[];
        final firstError = Completer<Object>();
        final firstSub = first.listen(
          firstEvents.add,
          onError: (Object error) {
            if (!firstError.isCompleted) firstError.complete(error);
          },
          cancelOnError: true,
        );
        addTearDown(firstSub.cancel);

        expect(
          await firstError.future,
          isA<ORPCError>().having((e) => e.code, 'code', 'SERVICE_UNAVAILABLE'),
        );
        expect(firstEvents.map((e) => e.seq), [1, 2]);
        final lastId = getEventMeta(firstEvents.last)?.id;
        expect(lastId, '2');
        expect(getEventMeta(firstEvents.first)?.retry, 15);

        final second = api.streams.resumable(
          StreamsResumableInput(
            key: 'example-resumable',
            total: 4,
            failAfter: 2,
            retryMs: 15,
          ),
          options: ClientOptions(lastEventId: lastId),
        );
        final secondEvents = await second.toList();
        final ret = await second.returnValue;
        expect(secondEvents.map((e) => (e.seq, e.at)), [
          (3, DateTime.utc(1970, 1, 1, 0, 0, 3)),
          (4, DateTime.utc(1970, 1, 1, 0, 0, 4)),
        ]);
        expect(secondEvents.map((e) => getEventMeta(e)?.id), ['3', '4']);
        expect(ret.resumedFrom, '2');
        expect(ret.delivered, 2.0);
      },
    );

    test('cancelling streams.endless closes the server connection', () async {
      expect(await server.waitForOpenStreams(0), 0);

      // Subscription cancel closes the connection and fails returnValue.
      final stream1 = api.streams.endless(
        input: StreamsEndlessInput(intervalMs: 15),
      );
      final firstEvent = Completer<StreamsEndlessEvent>();
      final sub = stream1.listen((event) {
        if (!firstEvent.isCompleted) firstEvent.complete(event);
      });
      final tick = await firstEvent.future;
      expect(tick.seq, 1.0);
      expect(getEventMeta(tick)?.id, '1');
      expect(await server.openStreams(), 1);

      await sub.cancel();
      await expectLater(stream1.returnValue, throwsStateError);
      expect(await server.waitForOpenStreams(0), 0);

      // CancelToken also closes the server connection.
      final token = CancelToken();
      final stream2 = api.streams.endless(
        input: StreamsEndlessInput(intervalMs: 15),
        options: ClientOptions(signal: token),
      );
      final secondEvent = Completer<StreamsEndlessEvent>();
      final secondError = Completer<Object>();
      final sub2 = stream2.listen(
        (event) {
          if (!secondEvent.isCompleted) secondEvent.complete(event);
        },
        onError: (Object error) {
          if (!secondError.isCompleted) secondError.complete(error);
        },
        cancelOnError: true,
      );
      addTearDown(sub2.cancel);

      expect((await secondEvent.future).seq, 1.0);
      expect(await server.openStreams(), 1);

      token.cancel('done');
      await secondError.future;
      await sub2.cancel();
      expect(await server.waitForOpenStreams(0), 0);
    });
  });

  group('live', () {
    test(
      'live.changes receives initial, notify, and counter bump events',
      () async {
        final changes = api.live.changes();
        final queue = StreamIterator<LiveChangesEvent>(changes);
        addTearDown(queue.cancel);

        expect(await queue.moveNext(), isTrue);
        expect(queue.current.namespaces, ['*']);

        final notified = await api.live.notify(
          LiveNotifyInput(namespaces: ['tasks', 'users']),
        );
        expect(notified.listeners, 1);
        expect(await queue.moveNext(), isTrue);
        expect(queue.current.namespaces, ['tasks', 'users']);

        final initial = await api.live.getCounter(
          LiveGetCounterInput(name: 'widgets'),
        );
        expect(initial.name, 'widgets');
        expect(initial.value, 0.0);

        final bumped = await api.live.bumpCounter(
          LiveBumpCounterInput(name: 'widgets', delta: 3, notify: true),
        );
        expect(bumped.name, 'widgets');
        expect(bumped.value, 3.0);
        expect(await queue.moveNext(), isTrue);
        expect(queue.current.namespaces, ['widgets']);

        final after = await api.live.getCounter(
          LiveGetCounterInput(name: 'widgets'),
        );
        expect(after.value, 3.0);

        await queue.cancel();
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  group('retry (plain calls)', () {
    test('retry procedures execute plainly without retry plugins', () async {
      final ok = await api.retry.failThenSucceed(
        RetryFailThenSucceedInput(key: 'plain-ok', failCount: 0),
      );
      expect(ok.key, 'plain-ok');
      expect(ok.attempts, 1.0);

      await expectLater(
        api.retry.failThenSucceed(
          RetryFailThenSucceedInput(
            key: 'plain-fail',
            failCount: 1,
            code: 'BAD_REQUEST',
          ),
        ),
        throwsA(isA<ORPCError>().having((e) => e.code, 'code', 'BAD_REQUEST')),
      );

      final after = await api.retry.retryAfter(
        RetryRetryAfterInput(
          key: 'plain-after',
          failCount: 0,
          status: RetryRetryAfterInputStatus.tooManyRequests,
        ),
      );
      expect(after.key, 'plain-after');
      expect(after.attempts, 1.0);

      final slow = await api.retry.slow(RetrySlowInput(delayMs: 5));
      expect(slow.waitedMs, 5.0);
    });
  });

  group('decode mismatch', () {
    test(
      'mismatched wire result fails as FormatException naming the procedure',
      () async {
        final redirected = Api(
          _RedirectLink(link, const {
            'inferred.list': ['schemas', 'tupleAndRecord'],
            'streams.ticks': ['live', 'changes'],
          }),
        );

        await expectLater(
          redirected.inferred.list(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(startsWith('inferred.list: '), contains('Expected List')),
            ),
          ),
        );

        final badStream = redirected.streams.ticks();
        await expectLater(
          badStream.toList(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(startsWith('streams.ticks: '), contains('Expected int')),
            ),
          ),
        );
        await expectLater(
          badStream.returnValue,
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('streams.ticks: '),
            ),
          ),
        );
        expect(await server.waitForOpenStreams(0), 0);
      },
    );
  });

  test(
    'completeness guard: every procedure in orpc/spec.json was called',
    () async {
      final exampleDir = await resolveExampleDir();
      final specProcedures = _specOperationIds(exampleDir);
      expect(specProcedures, isNotEmpty);

      final missing = specProcedures.difference(calledProcedures).toList()
        ..sort();
      expect(
        missing,
        isEmpty,
        reason: 'Procedures in orpc/spec.json never called: $missing',
      );
    },
  );
}
