import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/tasks_client.dart';
import '../models/task_draft.dart';
import '../models/task_template.dart';
import '../schema/host_info.dart';
import '../schema/tasks.dart';
import 'app_log.dart';
import 'live_controller.dart';
import 'task_detail_controller.dart';
import 'task_form_controller.dart';

/// The tasks. The list, the open task and the form all act through this object, so the list is right after each action.
final class TasksController extends LiveController<TaskListReply> {
  /// Creates the controller of the tasks behind [_client]. The [_log] never shows a secret of a form.
  TasksController(this._client, {this._log});

  final TasksClient _client;
  final AppLog? _log;

  Set<TaskWork> _work = const {};

  /// Whether the daemon can add and change tasks. Until then that is done in `config.yaml`.
  bool get canSave => _work.contains(TaskWork.save);

  /// Whether the daemon can propose a task made from a file or folder.
  bool get canAnalyze => _work.contains(TaskWork.analyze);

  /// Whether the daemon can try a task and say which tools it finds.
  bool get canCheck => _work.contains(TaskWork.check);

  @override
  Future<TaskListReply> fetch() async {
    final list = await _client.list();
    // With each look, because another daemon may answer now.
    _work = await _client.abilities();
    return list;
  }

  /// Runs the task [name] now.
  Future<void> run(String name) => act(#run, () => _client.run(name));

  /// Stops the run [id].
  Future<void> cancel(String id) => act(#cancel, () => _client.cancel(id));

  /// Lets the schedule start the task [name], or not.
  Future<void> setEnabled(String name, {required bool enabled}) =>
      act(#setEnabled, () => _client.setEnabled(name, enabled: enabled));

  /// A controller of the task [name] and its runs, for the page that opens it. The page disposes of it.
  TaskDetailController open(String name) => TaskDetailController(_client, name);

  /// The form of a new task, filled in by [template] if there is one, or of a change to [task] as the config with
  /// [revision] had it. The sheet disposes of it.
  TaskFormController form({required HostInfo host, ConfiguredTask? task, String? revision, TaskTemplate? template}) {
    final zone = value?.localTimeZone ?? 'UTC';
    final draft = task == null
        ? TaskDraft(host: host, timeZone: zone)
        : TaskDraft.edit(task, host: host, timeZone: zone);
    if (template != null) draft.name = _freeName(template.taskName);
    return TaskFormController(_client, draft, template: template, revision: revision, log: _log);
  }

  /// [name], with a number after it when a task has it already.
  String _freeName(String name) {
    final taken = {for (final it in value?.tasks ?? const <TaskListReplyTask>[]) it.task.name};
    var free = name;
    for (var number = 2; taken.contains(free); number++) {
      free = '$name-$number';
    }
    return free;
  }
}
