import 'package:kinhin_schema/kinhin_schema.dart';

/// The list of tasks, arranged for the tiles over it.
final class TaskOverview {
  /// Arranges [list].
  TaskOverview(TaskListReply list)
    : next = list.tasks.where((it) => it.nextRun != null).fold(null, _earlier),
      running = {
        for (final place in TaskListReplyTaskPlace.known)
          place: list.tasks.where((it) => it.place == place).fold(0, (sum, it) => sum + it.running),
      },
      runningCount = list.tasks.fold(0, (sum, it) => sum + it.running);

  /// The task that runs next; null when nothing is planned.
  final TaskListReplyTask? next;

  /// How many runs are going in each place that this version knows.
  final Map<TaskListReplyTaskPlace, int> running;

  /// How many runs are going.
  final int runningCount;

  /// How many runs are going in the sandbox.
  int get runningSandboxed =>
      running[TaskListReplyTaskPlace.sandboxUser]! + running[TaskListReplyTaskPlace.sandboxYou]!;

  static TaskListReplyTask _earlier(TaskListReplyTask? a, TaskListReplyTask b) =>
      a == null || b.nextRun!.toDateTime().isBefore(a.nextRun!.toDateTime()) ? b : a;
}
