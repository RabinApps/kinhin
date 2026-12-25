import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/theme/colors.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

bool _enabled(WidgetTester tester, Finder button) => tester.widget<AppButton>(button).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Lets the page look again.
Future<void> _wait(WidgetTester tester, [int seconds = 3]) async {
  await tester.pump(Duration(seconds: seconds));
  await tester.pumpAndSettle();
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(1000, 780), String? task}) async {
    await openApp(tester, client, size: size, desktop: desktop);
    await goTo(tester, Section.tasks);
    if (task == null) return;
    shellOf(tester).showTask(task);
    await tester.pumpAndSettle();
  }

  group('the list', () {
    testWidgets('shows the tiles, the tasks and their notes', (tester) async {
      await open(tester);
      for (final text in const [
        'in 12 min', '38 succeeded', '1 failed · 0 missed', '0 tasks', '0 sandboxed · 0 in a VM · 0 unisolated', //
        'Every day at 02:00 · Europe/Berlin', 'Mondays at 09:00 · America/New_York', 'Every 6h', 'Disabled',
        'legacy-script is unisolated: it runs as your user with no sandbox.', 'never run', 'ISOLATION',
      ]) {
        expect(find.text(text), findsAtLeast(1), reason: text);
      }
      expect(_button('Run now'), findsNWidgets(5));
    });

    testWidgets('opens the task of a row', (tester) async {
      await open(tester);
      await _tap(tester, find.text('sync-assets'));
      expect(shellOf(tester).openTask, 'sync-assets');
      expect(find.text('Run history'), findsOneWidget);
    });

    testWidgets('keeps the state and the button of a row on one line in German', (tester) async {
      await openApp(tester, client, locale: AppLocale.de);
      await goTo(tester, Section.tasks);
      for (final words in const ['fehlgeschlagen', 'Jetzt ausführen']) {
        expect(tester.getSize(find.text(words).first).height, lessThan(24), reason: words);
      }
    });

    testWidgets('puts each number under its name where large text leaves no room beside it', (tester) async {
      await openApp(tester, client, size: const Size(350, 1200), textScale: 2);
      await goTo(tester, Section.tasks);
      final (name, value) = (tester.getRect(find.text('NEXT RUN')), tester.getRect(find.text('in 12 min')));
      expect(value.top, greaterThanOrEqualTo(name.bottom));
      expect(value.left, name.left);
    });

    testWidgets('is a block per task where a table has no room', (tester) async {
      await open(tester, size: const Size(350, 1200));
      expect(find.text('ISOLATION'), findsNothing);
      expect(find.text('Sandbox (you) · next in 3 h · last failed'), findsOneWidget);
      expect(_button('Run now'), findsNWidgets(5));
      await _tap(tester, find.bySemanticsLabel('Run nightly-backup now'));
      expect(find.text('1 task'), findsOneWidget);
      await _tap(tester, find.text('sync-assets'));
      expect(shellOf(tester).openTask, 'sync-assets');
    });

    testWidgets('runs a task and counts it where it runs', (tester) async {
      client.tasks.add(
        taskWith(name: 'lint', run: 'lint', runtime: ConfigTaskRuntime.docker, isolation: ConfigTaskIsolation.shared),
      );
      client.tasks.output = [for (var line = 0; line < 99; line++) '$line'];
      await open(tester, size: const Size(1000, 1000));
      await _tap(tester, _button('Run now').first);
      expect(find.text('1 task'), findsOneWidget);
      expect(find.text('1 sandboxed · 0 in a VM · 0 unisolated'), findsOneWidget);
      await _tap(tester, _button('Run now').last);
      expect(find.text('1 sandboxed · 0 in a VM · 0 unisolated · 1 in Docker'), findsOneWidget);
    });

    testWidgets('says why a task did not run, or its switch did not move', (tester) async {
      await open(tester);
      client.connection.failOnce = const DaemonRefused('the queue is full');
      await _tap(tester, _button('Run now').first);
      expect(find.text("Couldn't run nightly-backup"), findsOneWidget);
      expect(find.textContaining('the queue is full'), findsOneWidget);
      await _tap(tester, _button('OK'));
      client.connection.failOnce = const DaemonRefused('config.yaml is read-only');
      await _tap(tester, find.byType(AppSwitch).first);
      expect(find.text("Couldn't change nightly-backup"), findsOneWidget);
      await _tap(tester, _button('OK'));
      expect(find.text('Disabled'), findsOneWidget);
      await _tap(tester, find.byType(AppSwitch).first);
      expect(find.text('Disabled'), findsNWidgets(2));
    });

    testWidgets('names a task that this machine cannot run', (tester) async {
      client.tasks.clear();
      client.tasks.add(taskWith(name: 'lint', run: 'lint', runtime: ConfigTaskRuntime.docker));
      await open(tester);
      expect(find.textContaining("lint can't run: on a Mac"), findsOneWidget);
      expect(_enabled(tester, _button('Run now')), isFalse);
      expect(find.text('—'), findsAtLeast(2), reason: 'nothing is planned');
    });

    testWidgets('gives another machine its own words', (tester) async {
      client.host.system = HostSystem.windows;
      client.tasks.add(taskWith(name: 'lint', run: 'lint', runtime: ConfigTaskRuntime.docker));
      await open(tester, size: const Size(1000, 1000));
      expect(find.textContaining("lint can't run on this machine"), findsOneWidget);
      await resize(tester, const Size(350, 3000));
      final line = tester.widget<Text>(find.textContaining("Can't run · next"));
      expect(line.style!.color, tester.element(find.byWidget(line)).colors.warn);
    });

    testWidgets('leads from a missed run to its output', (tester) async {
      client.tasks.setLog('weekly-release-notes', 'notes-1', ['posted the notes']);
      await open(tester);
      expect(find.textContaining('weekly-release-notes ran once to catch up'), findsOneWidget);
      await _tap(tester, _button('See run'));
      expect(shellOf(tester).openTask, 'weekly-release-notes');
      expect(find.text('posted the notes'), findsOneWidget);
    });

    testWidgets('tells of a missed run that nothing made up for', (tester) async {
      client.tasks.missedRun = fakeRun(
        id: 'm',
        task: 'db-vacuum',
        trigger: TaskRunRecordTrigger.schedule,
        startedAt: DateTime.now(),
        status: TaskRunRecordStatus.missed,
        reason: const TaskRunRecordReason(kind: TaskRunRecordReasonKind.missed, message: 'missed 2 runs'),
      );
      await open(tester);
      expect(find.text('db-vacuum missed a scheduled run while kinhin was not running.'), findsOneWidget);
    });

    testWidgets('shows what is wrong with config.yaml, and opens it', (tester) async {
      client.config.problem = 'config.yaml: line 3: unknown key';
      await open(tester);
      expect(find.text('config.yaml: line 3: unknown key'), findsOneWidget);
      await _tap(tester, _button('Open config.yaml'));
      expect(desktop.opened.single, endsWith('config.yaml'));
      desktop.canOpen = false;
      await _tap(tester, _button('Open config.yaml'));
      expect(find.textContaining("Couldn't open"), findsOneWidget);
    });

    testWidgets('invites to a first task when there is none', (tester) async {
      client.tasks
        ..clear()
        ..missedRun = null;
      await open(tester);
      expect(find.text('No tasks yet'), findsOneWidget);
      await _tap(tester, _button('New Task…').last);
      expect(find.text('New task'), findsOneWidget);
    });

    testWidgets('is read-only without a daemon', (tester) async {
      client.failure = const DaemonNotRunning();
      await open(tester);
      expect(find.text('Tasks are read-only until the daemon is back.'), findsOneWidget);
      expect(_button('New Task…'), findsNothing);
      expect(_button('Start daemon'), findsOneWidget);
      client.settings.cli = AppCli.missing;
      await tester.pump(const Duration(seconds: 16));
      await _tap(tester, _button('Open Daemon Settings'));
      expect(shellOf(tester).section, Section.settings);
    });

    testWidgets('keeps the last answer, greyed, when the daemon is only slow', (tester) async {
      await open(tester);
      client.failure = const DaemonTimedOut(Duration(seconds: 5));
      await _wait(tester);
      expect(find.textContaining('Fleet not responding'), findsOneWidget);
      expect(find.text('nightly-backup'), findsAtLeast(1));
      expect(_enabled(tester, _button('Run now').first), isFalse);
    });
  });

  group('an open task', () {
    testWidgets('shows its runs, output, artifacts and settings', (tester) async {
      await open(tester, size: const Size(1000, 1700), task: 'nightly-backup');
      for (final text in const [
        'Every day at 02:00 · Europe/Berlin · next run in 12 min', 'Today 02:00', '3 min 12 s', 'timed out', //
        'missed → run once', 'finished', 'dist/backup-2026-12-09.tar.gz', '1.8 GB', './scripts/backup.sh --target s3',
        'Profile: generic · runs as a separate sandbox user',
        's3.amazonaws.com, github.com',
        'dist/*.tar.gz, report.json',
      ]) {
        expect(find.text(text), findsAtLeast(1), reason: text);
      }
      expect(find.textContaining('uploaded 412 files'), findsOneWidget);
      expect(_button('Retry'), findsNothing, reason: 'the newest run went well');
      await _tap(tester, find.text('Yesterday 02:00'));
      expect(find.text('exceeded the 30 min timeout and was stopped'), findsOneWidget);
      expect(find.text('Artifacts'), findsNothing);
      await resize(tester, const Size(350, 3000));
      await _tap(tester, find.text('Today 02:00'));
      expect(find.text('Artifacts'), findsOneWidget);
      await resize(tester, const Size(1000, 1700));
      await _tap(tester, find.text('‹ All tasks'));
      expect(shellOf(tester).openTask, isNull);
      expect(find.text('All tasks'), findsOneWidget);
    });

    testWidgets('shows the state of its secrets, and never a value', (tester) async {
      client.tasks.secrets['slack-token'] = 'hunter2';
      await open(tester, size: const Size(1000, 1700), task: 'weekly-release-notes');
      for (final text in const [
        'Secret SLACK_TOKEN', 'Also an env var · stored', 'missing', 'CHANNEL', //
        'A fresh Tart VM per run, deleted afterwards',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('hunter2'), findsNothing);
      expect(find.textContaining('No output.'), findsOneWidget);
    });

    testWidgets('names how each kind of run is kept apart', (tester) async {
      ConfiguredTask task(String name, ConfigTaskRuntime runtime, [ConfigTaskProfile? profile]) => taskWith(
        name: name,
        run: 'true',
        runtime: runtime,
        isolation: ConfigTaskIsolation.shared,
        profile: profile ?? ConfigTaskProfile.generic,
      );
      client.tasks
        ..add(task('box', ConfigTaskRuntime.container))
        ..add(task('whale', ConfigTaskRuntime.docker))
        ..add(
          taskWith(name: 'web', run: 'true', runtime: ConfigTaskRuntime.sandboxed, profile: ConfigTaskProfile.node),
        );
      await open(tester, size: const Size(1000, 1700));
      for (final (name, words) in const [
        ('box', 'A fresh Apple container per run, deleted afterwards'),
        ('whale', 'A fresh Docker container per run, deleted afterwards · shares its kernel'),
        ('web', 'registry.npmjs.org'),
        ('sync-assets', 'No network'),
        ('legacy-script', 'Unisolated'),
      ]) {
        shellOf(tester).showTask(name);
        await tester.pumpAndSettle();
        expect(find.text(words), findsAtLeast(1), reason: name);
      }
    });

    testWidgets('runs, prints live output, and ends', (tester) async {
      await open(tester, size: const Size(1000, 1700), task: 'db-vacuum');
      expect(find.text('No runs yet.'), findsOneWidget);
      await _tap(tester, _button('Run now'));
      expect(find.textContaining('Running · started'), findsOneWidget);
      expect(find.text('● live'), findsOneWidget);
      expect(find.text('starting…'), findsOneWidget);
      expect(find.byType(AppSwitch), findsNothing);
      await _wait(tester, 12);
      expect(find.textContaining('done · exit 0'), findsOneWidget);
      expect(find.text('finished'), findsOneWidget);
    });

    testWidgets('a run that has printed nothing yet does not look like a silent one', (tester) async {
      client.tasks.waitsForSlot = true;
      await open(tester, size: const Size(1000, 1700), task: 'db-vacuum');
      await _tap(tester, _button('Run now'));
      expect(find.text('● live'), findsOneWidget);
      expect(find.text('No output yet.'), findsOneWidget);
    });

    testWidgets('counts the retries of a run once the daemon has', (tester) async {
      client.tasks.output = [for (var line = 0; line < 99; line++) '$line'];
      client.tasks
        ..add(
          taskWith(name: 'flaky', run: 'x', retries: 3),
          runs: [
            fakeRun(
              id: 'f',
              task: 'flaky',
              status: TaskRunRecordStatus.running,
              attempts: 2,
              startedAt: DateTime.now(),
            ),
          ],
        )
        ..setLog('flaky', 'f', []);
      await open(tester, task: 'flaky');
      expect(find.textContaining('1 of 3 retries used'), findsOneWidget);
    });

    testWidgets('stops a run, or says why it did not', (tester) async {
      client.tasks.output = [for (var line = 0; line < 99; line++) '$line'];
      await open(tester, task: 'sync-assets');
      await _tap(tester, _button('Run now'));
      expect(find.textContaining('retries used'), findsNothing, reason: 'the daemon has not counted them');
      client.connection.failOnce = const DaemonRefused('too late');
      await _tap(tester, _button('Cancel run'));
      expect(find.text("Couldn't cancel the run"), findsOneWidget);
      await _tap(tester, _button('OK'));
      await _tap(tester, _button('Cancel run'));
      expect(find.text('cancelled'), findsAtLeast(1));
      expect(_button('Run now'), findsOneWidget);
    });

    testWidgets('offers to retry a failed run', (tester) async {
      await open(tester, task: 'sync-assets');
      expect(find.text('exited with code 1'), findsAtLeast(1));
      await _tap(tester, _button('Retry'));
      expect(_button('Retry'), findsNothing);
      expect(_button('Cancel run'), findsOneWidget);
    });

    testWidgets('has no retry when the machine cannot run it', (tester) async {
      client.tasks.add(
        taskWith(name: 'lint', run: 'lint', runtime: ConfigTaskRuntime.docker),
        runs: [
          fakeRun(
            id: 'lint-1',
            task: 'lint',
            trigger: TaskRunRecordTrigger.schedule,
            startedAt: DateTime.now(),
            status: TaskRunRecordStatus.failed,
            reason: const TaskRunRecordReason(kind: TaskRunRecordReasonKind.failed, message: 'strict refuses Docker'),
          ),
        ],
      );
      await open(tester, task: 'lint');
      expect(find.text('strict refuses Docker'), findsAtLeast(1));
      expect(_button('Retry'), findsNothing);
      expect(_enabled(tester, _button('Check')), isFalse);
    });

    testWidgets('is checked, with what is missing', (tester) async {
      client.tasks.holdChecks = true;
      await open(tester, size: const Size(1000, 1700), task: 'db-vacuum');
      expect(find.textContaining('Not checked yet.'), findsOneWidget);
      await _tap(tester, _button('Check'));
      expect(find.text('Checking on the runner…'), findsOneWidget);
      expect(_enabled(tester, _button('Check')), isFalse);
      client.tasks.holdChecks = false;
      await _wait(tester);
      expect(find.text('found · v20.11.1'), findsOneWidget);
      expect(find.text('missing pnpm · the run failed (exit 127)'), findsOneWidget);
      expect(find.text('sh: pnpm: command not found'), findsAtLeast(1));
      expect(find.textContaining(RegExp(r'^Checked \w+ \d+, \d{4}, \d+:\d\d')), findsOneWidget);
      await resize(tester, const Size(350, 1700));
      expect(find.text('missing'), findsOneWidget, reason: 'a resize keeps the report');

      client.tasks.tools = const [TaskCheckResultTool(command: 'psql', state: TaskCheckResultToolState.found)];
      await _tap(tester, _button('Check'));
      expect(find.text('1 tool found · the run succeeded'), findsOneWidget);
      client.connection.failOnce = const DaemonRefused('no room for a check');
      await _tap(tester, _button('Check'));
      expect(find.text('no room for a check'), findsOneWidget);
      client.connection.failOnce = const DaemonNotRunning();
      await _tap(tester, _button('Check'));
      expect(find.text("The check did not work: the daemon isn't running"), findsOneWidget);
    });

    testWidgets('says that a long log is cut', (tester) async {
      client.tasks.setLog('sync-assets', 'assets-1', [for (var line = 0; line < 600; line++) '$line']);
      await open(tester, size: const Size(1000, 1700), task: 'sync-assets');
      expect(find.text('Output shows the newest 500 lines.'), findsOneWidget);
    });

    testWidgets('stays on screen, greyed, while the daemon is away, and closes when it is gone', (tester) async {
      await open(tester, task: 'sync-assets');
      client.failure = const DaemonNotRunning();
      await _wait(tester);
      expect(find.textContaining('Fleet not responding'), findsOneWidget);
      expect(_enabled(tester, _button('Run now')), isFalse);
      client.failure = null;
      client.tasks.clear();
      await _wait(tester);
      await _wait(tester);
      expect(shellOf(tester).openTask, isNull);
      expect(find.text('No tasks yet'), findsOneWidget);
    });
  });

  testWidgets('from Wide up the list stays beside the open task, and a resize keeps it', (tester) async {
    await open(tester, size: const Size(1240, 800));
    expect(find.text('Select a task'), findsOneWidget);
    await _tap(tester, find.text('sync-assets'));
    expect(find.text('Select a task'), findsNothing);
    expect(find.text('All tasks'), findsOneWidget);
    expect(find.text('Run history'), findsOneWidget);
    await _tap(tester, find.text('nightly-backup').last);
    expect(find.text('timed out'), findsOneWidget);

    final list = tester.getTopLeft(find.text('All tasks'));
    await tester.drag(find.text('Run history'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('All tasks')), list, reason: 'each side scrolls by itself');

    await resize(tester, const Size(1000, 780));
    expect(find.text('All tasks'), findsNothing);
    expect(find.text('nightly-backup'), findsOneWidget);
    await resize(tester, const Size(1440, 800));
    expect(find.text('All tasks'), findsOneWidget);
  });

  testWidgets('in Narrow the header leads back to the list', (tester) async {
    await open(tester, size: const Size(350, 700), task: 'nightly-backup');
    expect(find.byTooltip('Open navigation'), findsNothing);
    expect(find.text('nightly-backup'), findsOneWidget, reason: 'the header has the name');
    await _tap(tester, find.byTooltip('Back'));
    expect(shellOf(tester).openTask, isNull);
    expect(find.byTooltip('Open navigation'), findsOneWidget);
    shellOf(tester)
      ..showTask('nightly-backup')
      ..select(Section.fleet);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open navigation'), findsOneWidget, reason: 'another page has its own header');
  });

  Future<void> show(WidgetTester tester, [String? task]) async {
    await goTo(tester, Section.tasks);
    if (task != null) shellOf(tester).showTask(task);
    await tester.pumpAndSettle();
  }

  testLayout('Tasks', () => FakeKinhinClient(DemoFleet.running), open: show);
  testLayout('Tasks without a task', () => FakeKinhinClient(DemoFleet.running)..tasks.clear(), open: show);
  testLayout('Tasks without a daemon', () => FakeKinhinClient(DemoFleet.unreachable), open: show);
  testLayout('a task', () => FakeKinhinClient(DemoFleet.running), open: (tester) => show(tester, 'nightly-backup'));
  testLayout('a failed task', () => FakeKinhinClient(DemoFleet.running), open: (tester) => show(tester, 'sync-assets'));
}
