import '../schema/tasks.dart';

/// The list of tasks, arranged for the tiles over it.
final class TaskOverview {
  /// Arranges [list].
  TaskOverview(TaskList list)
    : next = list.tasks.where((it) => it.nextRun != null).fold(null, _earlier),
      running = {
        for (final place in TaskPlace.values)
          place: list.tasks.where((it) => it.place == place).fold(0, (sum, it) => sum + it.running),
      };

  /// The task that runs next; null when nothing is planned.
  final TaskSummary? next;

  /// How many runs are going in each place.
  final Map<TaskPlace, int> running;

  /// How many runs are going.
  int get runningCount => running.values.fold(0, (sum, count) => sum + count);

  /// How many runs are going in the sandbox.
  int get runningSandboxed => running[TaskPlace.sandboxUser]! + running[TaskPlace.sandboxYou]!;

  static TaskSummary _earlier(TaskSummary? a, TaskSummary b) => a == null || b.nextRun!.isBefore(a.nextRun!) ? b : a;
}
