import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_pipelines_client.dart';
import 'package:kinhin_app/client/pipelines_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/pipeline.dart';
import 'package:kinhin_app/state/pipeline_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late DateTime now;
  late FakePipelinesClient client;
  late PipelineController pipeline;
  setUp(() {
    now = DateTime.utc(2026, 12, 24, 12);
    client = FakeKinhinClient(DemoFleet.running, now: () => now).pipelines;
    pipeline = PipelineController(client, 'vm-a1', now: () => now);
    addTearDown(pipeline.dispose);
  });

  test('an instance without a job is no failure', () async {
    client.ended.add('vm-a1');
    await pipeline.refresh();
    expect((pipeline.pipeline, pipeline.failure, pipeline.value!.endedAt), (null, null, null));
  });

  test('a job that ended keeps its last picture, and what never finished stands still', () async {
    await pipeline.refresh();
    expect(pipeline.clockFor(PipelineStepState.running, now), now);
    client.ended.add('vm-a1');
    final end = now;
    await pipeline.refresh();
    now = now.add(const Duration(minutes: 1));
    await pipeline.refresh();
    expect(pipeline.pipeline!.detail.jobs, hasLength(2));
    expect(pipeline.value!.endedAt, end);
    expect(pipeline.clockFor(PipelineStepState.running, now), end);
    expect(pipeline.clockFor(PipelineStepState.pending, now), end);
    expect(pipeline.clockFor(PipelineStepState.succeeded, now), now);
    client.ended.clear();
    await pipeline.refresh();
    expect(pipeline.value!.endedAt, isNull);
  });

  test('a job whose instance is deleted has ended too', () async {
    const gone = DaemonRefused("'vm-a1' is not a VM managed by kinhin");
    client.connection.failure = gone;
    await pipeline.refresh();
    expect((pipeline.pipeline, pipeline.failure), (null, gone));
    client.connection.failure = null;
    await pipeline.refresh();
    pipeline.openJob('1');
    await pipeline.openOutput(step: 0);
    final before = pipeline.output!.log;
    client.connection.failure = gone;
    await pipeline.refresh();
    expect((pipeline.failure, pipeline.value!.endedAt), (null, now));
    expect((pipeline.output!.log, pipeline.output!.failure), (before, null));
    client.connection.failure = const DaemonRefused('no');
    await pipeline.refresh();
    expect(pipeline.failure, isA<DaemonRefused>());
  });

  test('goes from the jobs to the steps to the output, and back', () async {
    await pipeline.refresh();
    expect((pipeline.job, pipeline.stage, pipeline.step, pipeline.output), (null, null, null, null));
    pipeline.openJob('1');
    expect((pipeline.job!.name, pipeline.stage), ('build', null));
    final opening = pipeline.openOutput(step: 2);
    expect((pipeline.step!.name, pipeline.output), ('pnpm build', null));
    await opening;
    expect(pipeline.output!.log!.text, contains('pnpm build'));
    pipeline.back();
    expect((pipeline.job!.name, pipeline.stage, pipeline.output), ('build', null, null));
    await pipeline.openOutput();
    expect((pipeline.stage, pipeline.step), ((job: '1', step: null), null));
    expect(pipeline.output!.stage, (job: '1', step: null));
    pipeline
      ..back()
      ..back();
    expect(pipeline.job, isNull);
  });

  test('output that cannot be read, or is gone, keeps the text from before', () async {
    await pipeline.refresh();
    pipeline.openJob('1');
    await pipeline.openOutput(step: 0);
    final before = pipeline.output!.log;
    client.log = null;
    await pipeline.refresh();
    expect((pipeline.output!.log, pipeline.output!.failure), (before, null));
    final failing = PipelineController(_NoOutput(client), 'vm-a1');
    addTearDown(failing.dispose);
    await failing.refresh();
    failing.openJob('1');
    await failing.openOutput();
    expect(failing.output!.failure, isA<DaemonRefused>());
    expect((failing.output!.log, failing.failure), (null, null));
  });
}

/// A daemon that finds the pipeline and not its output.
final class _NoOutput implements PipelinesClient {
  _NoOutput(this._client);

  final PipelinesClient _client;

  @override
  Future<Pipeline?> pipeline(String instance) => _client.pipeline(instance);

  @override
  Future<PipelineLog?> output(String instance, PipelineStage stage) async => throw const DaemonRefused('HTTP 500');

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
