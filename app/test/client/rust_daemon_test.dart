import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/recorded_daemon.dart';

/// The app's clients against what the Rust daemon really answered (`tool/record_daemon.dart`).
void main() {
  test('the generated types have every field of every answer', () {
    final readers = <String, Object Function(Object?)>{
      'ping': PingReply.fromJson,
      'status': FleetStatus.fromJson,
      'host_info': HostInfoReply.fromJson,
      'config_get': ConfigReply.fromJson,
      'config_validate': ConfigValidation.fromJson,
      'doctor': DoctorReply.fromJson,
    };
    void check(Object Function(Object?) read, RecordedDaemon daemon, String answer) {
      final payload = daemon.payload(answer);
      expect(jsonDecode(jsonEncode(read(payload))), payload, reason: answer);
    }

    for (final name in recordings) {
      final daemon = RecordedDaemon(name);
      readers.forEach((method, read) => check(read, daemon, method));
    }
    check(HealingSnapshot.fromJson, RecordedDaemon('ready'), 'healing_status');
    for (final moment in ['waiting', 'running', 'done']) {
      check(HealingSnapshot.fromJson, RecordedDaemon('healing'), moment);
    }
    for (final outcome in ['saved', 'unchanged', 'conflict', 'not_reloaded']) {
      check(ConfigEditReply.fromJson, RecordedDaemon('edits'), outcome);
    }
  });

  test('it lists the methods that it has, and no others', () {
    final daemon = RecordedDaemon('ready');
    final capabilities = PingReply.fromJson(daemon.payload('ping')).capabilities!;
    expect(capabilities, containsAll(['status', 'host_info', 'config_get', 'config_edit', 'healing_status']));
    for (final MapEntry(key: method, value: answer) in daemon.answers.entries) {
      expect(capabilities.contains(method), (answer! as Map).containsKey('payload'), reason: method);
    }
  });

  test('only a config that is missing or has no accounts leaves setup unfinished', () async {
    final complete = {
      for (final name in recordings) name: (await RpcKinhinClient(RecordedDaemon(name)).host.info()).setupComplete, //
    };
    expect(complete, {
      'ready': true,
      'webhook': true,
      'no_config': false,
      'no_accounts': false,
      'broken_config': true,
      'no_token': true,
    });
    final info = await RpcKinhinClient(RecordedDaemon('ready')).host.info();
    expect(info.system, HostSystem.linux);
    expect(info.runtimes, [RuntimeId.docker, RuntimeId.host]);
  });

  test('the config comes as text and settings, with what is wrong and what is hidden', () async {
    Future<(String?, bool, bool, bool)> read(String name) async {
      final file = await RpcKinhinClient(RecordedDaemon(name)).config.read();
      return (file.problem, file.masked, file.config != null, file.text.isEmpty);
    }

    expect(await read('ready'), (null, false, true, false));
    expect(await read('webhook'), (null, true, true, false));
    expect(await read('broken_config'), ('config: docker.max_slots must be Int', true, false, false));
    final (problem, _, _, isEmpty) = await read('no_config');
    expect(problem, startsWith('config not found at '));
    expect(isEmpty, isTrue);
  });

  test('the doctor says what it did not check', () async {
    final report = await RpcKinhinClient(RecordedDaemon('ready')).diagnostics.doctor();
    expect(report.reply.docker!.state, 'broken');
    expect(report.reply.notChecked, contains('toolchainCache'));
    expect(report.toolchainCache, isNull);
  });

  test('a method that was not ported means that the daemon is too old', () {
    final client = RpcKinhinClient(RecordedDaemon('ready'));
    expect(client.settings.telemetry(), throwsA(isA<DaemonTooOld>()));
    expect(client.diagnostics.benchmark(), throwsA(isA<DaemonTooOld>()));
  });

  test('healing says what waits, or that there is no fleet to look after', () async {
    final snapshot = await RpcKinhinClient(RecordedDaemon('ready')).diagnostics.healing();
    expect((snapshot.enabled, snapshot.automatic, snapshot.events.length), (true, true, 0));
    expect(
      RpcKinhinClient(RecordedDaemon('no_config')).diagnostics.healing(),
      throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', startsWith('the daemon has no fleet yet: '))),
    );
  });
}
