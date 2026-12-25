import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/local_jobs_client.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/fake_cli.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';

void main() {
  late FakeKinhinClient daemon;
  late FakeCli cli;
  late LocalJobsClient jobs;
  setUp(() {
    daemon = FakeKinhinClient(DemoFleet.running);
    cli = FakeCli();
    jobs = LocalJobsClient(daemon.jobs, CliRunner(cli));
  });

  Future<String> reset(String scope) => jobs.start(JobRequest(JobKind.reset, arguments: {'scope': scope}));

  Future<JobStatus> end(String id) async {
    await pumpEventQueue();
    return jobs.status(id, fromLine: 0);
  }

  test('the daemon does everything but a reset', () async {
    final id = await jobs.start(const JobRequest(JobKind.installTool));
    expect((await jobs.current())!.id, id);
    expect((await jobs.status(id, fromLine: 0)).state, JobState.running);
    await jobs.cancel(id);
    expect((await jobs.status(id, fromLine: 0)).state, JobState.cancelled);
    expect(daemon.jobs.requests, hasLength(1));
    expect(cli.runs, isEmpty);
    daemon.jobs.unavailable.addAll(JobKind.values);
    expect([jobs.canStart(JobKind.installTool), jobs.canStart(JobKind.reset)], [false, true]);
  });

  test('the CLI resets every scope, and its output is read once', () async {
    cli.answer = (_) => const CliResult(output: 'daemon removed\n2 VMs deleted\n');
    final id = await reset('all');
    expect(cli.runs, ['reset --scope all --yes']);
    final status = await end(id);
    expect((status.state, status.nextLine), (JobState.succeeded, 2));
    expect(status.lines, ['daemon removed', '2 VMs deleted']);
    expect((await jobs.status(id, fromLine: 1)).lines, ['2 VMs deleted']);
    expect(daemon.jobs.requests, isEmpty);
    await reset('config');
    expect(cli.runs.last, 'reset --scope config --yes');
  });

  test('what was left behind is told, and any other failure is one', () async {
    cli.answer = (_) => const CliResult(
      exitCode: 1,
      output: 'daemon removed',
      errors: 'a log line\nwarning: tart is busy\nkinhin: 1 item(s) were left behind',
    );
    final partly = await end(await reset('all'));
    expect(partly.state, JobState.succeeded);
    expect(partly.lines, ['daemon removed', 'warning: tart is busy', 'kinhin: 1 item(s) were left behind']);
    cli.answer = (_) => const CliResult(exitCode: 1, errors: 'kinhin: the disk is read-only');
    expect((await end(await reset('all'))).error, 'the disk is read-only');
    cli.answer = (_) => throw const CliTimedOut();
    expect((await end(await reset('all'))).error, 'it took too long');
  });

  test('can be stopped, and needs the CLI', () async {
    cli.answer = (_) => Future.delayed(const Duration(minutes: 1), CliResult.new);
    final id = await reset('all');
    expect((await jobs.status(id, fromLine: 0)).state, JobState.running);
    await jobs.cancel(id);
    expect((await end(id)).state, JobState.cancelled);
    cli.path = null;
    await expectLater(reset('daemon'), throwsA(isA<CliMissing>()));
  });
}
