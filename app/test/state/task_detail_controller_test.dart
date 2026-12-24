import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/task_detail_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late FakeTasksClient client;
  setUp(() => client = FakeTasksClient(FakeConnection()));

  TaskDetailController open(String name) {
    final controller = TaskDetailController(client, name);
    addTearDown(controller.dispose);
    return controller;
  }

  test('shows the newest run until the user chooses one', () async {
    final task = open('nightly-backup');
    await task.refresh();
    expect((task.value!.run!.id, task.value!.log.lines.length), ('backup-4', 4));
    await task.show('backup-3');
    expect((task.value!.run!.id, task.value!.log.lines.length), ('backup-3', 0));
    await client.run('nightly-backup');
    await task.refresh();
    expect(task.value!.run!.id, 'backup-3', reason: 'a new run does not take the page away');
    await task.showNewest();
    expect(task.value!.run!.status, TaskRunRecordStatus.running);
  });

  test('reads the output of a run again only while it is going', () async {
    final task = open('sync-assets');
    await task.refresh();
    client.setLog('sync-assets', 'assets-1', ['late']);
    await task.refresh();
    expect(task.value!.log.lines, isEmpty);
    await client.run('sync-assets');
    for (final lines in [0, 1, 2]) {
      await task.refresh();
      expect(task.value!.log.lines, hasLength(lines));
      await client.list();
    }
  });

  test('a task that never ran has no run, and one that is gone says so', () async {
    final task = open('db-vacuum');
    await task.refresh();
    expect(task.value!.run, isNull);
    client.clear();
    await task.refresh();
    expect(task.failure, isA<DaemonRefused>());
  });

  test('a check is a run and keeps its report', () async {
    final task = open('db-vacuum');
    await task.refresh();
    await task.check();
    expect(task.checker.report!.tools, hasLength(2));
    expect(task.value!.run!.trigger, TaskRunRecordTrigger.check);
  });
}
