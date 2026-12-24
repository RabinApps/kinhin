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
  late int uninstalled;
  setUp(() {
    daemon = FakeKinhinClient(DemoFleet.running);
    cli = FakeCli();
    uninstalled = 0;
    jobs = LocalJobsClient(daemon.jobs, CliRunner(cli), uninstallDaemon: () async => uninstalled++);
  });

  Future<String> reset(String scope) => jobs.start(JobRequest(JobKind.reset, arguments: {'scope': scope}));

  Future<JobStatus> end(String id) async {
    await pumpEventQueue();
    return jobs.status(id, fromLine: 0);
  }

  test('the daemon does everything that leaves it there', () async {
    final id = await reset('config');
    expect((await jobs.status(id, fromLine: 0)).state, JobState.running);
    await jobs.cancel(id);
    expect((await jobs.status(id, fromLine: 0)).state, JobState.cancelled);
    expect(daemon.jobs.requests, hasLength(1));
    expect(cli.runs, isEmpty);
  });

  test('the CLI resets what ends the daemon, and its output is read once', () async {
    cli.answer = (_) => const CliResult(output: 'daemon removed\n2 VMs deleted\n');
    final id = await reset('all');
    expect(cli.runs, ['reset --scope all --yes']);
    final status = await end(id);
    expect((status.state, status.nextLine), (JobState.succeeded, 2));
    expect(status.lines, ['daemon removed', '2 VMs deleted']);
    expect((await jobs.status(id, fromLine: 1)).lines, ['2 VMs deleted']);
    expect(daemon.jobs.requests, isEmpty);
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

  test('a CLI without a reset can still remove the daemon', () async {
    cli.answer = (_) => const CliResult(exitCode: 2, errors: "kinhin: unrecognized subcommand 'reset'");
    expect(((await end(await reset('daemon'))).state, uninstalled), (JobState.succeeded, 1));
    final all = await end(await reset('all'));
    expect((all.state, all.error), (JobState.failed, 'the command line tool in this app cannot do that yet'));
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
