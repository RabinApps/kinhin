import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/tasks_controller.dart';

void main() {
  test('runs, cancels and switches, and the list is right after each', () async {
    final client = FakeKinhinClient(DemoFleet.running).tasks;
    final tasks = TasksController(client);
    addTearDown(tasks.dispose);
    await tasks.refresh();
    await tasks.run('sync-assets');
    expect(tasks.value!.tasks[2].running, 1);
    await tasks.cancel(tasks.value!.tasks[2].lastRun!.id);
    expect(tasks.value!.tasks[2].running, 0);
    await tasks.setEnabled('nightly-backup', enabled: false);
    expect(tasks.value!.tasks.first.enabled, isFalse);
    client.connection.failOnce = const DaemonRefused('busy');
    await expectLater(tasks.run('sync-assets'), throwsA(isA<DaemonRefused>()));
    expect(tasks.canAct, isTrue);
  });

  test('a new task follows the clock of the daemon, and a saved one its own', () async {
    final client = FakeKinhinClient(DemoFleet.running);
    final tasks = TasksController(client.tasks);
    addTearDown(tasks.dispose);
    final host = await client.host.info();
    final early = tasks.form(host: host);
    addTearDown(early.dispose);
    expect(early.draft.timeZone, 'UTC');
    await tasks.refresh();
    final fresh = tasks.form(host: host);
    addTearDown(fresh.dispose);
    expect((fresh.draft.timeZone, fresh.draft.original), ('Europe/Berlin', null));
    final edit = tasks.form(host: host, task: tasks.value!.tasks[1].task);
    addTearDown(edit.dispose);
    expect((edit.draft.timeZone, edit.draft.schedule), ('America/New_York', SchedulePreset.weekly));
  });
}
