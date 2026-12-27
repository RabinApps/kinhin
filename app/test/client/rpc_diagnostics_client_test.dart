import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_diagnostics_client.dart';
import 'package:kinhin_app/rpc/relay_channel.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/rpc/socket_channel.dart';
import 'package:kinhin_app/schema/container_action.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:path/path.dart' as p;

final class _RecordingChannel implements RpcChannel {
  Object? answer;
  RpcFailure? failure;
  final List<(String, Object?)> calls = [];

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add((method.raw, payload));
    if (failure case final failure?) throw failure;
    return answer;
  }
}

const _options = BenchmarkOptions(
  suites: [BenchmarkOptionsSuite.boot],
  intensity: BenchmarkOptionsIntensity.quick,
  allToolchains: false,
  toolchains: [],
  confirmed: true,
  force: false,
  includeHost: false,
  keep: false,
);

void main() {
  late _RecordingChannel channel;
  late RpcDiagnosticsClient client;
  final fake = FakeKinhinClient(DemoFleet.running).diagnostics;
  Object? wire(Object? value) => jsonDecode(jsonEncode(value));
  setUp(() {
    channel = _RecordingChannel();
    client = RpcDiagnosticsClient(channel);
  });

  test('reads the healing events, the log and the benchmark', () async {
    channel.answer = wire(await fake.healing());
    expect(wire(await client.healing()), channel.answer);
    channel.answer = wire(await fake.logs());
    expect(wire(await client.logs()), channel.answer);
    await fake.startBenchmark(_options);
    channel.answer = wire(await fake.benchmark());
    expect(wire(await client.benchmark()), channel.answer);
    expect([for (final (method, _) in channel.calls) method], ['healing_status', 'logs', 'bench_status']);
  });

  test('each action calls its method', () async {
    await client.approveHealing('h-1');
    await client.dismissHealing('h-2');
    await client.startBenchmark(_options);
    await client.cancelBenchmark('bench-1');
    expect(
      wire([
        for (final (method, payload) in channel.calls) [method, payload],
      ]),
      [
        [
          'healing_approve',
          {'id': 'h-1'},
        ],
        [
          'healing_dismiss',
          {'id': 'h-2'},
        ],
        ['bench_start', wire(_options)],
        [
          'bench_cancel',
          {'runID': 'bench-1'},
        ],
      ],
    );
  });

  test('an answer it cannot read is a failure like any other', () {
    channel.answer = {'enabled': 'yes'};
    expect(client.healing(), throwsA(isA<UnreadableAnswer>()));
  });

  test('a daemon that does not know a method is too old', () {
    channel.failure = const DaemonTooOld();
    expect(client.logs(), throwsA(isA<DaemonTooOld>()));
    expect(client.benchmark(), throwsA(isA<DaemonTooOld>()));
  });

  test('no benchmark is an answer, and nothing to cancel', () async {
    channel.failure = const DaemonRefused('no benchmark run has been started');
    expect(await client.benchmark(), isNull);
    await client.cancelBenchmark('bench-1');
    channel.failure = const DaemonRefused('busy');
    expect(client.benchmark(), throwsA(isA<DaemonRefused>()));
    expect(client.cancelBenchmark('bench-1'), throwsA(isA<DaemonRefused>()));
  });

  test('the log files are beside the socket', () async {
    const path = '/home/me/kinhin/kinhin.sock';
    for (final channel in [SocketChannel(path), RelayChannel(null, path)]) {
      expect(p.split(await RpcDiagnosticsClient(channel).logsFolder()), [...p.split('/home/me/kinhin'), 'logs']);
    }
    expect(client.logsFolder(), throwsA(isA<DaemonTooOld>()));
  });

  test('reads the saved benchmarks, the containers and the outcome of a repair', () async {
    channel.answer = wire({'reports': await fake.benchmarkHistory()});
    expect(wire(await client.benchmarkHistory()), wire(await fake.benchmarkHistory()));
    channel.answer = wire(await fake.benchmarkReport('bench-1'));
    expect(wire(await client.benchmarkReport('bench-1')), channel.answer);
    channel.answer = wire(await fake.containers(null));
    expect(wire(await client.containers(null)), channel.answer);
    await client.containers(RuntimeId.docker);
    channel.answer = wire(await fake.repairCredentials());
    expect(wire(await client.repairCredentials()), channel.answer);
    expect(
      wire([
        for (final (method, payload) in channel.calls) [method, payload],
      ]),
      [
        ['bench_reports', null],
        [
          'bench_report',
          {'runID': 'bench-1'},
        ],
        ['containers_list', <String, Object?>{}],
        [
          'containers_list',
          {'runtime': 'docker'},
        ],
        ['credential_repair', null],
      ],
    );
  });

  test('changes a container and removes a volume', () async {
    for (final action in ContainerAction.values) {
      await client.changeContainer(RuntimeId.docker, 'd1', action);
    }
    await client.deleteVolume(RuntimeId.docker, 'pgdata');
    expect(
      [for (final (method, _) in channel.calls) method],
      [
        'container_start', 'container_stop', 'container_restart', 'container_delete', 'volume_delete', //
      ],
    );
    expect(channel.calls.first.$2, {'runtime': 'docker', 'id': 'd1'});
    expect(channel.calls.last.$2, {'runtime': 'docker', 'name': 'pgdata'});
  });
}
