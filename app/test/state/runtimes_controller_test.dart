import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/runtimes_status.dart';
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
    expect(client.jobs.requests.single.arguments, {
      'runtime': 'docker',
      'option': 'docker-desktop',
      'prepare_image': false,
    });
    await runtimes.buildImage(RuntimeId.docker, 'x');
    await pumpEventQueue();
    expect(tool(RuntimeId.docker).status.builtImages, contains('x'));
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
    expect(tool(RuntimeId.appleContainer).status.health, RuntimeToolHealth.ready);
  });
}
