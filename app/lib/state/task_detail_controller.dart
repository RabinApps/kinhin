import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/tasks_client.dart';
import '../schema/tasks.dart';
import 'live_controller.dart';
import 'task_checker.dart';

/// A task, its runs, and the one run whose output is on screen.
final class OpenTask {
  /// Creates the picture.
  const OpenTask(this.detail, {this.run, this.log = const TaskLogReply(lines: [], truncated: false)});

  /// The task and its runs.
  final TaskDetailReply detail;

  /// The run on screen; null for a task that never ran.
  final TaskRunRecord? run;

  /// The output of [run].
  final TaskLogReply log;
}

/// The open task. It lives as long as the page shows that task.
final class TaskDetailController extends LiveController<OpenTask> {
  /// Creates the controller of the task [name] behind [_client].
  TaskDetailController(this._client, this.name)
    : checker = TaskChecker(_client),
      super(watchedInterval: const Duration(seconds: 2));

  final TasksClient _client;

  /// The task's name.
  final String name;

  /// The check that was started on the page.
  final TaskChecker checker;

  String? _chosenRun;

  /// Shows the output of the run [id]. Until the user chooses one, the newest is on screen.
  Future<void> show(String id) {
    _chosenRun = id;
    return refresh();
  }

  /// Shows the newest run again, such as the one that was just started.
  Future<void> showNewest() {
    _chosenRun = null;
    return refresh();
  }

  /// Checks the task as it is saved. The check is a run, so it joins the others, and goes on when the page closes.
  Future<void> check() async {
    // By its name the daemon finds what it hid from the app.
    await checker.start(TaskCheckRequest(task: value!.detail.summary.task, replaces: name));
    await refresh();
  }

  @override
  Future<OpenTask> fetch() async {
    final detail = await _client.detail(name);
    // A chosen run can be so old that the daemon has let it go.
    final run = detail.runs.where((it) => it.id == _chosenRun).firstOrNull ?? detail.runs.firstOrNull;
    if (run == null) return OpenTask(detail);
    final before = value;
    // The output of a run that has ended does not change.
    final known = before?.run?.id == run.id && !before!.run!.isRunning;
    return OpenTask(detail, run: run, log: known ? before.log : await _client.log(run.id));
  }

  @override
  void dispose() {
    checker.dispose();
    super.dispose();
  }
}
