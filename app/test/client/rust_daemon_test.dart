import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/models/telemetry_overview.dart';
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
      'setup_status': SetupStatusReply.fromJson,
      'runtimes_status': RuntimesStatusReply.fromJson,
      'credential_status': CredentialStatusReply.fromJson,
      'isolation_status': IsolationStatusReply.fromJson,
      'telemetry_status': TelemetryStatus.fromJson,
    };
    const needsFleet = {'eta_status': EtaStatus.fromJson, 'healing_status': HealingSnapshot.fromJson};
    void check(Object Function(Object?) read, RecordedDaemon daemon, String answer) {
      final payload = daemon.payload(answer);
      expect(jsonDecode(jsonEncode(read(payload))), payload, reason: answer);
    }

    for (final name in recordings) {
      final daemon = RecordedDaemon(name);
      readers.forEach((method, read) => check(read, daemon, method));
    }
    for (final name in ['ready', 'not_in_use', 'live']) {
      needsFleet.forEach((method, read) => check(read, RecordedDaemon(name), method));
    }
    check(PipelineDetail.fromJson, RecordedDaemon('live'), 'pipeline_detail');
    for (final moment in ['waiting', 'running', 'done']) {
      check(HealingSnapshot.fromJson, RecordedDaemon('healing'), moment);
    }
    check(ForgeProbeReply.fromJson, RecordedDaemon('tokens'), 'not_answering');
    check(ForgeProbeReply.fromJson, RecordedDaemon('tokens'), 'wrong_address');
    check(CredentialSetReply.fromJson, RecordedDaemon('tokens'), 'set');
    final tasks = RecordedDaemon('tasks');
    for (final list in ['first_list', 'running_list', 'task_list']) {
      check(TaskListReply.fromJson, tasks, list);
    }
    for (final detail in ['running_detail', 'task_detail']) {
      check(TaskDetailReply.fromJson, tasks, detail);
    }
    for (final log in ['running_log', 'task_log']) {
      check(TaskLogReply.fromJson, tasks, log);
    }
    check(TelemetryStatus.fromJson, tasks, 'telemetry_status');
    for (final outcome in ['task_save', 'save_unchanged', 'save_conflict']) {
      check(TaskSaveReply.fromJson, RecordedDaemon('task_save'), outcome);
    }
    final checks = RecordedDaemon('task_check');
    for (final source in ['task_analyze', 'analyze_empty']) {
      check(TaskAnalyzeReply.fromJson, checks, source);
    }
    check(TaskCheckReply.fromJson, checks, 'task_check');
    for (final report in checks.answers.keys.where((it) => it.contains('report') && it != 'report_unknown')) {
      check(TaskCheckReportReply.fromJson, checks, report);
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

  test('the daemon says why there is no fleet, and only two reasons leave setup unfinished', () async {
    final said = <String, (bool, String?)>{};
    for (final name in recordings) {
      final info = await RpcKinhinClient(RecordedDaemon(name)).host.info();
      said[name] = (info.setupComplete, info.setupProblem?.raw);
      final doctor = DoctorReply.fromJson(RecordedDaemon(name).payload('doctor'));
      expect(doctor.setupProblem?.raw, info.setupProblem?.raw, reason: name);
    }
    expect(said, {
      'ready': (true, null),
      'webhook': (true, null),
      'no_config': (false, 'config_missing'),
      'no_accounts': (false, 'no_accounts'),
      'broken_config': (true, 'config_invalid'),
      'no_token': (true, 'no_token'),
      'unsupported': (true, 'unsupported'),
      'not_in_use': (true, null),
      'live': (true, null),
      'strict': (true, null),
      'strict_accounts': (true, null),
      'sandbox_ready': (true, null),
      'host_route': (true, null),
    });
    final info = await RpcKinhinClient(RecordedDaemon('ready')).host.info();
    expect(info.system, HostSystem.linux);
    expect(info.runtimes, [RuntimeId.docker, RuntimeId.host]);
  });

  test('a file that is refused comes with its settings, unless it cannot be read as such', () async {
    final said = {
      for (final name in recordings)
        name: switch (await RpcKinhinClient(RecordedDaemon(name)).config.read()) {
          final file => (file.problem == null, file.config != null),
        },
    };
    expect(said['ready'], (true, true));
    expect(said['broken_config'], (false, false));
    expect(said['unsupported'], (true, true));
  });

  test('a token is stored also without a fleet to use it', () async {
    final tokens = RecordedDaemon('tokens').answers;
    final client = RpcKinhinClient(
      RecordedDaemon.of({
        'credential_set': tokens['set'],
        'credential_status': tokens['present'],
        'credential_delete': tokens['deleted'],
      }),
    ).accounts;
    expect(await client.setCredential(ForgeId.gitea, 'gitea', 'x'), startsWith('config not found at '));
    final present = (await client.credentialStatus()).where((token) => token.state == CredentialState.present);
    expect(present.map((token) => token.forge), [ForgeId.gitea]);
    await client.deleteCredential(ForgeId.gitea, 'gitea');
  });

  test('it lists the methods of tasks and telemetry', () {
    final daemon = RecordedDaemon('tasks');
    final capabilities = PingReply.fromJson(daemon.payload('ping')).capabilities!;
    expect(capabilities, containsAll(daemon.answers.keys.where((key) => RpcMethod.known.any((it) => it.raw == key))));
    expect(capabilities.where((method) => method.startsWith('task_')), hasLength(8));
  });

  test('telemetry says where each signal goes, and what failed', () async {
    final daemon = RecordedDaemon('tasks');
    final overview = TelemetryOverview(
      await RpcKinhinClient(daemon).settings.telemetry(),
      configured: true,
      now: DateTime.utc(2027),
    );
    expect(overview.state, TelemetryState.on);
    expect(overview.destinations, {
      for (final signal in ['logs', 'metrics', 'traces']) signal: 'http://127.0.0.1:9/v1/$signal',
    });
    expect(overview.prometheusUrl, 'http://127.0.0.1:19465/metrics');
    expect(overview.problem!.message, contains('Connection refused'));
    expect(overview.problem!.count, isPositive);
    expect(overview.problem!.age, greaterThan(const Duration(days: 1)));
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
    expect(report.reply.toolchainCache, isNull);
  });

  test('a method that it does not know means that the daemon is too old', () {
    // The recordings are older than the last methods, and refuse those in words that no daemon uses any more.
    final client = RpcKinhinClient(RecordedDaemon('ready')..answers.remove('bench_status'));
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
