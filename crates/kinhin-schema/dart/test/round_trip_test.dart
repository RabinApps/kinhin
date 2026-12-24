import 'dart:convert';
import 'dart:io';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:test/test.dart';

import 'generated/rpc_types.dart';

/// The samples the Rust tests use too; `tests/codegen` writes them.
Map<String, Object?> samples(String name) =>
    jsonDecode(File('../tests/generated/$name').readAsStringSync()) as Map<String, Object?>;

/// What a peer reads after the value was written.
Object? written(Object? value) => jsonDecode(jsonEncode(value));

/// Null keys and `x-` notes are not written back.
Object? withoutEmptyKeys(Object? json) => switch (json) {
  Map<String, Object?>() => {
    for (final MapEntry(:key, :value) in json.entries)
      if (value != null && !key.startsWith('x-')) key: withoutEmptyKeys(value),
  },
  List<Object?>() => json.map(withoutEmptyKeys).toList(),
  _ => json,
};

Matcher failsWith(String message) =>
    throwsA(isA<FormatException>().having((error) => error.message, 'message', message));

void main() {
  test('every RPC type keeps all its keys', () {
    final all = samples('rpc-samples.json');
    expect(rpcTypes.keys, unorderedEquals(all.keys));
    for (final MapEntry(key: name, value: read) in rpcTypes.entries) {
      final sample = all[name]! as Map<String, Object?>;
      expect(written(read(sample['filled'])), sample['filled'], reason: '$name, filled');
      expect(written(read(sample['minimal'])), sample['minimal'], reason: '$name, minimal');
      expect(written(read(sample['future'])), sample['futureRead'], reason: '$name, future');
    }
  });

  test('a missing or null key is an error that names it', () {
    final all = samples('rpc-samples.json');
    for (final MapEntry(key: name, value: read) in rpcTypes.entries) {
      final minimal = (all[name]! as Map<String, Object?>)['minimal'];
      if (minimal is! Map<String, Object?>) continue;
      for (final key in minimal.keys) {
        expect(() => read({...minimal}..remove(key)), failsWith('$key: missing'), reason: name);
        expect(() => read({...minimal, key: null}), throwsFormatException, reason: '$name.$key');
      }
    }
  });

  test('an error says where it is and not what was there', () {
    expect(
      () => PingReply.fromJson({
        'pong': true,
        'capabilities': ['status', 3],
      }),
      failsWith('capabilities: [1]: expected text, found a number'),
    );
    expect(() => TokenReplaceRequest.fromJson({'pat': <Object?>[]}), failsWith('pat: expected text, found a list'));
    expect(() => PingReply.fromJson({'pong': 'yes'}), failsWith('pong: expected a Boolean, found text'));
    expect(
      () => PingReply.fromJson({'pong': true, 'protocol': 1.0}),
      failsWith('protocol: expected a whole number, found a number'),
    );
    expect(() => PingReply.fromJson(true), failsWith('expected an object, found a Boolean'));
    expect(
      () => FleetStatus.fromJson({
        ...(samples('rpc-samples.json')['FleetStatus']! as Map)['minimal'] as Map<String, Object?>,
        'queueByRepo': {'acme/web': <String, Object?>{}},
      }),
      failsWith('queueByRepo: acme/web: expected a whole number, found an object'),
    );
  });

  test('the documented envelopes round-trip', () {
    const text = '{"id":123456,"method":"status","payload":"eyJpbmNsdWRlVXNhZ2UiOmZhbHNlfQ=="}';
    final request = RpcRequest.fromJson(jsonDecode(text));
    expect(request.method, RpcMethod.status);
    expect(StatusRequest.fromJson(request.payload!.decode()).includeUsage, isFalse);
    expect(jsonEncode(request), text);

    final built = RpcRequest(
      id: 123456,
      method: RpcMethod.status,
      payload: Base64Json.encode(const StatusRequest(includeUsage: false)),
    );
    expect(jsonEncode(built), text);
    expect(jsonEncode(const RpcRequest(id: 7, method: RpcMethod.stop)), '{"id":7,"method":"stop"}');

    final failed = {'id': -1, 'ok': false, 'error': 'undecodable request'};
    expect(written(RpcResponse.fromJson(failed)), failed);
    expect(() => RpcResponse.fromJson({'id': 1, 'ok': true, 'payload': '{}'}), throwsFormatException);
  });

  test('an unknown enum value is kept', () {
    final request = ForgeJobsRequest.fromJson({'forge': 'sourcehut'});
    expect(request.forge.isKnown, isFalse);
    expect(request.forge.raw, 'sourcehut');
    expect(written(request), {'forge': 'sourcehut'});
    expect(ForgeId.fromJson('github'), ForgeId.github);
    expect(ForgeId.github.isKnown, isTrue);
  });

  test('dates convert to and from DateTime', () {
    final when = DateTime.utc(2026, 5, 9, 6, 13, 20, 500);
    expect(const ReferenceDate(800000000.5).toDateTime(), when);
    expect(ReferenceDate.fromDateTime(when), const ReferenceDate(800000000.5));
    expect(ReferenceDate.fromJson(0).toDateTime(), DateTime.utc(2001));

    expect(Iso8601Date.fromJson('2026-12-20T16:41:32Z').toDateTime(), DateTime.utc(2026, 12, 20, 16, 41, 32));
    expect(
      () => Iso8601Date.fromJson('2026-12-20T16:41:32.5Z'),
      failsWith('expected a date such as 2026-12-20T16:41:32Z'),
    );
  });

  test('the method table has a row for every known method', () {
    expect(methods.map((spec) => spec.method), unorderedEquals(RpcMethod.known));
    final spec = methodSpec(RpcMethod.pipelineDetail)!;
    expect(spec.gated, isFalse);
    expect((spec.request!.typeName, spec.request!.optional), ('VMDeleteRequest', false));
    expect((spec.response!.typeName, spec.response!.optional), ('PipelineDetail', true));
    expect(methodSpec(RpcMethod.fromJson('teleport')), isNull);
  });

  test('every valid config fixture round-trips', () {
    final fixtures = samples('config-samples.json');
    expect(fixtures, isNotEmpty);
    for (final MapEntry(key: name, value: json) in fixtures.entries) {
      expect(written(Config.fromJson(json)), withoutEmptyKeys(json), reason: name);
    }
  });

  test('a config keeps how a value was written', () {
    final config = Config.fromJson({
      'auto_resume': 'off',
      'labels': [null, 'mac', 12],
      'container': {
        'docker': 'on',
        'pools': {
          'small': {
            'docker': {'cache': true},
          },
        },
      },
    });
    expect(config.autoResume, const Toggle.ofText('off'));
    expect(config.labels, const [null, Scalar.ofText('mac'), Scalar.ofNumber(12)]);
    final docker = config.container!.docker! as ConfigContainerDockerValueScalar;
    expect(docker.value, const Toggle.ofText('on'));
    final pool = config.container!.pools!['small']!.docker! as ConfigContainerDockerValueSection;
    expect(pool.section.cache, const Toggle.ofBool(true));

    for (final value in [true, false]) {
      expect(written(Scalar.ofBool(value)), value);
      expect(written(Toggle.ofBool(value)), value);
    }
    for (final value in [12, 0.5]) {
      expect(written(Scalar.ofNumber(value)), value);
    }
    for (final value in ['yes', '12']) {
      expect(written(Scalar.ofText(value)), value);
      expect(written(Toggle.ofText(value)), value);
    }

    expect(() => Toggle.fromJson(1), failsWith('expected a Boolean, found a number'));
    expect(() => Scalar.fromJson(null), failsWith('expected one value, found null'));
  });
}
