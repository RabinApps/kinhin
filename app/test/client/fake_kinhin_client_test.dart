import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/models/accounts.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  Future<FleetStatus> statusOf(FakeKinhinClient client) => client.status(includeUsage: true);

  test('each demo starts in its situation', () async {
    final running = await statusOf(FakeKinhinClient(DemoFleet.running));
    expect((running.running, running.paused, running.records.length, running.queueDepth), (true, false, 5, 4));
    final idle = await statusOf(FakeKinhinClient(DemoFleet.idle));
    expect((idle.running, idle.records.length, idle.queueDepth), (true, 0, 0));
    expect((await statusOf(FakeKinhinClient(DemoFleet.paused))).paused, isTrue);
    expect((await statusOf(FakeKinhinClient(DemoFleet.stopped))).running, isFalse);
    expect(statusOf(FakeKinhinClient(DemoFleet.unreachable)), throwsA(isA<DaemonNotRunning>()));
  });

  test('the actions change the fleet', () async {
    final client = FakeKinhinClient(DemoFleet.running);
    await client.pause();
    expect((await statusOf(client)).paused, isTrue);
    await client.resume();
    expect((await statusOf(client)).paused, isFalse);
    await client.deleteVm('vm-a1');
    expect((await statusOf(client)).records.map((record) => record.id), isNot(contains('vm-a1')));
    await client.stop();
    expect((await statusOf(client)).running, isFalse);
    await client.start();
    expect((await statusOf(client)).running, isTrue);
  });

  test('pinned jobs come first, and go back to their place', () async {
    final client = FakeKinhinClient(DemoFleet.running);
    Future<List<String>> names() async => [for (final job in (await statusOf(client)).queuedJobs!) job.name];
    await client.pinQueuedJob('job-4');
    expect(await names(), ['e2e', 'deploy', 'build', 'test']);
    await client.pinQueuedJob('job-3', index: 0);
    expect(await names(), ['test', 'e2e', 'deploy', 'build']);
    await client.unpinQueuedJob('job-3');
    await client.unpinQueuedJob('job-1');
    expect(await names(), ['deploy', 'e2e', 'build', 'test']);
  });

  test('refuses what a daemon would refuse', () {
    final client = FakeKinhinClient(DemoFleet.running);
    expect(client.deleteVm('nope'), throwsA(isA<DaemonRefused>()));
    expect(client.pinQueuedJob('nope'), throwsA(isA<DaemonRefused>()));
  });

  test('two forges cannot say anything about a token without its scope', () async {
    final accounts = FakeKinhinClient(DemoFleet.running).accounts;
    for (final forge in ForgeId.known) {
      final request = ForgeProbeRequest(forge: forge, name: forge.raw, token: 'fine');
      expect((await accounts.probeForge(request)).problem != null, !forge.listsRepositories, reason: forge.raw);
    }
  });
}
