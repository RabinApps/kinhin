import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/state/job_places.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/workflow_test_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

const _path = '/web/.github/workflows/ci.yml';

void main() {
  late FakeKinhinClient client;
  late JobsController jobs;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    jobs = JobsController(client.jobs);
  });

  test('reads a workflow, tests it and follows its jobs', () {
    fakeAsync((async) {
      final test = WorkflowTestController(client.pipelines, jobs);
      test.open(_path).ignore();
      async.flushMicrotasks();
      expect((test.file!.name, test.file!.jobs.length, test.report, test.isRunning), ('CI', 3, null, false));
      test.job = 'build';
      test.run().ignore();
      async.flushMicrotasks();
      expect(client.jobs.requests.single.arguments, {'path': _path, 'job': 'build'});
      expect((test.isRunning, test.report!.jobs.single.state), (true, PipelineStepState.running));
      expect(test.report!.outcome, isNull);
      async.elapse(const Duration(seconds: 5));
      expect((test.isRunning, test.report!.outcome), (false, WorkflowTestOutcome.succeeded));

      // A sheet that is opened again finds the test.
      final again = WorkflowTestController(client.pipelines, jobs)..resume().ignore();
      async.flushMicrotasks();
      expect((again.file!.path, again.report!.outcome), (_path, WorkflowTestOutcome.succeeded));
      again.open('/web/other.yml').ignore();
      async.flushMicrotasks();
      expect((again.report, jobs[JobPlaces.workflow]), (null, null));
      test.dispose();
      again.dispose();
      jobs.dispose();
    });
  });

  test('finds the test that went on while the app was closed', () async {
    await client.jobs.start(const JobRequest(JobKind.testWorkflow, arguments: {'path': _path}));
    final test = WorkflowTestController(client.pipelines, jobs);
    expect(await test.resume(), isTrue);
    expect((test.file!.path, test.isRunning), (_path, true));
    test.dispose();
    jobs.dispose();
    final closed = JobsController(client.jobs);
    final late = WorkflowTestController(client.pipelines, closed);
    final resuming = late.resume();
    late.dispose();
    expect(await resuming, isFalse);
    closed.dispose();
  });

  test('says why a file cannot be read, and why a test did not start', () async {
    final test = WorkflowTestController(client.pipelines, jobs);
    await test.open('/web/readme.md');
    expect(test.file, isNull);
    expect(test.failure, isA<DaemonRefused>());
    await test.open(_path);
    expect(test.failure, isNull);
    client.failure = const DaemonRefused('no container runtime');
    await test.run();
    expect(test.failure, isA<DaemonRefused>());
    expect(test.isRunning, isFalse);
    test.dispose();
  });

  test('keeps the last report while the daemon does not answer, and is quiet after it ended', () {
    fakeAsync((async) {
      final test = WorkflowTestController(client.pipelines, jobs);
      test.open(_path).ignore();
      async.flushMicrotasks();
      test.run().ignore();
      async.flushMicrotasks();
      final before = test.report;
      client.failure = const DaemonNotRunning();
      async.elapse(const Duration(seconds: 1));
      expect(before, isNotNull);
      expect(test.report, before);
      client.failure = null;
      test.open(_path).ignore();
      test.run().ignore();
      test.dispose();
      async.flushMicrotasks();
      jobs.dispose();
      async.elapse(const Duration(seconds: 1));
    });
  });
}
