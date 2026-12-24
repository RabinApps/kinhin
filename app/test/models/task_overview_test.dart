import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_app/models/task_overview.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  TaskListReplyTask task(String name, TaskListReplyTaskPlace place, {int running = 0, DateTime? next}) =>
      TaskListReplyTask(
        task: taskWith(name: name, run: 'true'),
        place: place,
        enabled: true,
        running: running,
        nextRun: next == null ? null : reportDate(next),
      );
  TaskOverview overview(List<TaskListReplyTask> tasks) => TaskOverview(
    TaskListReply(tasks: tasks, succeeded: 0, failed: 0, missed: 0, timeZones: const [], localTimeZone: 'UTC'),
  );

  test('finds the task that runs next and counts what runs where', () {
    final some = overview([
      task('by hand', TaskListReplyTaskPlace.sandboxUser, running: 1),
      task('late', TaskListReplyTaskPlace.sandboxYou, running: 1, next: DateTime(2026, 12, 9, 5)),
      task('soon', TaskListReplyTaskPlace.virtualMachine, running: 2, next: DateTime(2026, 12, 9, 2)),
      task('later', TaskListReplyTaskPlace.unisolated, next: DateTime(2026, 12, 10)),
    ]);
    expect(some.next!.task.name, 'soon');
    expect((some.runningCount, some.runningSandboxed, some.running[TaskListReplyTaskPlace.virtualMachine]), (4, 2, 2));
    expect(some.running[TaskListReplyTaskPlace.docker], 0);
  });

  test('counts a run in a place that only a newer daemon knows', () {
    final some = overview([task('far', const TaskListReplyTaskPlace('moon'), running: 1)]);
    expect((some.runningCount, some.runningSandboxed), (1, 0));
    expect(some.running.values, everyElement(0), reason: 'it is not counted as isolated');
  });

  test('has nothing next without a plan', () {
    expect(overview([task('by hand', TaskListReplyTaskPlace.docker)]).next, isNull);
    expect(overview(const []).runningCount, 0);
  });
}
