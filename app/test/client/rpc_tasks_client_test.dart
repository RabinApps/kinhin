import 'dart:convert';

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
    void can(Object? methods) => daemon.answers['ping'] = {
      'payload': {'pong': true, 'capabilities': ?methods},
    };
    for (final (methods, work) in const [
      (null, <TaskWork>{}),
      (['task_run', 'task_preview'], <TaskWork>{}),
      (['task_save'], {TaskWork.save}),
      (['task_analyze', 'task_check', 'task_save'], {...TaskWork.values}),
    ]) {
      can(methods);
      expect(await client.abilities(), work);
    }
    expect(daemon.calls.map((call) => call.$1).toSet(), {'ping'}, reason: 'it tries nothing');
  });

  group('saving', () {
    setUp(() {
      daemon = RecordedDaemon('task_save');
      client = RpcTasksClient(daemon);
    });

    test('is what this daemon can do, and says which config a task is from', () async {
      expect(await client.abilities(), {...TaskWork.values});
      final list = await client.list();
      expect(list.revision, isNotEmpty);
      expect((await client.detail('get')).revision, list.revision);
    });

    test('says what came of it', () async {
      final request = TaskSaveRequest(
        task: taskWith(name: 'report', run: 'make'),
        replaces: 'report',
        revision: 'r1',
      );
      for (final (answer, outcome) in const [
        ('task_save', ConfigEditReplyOutcome.saved),
        ('save_unchanged', ConfigEditReplyOutcome.unchanged),
        ('save_conflict', ConfigEditReplyOutcome.conflict),
      ]) {
        daemon.answers['task_save'] = daemon.answers[answer];
        expect(await client.save(request), outcome, reason: answer);
      }
      expect((daemon.calls.first.$2! as Map)['revision'], 'r1');
      // A daemon from before the revisions.
      daemon.answers['task_save'] = <String, Object?>{};
      expect(await client.save(request), ConfigEditReplyOutcome.saved);
    });

    test('sends the task, what it replaces, and the values of its secrets', () async {
      final task = taskWith(
        name: 'report',
        run: 'make',
        secrets: const {'T': ConfiguredTaskSecret(item: 't', env: false)},
      );
      await client.save(
        TaskSaveRequest(
          task: task,
          replaces: 'old',
          secretValues: const [TaskSecretValue(item: 't', secret: 'hush')],
        ),
      );
      final (method, payload) = daemon.calls.single;
      expect(method, 'task_save');
      final sent = jsonDecode(jsonEncode(payload)) as Map<String, Object?>;
      expect(sent.keys, unorderedEquals(['task', 'replaces', 'secretValues']));
      expect(sent['replaces'], 'old');
      expect(sent['secretValues'], [
        {'item': 't', 'secret': 'hush'},
      ]);
      expect('${sent['task']}', allOf(contains('name: report'), contains('masked: false'), isNot(contains('hush'))));
    });

    test('previews with everything that the daemon says', () async {
      final request = TaskPreviewRequest(
        task: taskWith(name: 'report', run: 'make'),
      );
      Future<TaskPreviewReply> preview(String answer) {
        daemon.answers['task_preview'] = daemon.answers[answer];
        return client.preview(request);
      }

      expect((await client.preview(request)).nextRuns, hasLength(3));
      expect((await preview('preview_stored')).storedSecrets, ['report-TOKEN']);
      final elsewhere = await preview('preview_elsewhere');
      expect(elsewhere.problem, isNull);
      expect(elsewhere.placeProblem, startsWith('this Linux host has no Tart VMs'));
      expect((await preview('preview_taken')).problem, "a task named 'report' already exists");
      expect(daemon.calls.map((call) => call.$1).toSet(), {'task_preview'});
    });

    test('passes on why the daemon did not', () async {
      final request = TaskSaveRequest(
        task: taskWith(name: 'report', run: 'make'),
      );
      for (final (answer, reason) in const [
        ('save_taken', "a task named 'report' already exists"),
        (
          'save_name',
          "config: task.name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), "
              "got 'a b'",
        ),
        ('save_cron', "config: task.schedule.cron: '0 2' needs 5 fields (minute hour day-of-month month day-of-week)"),
        (
          'save_mask',
          '[REDACTED] stands for a secret that was cut out, so it cannot be a new value. Type the value itself',
        ),
        ('save_gone', "no task named 'gone' in config.yaml"),
      ]) {
        daemon.answers['task_save'] = daemon.answers[answer];
        await expectLater(client.save(request), refused(reason));
      }
    });
  });

  group('sources and checks', () {
    setUp(() {
      daemon = RecordedDaemon('task_check');
      client = RpcTasksClient(daemon);
    });

    Future<TaskCheckResult?> report(String answer) {
      daemon.answers['task_check_report'] = daemon.answers[answer];
      return client.checkReport('c1');
    }

    test('a folder makes a task, with its languages, tools and warnings', () async {
      final web = await client.analyze('/home/me/src/web');
      expect((web.languages.single, web.task.name), ('JavaScript', 'web'));
      expect(web.task.run, contains('npm test'));
      expect((web.tools.single.command, web.tools.single.spec), ('node', 'node@20'));
      expect(asked(), [
        [
          'task_analyze',
          {'path': '/home/me/src/web'},
        ],
      ]);
      daemon.answers['task_analyze'] = daemon.answers['analyze_empty'];
      final empty = await client.analyze('/home/me/src/empty');
      expect([...empty.languages, ...empty.tools], isEmpty);
      expect(empty.warnings.first, startsWith('No build or test command was found'));
      daemon.answers['task_analyze'] = daemon.answers['analyze_gone'];
      await expectLater(client.analyze('/home/me/src/gone'), throwsA(isA<DaemonRefused>()));
    });

    test('a check has an id, and a report once it is over', () async {
      final request = TaskCheckRequest(
        task: taskWith(name: 'new', run: 'true'),
        replaces: 'old',
        secretValues: const [TaskSecretValue(item: 't', secret: 'hush')],
      );
      expect(await client.check(request), isNotEmpty);
      final sent = jsonDecode(jsonEncode(daemon.calls.single.$2)) as Map<String, Object?>;
      expect((sent['replaces'], '${sent['secretValues']}'), ('old', '[{item: t, secret: hush}]'));
      final passed = (await client.checkReport('c1'))!;
      expect((passed.passed, passed.exitCode), (true, 0));
      expect('${daemon.calls.last}', '(task_check_report, {id: c1})');
      expect(await report('report_running'), isNull);
      final missing = (await report('report_missing'))!;
      expect((missing.passed, missing.exitCode), (false, 127));
      expect(missing.tools.single.state, TaskCheckResultToolState.missing);
      expect((await report('report_failed'))!.logTail.last, 'oh no');
      final cancelled = (await report('report_cancelled'))!;
      expect((cancelled.runStatus, cancelled.exitCode), (TaskRunRecordStatus.cancelled, null));
      final lacking = (await report('report_no_secret'))!;
      expect(lacking.tools.single.state, TaskCheckResultToolState.unchecked);
      expect(lacking.runReason!.message, startsWith('secrets not stored: TOKEN (nowhere)'));
      await expectLater(report('report_unknown'), throwsA(isA<DaemonRefused>()));
      daemon.answers['task_check'] = daemon.answers['check_refused'];
      await expectLater(client.check(request), throwsA(isA<DaemonRefused>()));
    });
  });
}
