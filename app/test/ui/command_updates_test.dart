import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_update_client.dart';
import 'package:kinhin_app/client/local_daemon.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/app_version.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/app_update.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/pages/settings/updates_card.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';

// The updates on Linux and Windows, where the card itself installs them with the CLI beside the app.

const _found = UpdateCheck(current: '0.9.2', newer: '0.9.3', canInstall: true);
const _package = UpdateCheck(
  current: '0.9.2',
  newer: '0.9.3',
  command: 'sudo apt install ./kinhin_0.9.3_amd64.deb',
  needsDownload: true,
);

void main() {
  late FakeKinhinClient client;
  late FakeUpdateClient updates;
  late FakeTray tray;
  late FakeAppWindow window;
  late FakeNotifier notifier;
  late FakeAppRestart restart;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    updates = FakeUpdateClient(found: _found);
    tray = FakeTray();
    window = FakeAppWindow();
    notifier = FakeNotifier();
    restart = FakeAppRestart();
    desktop = FakeDesktop();
  });

  LocalDaemon local() => LocalDaemon(
    settings: client.settings,
    jobs: client.jobs,
    doctor: () async => client.diagnostics.report,
    installs: false,
    config: File('none'),
    updates: updates,
  );

  Future<void> open(
    WidgetTester tester, {
    Section section = Section.settings,
    String version = '0.9.2',
    PreferencesStore? preferences,
    bool hasRestart = true,
  }) async {
    await openApp(
      tester,
      client,
      size: const Size(1000, 1200),
      version: AppVersion(version),
      desktop: desktop,
      preferences: preferences,
      local: local(),
      services: SystemServices(window: window, tray: tray, notifier: notifier, restart: hasRestart ? restart : null),
    );
    await tester.pumpAndSettle();
    await goTo(tester, section);
  }

  Finder inCard(Finder finder) => find.descendant(of: find.byType(UpdatesCard), matching: finder);
  Finder button(String label) => inCard(buttonNamed(label));

  Future<void> install(WidgetTester tester) async {
    await press(tester, button('Install Update…'));
    await press(tester, buttonNamed('Install'));
  }

  testWidgets('installs a release after a question, step by step, and restarts only when the user says so', (
    tester,
  ) async {
    await open(tester);
    expect(inCard(find.text('Update available — kinhin 0.9.3 (you have 0.9.2).')), findsOneWidget);
    await press(tester, button('Install Update…'));
    expect(find.text('Install kinhin 0.9.3?'), findsOneWidget);
    expect(find.text('The daemon restarts with the new version. Jobs of the fleet go on.'), findsOneWidget);
    await press(tester, buttonNamed('Cancel'));
    expect(updates.isInstalling, isFalse);
    await install(tester);
    expect(inCard(find.text('Downloading kinhin 0.9.3…')), findsOneWidget);
    updates.progress(const UpdateProgress(UpdateStep.download, 0.4));
    await tester.pump();
    expect(tester.widget<ShareBar>(inCard(find.byType(ShareBar))).share, 0.4);
    updates.progress(const UpdateProgress(UpdateStep.install));
    await tester.pump();
    expect(inCard(find.text('Installing kinhin 0.9.3…')), findsOneWidget);
    expect(inCard(find.textContaining("can't be stopped any more")), findsOneWidget);
    expect(inCard(find.byType(AppButton)), findsNothing);
    updates.progress(const UpdateProgress(UpdateStep.restart));
    await tester.pump();
    expect(inCard(find.text('Restarting the daemon…')), findsOneWidget);
    updates.finish();
    await tester.pumpAndSettle();
    expect(inCard(find.text('kinhin 0.9.3 is installed. Restart kinhin to use it.')), findsOneWidget);
    expect((restart.starts, window.hasQuit), (0, false));
    await press(tester, button('Restart kinhin'));
    expect((restart.starts, window.hasQuit), (1, true));
  });

  testWidgets('can be cancelled until it installs, and says that nothing was changed', (tester) async {
    await open(tester);
    await install(tester);
    await tester.tap(button('Cancel'));
    await tester.pump();
    expect(updates.cancels, 1);
    expect(tester.widget<AppButton>(button('Cancel')).onPressed, isNull);
    updates.fail(const CliStopped());
    await tester.pumpAndSettle();
    expect(inCard(find.text('The update was cancelled. Nothing was changed.')), findsOneWidget);
    expect(button('Install Update…'), findsOneWidget);
  });

  testWidgets('says why it was not installed, or why the daemon is still the old one', (tester) async {
    await open(tester);
    await install(tester);
    updates.fail(const DaemonRefused('the signature does not match; run `kinhin update`'));
    await tester.pumpAndSettle();
    expect(
      inCard(find.text('The update was not installed: the signature does not match; run kinhin update')),
      findsOneWidget,
    );
    await install(tester);
    updates.finish(const UpdateOutcome(installed: '0.9.3', daemonProblem: '2 task run(s) are still going'));
    await tester.pumpAndSettle();
    expect(inCard(find.textContaining('was not restarted: 2 task run(s) are still going')), findsOneWidget);
    expect(button('Restart kinhin'), findsOneWidget);
  });

  testWidgets('says which runs the daemon waits for', (tester) async {
    client.runningTasks = 2;
    await open(tester);
    await press(tester, button('Install Update…'));
    const words = '2 task runs are going. The daemon waits for them to end before it restarts.';
    expect(find.textContaining(words), findsOneWidget);
    await press(tester, buttonNamed('Install'));
    updates.progress(const UpdateProgress(UpdateStep.restart));
    await tester.pump();
    expect(inCard(find.text(words)), findsOneWidget);
  });

  testWidgets('shows the command where a package manager does it, to be copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    updates.found = _package;
    await open(tester);
    expect(button('Install Update…'), findsNothing);
    expect(inCard(find.textContaining('Download the package from the release page.')), findsOneWidget);
    await press(tester, button('Copy'));
    expect(copied, 'sudo apt install ./kinhin_0.9.3_amd64.deb');
    await press(tester, button('Release page'));
    expect(desktop.opened, ['https://github.com/RabinApps/kinhin/releases/tag/v0.9.3']);
    updates.found = const UpdateCheck(current: '0.9.2', newer: '0.9.3', command: 'brew upgrade kinhin');
    await press(tester, button('Check for Updates…'));
    expect(inCard(find.text('Run this in a terminal to install it.')), findsOneWidget);
    updates.found = const UpdateCheck(current: '0.9.2', newer: '0.9.3');
    await press(tester, button('Check for Updates…'));
    expect(inCard(find.textContaining('This copy does not update itself.')), findsOneWidget);
    expect(button('Copy'), findsNothing);
  });

  testWidgets('shows only the version of a copy that nobody knows how to update', (tester) async {
    updates.found = const UpdateCheck(current: '0.9.2', newer: '0.9.3', isKnown: false);
    await open(tester);
    expect(inCard(find.text('kinhin 0.9.2')), findsOneWidget);
    expect(inCard(find.byType(AppButton)), findsNothing);
    expect(inCard(find.byType(AppCheckbox)), findsNothing);
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('checks once a day unless the user switches that off', (tester) async {
    final preferences = MemoryPreferencesStore();
    await open(tester, preferences: preferences);
    expect(updates.checks, 1);
    await press(tester, inCard(find.text('Check for updates automatically')));
    expect(tester.widget<AppCheckbox>(inCard(find.byType(AppCheckbox))).value, isFalse);
    expect(preferences.read()['checksForUpdates'], isFalse);
  });

  group('the restart', () {
    setUp(() => updates.found = const UpdateCheck(current: '0.9.3'));

    testWidgets('asks first while the app does something itself', (tester) async {
      await open(tester);
      final jobs = tester.element(find.byType(AppShell)).read<JobsController>();
      await jobs.start(#here, const JobRequest(JobKind.buildImage));
      await tester.pump();
      await tester.ensureVisible(button('Restart kinhin'));
      await tester.tap(button('Restart kinhin'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Restart kinhin?'), findsOneWidget);
      await tester.tap(buttonNamed('Cancel').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(restart.starts, 0);
      await tester.tap(button('Restart kinhin'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(buttonNamed('Restart kinhin').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect((restart.starts, window.hasQuit), (1, true));
    });

    testWidgets('that does not work leaves the app open, and says how to do it by hand', (tester) async {
      restart.problem = 'Permission denied';
      await open(tester);
      await press(tester, button('Restart kinhin'));
      expect(find.text("Couldn't restart kinhin"), findsOneWidget);
      expect(find.text('Quit kinhin and open it again. Permission denied'), findsOneWidget);
      expect(window.hasQuit, isFalse);
    });

    testWidgets('is nothing where the system has none', (tester) async {
      await open(tester, hasRestart: false);
      await press(tester, button('Restart kinhin'));
      expect(window.hasQuit, isFalse);
    });

    testWidgets('is in the tray too, and the newer daemon is no fault until then', (tester) async {
      client.settings.mismatch = const DaemonMismatch(
        daemonVersion: '0.9.3',
        appVersion: '0.9.2',
        fix: MismatchFix.restart,
      );
      await open(tester, section: Section.fleet);
      expect(find.textContaining('The background daemon runs 0.9.3'), findsNothing);
      expect(tray.texts, isNot(contains(contains('The background daemon runs'))));
      expect(tray.texts, contains('  kinhin 0.9.2'));
      tray.choose('Restart kinhin to use 0.9.3…');
      await tester.pumpAndSettle();
      expect((restart.starts, window.opened, window.hasQuit), (1, 1, true));
    });
  });

  testWidgets('a release is told once in a notification, which leads to Settings, like the tray', (tester) async {
    await open(tester, section: Section.fleet);
    final notice = notifier.notices.singleWhere((notice) => notice.title == 'kinhin 0.9.3 is available');
    expect(notice.body, 'Open Settings to install it.');
    notice.onOpened();
    await tester.pumpAndSettle();
    expect((shellOf(tester).section, window.opened), (Section.settings, 1));
    await goTo(tester, Section.fleet);
    tray.choose('Update available — kinhin 0.9.3…');
    await tester.pumpAndSettle();
    expect((shellOf(tester).section, updates.checks), (Section.settings, 1));
    await tester.pump(const Duration(days: 2));
    expect(notifier.notices.where((notice) => notice.title.contains('0.9.3')), hasLength(1));
  });

  testWidgets('no notification that the daemon is away while an update restarts it', (tester) async {
    await open(tester);
    await install(tester);
    updates.progress(const UpdateProgress(UpdateStep.restart));
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 13));
    await tester.pump(const Duration(seconds: 13));
    expect(notifier.notices.map((notice) => notice.title), isNot(contains(t.system.notResponding)));
    client.failure = null;
    updates.finish();
    await tester.pump();
  });

  for (final (what, found, then) in <(String, UpdateCheck, Future<void> Function(WidgetTester tester)?)>[
    ('An update by command', _package, null),
    ('A kinhin that waits for its restart', const UpdateCheck(current: '0.9.3'), null),
    (
      'The question before an update',
      _found,
      (tester) async {
        final t = LocaleSettings.currentLocale.buildSync();
        await press(
          tester,
          find.descendant(of: find.byType(UpdatesCard), matching: buttonNamed(t.settings.updates.install)),
        );
      },
    ),
    (
      'An update that installs',
      _found,
      (tester) async {
        final t = LocaleSettings.currentLocale.buildSync();
        await press(
          tester,
          find.descendant(of: find.byType(UpdatesCard), matching: buttonNamed(t.settings.updates.install)),
        );
        await press(tester, buttonNamed(t.setup.install.confirm).last);
        updates.progress(const UpdateProgress(UpdateStep.install));
        await tester.pump();
      },
    ),
  ]) {
    testLayout(
      what,
      () {
        client.runningTasks = 2;
        updates.found = found;
        return client;
      },
      version: const AppVersion('0.9.2'),
      local: local,
      services: () => SystemServices(window: window, tray: tray, restart: restart),
      open: (tester) async {
        await tester.pumpAndSettle();
        await goTo(tester, Section.settings);
        await then?.call(tester);
      },
    );
  }
}
