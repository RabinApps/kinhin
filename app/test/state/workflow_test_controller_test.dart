import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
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
      expect((test.isRunning, test.report!.state), (true, PipelineStepState.running));
      async.elapse(const Duration(seconds: 5));
      expect((test.isRunning, test.report!.state), (false, PipelineStepState.succeeded));

      // A sheet that is opened again finds the test.
      final again = WorkflowTestController(client.pipelines, jobs);
      async.flushMicrotasks();
      expect((again.file!.path, again.report!.state), (_path, PipelineStepState.succeeded));
      again.open('/web/other.yml').ignore();
      async.flushMicrotasks();
      expect((again.report, jobs[WorkflowTestController.place]), (null, null));
      test.dispose();
      again.dispose();
      jobs.dispose();
    });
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
