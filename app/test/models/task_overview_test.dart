import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/task_overview.dart';
import 'package:kinhin_app/schema/tasks.dart';

void main() {
  TaskSummary task(String name, TaskPlace place, {int running = 0, DateTime? next}) => TaskSummary(
    task: TaskDefinition(name: name, run: 'true'),
    place: place,
    running: running,
    nextRun: next,
  );
  TaskOverview overview(List<TaskSummary> tasks) => TaskOverview(
    TaskList(tasks: tasks, succeeded: 0, failed: 0, missed: 0, timeZones: const [], localTimeZone: 'UTC'),
  );

  test('finds the task that runs next and counts what runs where', () {
    final some = overview([
      task('by hand', TaskPlace.sandboxUser, running: 1),
      task('late', TaskPlace.sandboxYou, running: 1, next: DateTime(2026, 12, 9, 5)),
      task('soon', TaskPlace.virtualMachine, running: 2, next: DateTime(2026, 12, 9, 2)),
      task('later', TaskPlace.unisolated, next: DateTime(2026, 12, 10)),
    ]);
    expect(some.next!.task.name, 'soon');
    expect((some.runningCount, some.runningSandboxed, some.running[TaskPlace.virtualMachine]), (4, 2, 2));
    expect(some.running[TaskPlace.docker], 0);
  });

  test('has nothing next without a plan', () {
    expect(overview([task('by hand', TaskPlace.docker)]).next, isNull);
    expect(overview(const []).runningCount, 0);
  });
}
