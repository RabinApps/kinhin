import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/tasks.dart';
import '../tasks_client.dart';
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
  final Map<String, TaskCheckReport> _checks = {};
  int _lastId = 0;
  int _succeeded = 38;
  int _failed = 1;

  /// How many runs of the last day were missed.
  int missed = 0;

  /// The run that the banner over the list tells of.
  TaskRun? missedRun;

  /// The Keychain items that have a value, with it, for tests. No answer has a value.
  final Map<String, String> secrets = {'slack-token': 'x'};

  /// What a run prints.
  List<String> output = const ['starting…', 'fetching 214 assets…', 'halfway…', 'done · exit 0'];

  /// The exit code of the runs that start from now on.
  int exitCode = 0;

  /// What a check finds.
  List<CheckedTool> tools = const [
    CheckedTool('node', ToolState.found, version: 'v20.11.1'),
    CheckedTool('pnpm', ToolState.missing),
  ];

  /// What [analyze] waits for before it answers; null for nothing.
  Future<void>? reading;

  /// While it is true, no check ends.
  bool holdChecks = false;

  /// Why a task must not be saved, as the daemon would say it; null for no reason.
  String? Function(TaskDefinition task) refuse = (_) => null;

  /// What [analyze] proposes.
  TaskAnalysis analysis = const TaskAnalysis(
    task: TaskDefinition(
      name: 'web-app',
      run: 'pnpm install && pnpm test',
      runtime: ConfigTaskRuntime.sandboxed,
      profile: ConfigTaskProfile.node,
      timeout: Duration(minutes: 20),
    ),
    languages: ['TypeScript'],
    tools: [
      NeededTool('node', spec: 'node@22', verify: 'node --version'),
      NeededTool('pnpm', spec: 'pnpm@9', verify: 'pnpm --version', calledAs: 'pnpm'),
      NeededTool('acme-lint', calledAs: 'acme-lint'),
    ],
    warnings: ['Not in the catalog, so no task can install them: acme-lint'],
  );

  /// The saved tasks.
  List<TaskDefinition> get saved => [for (final it in _tasks) it.task];

  /// Forgets all tasks.
  void clear() => _tasks.clear();

  /// Adds [task] as if it was written into `config.yaml` by hand.
  void add(TaskDefinition task, {TaskPlace? place, List<TaskRun> runs = const []}) =>
      _tasks.add(_FakeTask(task, place: place, runs: [...runs]));

  @override
  Future<TaskList> list() async {
    connection.check();
    for (final task in _tasks) {
      _advance(task);
    }
    return TaskList(
      tasks: [for (final task in _tasks) _summary(task)],
      succeeded: _succeeded,
      failed: _failed,
      missed: missed,
      missedRun: missedRun,
      timeZones: const ['America/New_York', 'Asia/Tokyo', 'Europe/Berlin', 'Europe/London', 'UTC'],
      localTimeZone: 'Europe/Berlin',
    );
  }

  TaskSummary _summary(_FakeTask task) => TaskSummary(
    task: task.task,
    place: task.place ?? _placeOf(task.task),
    enabled: task.enabled,
    nextRun: task.enabled && task.task.schedule != null ? _now().add(task.nextIn) : null,
    lastRun: task.runs.firstOrNull,
    running: task.runs.where((run) => run.state == TaskRunState.running).length,
  );

  static TaskPlace _placeOf(TaskDefinition task) => switch ((task.isolation, task.runtime)) {
    (ConfigTaskIsolation.none, _) => TaskPlace.unisolated,
    (ConfigTaskIsolation.shared, null || ConfigTaskRuntime.sandboxed) => TaskPlace.sandboxYou,
    (_, ConfigTaskRuntime.sandboxed) => TaskPlace.sandboxUser,
    (ConfigTaskIsolation.shared, ConfigTaskRuntime.docker) => TaskPlace.docker,
    (_, ConfigTaskRuntime.docker) => TaskPlace.unavailable,
    _ => TaskPlace.virtualMachine,
  };

  void _advance(_FakeTask task) {
    for (final (index, run) in task.runs.indexed) {
      if (run.state != TaskRunState.running) continue;
      final printed = task.logs[run.id]!..add(output[task.logs[run.id]!.length]);
      if (printed.length < output.length) continue;
      exitCode == 0 ? _succeeded++ : _failed++;
      task.runs[index] = _ended(
        run,
        exitCode == 0 ? TaskRunState.succeeded : TaskRunState.failed,
        exitCode: exitCode,
        reason: exitCode == 0 ? null : RunExited(exitCode),
      );
    }
  }

  TaskRun _ended(TaskRun run, TaskRunState state, {int? exitCode, TaskRunReason? reason}) => TaskRun(
    id: run.id,
    task: run.task,
    trigger: run.trigger,
    startedAt: run.startedAt,
    endedAt: _now(),
    state: state,
    exitCode: exitCode,
    reason: reason,
  );

  _FakeTask _named(String name) =>
      _tasks.where((it) => it.task.name == name).firstOrNull ??
      (throw DaemonRefused("no task named '$name' (tasks: in the config)"));

  @override
  Future<TaskDetail> detail(String name) async {
    connection.check();
    final task = _named(name);
    return TaskDetail(summary: _summary(task), runs: List.of(task.runs), storedSecrets: _stored(task.task));
  }

  Set<String> _stored(TaskDefinition task) => {
    for (final secret in task.secrets.values)
      if (secrets.containsKey(secret.item)) secret.item,
  };

  @override
  Future<TaskLog> log(String id) async {
    connection.check();
    final lines = _tasks.map((task) => task.logs[id]).nonNulls.firstOrNull ?? const [];
    return TaskLog(lines.skip(lines.length > 500 ? lines.length - 500 : 0).toList(), truncated: lines.length > 500);
  }

  /// Sets what the run [id] of the task [name] printed.
  void setLog(String name, String id, List<String> lines) => _named(name).logs[id] = lines;

  @override
  Future<void> run(String name) async {
    connection.check();
    final task = _named(name);
    if (_placeOf(task.task) == TaskPlace.unavailable) throw DaemonRefused('cannot run $name here');
    _start(task, TaskTrigger.manual);
  }

  void _start(_FakeTask task, TaskTrigger trigger) {
    final id = 'run-${++_lastId}';
    task.logs[id] = [];
    task.runs.insert(
      0,
      TaskRun(id: id, task: task.task.name, trigger: trigger, startedAt: _now(), state: TaskRunState.running),
    );
  }

  @override
  Future<void> cancel(String id) async {
    connection.check();
    for (final task in _tasks) {
      final index = task.runs.indexWhere((run) => run.id == id && run.state == TaskRunState.running);
      if (index >= 0) task.runs[index] = _ended(task.runs[index], TaskRunState.cancelled);
    }
  }

  @override
  Future<void> setEnabled(String name, {required bool enabled}) async {
    connection.check();
    _named(name).enabled = enabled;
  }

  /// Why the daemon would not save [task]; null when it would.
  String? _problem(TaskDefinition task, String? replaces) {
    if (task.name != replaces && _tasks.any((it) => it.task.name == task.name)) {
      return "a task named '${task.name}' already exists";
    }
    if (task.schedule case CronSchedule(:final expression) when expression.split(' ').length != 5) {
      return "invalid cron expression: '$expression' needs 5 fields (minute hour day-of-month month day-of-week)";
    }
    return refuse(task);
  }

  void _accept(TaskDefinition task, Map<String, String> values) {
    for (final MapEntry(key: name, value: secret) in task.secrets.entries) {
      if (!values.containsKey(secret.item) && !secrets.containsKey(secret.item)) {
        throw DaemonRefused(
          "secret $name is not stored: no Keychain item '${secret.item}'; "
          'store it with `kinhin task set-secret ${secret.item}`',
        );
      }
    }
    secrets.addAll(values);
  }

  @override
  Future<void> save(TaskDefinition task, {String? replaces, Map<String, String> secretValues = const {}}) async {
    connection.check();
    if (_problem(task, replaces) case final problem?) throw DaemonRefused(problem);
    _accept(task, secretValues);
    replaces == null ? _tasks.add(_FakeTask(task)) : _named(replaces).task = task;
  }

  @override
  Future<TaskPreview> preview(TaskDefinition task, {String? replaces}) async {
    connection.check();
    final problem = _problem(task, replaces);
    final today = DateTime(_now().year, _now().month, _now().day, 2);
    return TaskPreview(
      problem: problem,
      nextRuns: [
        if (problem == null && task.schedule != null)
          for (var day = 1; day <= 3; day++) today.add(Duration(days: day)),
      ],
      storedSecrets: _stored(task),
    );
  }

  @override
  Future<TaskAnalysis> analyze(String path) async {
    connection.check();
    if (reading case final reading?) await reading;
    return analysis;
  }

  @override
  Future<String> check(TaskDefinition task, {Map<String, String> secretValues = const {}}) async {
    connection.check();
    _accept(task, secretValues);
    final id = 'check-${++_lastId}';
    final passed = tools.every((tool) => tool.state == ToolState.found);
    final state = passed ? TaskRunState.succeeded : TaskRunState.failed;
    _checks[id] = TaskCheckReport(
      checkedAt: _now(),
      tools: tools,
      runState: state,
      exitCode: passed ? 0 : 127,
      logTail: passed ? const ['ok'] : const ['sh: pnpm: command not found'],
    );
    final saved = _tasks.where((it) => it.task.name == task.name).firstOrNull;
    if (saved != null) {
      saved.runs.insert(
        0,
        TaskRun(
          id: id,
          task: task.name,
          trigger: TaskTrigger.check,
          startedAt: _now(),
          endedAt: _now(),
          state: state,
          exitCode: passed ? 0 : 127,
          reason: passed ? null : const RunExited(127),
        ),
      );
      saved.logs[id] = _checks[id]!.logTail;
    }
    return id;
  }

  @override
  Future<TaskCheckReport?> checkReport(String id) async {
    connection.check();
    if (holdChecks) return null;
    return _checks[id] ?? (throw DaemonRefused("no check matches '$id'"));
  }

  List<_FakeTask> _demoTasks() {
    final today = DateTime(_now().year, _now().month, _now().day, 2);
    TaskRun run(
      String id,
      String task,
      int daysAgo,
      Duration took, {
      TaskTrigger trigger = TaskTrigger.schedule,
      TaskRunState state = TaskRunState.succeeded,
      int? exitCode = 0,
      TaskRunReason? reason,
      List<TaskArtifact> artifacts = const [],
    }) {
      final start = DateTime(today.year, today.month, today.day - daysAgo, today.hour);
      return TaskRun(
        id: id,
        task: task,
        trigger: trigger,
        startedAt: start,
        endedAt: start.add(took),
        state: state,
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
      trigger: TaskTrigger.catchUp,
    );
    missedRun = notes;
    return [
      _FakeTask(
          const TaskDefinition(
            name: 'nightly-backup',
            run: './scripts/backup.sh --target s3',
            schedule: CronSchedule('0 2 * * *', timeZone: 'Europe/Berlin'),
            runtime: ConfigTaskRuntime.sandboxed,
            timeout: Duration(minutes: 30),
            missed: ConfigTaskMissed.runOnce,
            network: ['s3.amazonaws.com', 'github.com'],
            artifacts: ['dist/*.tar.gz', 'report.json'],
          ),
          nextIn: const Duration(minutes: 12, seconds: 30),
          runs: [
            run(
              'backup-4',
              'nightly-backup',
              0,
              const Duration(minutes: 3, seconds: 12),
              artifacts: const [
                TaskArtifact('dist/backup-2026-12-09.tar.gz', bytes: 1800000000),
                TaskArtifact('report.json', bytes: 12000),
              ],
            ),
            run(
              'backup-3',
              'nightly-backup',
              1,
              const Duration(minutes: 30),
              state: TaskRunState.timedOut,
              exitCode: null,
              reason: const RunTimedOut(Duration(minutes: 30)),
            ),
            run('backup-2', 'nightly-backup', 2, const Duration(minutes: 3, seconds: 3), trigger: TaskTrigger.manual),
            run('backup-1', 'nightly-backup', 3, const Duration(minutes: 3, seconds: 20), trigger: TaskTrigger.catchUp),
          ],
        )
        ..logs['backup-4'] = [
          '02:00:01 starting in sandbox (generic) · HOME=/private/var/kinhin/tasks/a91c/home',
          r'02:00:03 $ ./scripts/backup.sh --target s3',
          '02:00:41 uploaded 412 files (1.8 GB)',
          '02:03:12 done · exit 0 · artifacts: 2',
        ],
      _FakeTask(
        const TaskDefinition(
          name: 'weekly-release-notes',
          run: './scripts/release-notes.sh',
          schedule: CronSchedule('0 9 * * 1', timeZone: 'America/New_York'),
          runtime: ConfigTaskRuntime.tart,
          missed: ConfigTaskMissed.runOnce,
          env: {'CHANNEL': 'releases'},
          secrets: {
            'SLACK_TOKEN': TaskSecret(item: 'slack-token', env: true),
            'GITHUB_TOKEN': TaskSecret(item: 'release-token'),
          },
        ),
        nextIn: const Duration(days: 2, hours: 1),
        runs: [notes],
      ),
      _FakeTask(
        const TaskDefinition(
          name: 'sync-assets',
          run: './sync.sh',
          schedule: IntervalSchedule('6h'),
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
            state: TaskRunState.failed,
            exitCode: 1,
            reason: const RunExited(1),
          ),
        ],
      ),
      _FakeTask(
        const TaskDefinition(
          name: 'db-vacuum',
          run: 'psql -c "VACUUM"',
          schedule: CronSchedule('0 3 * * *', timeZone: 'Europe/Berlin'),
          runtime: ConfigTaskRuntime.sandboxed,
        ),
      )..enabled = false,
      _FakeTask(
        const TaskDefinition(
          name: 'legacy-script',
          run: '~/bin/legacy.sh',
          schedule: CronSchedule('30 4 * * *', timeZone: 'Europe/Berlin'),
          isolation: ConfigTaskIsolation.none,
        ),
        nextIn: const Duration(hours: 6, minutes: 1),
        runs: [run('legacy-1', 'legacy-script', 0, const Duration(seconds: 9))],
      ),
    ];
  }
}

final class _FakeTask {
  _FakeTask(this.task, {this.place, this.nextIn = const Duration(hours: 24, minutes: 1), List<TaskRun>? runs})
    : runs = runs ?? [];

  TaskDefinition task;
  final TaskPlace? place;
  final Duration nextIn;
  final List<TaskRun> runs;
  final Map<String, List<String>> logs = {};
  bool enabled = true;
}
