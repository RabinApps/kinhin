import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_host_client.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late HostInfo mac;
  late HostInfo linux;
  late HostInfo windows;
  setUpAll(() async {
    Future<HostInfo> host(HostSystem system) => (FakeHostClient(FakeConnection())..system = system).info();
    mac = await host(HostSystem.macos);
    linux = await host(HostSystem.linux);
    windows = await host(HostSystem.windows);
  });

  TaskDraft draft([HostInfo? host]) => TaskDraft(host: host ?? mac, timeZone: 'Europe/Berlin')
    ..name = ' nightly '
    ..command = ' ./backup.sh ';
  TaskDraft edit(TaskDefinition task, [HostInfo? host]) => TaskDraft.edit(task, host: host ?? mac, timeZone: 'UTC');

  test('a machine offers the modes it has', () {
    expect(TaskMode.of(mac), TaskMode.values);
    expect(TaskMode.of(linux), [TaskMode.docker, TaskMode.sandboxed, TaskMode.none]);
    expect(TaskMode.of(windows), [TaskMode.docker, TaskMode.none]);
    expect(draft().mode, TaskMode.virtualMachine);
    expect(draft(windows).mode, TaskMode.docker);
  });

  test('the mode follows the runtime and isolation of a task', () {
    TaskMode of(ConfigTaskRuntime? runtime, ConfigTaskIsolation isolation) =>
        TaskMode.ofTask(TaskDefinition(name: 'a', run: 'b', runtime: runtime, isolation: isolation));
    expect(of(null, ConfigTaskIsolation.strict), TaskMode.virtualMachine);
    expect(of(ConfigTaskRuntime.container, ConfigTaskIsolation.shared), TaskMode.virtualMachine);
    expect(of(null, ConfigTaskIsolation.shared), TaskMode.sandboxed);
    expect(of(ConfigTaskRuntime.sandboxed, ConfigTaskIsolation.strict), TaskMode.sandboxed);
    expect(of(ConfigTaskRuntime.docker, ConfigTaskIsolation.shared), TaskMode.docker);
    expect(of(ConfigTaskRuntime.tart, ConfigTaskIsolation.none), TaskMode.none);
  });

  test('each mode is saved so that the machine runs it', () {
    (ConfigTaskRuntime?, ConfigTaskIsolation, String?) saved(HostInfo host, TaskMode mode) {
      final task =
          (draft(host)
                ..image = ' my-image '
                ..mode = mode)
              .task;
      return (task.runtime, task.isolation, task.image);
    }

    expect(saved(mac, TaskMode.virtualMachine), (ConfigTaskRuntime.tart, ConfigTaskIsolation.strict, 'my-image'));
    expect(saved(mac, TaskMode.docker), (ConfigTaskRuntime.docker, ConfigTaskIsolation.shared, 'my-image'));
    expect(saved(linux, TaskMode.docker), (ConfigTaskRuntime.docker, ConfigTaskIsolation.strict, 'my-image'));
    expect(saved(mac, TaskMode.sandboxed), (ConfigTaskRuntime.sandboxed, ConfigTaskIsolation.strict, null));
    expect(saved(linux, TaskMode.sandboxed), (ConfigTaskRuntime.sandboxed, ConfigTaskIsolation.shared, null));
    expect(saved(mac, TaskMode.none), (null, ConfigTaskIsolation.none, null));
    final container = draft()..vmRuntime = ConfigTaskRuntime.container;
    expect(container.task.runtime, ConfigTaskRuntime.container);
  });

  test('every way to say when becomes a schedule', () {
    final some = draft();
    TaskSchedule? of(SchedulePreset preset) => (some..schedule = preset).task.schedule;
    final nightly = of(SchedulePreset.nightly)! as CronSchedule;
    expect((nightly.expression, nightly.timeZone), ('0 2 * * *', 'Europe/Berlin'));
    some.cron = ' 5 4 * * * ';
    expect((of(SchedulePreset.cron)! as CronSchedule).expression, '5 4 * * *');
    expect(some.usesTimeZone, isTrue);
    some.every = ' 30m ';
    expect((of(SchedulePreset.every)! as IntervalSchedule).every, '30m');
    expect(some.usesTimeZone, isFalse);
    expect(of(SchedulePreset.byHand), isNull);
  });

  test('says what is missing', () {
    final empty = TaskDraft(host: mac, timeZone: 'UTC');
    expect(empty.problems, {DraftProblem.noName, DraftProblem.noCommand});
    final some = draft();
    expect(some.problems, isEmpty);
    some.envRows.single.value = 'production';
    some.secretRows.single.item = 'token';
    expect(some.problems, {DraftProblem.envWithoutName, DraftProblem.secretWithoutName});
    some.envRows.single.name = 'APP_ENV';
    some.secretRows.single.name = 'TOKEN';
    some.mode = TaskMode.none;
    expect(some.problems, {DraftProblem.noConsent});
    some.consent = true;
    expect(some.problems, isEmpty);
  });

  test('variables and secrets are saved, and a value never is', () {
    final some = draft()
      ..envRows = [EnvRow(name: ' APP_ENV ', value: 'production'), EnvRow()]
      ..secretRows = [
        SecretRow(name: ' TOKEN ', value: 'hunter2', env: true),
        SecretRow(name: 'SHARED', item: ' slack-token '),
        SecretRow(),
      ];
    final task = some.task;
    expect(task.env, {'APP_ENV': 'production'});
    expect(task.secrets.map((name, it) => MapEntry(name, (it.item, it.env))), {
      'TOKEN': ('nightly-TOKEN', true),
      'SHARED': ('slack-token', false),
    });
    expect(some.secretValues, {'nightly-TOKEN': 'hunter2'}, reason: 'an empty field leaves the stored value alone');
  });

  test('a mode without strict isolation takes the secrets out of the environment', () {
    final some = draft()..secretRows.single.env = true;
    some.mode = TaskMode.sandboxed;
    expect((some.allowsEnvSecrets, some.secretRows.single.env), (true, true));
    some.mode = TaskMode.docker;
    expect((some.allowsEnvSecrets, some.secretRows.single.env), (false, false));
  });

  test('HTTPS is inspected only in a sandbox with a host', () {
    final some = draft()
      ..mode = TaskMode.sandboxed
      ..inspectTls = true;
    expect((some.canInspectTls, some.task.inspectTls), (false, false));
    some.network = 'github.com, s3.amazonaws.com  ';
    expect(some.hosts, ['github.com', 's3.amazonaws.com']);
    expect((some.canInspectTls, some.task.inspectTls), (true, true));
    some.mode = TaskMode.virtualMachine;
    expect(some.task.inspectTls, isFalse);
    expect(some.task.network, isEmpty);
    final node = draft()..profile = ConfigTaskProfile.node;
    expect(node.canInspectTls, isTrue);
  });

  group('an analysis', () {
    const proposal = TaskDefinition(
      name: 'web-app',
      run: 'pnpm test',
      runtime: ConfigTaskRuntime.docker,
      isolation: ConfigTaskIsolation.shared,
      image: 'node:22',
      timeout: Duration(minutes: 20),
    );

    test('fills the draft in and leaves a typed name and the VM runtime alone', () {
      final some = draft()
        ..name = ''
        ..vmRuntime = ConfigTaskRuntime.container
        ..apply(proposal);
      expect((some.name, some.command, some.image), ('web-app', 'pnpm test', 'node:22'));
      expect((some.mode, some.vmRuntime, some.timeout.inMinutes), (TaskMode.docker, ConfigTaskRuntime.container, 20));
      const second = TaskDefinition(name: 'api', run: 'go test', runtime: ConfigTaskRuntime.container);
      some.apply(second, earlier: proposal);
      expect((some.name, some.mode), ('api', TaskMode.virtualMachine));
      some
        ..name = 'mine'
        ..apply(proposal, earlier: second);
      expect(some.name, 'mine');
    });

    test('cannot choose a mode that the machine lacks', () {
      final some = draft(windows)..apply(const TaskDefinition(name: 'a', run: 'b', runtime: ConfigTaskRuntime.tart));
      expect(some.mode, TaskMode.docker);
    });
  });

  group('a change', () {
    test('that changes nothing keeps everything', () {
      const task = TaskDefinition(
        name: 'sync',
        run: './sync.sh',
        schedule: CronSchedule('5 4 * * *', timeZone: 'Asia/Tokyo'),
        runtime: ConfigTaskRuntime.sandboxed,
        isolation: ConfigTaskIsolation.shared,
        profile: ConfigTaskProfile.node,
        timeout: Duration(minutes: 7),
        retries: 2,
        concurrency: ConfigTaskConcurrency.queue,
        missed: ConfigTaskMissed.runOnce,
        env: {'A': '1'},
        secrets: {'T': TaskSecret(item: 'token')},
        network: ['github.com'],
        inspectTls: true,
        artifacts: ['dist'],
        allowRead: ['~/assets'],
        notify: false,
      );
      final some = edit(task);
      expect((some.schedule, some.timeZone, some.hasSandboxUser), (SchedulePreset.cron, 'Asia/Tokyo', false));
      final again = some.task;
      expect(
        (again.name, again.run, again.runtime, again.isolation, again.profile, again.timeout, again.retries),
        (task.name, task.run, task.runtime, task.isolation, task.profile, task.timeout, task.retries),
      );
      expect(
        (again.concurrency, again.missed, again.inspectTls, again.notify),
        (task.concurrency, task.missed, true, false),
      );
      expect(
        [again.env, again.network, again.artifacts, again.allowRead],
        [task.env, task.network, task.artifacts, task.allowRead],
      );
      expect(again.secrets['T']!.item, 'token');
      expect(some.secretValues, isEmpty);
    });

    test('knows the other schedules', () {
      final interval = edit(const TaskDefinition(name: 'a', run: 'b', schedule: IntervalSchedule('2h')));
      expect((interval.schedule, interval.every), (SchedulePreset.every, '2h'));
      expect(edit(const TaskDefinition(name: 'a', run: 'b')).schedule, SchedulePreset.byHand);
      const weekly = CronSchedule('0 9 * * 1', timeZone: 'UTC');
      expect(edit(const TaskDefinition(name: 'a', run: 'b', schedule: weekly)).schedule, SchedulePreset.weekly);
    });

    test('gives another mode the isolation it needs', () {
      const shared = TaskDefinition(name: 'a', run: 'b', isolation: ConfigTaskIsolation.shared);
      final some = edit(shared)..mode = TaskMode.virtualMachine;
      expect(some.isolation, ConfigTaskIsolation.strict);
      const refused = TaskDefinition(name: 'a', run: 'b', runtime: ConfigTaskRuntime.docker);
      expect(edit(refused).isolation, ConfigTaskIsolation.shared, reason: 'a Mac refuses strict Docker');
      expect(edit(refused, linux).isolation, ConfigTaskIsolation.strict);
      const open = TaskDefinition(name: 'a', run: 'b', isolation: ConfigTaskIsolation.none);
      expect(edit(open).problems, isEmpty, reason: 'it was confirmed before');
    });
  });
}
