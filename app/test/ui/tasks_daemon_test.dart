import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

const _needsNewer =
    'Tasks run on this daemon, but adding, changing and checking one in the app needs a newer one. Until then, write tasks in config.yaml.';

/// A daemon that runs tasks and cannot save or check them, with one task of every kind that is out of the ordinary.
FakeKinhinClient _limited() {
  final client = FakeKinhinClient(DemoFleet.running);
  client.host.system = HostSystem.linux;
  client.tasks
    ..work = {}
    ..secretsProblem = 'the token file cannot be read'
    ..add(
      taskWith(name: 'walled', run: 'make', runtime: ConfigTaskRuntime.tart),
      place: TaskListReplyTaskPlace.unavailable,
      placeProblem: 'this Linux host has no Tart VMs',
    )
    ..add(
      taskWith(
        name: 'hidden',
        run: 'curl [REDACTED]',
        masked: true,
        secrets: const {'KEY': ConfiguredTaskSecret(item: 'key', env: false)},
      ),
      place: const TaskListReplyTaskPlace('enclave'),
    );
  return client;
}

/// The Tasks page on daemons that cannot do everything, and on what the Rust daemon really said.
void main() {
  Future<void> show(WidgetTester tester, [String? task]) async {
    await goTo(tester, Section.tasks);
    if (task != null) shellOf(tester).showTask(task);
    await tester.pumpAndSettle();
  }

  group('on the Rust daemon', () {
    late RecordedDaemon daemon;
    setUp(() => daemon = RecordedDaemon.withTasks());

    Future<void> open(WidgetTester tester, {String? task, Size size = const Size(1000, 1600)}) async {
      await openApp(tester, RpcKinhinClient(daemon), size: size);
      await show(tester, task);
    }

    testWidgets('lists the tasks, says where each runs, and never that a refused one is isolated', (tester) async {
      await open(tester);
      for (final name in ['works', 'fails', 'counts', 'boxed', 'walled']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.widgetWithText(AppBadge, 'Unisolated'), findsNWidgets(3));
      expect(find.widgetWithText(AppBadge, 'Docker'), findsOneWidget);
      expect(find.widgetWithText(AppBadge, "Can't run"), findsOneWidget);
      expect(find.textContaining("walled can't run on this machine"), findsOneWidget);
      expect(find.textContaining('the task cannot run here'), findsOneWidget);
      expect(tester.widget<AppButton>(buttonNamed('Run now').last).onPressed, isNull);
    });

    testWidgets('runs one', (tester) async {
      await open(tester);
      await press(tester, buttonNamed('Run now').first);
      final (method, payload) = daemon.calls.firstWhere((call) => call.$1 == 'task_run');
      expect((method, '$payload'), ('task_run', '{name: works}'));
    });

    testWidgets('says why one does not run now', (tester) async {
      daemon.answers['task_run'] = daemon.answers['overlapping'];
      await open(tester);
      await press(tester, buttonNamed('Run now').at(2));
      expect(find.textContaining('is already running (concurrency: forbid)'), findsOneWidget);
    });

    testWidgets('shows the failed run and what it printed', (tester) async {
      await open(tester, task: 'fails');
      expect(find.textContaining('exited with code 3'), findsWidgets);
      expect(find.textContaining('oh no'), findsWidgets);
    });

    testWidgets('shows a run that goes on, and stops it', (tester) async {
      for (final (now, then) in const [
        ('task_list', 'running_list'),
        ('task_detail', 'running_detail'),
        ('task_log', 'running_log'),
      ]) {
        daemon.answers[now] = daemon.answers[then];
      }
      await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 1600));
      await show(tester, 'counts');
      expect(find.text('line 1\nline 2'), findsOneWidget);
      expect(find.textContaining('retries used'), findsNothing);
      await press(tester, buttonNamed('Cancel run'));
      expect(daemon.calls.map((call) => call.$1), contains('task_cancel'));
      // It is over since the last look.
      daemon.answers['task_cancel'] = daemon.answers['cancel_again'];
      await press(tester, buttonNamed('Cancel run'));
      expect(find.textContaining('is going in the daemon'), findsOneWidget);
    });

    testWidgets('a config that it refuses is never an empty list', (tester) async {
      const reason = 'config: tasks[0]: inspect_tls needs network hosts to inspect';
      daemon.answers['task_list'] = {'error': reason};
      await open(tester);
      expect(find.widgetWithText(AppBanner, reason), findsOneWidget);
      expect(find.text('No tasks yet'), findsNothing);
    });

    testWidgets('a config that does not load says why once', (tester) async {
      const reason = 'config: docker.max_slots must be Int';
      daemon.answers['config_get'] = RecordedDaemon('broken_config').answers['config_get'];
      daemon.answers['task_list'] = {'error': reason};
      await open(tester);
      expect(find.widgetWithText(AppBanner, reason), findsOneWidget);
      expect(buttonNamed('Open config.yaml'), findsOneWidget);
      expect(find.text('No tasks yet'), findsNothing);
    });

    testWidgets('one without tasks says that it is too old', (tester) async {
      daemon = RecordedDaemon('ready');
      await open(tester);
      expect(find.textContaining('needs a newer daemon'), findsOneWidget);
      expect(find.text('No tasks yet'), findsNothing);
    });
  });

  group('on a daemon that cannot save or check tasks', () {
    testWidgets('they are written in config.yaml, and the page says so', (tester) async {
      await openApp(tester, _limited(), size: const Size(1000, 1200));
      await show(tester);
      expect(find.text(_needsNewer), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'New Task…'), findsNothing);
      expect(find.widgetWithText(AppButton, 'Gallery…'), findsNothing);
      await press(tester, buttonNamed('Edit YAML…'));
      expect(find.byType(AppSheet), findsOneWidget);
    });

    testWidgets('a task runs, and is not checked', (tester) async {
      await openApp(tester, _limited(), size: const Size(1000, 1800));
      await show(tester, 'nightly-backup');
      expect(canPress(tester, 'Run now'), isTrue);
      expect(find.text('Checking a task needs a newer daemon.'), findsOneWidget);
      expect(
        tester
            .widgetList<AppButton>(find.byType(AppButton))
            .where((it) => it.label.startsWith('Check'))
            .single
            .onPressed,
        isNull,
      );
      expect(buttonNamed('Edit YAML…'), findsNWidgets(2));
    });

    testWidgets('one that cannot run here says why, and has no button', (tester) async {
      await openApp(tester, _limited(), size: const Size(1000, 1800));
      await show(tester, 'walled');
      expect(find.text('this Linux host has no Tart VMs'), findsOneWidget);
      expect(canPress(tester, 'Run now'), isFalse);
    });

    testWidgets('one with a place that the app does not know is shown as the daemon says it', (tester) async {
      final client = _limited()..tasks.work = {...TaskWork.values};
      await openApp(tester, client, size: const Size(1000, 1800));
      await show(tester, 'hidden');
      expect(find.widgetWithText(AppBadge, 'enclave'), findsNWidgets(2));
      expect(find.text('unknown'), findsOneWidget, reason: 'nobody can say whether the secret is stored');
      expect(find.text('the token file cannot be read'), findsOneWidget);
      expect(find.text('Something here looked like a credential, so the daemon hides it.'), findsOneWidget);
      expect(canPress(tester, 'Edit…'), isTrue, reason: 'the daemon keeps what it hid');
    });
  });

  group('on a daemon that saves tasks and checks none', () {
    late FakeKinhinClient client;
    setUp(() => client = _limited()..tasks.work = {TaskWork.save});
    const size = Size(1000, 2600);

    testWidgets('the form says what is off, and why, and saves', (tester) async {
      await openApp(tester, client, size: size);
      await show(tester);
      expect(find.text(_needsNewer), findsNothing);
      expect(buttonNamed('Gallery…'), findsOneWidget);
      await press(tester, buttonNamed('New Task…'));
      expect(canPress(tester, 'Choose a File or Folder…'), isFalse);
      expect(find.text('Reading a file or folder needs a newer daemon. Fill in the task yourself.'), findsOneWidget);
      expect(find.text('Checking a task needs a newer daemon.'), findsOneWidget);
      expect(tester.widget<AppButton>(buttonNamed('Check').last).onPressed, isNull);
      // The first one is the task's own.
      await tester.enterText(fieldNamed('Name').first, 'report');
      await typeInto(tester, 'Command or script', 'make');
      client.tasks.displace = (task) => 'no Docker here';
      await tester.pump(TaskFormController.pause);
      await tester.pumpAndSettle();
      expect(find.text('It can be saved, but not run on this machine: no Docker here'), findsOneWidget);
      await press(tester, buttonNamed('Add Task'));
      expect(find.byType(AppSheet), findsNothing);
      expect(client.tasks.saved.last.name, 'report');
    });

    testWidgets('something hidden stays hidden, and what nobody knows is not called missing', (tester) async {
      await openApp(tester, client, size: size);
      await show(tester, 'hidden');
      await press(tester, buttonNamed('Edit…').first);
      expect(find.textContaining('What looks like a credential is hidden here'), findsOneWidget);
      final sheet = find.byType(AppSheet);
      expect(find.descendant(of: sheet, matching: find.text('unknown')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('the token file cannot be read')), findsOneWidget);
      await press(tester, find.byTooltip('Retries: more'));
      await press(tester, buttonNamed('Save'));
      expect(find.byType(AppSheet), findsNothing);
      final saved = client.tasks.saved.last;
      expect((saved.run, saved.retries), ('curl [REDACTED]', 1));

      // The page has what was saved, so the next change starts from there.
      await press(tester, buttonNamed('Edit…').first);
      await press(tester, find.byTooltip('Retries: more'));
      await press(tester, buttonNamed('Save'));
      expect(client.tasks.saved.last.retries, 2);
    });

    testWidgets('someone else changed the task in the meantime', (tester) async {
      await openApp(tester, client, size: size);
      await show(tester, 'hidden');
      await press(tester, buttonNamed('Edit…').first);
      await client.tasks.save(
        TaskSaveRequest(
          task: taskWith(name: 'hidden', run: 'true'),
          replaces: 'hidden',
        ),
      );
      await press(tester, buttonNamed('Save'));
      expect(find.textContaining('This task changed in config.yaml while the form was open.'), findsOneWidget);
      await press(tester, buttonNamed('Cancel'));
      expect(client.tasks.saved.last.run, 'true');
    });
  });

  FakeKinhinClient saving() => _limited()
    ..tasks.work = {TaskWork.save}
    ..tasks.displace = (task) => 'this Linux host has no Tart VMs or Apple containers, so the task was not run';
  Future<void> openSheet(WidgetTester tester, String? task, int button) async {
    await show(tester, task);
    await press(tester, find.byType(AppButton).at(button));
  }

  testLayout('New Task on a daemon that checks none', saving, open: (tester) => openSheet(tester, null, 0));
  testLayout('Edit of a task with something hidden', saving, open: (tester) => openSheet(tester, 'hidden', 1));
  testLayout('Tasks of a daemon that cannot save', _limited, open: show);
  testLayout('a task that cannot run', _limited, open: (tester) => show(tester, 'walled'));
  testLayout('a task with something hidden', _limited, open: (tester) => show(tester, 'hidden'));
}
