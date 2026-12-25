import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_jobs_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';

import '../support/recorded_daemon.dart';

Map<String, Object?> _status(String state, {String kind = 'prepare_image', Map<String, Object?> more = const {}}) => {
  'payload': {
    'id': '7',
    'kind': kind,
    'state': state,
    'lines': ['one', 'two'],
    'nextLine': 5,
    'droppedLines': 0,
    'startedAt': '2026-12-25T06:00:00Z',
    ...more,
  },
};

void main() {
  late RecordedDaemon daemon;
  late RpcJobsClient jobs;
  setUp(() {
    daemon = RecordedDaemon.of({
      'job_start': {
        'payload': {'id': '7'},
      },
      'job_cancel': <String, Object?>{},
    });
    jobs = RpcJobsClient(daemon);
  });

  test('asks for each kind of work by the names that the daemon knows', () async {
    const image = JobRequest(JobKind.buildImage, arguments: {'runtime': 'docker', 'image': 'x'});
    expect(await jobs.start(image), '7');
    await jobs.start(const JobRequest(JobKind.installTool, arguments: {'runtime': 'tart', 'method': 'brew'}));
    await jobs.start(const JobRequest(JobKind.startContainerService, arguments: {'runtime': 'appleContainer'}));
    await jobs.start(const JobRequest(JobKind.installSandbox));
    await jobs.start(
      const JobRequest(
        JobKind.runCommand,
        arguments: {
          'arguments': ['/bin/sh', '-c', 'true'],
          'timeoutSeconds': 60,
        },
      ),
    );
    await jobs.start(const JobRequest(JobKind.testWorkflow, arguments: {'path': '/web/ci.yml', 'job': 'build'}));
    await jobs.start(
      const JobRequest(JobKind.makeVideo, arguments: {'repository': '/web', 'video': 'launch', 'fast': true}),
    );
    await jobs.cancel('7');
    expect(daemon.calls.map((call) => call.$1), [...List.filled(7, 'job_start'), 'job_cancel']);
    expect(daemon.calls.map((call) => call.$2), [
      {'kind': 'prepare_image', 'runtime': 'docker', 'image': 'x'},
      {'kind': 'install', 'runtime': 'tart', 'method': 'brew'},
      {'kind': 'start_container_service'},
      {'kind': 'install_sandbox'},
      {
        'kind': 'run_command',
        'arguments': ['/bin/sh', '-c', 'true'],
        'timeoutSeconds': 60,
      },
      {'kind': 'test_workflow', 'path': '/web/ci.yml', 'job': 'build'},
      {'kind': 'make_video', 'repository': '/web', 'video': 'launch', 'fast': true},
      {'id': '7'},
    ]);
  });

  test('does not offer what the daemon has no work for', () async {
    expect(JobKind.values.where(jobs.canStart), [
      JobKind.installTool,
      JobKind.startContainerService,
      JobKind.buildImage,
      JobKind.installSandbox,
      JobKind.runCommand,
      JobKind.testWorkflow,
      JobKind.makeVideo,
    ]);
    await expectLater(jobs.start(const JobRequest(JobKind.reset)), throwsA(isA<DaemonTooOld>()));
    expect(daemon.calls, isEmpty);
  });

  test('reads how far a job is, and why and with what help it failed', () async {
    daemon.answers['job_status'] = _status('running');
    final running = await jobs.status('7', fromLine: 3);
    expect((running.state, running.nextLine, running.error), (JobState.running, 5, null));
    expect(running.lines, ['one', 'two']);
    expect(daemon.calls.single.$2, {'id': '7', 'afterLine': 3});
    daemon.answers['job_status'] = _status('failed', more: {'problem': 'no network', 'command': 'brew install tart'});
    final failed = await jobs.status('7', fromLine: 5);
    expect((failed.state, failed.error, failed.command), (JobState.failed, 'no network', 'brew install tart'));
    for (final (state, read) in [
      ('succeeded', JobState.succeeded),
      ('cancelled', JobState.cancelled),
      ('of a later version', JobState.failed),
    ]) {
      daemon.answers['job_status'] = _status(state);
      expect((await jobs.status('7', fromLine: 0)).state, read, reason: state);
    }
  });

  test('a workflow test that left something out did all that it can, and says so', () async {
    Map<String, Object?> workflow(String? outcome) => {
      'workflow': {
        'path': '/web/ci.yml',
        'jobs': [
          {'id': 'build', 'name': 'build', 'state': 'succeeded', 'durationSeconds': 3},
        ],
        'outcome': ?outcome,
        'notices': <String>[],
        'unsupportedSkips': ['ios: needs a Mac'],
      },
    };
    for (final (outcome, state) in [('partial', JobState.succeeded), ('failed', JobState.failed)]) {
      daemon.answers['job_status'] = _status('failed', kind: 'test_workflow', more: workflow(outcome));
      final status = await jobs.status('7', fromLine: 0);
      expect((status.state, status.workflow!.jobs.single.durationSeconds), (state, 3));
    }
    daemon.answers['job_status'] = _status('running', kind: 'test_workflow', more: workflow(null));
    final current = (await jobs.current())!.request;
    expect(current.kind, JobKind.testWorkflow);
    expect(current.arguments, {'path': '/web/ci.yml'});
  });

  test('finds the work that goes on', () async {
    daemon.answers['job_status'] = <String, Object?>{};
    expect(await jobs.current(), isNull, reason: 'there was none yet');
    daemon.answers['job_status'] = _status('running', more: {'runtime': 'docker', 'image': 'x'});
    final current = (await jobs.current())!;
    expect((current.id, current.request.kind), ('7', JobKind.buildImage));
    expect(current.request.arguments, {'runtime': 'docker', 'image': 'x'});
    daemon.answers['job_status'] = _status('succeeded');
    expect(await jobs.current(), isNull, reason: 'it has ended');
    daemon.answers['job_status'] = _status('running', kind: 'of a later version');
    expect(await jobs.current(), isNull, reason: 'the app has no place for it');
  });

  test('an older daemon has none of this, until it is updated', () async {
    await expectLater(jobs.current(), throwsA(isA<DaemonTooOld>()));
    expect(JobKind.values.where(jobs.canStart), isEmpty);
    daemon.answers['job_status'] = <String, Object?>{};
    await jobs.current();
    expect(jobs.canStart(JobKind.installTool), isTrue);
  });
}
