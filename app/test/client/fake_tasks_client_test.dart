import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late FakeTasksClient client;
  setUp(() => client = FakeTasksClient(FakeConnection(), now: () => DateTime(2026, 12, 9, 1, 48)));

  Matcher refused(String words) =>
      throwsA(isA<DaemonRefused>().having((failure) => failure.message, 'message', contains(words)));

  test('a run prints a line per look and is counted when it ends', () async {
    client.output = ['one', 'two'];
    await client.run('db-vacuum');
    expect((await client.list()).tasks[3].running, 1);
    final going = (await client.detail('db-vacuum')).runs.first;
    expect(going.status, TaskRunRecordStatus.running);
    expect((await client.log(going.id)).lines, ['one']);
    expect((await client.list()).succeeded, 39);
    expect((await client.detail('db-vacuum')).runs.first.status, TaskRunRecordStatus.succeeded);
    client.exitCode = 3;
    await client.run('db-vacuum');
    await client.list();
    expect((await client.list()).failed, 2);
    expect(((await client.detail('db-vacuum')).runs.first.reason!).code, 3);
    await client.run('db-vacuum');
    await client.cancel((await client.detail('db-vacuum')).runs.first.id);
    final stopped = (await client.detail('db-vacuum')).runs.first;
    expect(stopped.status, TaskRunRecordStatus.cancelled);
    expect(client.cancel(stopped.id), refused("no run '${stopped.id}' is going"));
  });

  test('refuses what the daemon would refuse', () async {
    final task = taskWith(name: 'new', run: 'true');
    expect(client.run('nope'), refused("no task named 'nope'"));
    expect(client.save(taskWith(name: 'db-vacuum', run: 'true')), refused('already exists'));
    const cron = ConfiguredTaskSchedule(cron: '0 2', timeZone: 'UTC');
    final preview = await client.preview(taskWith(name: 'new', run: 'true', schedule: cron));
    expect(preview.problem, contains('needs 5 fields'));
    expect(preview.nextRuns, isEmpty);
    client.refuse = (task) => 'not today';
    expect(client.save(task), refused('not today'));
    expect(client.checkReport('check-9'), refused('no check matches'));
    client.add(taskWith(name: 'lint', run: 'true', runtime: ConfigTaskRuntime.docker));
    expect(client.run('lint'), refused('cannot run lint'));
  });

  test('says where each kind of task runs', () async {
    ConfiguredTask task(ConfigTaskRuntime? runtime, ConfigTaskIsolation isolation) =>
        taskWith(name: '$runtime$isolation', run: 'true', runtime: runtime, isolation: isolation);
    client
      ..clear()
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.shared))
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.strict))
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.strict), place: TaskListReplyTaskPlace.docker)
      ..add(task(null, ConfigTaskIsolation.strict));
    expect(
      [for (final task in (await client.list()).tasks) task.place],
      [
        TaskListReplyTaskPlace.docker,
        TaskListReplyTaskPlace.unavailable,
        TaskListReplyTaskPlace.docker,
        TaskListReplyTaskPlace.virtualMachine, //
      ],
    );
  });

  test('keeps the values of secrets, all of them or none', () async {
    final task = taskWith(
      name: 'new',
      run: 'true',
      secrets: {
        'A': const ConfiguredTaskSecret(item: 'a', env: false),
        'B': const ConfiguredTaskSecret(item: 'b', env: false),
      },
    );
    await expectLater(client.save(task, secretValues: {'a': '1'}), refused('secret B is not stored'));
    expect(client.secrets.keys, isNot(contains('a')));
    await client.save(task, secretValues: {'a': '1', 'b': '2'});
    expect((await client.detail('new')).storedSecrets, {'a', 'b'});
  });

  test('a long log is cut to its newest 500 lines', () async {
    client.setLog('sync-assets', 'assets-1', [for (var line = 0; line < 600; line++) '$line']);
    final log = await client.log('assets-1');
    expect((log.lines.length, log.lines.first, log.truncated), (500, '100', true));
  });
}
