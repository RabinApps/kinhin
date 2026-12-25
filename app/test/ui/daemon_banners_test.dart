import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/daemon_controller.dart';
import 'package:kinhin_app/state/settings_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  late FakeKinhinClient client;
  Future<void> open(WidgetTester tester) async {
    await openApp(tester, client);
    await tester.pumpAndSettle();
  }

  setUp(() => client = FakeKinhinClient(DemoFleet.running)..failure = const DaemonNotRunning());

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(_button(label));
    await tester.pumpAndSettle();
  }

  testWidgets('every page starts a daemon that is not there', (tester) async {
    await open(tester);
    for (final section in Section.values) {
      await goTo(tester, section);
      expect(_button('Start daemon'), findsOneWidget, reason: section.name);
    }
    await goTo(tester, Section.fleet);
    client.settings.cliTime = const Duration(seconds: 3);
    await tester.tap(_button('Start daemon'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Installing the daemon…'), findsOneWidget);
    expect(find.textContaining('Fleet not responding'), findsNothing, reason: 'the app is at work on it');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('vm-a1'), findsOneWidget);
    expect(_button('Start daemon'), findsNothing);
  });

  testWidgets('says why it did not start, until it answers', (tester) async {
    await open(tester);
    client.settings.cliProblem = 'launchctl failed';
    await tap(tester, 'Start daemon');
    expect(find.textContaining("kinhin couldn't start its background daemon: launchctl failed"), findsOneWidget);
    expect(_button('Start daemon'), findsOneWidget);
    client.failure = null;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('launchctl failed'), findsNothing);
  });

  testWidgets('a daemon that is starting only needs its time', (tester) async {
    client.settings.daemonStarting = true;
    await openApp(tester, client);
    final daemon = tester.element(find.byType(AppShell)).read<DaemonController>();
    final launch = daemon.launch(installs: true);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Connecting…'), findsOneWidget);
    for (var second = 0; second <= DaemonController.startingTries; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await launch;
    await tester.pump();
    expect(find.textContaining('still starting. Reopen kinhin in a minute.'), findsOneWidget);
    expect(_button('Start daemon'), findsNothing);
  });

  testWidgets('restarts a daemon that hangs', (tester) async {
    client.failure = const DaemonTimedOut(Duration(seconds: 5));
    await openApp(tester, client);
    expect(_button('Start daemon'), findsNothing);
    await tap(tester, 'Restart daemon');
    expect(find.text('vm-a1'), findsOneWidget);
  });

  testWidgets('has no button for a daemon that nobody installed, or without the CLI', (tester) async {
    client.failure = const DaemonTimedOut(Duration(seconds: 5));
    client.settings.daemonInstalled = false;
    await openApp(tester, client);
    expect(find.textContaining('no answer within 5s'), findsOneWidget);
    expect(_button('Restart daemon'), findsNothing);
    client.failure = const DaemonNotRunning();
    client.settings.cli = AppCli.missing;
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    // No daemon has said which system it runs on, so the app goes by its own.
    final where = defaultTargetPlatform == TargetPlatform.macOS ? 'in Terminal' : 'in a terminal';
    expect(find.textContaining('Run kinhin daemon $where'), findsOneWidget);
    expect(_button('Start daemon'), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.linux, TargetPlatform.windows}));

  testWidgets('a page that needs a newer daemon has the button for it', (tester) async {
    client.failure = const DaemonTooOld();
    client.settings.mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2', fix: MismatchFix.reinstall);
    await openApp(tester, client);
    await goTo(tester, Section.tasks);
    expect(find.textContaining('This page needs a newer daemon.'), findsOneWidget);
    await tap(tester, 'Use this app’s copy');
    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(find.textContaining('This page needs a newer daemon.'), findsNothing);
  });

  testWidgets('no notification for a daemon that the app restarts', (tester) async {
    final notifier = FakeNotifier();
    client
      ..failure = null
      ..settings.cliTime = const Duration(seconds: 30);
    await openApp(
      tester,
      client,
      services: SystemServices(window: FakeAppWindow(), notifier: notifier),
    );
    await goTo(tester, Section.settings);
    await tester.ensureVisible(_button('Restart daemon'));
    await tester.tap(_button('Restart daemon'));
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 25));
    expect(notifier.notices, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 5));
    expect(notifier.notices, hasLength(1));
  });

  testLayout(
    'The banner of a daemon that did not start',
    () => client,
    open: (tester) async {
      await tester.pumpAndSettle();
      client.settings.cliProblem = 'launchctl bootstrapped the daemon but it is not healthy: Failed to connect to bus';
      await tester.tap(find.descendant(of: find.byType(AppBanner), matching: find.byType(AppButton)));
      await tester.pumpAndSettle();
      expect(find.textContaining('launchctl bootstrapped'), findsOneWidget);
    },
  );
  testLayout(
    'The daemon card at work',
    () => FakeKinhinClient(DemoFleet.running)..settings.cliTime = const Duration(hours: 9),
    open: (tester) async {
      await goTo(tester, Section.settings);
      final settings = tester.element(find.byType(AppShell)).read<DaemonController>();
      settings.start().ignore();
      addTearDown(() => tester.pump(const Duration(hours: 10)));
      await tester.pumpAndSettle();
    },
  );

  group('a saved change that the fleet does not take', () {
    final banner = find.descendant(of: find.byType(AppBanner), matching: find.textContaining('no token'));
    const pages = [Section.fleet, Section.accounts, Section.runtimes, Section.isolation, Section.settings];

    Future<FakeKinhinClient> save(WidgetTester tester) async {
      final client = FakeKinhinClient(DemoFleet.running)..config.reloadProblem = 'no token';
      await openApp(tester, client, size: const Size(1000, 1400));
      final config = tester.element(find.byType(AppShell)).read<ConfigController>();
      await config.edit(const [
        SetValues({'max_runners': 5}),
      ]);
      await tester.pumpAndSettle();
      return client;
    }

    testWidgets('is said on each page with settings, until one is taken', (tester) async {
      final client = await save(tester);
      for (final page in pages) {
        await goTo(tester, page);
        expect(banner, findsOneWidget, reason: page.name);
      }
      client.config.reloadProblem = null;
      await tester.element(find.byType(AppShell)).read<ConfigController>().edit(const [
        SetValues({'max_runners': 6}),
      ]);
      await tester.pumpAndSettle();
      for (final page in pages) {
        await goTo(tester, page);
        expect(banner, findsNothing, reason: page.name);
      }
    });

    testWidgets('is over when the daemon was started again', (tester) async {
      await save(tester);
      await goTo(tester, Section.settings);
      expect(banner, findsOneWidget);
      await tester.element(find.byType(AppShell)).read<SettingsController>().restartDaemon();
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });
  });
}
