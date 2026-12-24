import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_tasks_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/recorded_daemon.dart';

/// The tasks of the Rust daemon, from what it really answered.
void main() {
  late RecordedDaemon daemon;
  late RpcTasksClient client;
  setUp(() {
    daemon = RecordedDaemon('tasks');
    client = RpcTasksClient(daemon);
  });

  List<List<Object?>> asked() => [
    for (final (method, payload) in daemon.calls) [method, payload],
  ];

  Matcher refused(String message) => throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', message));

  test('lists the tasks, where each runs and how it went', () async {
    final list = await client.list();
    expect(
      {for (final it in list.tasks) it.task.name: (it.place, it.enabled, it.lastRun?.status)},
      const {
        'works': (TaskListReplyTaskPlace.unisolated, false, TaskRunRecordStatus.succeeded),
        'fails': (TaskListReplyTaskPlace.unisolated, true, TaskRunRecordStatus.failed),
        'counts': (TaskListReplyTaskPlace.unisolated, true, TaskRunRecordStatus.cancelled),
        'boxed': (TaskListReplyTaskPlace.docker, true, TaskRunRecordStatus.succeeded),
        'walled': (TaskListReplyTaskPlace.unavailable, true, TaskRunRecordStatus.failed),
      },
    );
    expect(list.tasks.first.task.schedule!.every, '6h');
    expect(list.tasks.last.placeProblem, 'the task cannot run here');
    expect(list.tasks.last.lastRun!.exitCode, isNull, reason: 'it never ran');
  });

  test('asks for one task and one log by name', () async {
    final detail = await client.detail('fails');
    expect(detail.runs.single.reason!.code, 3);
    expect((await client.log(detail.runs.single.id)).lines, ['oh no']);
    expect(asked(), [
      [
        'task_detail',
        {'name': 'fails'},
      ],
      [
        'task_log',
        {'id': detail.runs.single.id},
      ],
    ]);
  });

  test('runs, stops and switches', () async {
    await client.run('counts');
    await client.cancel('r1');
    await client.setEnabled('works', enabled: false);
    expect(asked(), [
      [
        'task_run',
        {'name': 'counts'},
      ],
      [
        'task_cancel',
        {'id': 'r1'},
      ],
      [
        'task_set_enabled',
        {'name': 'works', 'enabled': false},
      ],
    ]);
  });

  test('passes on why the daemon did not', () async {
    final answers = daemon.answers;
    answers['task_run'] = answers['overlapping'];
    await expectLater(client.run('counts'), refused("task 'counts' is already running (concurrency: forbid)"));
    answers['task_run'] = answers['unknown_task'];
    await expectLater(client.run('none'), refused("no task named 'none' (tasks: in the config)"));
    answers['task_cancel'] = answers['cancel_again'];
    await expectLater(client.cancel('x'), throwsA(isA<DaemonRefused>()));
    answers['task_list'] = {'error': 'config: tasks[0].run is required'};
    await expectLater(client.list(), refused('config: tasks[0].run is required'));
  });

  test('a daemon from before the tasks is too old', () async {
    client = RpcTasksClient(RecordedDaemon('ready'));
    await expectLater(client.list(), throwsA(isA<DaemonTooOld>()));
  });

  test('knows from the names of the methods what else a daemon can do', () async {
    expect(await client.abilities(), {TaskWork.save}, reason: 'the Rust daemon');
    void can(Object? methods) => daemon.answers['ping'] = {
      'payload': {'pong': true, 'capabilities': ?methods},
    };
    can(['task_save']);
    expect(await client.abilities(), {TaskWork.save});
    can(['task_check', 'task_save']);
    expect(await client.abilities(), {...TaskWork.values});
    can(null);
    expect(await client.abilities(), isEmpty);
    expect(daemon.calls.map((call) => call.$1).toSet(), {'ping'}, reason: 'it tries nothing');
  });

  test('what no daemon has yet fails without a question', () async {
    final task = taskWith(name: 'a', run: 'b');
    for (final work in [
      () => client.save(task),
      () => client.preview(task),
      () => client.analyze('/src'),
      () => client.check(task),
      () => client.checkReport('c'),
    ]) {
      await expectLater(work(), throwsA(isA<DaemonTooOld>()));
    }
    expect(daemon.calls, isEmpty);
  });
}
