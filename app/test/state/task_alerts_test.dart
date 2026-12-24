import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/task_alerts.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

TaskListReply _list(
  String id, {
  TaskRunRecordStatus status = TaskRunRecordStatus.failed,
  TaskRunRecordTrigger trigger = TaskRunRecordTrigger.schedule,
  bool enabled = true,
  bool notify = true,
}) => TaskListReply(
  tasks: [
    TaskListReplyTask(
      task: taskWith(name: 'lint', run: 'lint', notify: notify),
      place: TaskListReplyTaskPlace.docker,
      enabled: enabled,
      running: 0,
      lastRun: fakeRun(id: id, task: 'lint', status: status, trigger: trigger, startedAt: DateTime(2026)),
    ),
  ],
  succeeded: 0,
  failed: 0,
  missed: 0,
  timeZones: const [],
  localTimeZone: 'UTC',
);

const _never = TaskListReply(tasks: [], succeeded: 0, failed: 0, missed: 0, timeZones: [], localTimeZone: 'UTC');

void main() {
  late TaskAlerts alerts;
  setUp(() => alerts = TaskAlerts()..observe(_never));

  List<String> told(TaskListReply list) => [for (final run in alerts.observe(list)) run.id];

  test('what went wrong before the first look is history', () {
    alerts = TaskAlerts();
    expect(told(_list('1')), isEmpty);
    expect(told(_list('2')), ['2']);
  });

  test('each run that failed, took too long or was missed is told once', () {
    for (final (id, status) in const [
      ('1', TaskRunRecordStatus.failed),
      ('2', TaskRunRecordStatus.timedOut),
      ('3', TaskRunRecordStatus.missed),
    ]) {
      expect(told(_list(id, status: status)), [id]);
      expect(told(_list(id, status: status)), isEmpty);
    }
  });

  test('a run is told when it ends badly, not while it goes', () {
    expect(told(_list('1', status: TaskRunRecordStatus.running)), isEmpty);
    expect(told(_list('1')), ['1']);
  });

  test('anything else is no news', () {
    for (final status in const [
      TaskRunRecordStatus.succeeded,
      TaskRunRecordStatus.cancelled,
      TaskRunRecordStatus.skipped,
      TaskRunRecordStatus('paused'),
    ]) {
      expect(told(_list(status.raw, status: status)), isEmpty, reason: status.raw);
    }
    expect(told(_list('try', trigger: TaskRunRecordTrigger.check)), isEmpty);
    expect(told(_list('quiet', notify: false)), isEmpty);
    expect(told(_never), isEmpty);
  });

  test('a task that is switched on again does not tell of its old run', () {
    expect(told(_list('1', enabled: false)), isEmpty);
    expect(told(_list('1')), isEmpty);
    expect(told(_list('2')), ['2']);
  });
}
