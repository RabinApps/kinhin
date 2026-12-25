import 'package:flutter/widgets.dart' show AppLifecycleState, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/app_driver.dart';

/// Longer than the wait between two looks at the fleet, also while the window is hidden.
const _nextLook = Duration(seconds: 13);

void main() {
  late FakeNotifier notifier;
  late FakeAppWindow window;
  late FakeKeepAwake keepAwake;
  setUp(() {
    notifier = FakeNotifier();
    window = FakeAppWindow();
    keepAwake = FakeKeepAwake();
  });

  Future<FakeKinhinClient> open(
    WidgetTester tester, {
    DemoFleet demo = DemoFleet.running,
    AppLocale locale = AppLocale.en,
  }) async {
    final client = FakeKinhinClient(demo);
    await openApp(
      tester,
      client,
      locale: locale,
      services: SystemServices(window: window, notifier: notifier, keepAwake: keepAwake, tray: FakeTray()),
    );
    return client;
  }

  void hide(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
  }

  List<(String, String)> notices() => [for (final notice in notifier.notices) (notice.title, notice.body)];

  group('notifications', () {
    testWidgets('a rejected token leads to Accounts, also while the window is hidden', (tester) async {
      final client = await open(tester);
      await tester.pump(_nextLook);
      expect(notices(), isEmpty, reason: 'repairs from before the app started are history');
      hide(tester);
      client.lastError = "account 'work': GitLab rejected the access token (401)";
      await tester.pump(_nextLook);
      await tester.pump(_nextLook);
      expect(notices(), [('kinhin needs attention', "account 'work': GitLab rejected the access token (401)")]);
      expect(window.opened, 0);
      notifier.notices.single.onOpened();
      expect((window.opened, shellOf(tester).section), (1, Section.accounts));
    });

    testWidgets('any other error leads to Fleet', (tester) async {
      final client = await open(tester);
      await goTo(tester, Section.settings);
      client.lastError = 'disk pressure: 25 GB free';
      await tester.pump(_nextLook);
      expect(notices(), [('kinhin needs attention', 'disk pressure: 25 GB free')]);
      notifier.notices.single.onOpened();
      expect((window.opened, shellOf(tester).section), (1, Section.fleet));
    });

    testWidgets('a fleet without any token leads to Accounts', (tester) async {
      final client = await open(tester);
      client.host.setupProblem = SetupProblem.noToken;
      client.lastError = 'no account has a token in the token file';
      await tester.pump(const Duration(minutes: 1));
      notifier.notices.single.onOpened();
      expect(shellOf(tester).section, Section.accounts);
    });

    testWidgets('a fleet that stops answering is told once, and leads to Fleet', (tester) async {
      final client = await open(tester);
      await goTo(tester, Section.settings);
      client.failure = const DaemonNotRunning();
      await tester.pump(_nextLook);
      await tester.pump(_nextLook);
      expect(notices(), [('kinhin fleet not responding', "the daemon isn't running")]);
      notifier.notices.single.onOpened();
      expect((window.opened, shellOf(tester).section), (1, Section.fleet));
    });

    testWidgets('a finished repair leads to Health', (tester) async {
      final client = await open(tester);
      shellOf(tester).showDiagnostics(DiagnosticsPane.logs);
      await client.diagnostics.approveHealing('h-3');
      await tester.pump(_nextLook);
      expect(notices(), [('kinhin fixed a problem', 'Free 3.2 GB by removing 2 unused images.')]);
      notifier.notices.single.onOpened();
      expect(
        (window.opened, shellOf(tester).section, shellOf(tester).diagnosticsPane),
        (1, Section.diagnostics, DiagnosticsPane.health),
      );
    });

    testWidgets('stopping and starting the fleet is no news', (tester) async {
      final client = await open(tester);
      for (final action in ['Stop', 'Start']) {
        await tester.tap(find.widgetWithText(AppButton, action));
        if (action == 'Stop') {
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(AppButton, 'Stop Fleet'));
        }
        await tester.pumpAndSettle();
        await tester.pump(_nextLook);
      }
      expect((await client.status(includeUsage: false)).running, isTrue);
      expect(notices(), isEmpty);
    });

    testWidgets('a daemon that was never there is no news', (tester) async {
      await open(tester, demo: DemoFleet.unreachable);
      await tester.pump(_nextLook);
      expect(notices(), isEmpty);
    });

    testWidgets('nothing is told until setup is finished', (tester) async {
      final client = await open(tester, demo: DemoFleet.setup);
      client.lastError = 'no account';
      await tester.pump(_nextLook);
      client.failure = const DaemonNotRunning();
      await tester.pump(_nextLook);
      expect(notices(), isEmpty);
    });

    testWidgets('speak the language of the app, also when it changes while the window is hidden', (tester) async {
      final client = await open(tester, locale: AppLocale.de);
      client.lastError = 'disk full';
      await tester.pump(_nextLook);
      hide(tester);
      await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.fr));
      client.failure = const DaemonNotRunning();
      await tester.pump(_nextLook);
      expect(notifier.notices.map((notice) => notice.title), [
        'kinhin braucht Aufmerksamkeit',
        'La flotte kinhin ne répond pas',
      ]);
    });

    testWidgets('a click after the app has gone does nothing', (tester) async {
      final client = await open(tester);
      client.lastError = 'disk full';
      await tester.pump(_nextLook);
      await tester.pumpWidget(const SizedBox());
      notifier.notices.single.onOpened();
      expect(window.opened, 0);
    });
  });

  group('a task', () {
    /// A bit longer than the wait between two looks of the tray at the tasks.
    const nextTasks = Duration(seconds: 31);

    Future<void> end(WidgetTester tester, FakeKinhinClient client, TaskRunRecordStatus status) async {
      client.tasks
        ..clear()
        ..add(
          taskWith(name: 'lint', run: 'lint'),
          runs: [
            fakeRun(
              id: status.raw,
              task: 'lint',
              status: status,
              startedAt: DateTime(2026),
              reason: status == TaskRunRecordStatus.failed ? exitedWith(3) : null,
            ),
          ],
        );
      await tester.pump(nextTasks);
    }

    testWidgets('that fails is told once, also while the window is hidden, and opens', (tester) async {
      final client = await open(tester);
      await tester.pump(nextTasks);
      expect(notices(), isEmpty, reason: 'runs from before the app started are history');
      hide(tester);
      await end(tester, client, TaskRunRecordStatus.failed);
      await tester.pump(nextTasks);
      expect(notices(), [('The task lint failed', 'exited with code 3')]);
      notifier.notices.single.onOpened();
      expect((window.opened, shellOf(tester).section, shellOf(tester).openTask), (1, Section.tasks, 'lint'));
    });

    testWidgets('that missed a run says so', (tester) async {
      final client = await open(tester);
      await end(tester, client, TaskRunRecordStatus.missed);
      expect(notices(), [('The task lint missed a run', 'missed')]);
    });

    testWidgets('that works is no news, and one that failed while the daemon was away is told later', (tester) async {
      final client = await open(tester);
      await end(tester, client, TaskRunRecordStatus.succeeded);
      expect(notices(), isEmpty);
      client.failure = const DaemonNotRunning();
      await end(tester, client, TaskRunRecordStatus.failed);
      expect(notices().map((it) => it.$1), ['kinhin fleet not responding']);
      client.failure = null;
      await tester.pump(nextTasks);
      expect(notices().last.$1, 'The task lint failed');
    });
  });

  group('the machine stays awake', () {
    testWidgets('while the fleet takes jobs, also when the window is hidden', (tester) async {
      final client = await open(tester);
      expect(keepAwake.reason, 'kinhin is serving CI jobs');
      hide(tester);
      await client.pause();
      await tester.pump(_nextLook);
      expect(keepAwake.reason, isNull);
      await client.resume();
      await tester.pump(_nextLook);
      expect(keepAwake.reason, isNotNull);
      await client.stop();
      await tester.pump(_nextLook);
      expect(keepAwake.reason, isNull);
    });

    testWidgets('until the fleet no longer answers', (tester) async {
      final client = await open(tester);
      client.failure = const DaemonNotRunning();
      await tester.pump(_nextLook);
      expect(keepAwake.reason, isNull);
      client.failure = null;
      await tester.pump(_nextLook);
      expect(keepAwake.reason, isNotNull);
    });

    testWidgets('until the app ends', (tester) async {
      await open(tester);
      await tester.pumpWidget(const SizedBox());
      expect(keepAwake.reason, isNull);
    });

    testWidgets('for a reason in the language of the app', (tester) async {
      await open(tester, locale: AppLocale.de);
      expect(keepAwake.reason, 'kinhin bearbeitet CI-Jobs');
    });

    for (final demo in [DemoFleet.paused, DemoFleet.stopped, DemoFleet.unreachable, DemoFleet.setup]) {
      testWidgets('but not for a fleet that is ${demo.name}', (tester) async {
        await open(tester, demo: demo);
        await tester.pump(_nextLook);
        expect(keepAwake.reason, isNull);
      });
    }
  });
}
