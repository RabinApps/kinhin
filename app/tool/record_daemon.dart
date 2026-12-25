// Records what a daemon answers, as a fixture for test/client/rust_daemon_test.dart.
//
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json>      from app/
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --edits
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --healing
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --tokens
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --tasks
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --task-save
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --task-check
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --signals
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --replace=http://10.0.0.5:3000=https://git.example.com
//
// It asks only for what changes nothing; with `--edits` it records what the daemon answers to changes of its config.yaml,
// so give it one in a folder of its own. With `--healing` it approves the first fix that waits, so the fleet has to have
// one: the test "a fix that waits" of tool/real_daemon_test.dart says how to get it. With `--tokens` it stores and
// removes an invented token, so give it a daemon with an empty folder and without KINHIN_TOKEN_STORE. With `--tasks` it runs
// the tasks of `taskExamples` in test/support/task_examples.dart, so give it a daemon with that config.yaml. With `--task-save` it
// adds and changes tasks, so give it a daemon with `maskedTask` of the same file and without KINHIN_TOKEN_STORE. With `--task-check`
// it reads sources that it makes in a folder of its own, and runs harmless commands on the machine itself. With `--signals` it
// adds a comment to config.yaml and starts the task `boxed` of `taskExamples`, so give it a daemon with `autostart: true`, a forge
// that is down, one instance at most and a Docker that has one: the test "a task in a container waits" of
// tool/real_daemon_test.dart says how to get it. The name, the chip
// and the folders of the machine are replaced, and so is the time; `--replace=<text>=<other>` replaces more. See "Test against a real daemon" in
// docs/plans/rust-flutter/flutter-architecture.md.
import 'dart:convert';
import 'dart:io';

import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

const _methods = [
  RpcMethod.ping,
  RpcMethod.status,
  RpcMethod.hostInfo,
  RpcMethod.configGet,
  RpcMethod.configValidate,
  RpcMethod.doctor,
  RpcMethod.telemetryStatus,
  RpcMethod.healingStatus,
  RpcMethod.benchStatus,
  RpcMethod.etaStatus,
  RpcMethod.setupStatus,
  RpcMethod.runtimesStatus,
  RpcMethod.credentialStatus,
  RpcMethod.isolationStatus,
];

Future<void> main(List<String> arguments) async {
  final [socket, fixture, ...flags] = arguments;
  final answers = flags.contains('--edits')
      ? await _edits(socket)
      : flags.contains('--healing')
      ? await _healing(socket)
      : flags.contains('--tokens')
      ? await _tokens(socket)
      : flags.contains('--tasks')
      ? await _tasks(socket)
      : flags.contains('--task-save')
      ? await _taskSave(socket)
      : flags.contains('--task-check')
      ? await _taskCheck(socket)
      : flags.contains('--signals')
      ? await _signals(socket)
      : await _all(socket);
  if (answers['host_info'] case {'payload': final Map<String, Object?> host}) {
    host['name'] = 'runner-01';
    host['chip'] = 'Example CPU';
  }
  if (answers['status'] case {'payload': final Map<String, Object?> status}) status['updatedAt'] = 788000000.5;
  final text = const JsonEncoder.withIndent('  ').convert(answers);
  final replacements = {
    File(socket).parent.path: '/home/me/.local/share/kinhin',
    for (final flag in flags)
      if (flag.split('=') case ['--replace', final from, final to]) from: to,
  };
  await File(fixture)
      .writeAsString('${replacements.entries.fold(text, (text, it) => text.replaceAll(it.key, it.value))}\n');
}

/// The answers to everything that only asks.
Future<Map<String, Object?>> _all(String socket) async {
  Future<FleetStatus> status() async => FleetStatus.fromJson((await _ask(socket, RpcMethod.status))['payload']);
  if ((await status()).records.isNotEmpty) {
    // The load of the processor is that since an earlier look, and a look is used for two seconds.
    for (var looks = 0; looks < 2; looks++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      await status();
    }
  }
  return {for (final method in _methods) method.raw: await _ask(socket, method), ...await _pipeline(socket)};
}

/// The pipeline of the first instance with a job, if there is one.
Future<Map<String, Object?>> _pipeline(String socket) async {
  final status = FleetStatus.fromJson((await _ask(socket, RpcMethod.status))['payload']);
  final busy = status.records.where((record) => record.phase == VmPhase.busy).firstOrNull;
  if (busy == null) return const {};
  return {
    RpcMethod.pipelineDetail.raw: await _ask(socket, RpcMethod.pipelineDetail, payload: {'id': busy.id}),
  };
}

/// The answers to `config_edit`, by what came of the change.
Future<Map<String, Object?>> _edits(String socket) async {
  Future<Map<String, Object?>> edit(Map<String, Object?> change, {String? revision}) async {
    final now = ConfigReply.fromJson((await _ask(socket, RpcMethod.configGet))['payload']);
    return _ask(socket, RpcMethod.configEdit, payload: {'revision': revision ?? now.revision, ...change});
  }

  Map<String, Object?> set(String key, Map<String, Object?> value) => {
    'edits': [
      {
        'action': 'set',
        'values': [
          {'key': key, ...value},
        ],
      },
    ],
  };
  final four = set('max_runners', {'number': 4});
  return {
    'saved': await edit(four),
    'unchanged': await edit(four),
    'conflict': await edit(four, revision: 'an older one'),
    'not_reloaded': await edit(set('warm_pool', {'number': 1})),
    'refused': await edit(set('image', {'text': '[REDACTED]'})),
    'text_refused': await edit({'text': 'accounts: ['}),
  };
}

/// The answers about the first event, before and after its fix is approved.
Future<Map<String, Object?>> _healing(String socket) async {
  final waiting = await _ask(socket, RpcMethod.healingStatus);
  final id = HealingSnapshot.fromJson(waiting['payload']).events.first.id;
  final approved = await _ask(socket, RpcMethod.healingApprove, payload: {'id': id});
  final running = await _ask(socket, RpcMethod.healingStatus);
  await Future<void>.delayed(const Duration(seconds: 5));
  return {
    'waiting': waiting,
    'approved': approved,
    'running': running,
    'done': await _ask(socket, RpcMethod.healingStatus),
    'closed': await _ask(socket, RpcMethod.healingDismiss, payload: {'id': id}),
    'unknown': await _ask(socket, RpcMethod.healingDismiss, payload: {'id': 'none'}),
  };
}

/// What the daemon says about itself: that it tries again, that its config.yaml is new, which part of a connection to
/// repair, and that a run waits.
Future<Map<String, Object?>> _signals(String socket) async {
  final blocked = await _ask(socket, RpcMethod.status);
  final refused = await _ask(socket, RpcMethod.start);
  File('${File(socket).parent.path}/config.yaml').writeAsStringSync('# by hand\n', mode: FileMode.append);
  final changed = await _ask(socket, RpcMethod.status);
  final reloaded = await _ask(socket, RpcMethod.reloadConfig);
  final forge = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  forge.listen((request) async {
    await request.drain<void>();
    request.response.statusCode = 401;
    await request.response.close();
  });
  Future<Map<String, Object?>> probe(String server) => _ask(
    socket,
    RpcMethod.forgeProbe,
    payload: {'forge': 'gitea', 'name': 'gitea', 'scope': 'acme/web', 'token': 'invented', 'instance': server},
  );
  final unreachable = await probe('http://127.0.0.1:9');
  final tokenRefused = await probe('http://127.0.0.1:${forge.port}');
  await forge.close(force: true);
  await _ask(socket, RpcMethod.taskRun, payload: {'name': 'boxed'});
  await Future<void>.delayed(const Duration(seconds: 2));
  return {
    'blocked': blocked,
    'start_refused': refused,
    'changed': changed,
    'reloaded': reloaded,
    'unreachable': unreachable,
    'token_refused': tokenRefused,
    'waiting_list': await _ask(socket, RpcMethod.taskList),
    'waiting_detail': await _ask(socket, RpcMethod.taskDetail, payload: {'name': 'boxed'}),
  };
}

/// The answers about a token of a daemon without a config. None of them has the token.
Future<Map<String, Object?>> _tokens(String socket) async {
  const token = {'forge': 'gitea', 'name': 'gitea', 'token': 'invented'};
  const account = {'forge': 'gitea', 'name': 'gitea'};
  return {
    'not_answering': await _ask(socket, RpcMethod.forgeProbe, payload: {...token, 'instance': 'http://127.0.0.1:9'}),
    'wrong_address': await _ask(socket, RpcMethod.forgeProbe, payload: {...token, 'instance': 'http://192.0.2.1:3000'}),
    'missing': await _ask(socket, RpcMethod.credentialStatus),
    'set': await _ask(socket, RpcMethod.credentialSet, payload: token),
    'present': await _ask(socket, RpcMethod.credentialStatus),
    'deleted': await _ask(socket, RpcMethod.credentialDelete, payload: account),
  };
}

/// The answers about tasks: one that works, one that fails, one that is stopped while it runs, and two that cannot run.
Future<Map<String, Object?>> _tasks(String socket) async {
  Future<Map<String, Object?>> ask(RpcMethod method, [Map<String, Object?>? payload]) =>
      _ask(socket, method, payload: payload);
  Future<Map<String, Object?>> list() async {
    final answer = await ask(RpcMethod.taskList);
    // Hundreds of names, which are those of the machine.
    (answer['payload']! as Map<String, Object?>)['timeZones'] = ['Europe/Berlin', 'UTC'];
    return answer;
  }

  Future<TaskListReply> settled() async {
    while (true) {
      final reply = TaskListReply.fromJson((await list())['payload']);
      if (reply.tasks.every((task) => task.running == 0)) return reply;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  final first = await list();
  for (final name in ['works', 'fails', 'boxed', 'walled']) {
    await ask(RpcMethod.taskRun, {'name': name});
  }
  final failed = (await settled()).tasks.firstWhere((task) => task.task.name == 'fails').lastRun!;
  final started = await ask(RpcMethod.taskRun, {'name': 'counts'});
  await Future<void>.delayed(const Duration(milliseconds: 2500));
  final running = await list();
  final detail = await ask(RpcMethod.taskDetail, {'name': 'counts'});
  final id = TaskDetailReply.fromJson(detail['payload']).runs.first.id;
  final answers = {
    RpcMethod.ping.raw: await ask(RpcMethod.ping),
    RpcMethod.telemetryStatus.raw: await ask(RpcMethod.telemetryStatus),
    'first_list': first,
    'running_list': running,
    'running_detail': detail,
    'running_log': await ask(RpcMethod.taskLog, {'id': id}),
    'overlapping': await ask(RpcMethod.taskRun, {'name': 'counts'}),
    RpcMethod.taskRun.raw: started,
    RpcMethod.taskCancel.raw: await ask(RpcMethod.taskCancel, {'id': id}),
  };
  await settled();
  return {
    ...answers,
    'cancel_again': await ask(RpcMethod.taskCancel, {'id': id}),
    'unknown_task': await ask(RpcMethod.taskRun, {'name': 'none'}),
    RpcMethod.taskSetEnabled.raw: await ask(RpcMethod.taskSetEnabled, {'name': 'works', 'enabled': false}),
    RpcMethod.taskList.raw: await list(),
    RpcMethod.taskDetail.raw: await ask(RpcMethod.taskDetail, {'name': 'fails'}),
    RpcMethod.taskLog.raw: await ask(RpcMethod.taskLog, {'id': failed.id}),
  };
}

/// The answers about saving a task, and why it does not.
Future<Map<String, Object?>> _taskSave(String socket) async {
  final list = await _ask(socket, RpcMethod.taskList);
  (list['payload']! as Map<String, Object?>)['timeZones'] = ['Europe/Berlin', 'UTC'];
  final masked = TaskListReply.fromJson(list['payload']).tasks.single.task;
  ConfiguredTask task(Map<String, Object?> change) =>
      ConfiguredTask.fromJson({...jsonDecode(jsonEncode(masked)) as Map<String, Object?>, 'masked': false, ...change});
  Future<Map<String, Object?>> preview(ConfiguredTask task, {String? replaces}) => _ask(
    socket,
    RpcMethod.taskPreview,
    payload: TaskPreviewRequest(task: task, replaces: replaces),
  );
  Future<Map<String, Object?>> save(
    ConfiguredTask task, {
    String? replaces,
    String? revision,
    List<TaskSecretValue>? secretValues,
  }) => _ask(
    socket,
    RpcMethod.taskSave,
    payload: TaskSaveRequest(task: task, replaces: replaces, revision: revision, secretValues: secretValues),
  );
  const plain = {'run': 'make', 'env': <String, String>{}};
  final report = task({
    ...plain,
    'name': 'report',
    'secrets': {
      'TOKEN': {'item': 'report-TOKEN', 'env': false},
    },
  });
  return {
    RpcMethod.ping.raw: await _ask(socket, RpcMethod.ping),
    RpcMethod.taskList.raw: list,
    RpcMethod.taskDetail.raw: await _ask(socket, RpcMethod.taskDetail, payload: {'name': masked.name}),
    RpcMethod.taskPreview.raw: await preview(masked, replaces: masked.name),
    RpcMethod.taskSave.raw: await save(
      report,
      secretValues: const [TaskSecretValue(item: 'report-TOKEN', secret: 'invented')],
    ),
    'save_unchanged': await save(report, replaces: 'report'),
    'save_conflict': await save(report, replaces: 'report', revision: 'an older one'),
    'preview_stored': await preview(report, replaces: 'report'),
    'preview_elsewhere': await preview(task({...plain, 'name': 'vm', 'isolation': 'strict', 'runtime': 'tart'})),
    'preview_taken': await preview(report),
    'save_taken': await save(report),
    'save_name': await save(task({...plain, 'name': 'a b'})),
    'save_cron': await save(
      task({
        ...plain,
        'name': 'new',
        'schedule': {'cron': '0 2'},
      }),
    ),
    'save_mask': await save(task({'name': 'copy'})),
    'save_gone': await save(report, replaces: 'gone'),
  };
}

/// The answers about what a file or folder would make, and about checks: one that works, one that lacks a tool, one that
/// fails, one that is stopped, one without the value of its secret, and one that nobody knows.
Future<Map<String, Object?>> _taskCheck(String socket) async {
  final folder = await Directory.systemTemp.createTemp('kinhin-record');
  // Every daemon can run it on the machine itself.
  final plain = taskWith(name: 'new', run: 'true', isolation: ConfigTaskIsolation.none);
  Future<Map<String, Object?>> analyze(String name) =>
      _ask(socket, RpcMethod.taskAnalyze, payload: {'path': '${folder.path}/$name'});
  Future<Map<String, Object?>> check(String run, {Map<String, Object?> more = const {}}) => _ask(
    socket,
    RpcMethod.taskCheck,
    payload: {
      'task': {...jsonDecode(jsonEncode(plain)) as Map<String, Object?>, 'run': run, ...more},
    },
  );
  Future<Map<String, Object?>> report(Map<String, Object?> started) =>
      _ask(socket, RpcMethod.taskCheckReport, payload: started['payload']);
  Future<Map<String, Object?>> ended(Map<String, Object?> started) async {
    while (true) {
      final answer = await report(started);
      if (TaskCheckReportReply.fromJson(answer['payload']).report != null) return answer;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  try {
    await Directory('${folder.path}/web').create();
    await File('${folder.path}/web/package.json')
        .writeAsString('{"name": "web", "scripts": {"test": "node --test"}, "engines": {"node": "20"}}');
    await Directory('${folder.path}/empty').create();
    final going = await check('sleep 60');
    final running = await report(going);
    await _ask(socket, RpcMethod.taskCancel, payload: going['payload']);
    final answers = {
      RpcMethod.ping.raw: await _ask(socket, RpcMethod.ping),
      RpcMethod.taskAnalyze.raw: await analyze('web'),
      'analyze_empty': await analyze('empty'),
      'analyze_gone': await analyze('gone'),
      RpcMethod.taskCheck.raw: going,
      'report_running': running,
      'report_cancelled': await ended(going),
      RpcMethod.taskCheckReport.raw: await ended(await check('echo all good')),
      'report_missing': await ended(await check('no-such-tool --version')),
      'report_failed': await ended(await check('echo oh no; exit 3')),
      'report_no_secret': await ended(
        await check(
          'true',
          more: {
            'secrets': {
              'TOKEN': {'item': 'nowhere', 'env': false},
            },
          },
        ),
      ),
      'report_unknown': await _ask(socket, RpcMethod.taskCheckReport, payload: {'id': 'none'}),
      'check_refused': await check('true', more: {'name': 'a b'}),
    };
    return jsonDecode(jsonEncode(answers).replaceAll(folder.path, '/home/me/src')) as Map<String, Object?>;
  } finally {
    await folder.delete(recursive: true);
  }
}

/// The answer to [method] in the daemon's own words: `payload`, or `error`.
Future<Map<String, Object?>> _ask(String path, RpcMethod method, {Object? payload}) async {
  final socket = await Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);
  socket.writeln(
    jsonEncode(
      RpcRequest(
        id: 1,
        method: method,
        payload: payload == null ? null : Base64Json.encode(payload),
        // As the app asks.
        withoutCommands: true,
      ),
    ),
  );
  final line = await utf8.decoder.bind(socket).transform(const LineSplitter()).first;
  socket.destroy();
  final response = RpcResponse.fromJson(jsonDecode(line));
  return {'payload': ?response.payload?.decode(), 'error': ?response.error};
}
