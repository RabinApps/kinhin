import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/tasks.dart';

/// Lists, runs and changes tasks.
///
/// The value of a secret goes in as a [TaskSecretValue] and never comes back. The daemon stores the values only when it
/// accepts the task, and all of them or none.
///
/// What looks like a credential in a task comes back hidden (`masked`). The daemon keeps the real one when a change sends
/// it back as it was shown, and refuses it anywhere else.
abstract interface class TasksClient {
  /// What the daemon can do besides listing, running and stopping tasks.
  Future<Set<TaskWork>> abilities();

  /// All tasks, and how the last 24 hours went.
  Future<TaskListReply> list();

  /// The task [name] with its runs.
  Future<TaskDetailReply> detail(String name);

  /// The newest output of the run [id].
  Future<TaskLogReply> log(String id);

  /// Runs the task [name] now, and returns when the run is asked for.
  Future<void> run(String name);

  /// Stops the run [id].
  Future<void> cancel(String id);

  /// Lets the schedule start the task [name], or not.
  Future<void> setEnabled(String name, {required bool enabled});

  /// Adds the task of [request] to `config.yaml`, or puts it in the place of the one that `replaces` names. A conflict is
  /// an answer too: the file is no longer the one that `revision` names, and nothing was saved.
  Future<ConfigEditReplyOutcome> save(TaskSaveRequest request);

  /// What saving the task of [request] would come to. It changes nothing.
  Future<TaskPreviewReply> preview(TaskPreviewRequest request);

  /// Proposes a task made from the file or folder at [path], of which nothing is run.
  Future<TaskAnalyzeReply> analyze(String path);

  /// Starts to run the task of [request] once, with a look at the tools it uses, and returns the id of the check, which
  /// [cancel] stops. The task does not have to be saved, and the values of its secrets are not stored.
  Future<String> check(TaskCheckRequest request);

  /// What the check [id] found; null while it is going.
  Future<TaskCheckResult?> checkReport(String id);
}
