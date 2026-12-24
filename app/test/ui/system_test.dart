import 'package:flutter/widgets.dart' show AppLifecycleState, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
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
      services: SystemServices(window: window, notifier: notifier, keepAwake: keepAwake),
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
