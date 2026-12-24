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
    expect(going.state, TaskRunState.running);
    expect((await client.log(going.id)).lines, ['one']);
    expect((await client.list()).succeeded, 39);
    expect((await client.detail('db-vacuum')).runs.first.state, TaskRunState.succeeded);
    client.exitCode = 3;
    await client.run('db-vacuum');
    await client.list();
    expect((await client.list()).failed, 2);
    expect(((await client.detail('db-vacuum')).runs.first.reason! as RunExited).code, 3);
    await client.run('db-vacuum');
    await client.cancel((await client.detail('db-vacuum')).runs.first.id);
    expect((await client.detail('db-vacuum')).runs.first.state, TaskRunState.cancelled);
  });

  test('refuses what the daemon would refuse', () async {
    const task = TaskDefinition(name: 'new', run: 'true');
    expect(client.run('nope'), refused("no task named 'nope'"));
    expect(client.save(const TaskDefinition(name: 'db-vacuum', run: 'true')), refused('already exists'));
    const cron = CronSchedule('0 2', timeZone: 'UTC');
    final preview = await client.preview(const TaskDefinition(name: 'new', run: 'true', schedule: cron));
    expect(preview.problem, contains('needs 5 fields'));
    expect(preview.nextRuns, isEmpty);
    client.refuse = (task) => 'not today';
    expect(client.save(task), refused('not today'));
    expect(client.checkReport('check-9'), refused('no check matches'));
    client.add(const TaskDefinition(name: 'lint', run: 'true', runtime: ConfigTaskRuntime.docker));
    expect(client.run('lint'), refused('cannot run lint'));
  });

  test('says where each kind of task runs', () async {
    TaskDefinition task(ConfigTaskRuntime? runtime, ConfigTaskIsolation isolation) =>
        TaskDefinition(name: '$runtime$isolation', run: 'true', runtime: runtime, isolation: isolation);
    client
      ..clear()
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.shared))
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.strict))
      ..add(task(ConfigTaskRuntime.docker, ConfigTaskIsolation.strict), place: TaskPlace.docker)
      ..add(task(null, ConfigTaskIsolation.strict));
    expect(
      [for (final task in (await client.list()).tasks) task.place],
      [
        TaskPlace.docker, TaskPlace.unavailable, TaskPlace.docker, TaskPlace.virtualMachine, //
      ],
    );
  });

  test('keeps the values of secrets, all of them or none', () async {
    const task = TaskDefinition(
      name: 'new',
      run: 'true',
      secrets: {
        'A': TaskSecret(item: 'a'),
        'B': TaskSecret(item: 'b'),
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
