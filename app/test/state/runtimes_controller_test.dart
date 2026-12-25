import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/runtimes_status.dart';
import 'package:kinhin_app/state/job_places.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/runtimes_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late FakeKinhinClient client;
  late JobsController jobs;
  late RuntimesController runtimes;

  setUp(() async {
    client = FakeKinhinClient(DemoFleet.running);
    client.runtimes.installed.clear();
    jobs = JobsController(client.jobs, interval: Duration.zero);
    runtimes = RuntimesController(client.runtimes, jobs);
    await runtimes.refresh();
  });

  tearDown(() {
    runtimes.dispose();
    jobs.dispose();
  });

  RuntimeTool tool(RuntimeId runtime) => runtimes.value!.tools[runtime]!;

  test('an install shows as soon as it is done, and holds others back until then', () async {
    expect(
      (tool(RuntimeId.docker).installed, tool(RuntimeId.docker).status.health),
      (false, RuntimeToolHealth.missing),
    );
    final install = runtimes.install(RuntimeId.docker, tool(RuntimeId.docker).status.installOptions.first);
    expect(runtimes.busy, isTrue);
    await runtimes.buildImage(RuntimeId.docker, 'x');
    await install;
    await pumpEventQueue();
    expect((runtimes.busy, tool(RuntimeId.docker).status.health), (false, RuntimeToolHealth.ready));
    expect(client.jobs.requests.single.arguments, {'runtime': 'docker', 'method': 'desktop'});
    await runtimes.buildImage(RuntimeId.docker, 'x');
    await pumpEventQueue();
    expect(tool(RuntimeId.docker).status.builtImages, contains('x'));
  });

  test('the image of Tart follows its install, unless that failed or never started', () async {
    final option = tool(RuntimeId.tart).status.installOptions.first;
    Future<void> install() => runtimes.install(RuntimeId.tart, option, thenImage: 'base');
    client.connection.failOnce = const DaemonRefused('no');
    await expectLater(install(), throwsA(isA<DaemonRefused>()));
    client.jobs.errors[JobKind.installTool] = 'no network';
    await install();
    await pumpEventQueue();
    expect(client.jobs.requests.map((request) => request.kind), [JobKind.installTool]);
    client.jobs.errors.clear();
    await install();
    await install();
    await pumpEventQueue();
    expect(client.jobs.requests.map((request) => request.kind).skip(1), [JobKind.installTool, JobKind.buildImage]);
    expect(client.jobs.requests.last.arguments, {'runtime': 'tart', 'image': 'base'});
    expect(runtimes.busy, isFalse);
    expect(tool(RuntimeId.tart).status.builtImages, contains('base'));
  });

  test('work of the app before it was opened again is found at its place, and holds others back', () async {
    for (final (request, place) in [
      (
        const JobRequest(JobKind.buildImage, arguments: {'runtime': 'docker', 'image': 'x'}),
        JobPlaces.image(RuntimeId.docker, 'x'),
      ),
      (const JobRequest(JobKind.installTool, arguments: {'runtime': 'tart'}), JobPlaces.install(RuntimeId.tart)),
      (const JobRequest(JobKind.installSandbox), JobPlaces.sandboxEngine),
    ]) {
      final id = await client.jobs.start(request);
      final (again, controller) = switch (JobsController(client.jobs, interval: Duration.zero)) {
        final jobs => (jobs, RuntimesController(client.runtimes, jobs)),
      };
      client.jobs.output[request.kind] = ['one', 'two'];
      await controller.fetch();
      expect((controller.busy, again[place]?.request), (true, request));
      await pumpEventQueue();
      expect((controller.busy, again[place]?.state), (false, JobState.succeeded));
      expect((await client.jobs.status(id, fromLine: 0)).state, JobState.succeeded);
      controller.dispose();
      again.dispose();
    }
  });

  test('a job that does not start frees the way', () async {
    client.connection.failOnce = const DaemonRefused('no');
    await expectLater(runtimes.buildImage(RuntimeId.docker, 'x'), throwsA(isA<DaemonRefused>()));
    expect(runtimes.busy, isFalse);
  });

  test('the service of Apple container can be started', () async {
    client.runtimes
      ..installed.add(RuntimeId.appleContainer)
      ..containerServiceRunning = false;
    await runtimes.refresh();
    expect(tool(RuntimeId.appleContainer).status.health, RuntimeToolHealth.broken);
    await runtimes.startContainerService();
    await pumpEventQueue();
    expect(client.jobs.requests.single.kind, JobKind.startContainerService);
    expect(
      [runtimes.canStartService(RuntimeId.appleContainer), runtimes.canStartService(RuntimeId.docker)],
      [true, false],
    );
    expect(tool(RuntimeId.appleContainer).status.health, RuntimeToolHealth.ready);
  });
}
