import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/tasks.dart';
import '../tasks_client.dart';
import 'demo_diagnostics.dart';
import 'fake_connection.dart';

/// Tasks in memory: the ones of the design's frames, which the actions really change. A run prints a line each time
/// the list is asked for, and ends with the last one.
final class FakeTasksClient implements TasksClient {
  /// Creates it on [connection]. [_now] dates the runs.
  FakeTasksClient(this.connection, {this._now = DateTime.now}) {
    _tasks.addAll(_demoTasks());
  }

  /// Tells it to fail.
  final FakeConnection connection;

  final DateTime Function() _now;
  final List<_FakeTask> _tasks = [];
  final Map<String, TaskCheckResult> _checks = {};
  final Set<String> _going = {};
  int _lastId = 0;
  int _revision = 1;
  int _succeeded = 38;
  int _failed = 1;

  /// How many runs of the last day were missed.
  int missed = 0;

  /// The run that the banner over the list tells of.
  TaskRunRecord? missedRun;

  /// The Keychain items that have a value, with it, for tests. No answer has a value.
  final Map<String, String> secrets = {'slack-token': 'x'};

  /// What a run prints.
  List<String> output = const ['starting…', 'fetching 214 assets…', 'halfway…', 'done · exit 0'];

  /// Whether runs do not go on, and print nothing.
  bool isStuck = false;

  /// While set, a run that starts waits for a free slot, for this reason.
  String? noSlot;

  /// The exit code of the runs that start from now on.
  int exitCode = 0;

  /// Whether it says which config it read, and finds a conflict by that. The first Rust daemons do not.
  bool hasRevisions = true;

  /// What a check finds.
  List<TaskCheckResultTool> tools = const [
    TaskCheckResultTool(command: 'node', state: TaskCheckResultToolState.found, version: 'v20.11.1'),
    TaskCheckResultTool(command: 'pnpm', state: TaskCheckResultToolState.missing),
  ];

  /// The last check that someone asked for.
  TaskCheckRequest? checked;

  /// What [analyze] waits for before it answers; null for nothing.
  Future<void>? reading;

  /// While it is true, no check ends.
  bool holdChecks = false;

  /// Why a task must not be saved, as the daemon would say it; null for no reason.
  String? Function(ConfiguredTask task) refuse = (_) => null;

  /// What [analyze] proposes.
  TaskAnalyzeReply analysis = TaskAnalyzeReply(
    task: taskWith(
      name: 'web-app',
      run: 'pnpm install && pnpm test',
      runtime: ConfigTaskRuntime.sandboxed,
      profile: ConfigTaskProfile.node,
      timeout: const Duration(minutes: 20),
    ),
    languages: const ['TypeScript'],
    tools: const [
      TaskAnalyzeReplyTool(command: 'node', spec: 'node@22', verify: 'node --version'),
      TaskAnalyzeReplyTool(command: 'pnpm', spec: 'pnpm@9', verify: 'pnpm --version', calledAs: 'pnpm'),
      TaskAnalyzeReplyTool(command: 'acme-lint', calledAs: 'acme-lint'),
    ],
    warnings: const ['Not in the catalog, so no task can install them: acme-lint'],
    warningReasons: const [
      TaskAnalyzeReplyWarning(
        kind: TaskAnalyzeReplyWarningKind.unknownTools,
        names: ['acme-lint'],
        message: 'Not in the catalog, so no task can install them: acme-lint',
      ),
    ],
  );

  /// The saved tasks.
  List<ConfiguredTask> get saved => [for (final it in _tasks) it.task];

  /// What it can do besides running tasks.
  Set<TaskWork> work = {...TaskWork.values};

  /// Why the daemon could not run a task, although it can save it; null for no reason.
  String? Function(ConfiguredTask task) displace = (_) => null;

  /// Why nobody can say which secrets are stored; null when that is known.
  String? secretsProblem;

  @override
  Future<Set<TaskWork>> abilities() async {
    connection.check();
    return {...work};
  }

  /// Forgets all tasks.
  void clear() => _tasks.clear();

  /// Adds [task] as if it was written into `config.yaml` by hand.
  void add(
    ConfiguredTask task, {
    TaskListReplyTaskPlace? place,
    String? placeProblem,
    List<TaskRunRecord> runs = const [],
  }) {
    _tasks.add(_FakeTask(task, place: place, placeProblem: placeProblem, runs: [...runs]));
    _revision++;
  }

  String? get _seen => hasRevisions ? '$_revision' : null;

  @override
  Future<TaskListReply> list() async {
    connection.check();
    for (final task in _tasks) {
      _advance(task);
    }
    return TaskListReply(
      tasks: [for (final task in _tasks) _summary(task)],
      succeeded: _succeeded,
      failed: _failed,
      missed: missed,
      missedRun: missedRun,
      timeZones: const ['America/New_York', 'Asia/Tokyo', 'Europe/Berlin', 'Europe/London', 'UTC'],
      localTimeZone: 'Europe/Berlin',
      revision: _seen,
    );
  }

  TaskListReplyTask _summary(_FakeTask task) => TaskListReplyTask(
    task: task.task,
    place: task.place ?? _placeOf(task.task),
    placeProblem: task.placeProblem,
    enabled: task.enabled,
    nextRun: task.enabled && task.task.schedule != null ? reportDate(_now().add(task.nextIn)) : null,
    lastRun: task.runs.firstOrNull,
    running: task.runs.where((run) => run.isRunning).length,
    waiting: task.runs.where((run) => run.isWaiting).length,
  );

  static TaskListReplyTaskPlace _placeOf(ConfiguredTask task) => switch ((task.level, task.runsIn)) {
    (ConfigTaskIsolation.none, _) => TaskListReplyTaskPlace.unisolated,
    (ConfigTaskIsolation.shared, null || ConfigTaskRuntime.sandboxed) => TaskListReplyTaskPlace.sandboxYou,
    (_, ConfigTaskRuntime.sandboxed) => TaskListReplyTaskPlace.sandboxUser,
    (ConfigTaskIsolation.shared, ConfigTaskRuntime.docker) => TaskListReplyTaskPlace.docker,
    (_, ConfigTaskRuntime.docker) => TaskListReplyTaskPlace.unavailable,
    _ => TaskListReplyTaskPlace.virtualMachine,
  };

  void _advance(_FakeTask task) {
    for (final (index, run) in task.runs.indexed) {
      if (!run.isRunning || run.isWaiting || isStuck) continue;
      final printed = task.logs[run.id]!..add(output[task.logs[run.id]!.length]);
      if (printed.length < output.length) continue;
      exitCode == 0 ? _succeeded++ : _failed++;
      task.runs[index] = _ended(
        run,
        exitCode == 0 ? TaskRunRecordStatus.succeeded : TaskRunRecordStatus.failed,
        exitCode: exitCode,
        reason: exitCode == 0 ? null : exitedWith(exitCode),
      );
    }
  }

  TaskRunRecord _ended(TaskRunRecord run, TaskRunRecordStatus status, {int? exitCode, TaskRunRecordReason? reason}) =>
      fakeRun(
        id: run.id,
        task: run.task,
        trigger: run.trigger,
        startedAt: run.startedAt.local,
        endedAt: _now(),
        status: status,
        exitCode: exitCode,
        reason: reason,
      );

  _FakeTask _named(String name) =>
      _tasks.where((it) => it.task.name == name).firstOrNull ??
      (throw DaemonRefused("no task named '$name' (tasks: in the config)"));

  @override
  Future<TaskDetailReply> detail(String name) async {
    connection.check();
    final task = _named(name);
    return TaskDetailReply(
      summary: _summary(task),
      runs: List.of(task.runs),
      storedSecrets: secretsProblem == null ? _stored(task.task).toList() : const [],
      secretsProblem: secretsProblem,
      revision: _seen,
    );
  }

  Set<String> _stored(ConfiguredTask task) => {
    for (final secret in task.secrets.values)
      if (secrets.containsKey(secret.item)) secret.item,
  };

  @override
  Future<TaskLogReply> log(String id) async {
    connection.check();
    final lines = _tasks.map((task) => task.logs[id]).nonNulls.firstOrNull ?? const [];
    return TaskLogReply(
      lines: lines.skip(lines.length > 500 ? lines.length - 500 : 0).toList(),
      truncated: lines.length > 500,
    );
  }

  /// Sets what the run [id] of the task [name] printed.
  void setLog(String name, String id, List<String> lines) => _named(name).logs[id] = lines;

  @override
  Future<void> run(String name) async {
    connection.check();
    final task = _named(name);
    if (_placeOf(task.task) == TaskListReplyTaskPlace.unavailable) throw DaemonRefused('cannot run $name here');
    _start(task, TaskRunRecordTrigger.manual);
  }

  void _start(_FakeTask task, TaskRunRecordTrigger trigger) {
    final id = 'run-${++_lastId}';
    task.logs[id] = [];
    task.runs.insert(
      0,
      fakeRun(
        id: id,
        task: task.task.name,
        trigger: trigger,
        startedAt: _now(),
        status: TaskRunRecordStatus.running,
        attempts: 0,
        waitingFor: noSlot,
      ),
    );
  }

  @override
  Future<void> cancel(String id) async {
    connection.check();
    if (_going.remove(id)) {
      const cancelled = TaskRunRecordReason(kind: TaskRunRecordReasonKind.cancelled, message: 'cancelled');
      _checks[id] = _result(TaskRunRecordStatus.cancelled, reason: cancelled);
      return;
    }
    for (final task in _tasks) {
      final index = task.runs.indexWhere((run) => run.id == id && run.isRunning);
      if (index < 0) continue;
      task.runs[index] = _ended(
        task.runs[index],
        TaskRunRecordStatus.cancelled,
        reason: const TaskRunRecordReason(kind: TaskRunRecordReasonKind.cancelled, message: 'cancelled'),
      );
      return;
    }
    throw DaemonRefused("no run '$id' is going in the daemon");
  }

  @override
  Future<void> setEnabled(String name, {required bool enabled}) async {
    connection.check();
    _named(name).enabled = enabled;
  }

  /// Why the daemon would not save [task]; null when it would.
  String? _problem(ConfiguredTask task, String? replaces) {
    if (!RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9._-]{0,63}$').hasMatch(task.name)) {
      return "config: task.name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with "
          "'.'), got '${task.name}'";
    }
    if (task.name != replaces && _tasks.any((it) => it.task.name == task.name)) {
      return "a task named '${task.name}' already exists";
    }
    if (task.schedule case ConfiguredTaskSchedule(cron: final expression?) when expression.split(' ').length != 5) {
      return "config: task.schedule.cron: '$expression' needs 5 fields (minute hour day-of-month month day-of-week)";
    }
    final old = _tasks.where((it) => it.task.name == replaces).firstOrNull?.task;
    if (_isNewMask(task.run, old?.run) || task.env.entries.any((it) => _isNewMask(it.value, old?.env[it.key]))) {
      return '$_mask stands for a secret that was cut out, so it cannot be a new value. Type the value itself';
    }
    return refuse(task);
  }

  static const _mask = '[REDACTED]';

  /// Whether [text] has a mask that nobody knows the value of, because it is not where the daemon put it.
  static bool _isNewMask(String text, String? old) => text.contains(_mask) && text != old;

  /// [task] as the daemon tells it later: it still says that something in it is hidden.
  static ConfiguredTask _told(ConfiguredTask task) => [task.run, ...task.env.values].any((text) => text.contains(_mask))
      ? ConfiguredTask.fromJson({...jsonDecode(jsonEncode(task)) as Map<String, Object?>, 'masked': true})
      : task;

  @override
  Future<ConfigEditReplyOutcome> save(TaskSaveRequest request) async {
    connection.check();
    final TaskSaveRequest(:task, :replaces, :revision) = request;
    if (revision != null && revision != _seen) return ConfigEditReplyOutcome.conflict;
    if (_problem(task, replaces) case final problem?) throw DaemonRefused(problem);
    secrets.addAll({for (final it in request.secretValues ?? const <TaskSecretValue>[]) it.item: it.secret});
    final told = _told(task);
    if (replaces != null && _named(replaces).task.isSameAs(told)) return ConfigEditReplyOutcome.unchanged;
    replaces == null ? _tasks.add(_FakeTask(told)) : _named(replaces).task = told;
    _revision++;
    return ConfigEditReplyOutcome.saved;
  }

  @override
  Future<TaskPreviewReply> preview(TaskPreviewRequest request) async {
    connection.check();
    final TaskPreviewRequest(:task, :replaces) = request;
    final problem = _problem(task, replaces);
    final today = DateTime(_now().year, _now().month, _now().day, 2);
    return TaskPreviewReply(
      problem: problem,
      placeProblem: problem == null ? displace(task) : null,
      secretsProblem: secretsProblem,
      nextRuns: [
        if (problem == null && task.schedule != null)
          for (var day = 1; day <= 3; day++) reportDate(today.add(Duration(days: day))),
      ],
      storedSecrets: secretsProblem == null ? _stored(task).toList() : const [],
    );
  }

  @override
  Future<TaskAnalyzeReply> analyze(String path) async {
    connection.check();
    if (reading case final reading?) await reading;
    return analysis;
  }

  TaskCheckResult _result(
    TaskRunRecordStatus status, {
    TaskRunRecordReason? reason,
    int? exitCode,
    List<TaskCheckResultTool>? found,
    List<String> logTail = const [],
  }) => TaskCheckResult(
    checkedAt: reportDate(_now()),
    tools: found ?? tools,
    runStatus: status,
    runReason: reason,
    exitCode: exitCode,
    passed: status == TaskRunRecordStatus.succeeded,
    summary: '',
    logTail: logTail,
  );

  /// The given values stand in for the stored ones, and are not stored. Without one the task does not start.
  @override
  Future<String> check(TaskCheckRequest request) async {
    connection.check();
    checked = request;
    final TaskCheckRequest(:task, :replaces, :secretValues) = request;
    if (_problem(task, replaces) case final problem?) throw DaemonRefused(problem);
    final id = 'check-${++_lastId}';
    final given = {...secrets.keys, for (final it in secretValues ?? const <TaskSecretValue>[]) it.item};
    final lacking = [
      for (final MapEntry(key: name, value: secret) in task.secrets.entries)
        if (!given.contains(secret.item)) '$name (${secret.item})',
    ];
    final passed = tools.every((tool) => tool.state == TaskCheckResultToolState.found);
    final result = _checks[id] = lacking.isNotEmpty
        ? _result(
            TaskRunRecordStatus.failed,
            reason: TaskRunRecordReason(
              kind: TaskRunRecordReasonKind.failed,
              message: 'secrets not stored: ${lacking.join(', ')}; store each with `kinhin task set-secret ITEM`',
            ),
            found: [
              for (final it in tools)
                TaskCheckResultTool(command: it.command, state: TaskCheckResultToolState.unchecked),
            ],
          )
        : passed
        ? _result(TaskRunRecordStatus.succeeded, exitCode: 0, logTail: const ['ok'])
        : _result(
            TaskRunRecordStatus.failed,
            exitCode: 127,
            reason: exitedWith(127),
            logTail: const ['sh: pnpm: command not found'],
          );
    if (holdChecks) _going.add(id);
    final saved = _tasks.where((it) => it.task.name == task.name).firstOrNull;
    if (saved != null) {
      saved.runs.insert(
        0,
        fakeRun(
          id: id,
          task: task.name,
          trigger: TaskRunRecordTrigger.check,
          startedAt: _now(),
          endedAt: _now(),
          status: result.runStatus,
          exitCode: result.exitCode,
          reason: result.runReason,
        ),
      );
      saved.logs[id] = result.logTail;
    }
    return id;
  }

  @override
  Future<TaskCheckResult?> checkReport(String id) async {
    connection.check();
    if (holdChecks && _going.contains(id)) return null;
    _going.remove(id);
    return _checks[id] ??
        (throw DaemonRefused("there is no report of a check '$id': it broke off, or the daemon was restarted"));
  }

  List<_FakeTask> _demoTasks() {
    final today = DateTime(_now().year, _now().month, _now().day, 2);
    TaskRunRecord run(
      String id,
      String task,
      int daysAgo,
      Duration took, {
      TaskRunRecordTrigger trigger = TaskRunRecordTrigger.schedule,
      TaskRunRecordStatus status = TaskRunRecordStatus.succeeded,
      int? exitCode = 0,
      TaskRunRecordReason? reason,
      List<TaskRunRecordArtifact> artifacts = const [],
    }) {
      final start = DateTime(today.year, today.month, today.day - daysAgo, today.hour);
      return fakeRun(
        id: id,
        task: task,
        trigger: trigger,
        startedAt: start,
        endedAt: start.add(took),
        status: status,
        exitCode: exitCode,
        reason: reason,
        artifacts: artifacts,
      );
    }

    final notes = run(
      'notes-1',
      'weekly-release-notes',
      0,
      const Duration(minutes: 1, seconds: 5),
      trigger: TaskRunRecordTrigger.catchUp,
    );
    missedRun = notes;
    return [
      _FakeTask(
          taskWith(
            name: 'nightly-backup',
            run: './scripts/backup.sh --target s3',
            schedule: const ConfiguredTaskSchedule(cron: '0 2 * * *', timeZone: 'Europe/Berlin'),
            runtime: ConfigTaskRuntime.sandboxed,
            timeout: const Duration(minutes: 30),
            missed: ConfigTaskMissed.runOnce,
            network: const ['s3.amazonaws.com', 'github.com'],
            artifacts: const ['dist/*.tar.gz', 'report.json'],
          ),
          nextIn: const Duration(minutes: 12, seconds: 30),
          runs: [
            run(
              'backup-4',
              'nightly-backup',
              0,
              const Duration(minutes: 3, seconds: 12),
              artifacts: const [
                TaskRunRecordArtifact(path: 'dist/backup-2026-12-09.tar.gz', bytes: 1800000000),
                TaskRunRecordArtifact(path: 'report.json', bytes: 12000),
              ],
            ),
            run(
              'backup-3',
              'nightly-backup',
              1,
              const Duration(minutes: 30),
              status: TaskRunRecordStatus.timedOut,
              exitCode: null,
              reason: const TaskRunRecordReason(
                kind: TaskRunRecordReasonKind.timedOut,
                limitSeconds: 1800,
                message: 'exceeded the 30m timeout and was stopped',
              ),
            ),
            run(
              'backup-2',
              'nightly-backup',
              2,
              const Duration(minutes: 3, seconds: 3),
              trigger: TaskRunRecordTrigger.manual,
            ),
            run(
              'backup-1',
              'nightly-backup',
              3,
              const Duration(minutes: 3, seconds: 20),
              trigger: TaskRunRecordTrigger.catchUp,
            ),
          ],
        )
        ..logs['backup-4'] = [
          '02:00:01 starting in sandbox (generic) · HOME=/private/var/kinhin/tasks/a91c/home',
          r'02:00:03 $ ./scripts/backup.sh --target s3',
          '02:00:41 uploaded 412 files (1.8 GB)',
          '02:03:12 done · exit 0 · artifacts: 2',
        ],
      _FakeTask(
        taskWith(
          name: 'weekly-release-notes',
          run: './scripts/release-notes.sh',
          schedule: const ConfiguredTaskSchedule(cron: '0 9 * * 1', timeZone: 'America/New_York'),
          runtime: ConfigTaskRuntime.tart,
          missed: ConfigTaskMissed.runOnce,
          env: const {'CHANNEL': 'releases'},
          secrets: const {
            'SLACK_TOKEN': ConfiguredTaskSecret(item: 'slack-token', env: true),
            'GITHUB_TOKEN': ConfiguredTaskSecret(item: 'release-token', env: false),
          },
        ),
        nextIn: const Duration(days: 2, hours: 1),
        runs: [notes],
      ),
      _FakeTask(
        taskWith(
          name: 'sync-assets',
          run: './sync.sh',
          schedule: const ConfiguredTaskSchedule(everySeconds: 21600),
          isolation: ConfigTaskIsolation.shared,
          retries: 3,
        ),
        nextIn: const Duration(hours: 3, minutes: 1),
        runs: [
          run(
            'assets-1',
            'sync-assets',
            0,
            const Duration(seconds: 42),
            status: TaskRunRecordStatus.failed,
            exitCode: 1,
            reason: exitedWith(1),
          ),
        ],
      ),
      _FakeTask(
        taskWith(
          name: 'db-vacuum',
          run: 'psql -c "VACUUM"',
          schedule: const ConfiguredTaskSchedule(cron: '0 3 * * *', timeZone: 'Europe/Berlin'),
          runtime: ConfigTaskRuntime.sandboxed,
        ),
      )..enabled = false,
      _FakeTask(
        taskWith(
          name: 'legacy-script',
          run: '~/bin/legacy.sh',
          schedule: const ConfiguredTaskSchedule(cron: '30 4 * * *', timeZone: 'Europe/Berlin'),
          isolation: ConfigTaskIsolation.none,
        ),
        nextIn: const Duration(hours: 6, minutes: 1),
        runs: [run('legacy-1', 'legacy-script', 0, const Duration(seconds: 9))],
      ),
    ];
  }
}

/// The reason of a run whose command returned [code].
TaskRunRecordReason exitedWith(int code) =>
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.exited, code: code, message: 'exited with code $code');

/// A run as the daemon would record it. Its times are those of this machine.
TaskRunRecord fakeRun({
  required String id,
  required String task,
  TaskRunRecordTrigger trigger = TaskRunRecordTrigger.schedule,
  required DateTime startedAt,
  DateTime? endedAt,
  required TaskRunRecordStatus status,
  int attempts = 1,
  int? exitCode,
  TaskRunRecordReason? reason,
  List<TaskRunRecordArtifact> artifacts = const [],
  String? waitingFor,
}) => TaskRunRecord(
  id: id,
  task: task,
  trigger: trigger,
  startedAt: reportDate(startedAt),
  endedAt: endedAt == null ? null : reportDate(endedAt),
  status: status,
  attempts: attempts,
  exitCode: exitCode,
  reason: reason,
  artifacts: artifacts,
  waitingFor: waitingFor,
);

final class _FakeTask {
  _FakeTask(
    this.task, {
    this.place,
    this.placeProblem,
    this.nextIn = const Duration(hours: 24, minutes: 1),
    List<TaskRunRecord>? runs,
  }) : runs = runs ?? [];

  ConfiguredTask task;
  final TaskListReplyTaskPlace? place;
  final String? placeProblem;
  final Duration nextIn;
  final List<TaskRunRecord> runs;
  final Map<String, List<String>> logs = {};
  bool enabled = true;
}
