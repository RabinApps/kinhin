import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/queue_eta.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  test('only an instance with a job has a pipeline', () async {
    final client = FakeKinhinClient(DemoFleet.running).pipelines;
    expect((await client.pipeline('ctr-a1'))!.detail.granularity, PipelineGranularity.job);
    expect(await client.pipeline('vm-a2'), isNull);
    expect(client.pipeline('nope'), throwsA(isA<DaemonRefused>()));
    client.ended.add('vm-a1');
    expect(await client.pipeline('vm-a1'), isNull);
  });

  test('requeued jobs wait from the start again, and skipped ones are gone', () async {
    var now = DateTime.utc(2026, 12, 24);
    final client = FakeKinhinClient(DemoFleet.running, now: () => now);
    now = now.add(const Duration(minutes: 1));
    Future<List<FleetJobsReportEntry>> queue() async => (await client.status(includeUsage: false)).queuedJobs!;
    await client.pipelines.requeue(ForgeId.github);
    final again = (await queue()).where((job) => job.enqueuedAt!.toDateTime() == now);
    expect(again.map((job) => job.forge).toSet(), {'github'});
    await client.pipelines.skip(ForgeId.github);
    expect((await queue()).map((job) => job.forge), isNot(contains('github')));
    expect(client.pipelines.skip(ForgeId.gitlab), throwsA(isA<DaemonRefused>()));
  });

  test('the estimate counts down, and can be in every state', () async {
    var now = DateTime.utc(2026, 12, 24);
    final client = FakeKinhinClient(DemoFleet.running, now: () => now).pipelines;
    const vm = (instance: 'vm-a1', runner: 'vm-a1');
    expect((await client.eta()).running[vm], const Duration(seconds: 48));
    now = now.add(const Duration(seconds: 40));
    expect((await client.eta()).running[vm], const Duration(seconds: 8));
    now = now.add(const Duration(minutes: 10));
    expect((await client.eta()).running[vm], Duration.zero);
    for (final state in EtaState.values) {
      client.etaState = state;
      expect((await client.eta()).state, state);
    }
    client.etaState = null;
    expect(client.eta(), throwsA(isA<DaemonTooOld>()));
    expect((await FakeKinhinClient(DemoFleet.idle).pipelines.eta()).queueDepth, 0);
  });
}
