import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/desktop/tray.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';
import '../support/recorded_daemon.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  late FakeTray tray;
  late FakeAppWindow window;
  setUp(() {
    tray = FakeTray();
    window = FakeAppWindow();
  });

  Future<FakeKinhinClient> open(WidgetTester tester, [DemoFleet demo = DemoFleet.running]) async {
    final client = FakeKinhinClient(demo);
    await openApp(
      tester,
      client,
      services: SystemServices(window: window, tray: tray),
    );
    await tester.pumpAndSettle();
    return client;
  }

  /// Chooses the row that says [text] and lets the app follow.
  Future<void> choose(WidgetTester tester, String text) async {
    tray.choose(text);
    await tester.pumpAndSettle();
  }

  bool isGrey(String text) => tray.rows.whereType<TrayAction>().firstWhere((row) => row.text == text).onChosen == null;

  testWidgets('a config that does not load leaves the fleet on the one before', (tester) async {
    final client = await open(tester);
    client.config.problem = 'line 3';
    tray.turnMenu(isOpen: true);
    await tester.pumpAndSettle();
    expect(tray.texts, contains(allOf(contains("couldn't be applied: line 3"), contains('previous config'))));
    tray.turnMenu(isOpen: false);
    await tester.pumpAndSettle();
  });

  testWidgets('a saved config that the fleet does not take leaves it on the one before', (tester) async {
    final client = await open(tester);
    client.config.reloadProblem = 'no token';
    await tester.element(find.byType(AppShell)).read<ConfigController>().edit(const [
      SetValues({'max_runners': 5}),
    ]);
    tray.turnMenu(isOpen: true);
    await tester.pumpAndSettle();
    expect(tray.texts, contains(allOf(contains("couldn't be applied: no token"), contains('previous config'))));
    tray.turnMenu(isOpen: false);
    await tester.pumpAndSettle();
  });

  testWidgets('a daemon without a fleet says once why, and does not speak of an earlier config', (tester) async {
    await openApp(
      tester,
      RpcKinhinClient(RecordedDaemon('broken_config')),
      services: SystemServices(window: window, tray: tray),
    );
    tray.turnMenu(isOpen: true);
    await tester.pumpAndSettle();
    expect(tray.texts, contains(contains('docker.max_slots must be Int')));
    expect(tray.texts, isNot(contains(contains('previous config'))));
    tray.turnMenu(isOpen: false);
    await tester.pumpAndSettle();
  });

  testWidgets('says what the fleet does, what runs and what the tasks do', (tester) async {
    await open(tester);
    expect((tray.menu.title, tray.menu.label), ('4', 'kinhin, 4 runners'));
    expect(tray.texts, [
      'Kinhin',
      'Running — queue 4 · desired 4 · cap 6 · 8 job slots',
      allOf(startsWith('⏱ queue age: 4'), endsWith('s old (stale — a forge poll failed or the engine is stopped)')),
      '↳ acme/web ×2, acme/api ×1',
      '▶ acme/api ×1, acme/web ×1',
      'background daemon',
      'VMs',
      '  vm-a1 — busy — acme/web · build · CPU 120% · RAM 3.2/8 GB',
      '  vm-a2 — warm',
      '  vm-b2 — booting',
      '  ctr-a1 — busy — pool big · acme/api · 2 jobs: test, lint · CPU 90% · RAM 1.4/4 GB',
      '  ctr-b2 — failed ⚠︎ image not found: kinhin-linux',
      '(click a VM to delete it — confirms first)',
      'Tasks',
      '  Next: nightly-backup · in 12 min',
      startsWith('  Last failed: sync-assets · '),
      'Run Task',
      'nightly-backup',
      'weekly-release-notes',
      'sync-assets',
      'db-vacuum',
      'legacy-script',
      'Open Tasks…',
      'Open Kinhin',
      'Settings…',
      'Stop Fleet',
      'Pause Fleet',
      'Open Logs',
      'Support kinhin…',
      'Quit',
    ]);
    expect([isGrey('Kinhin'), isGrey('VMs'), isGrey('Stop Fleet'), isGrey('Quit')], [true, true, false, false]);
  });

  testWidgets('follows the fleet while the window is hidden, and only then gives a new menu', (tester) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final before = tray.menus.length;
    await tester.pump(const Duration(seconds: 40));
    expect(tray.menus, hasLength(before));
    unawaited(tester.element(find.byType(AppShell)).read<FleetController>().pause());
    await tester.pump(const Duration(seconds: 1));
    expect((tray.menu.title, tray.menu.label), ('⏸', 'kinhin, 4 runners, paused'));
    expect(tray.texts, contains('Resume Fleet'));
    tray.choose('Resume Fleet');
    await tester.pump(const Duration(seconds: 1));
    expect(tray.texts, contains('Pause Fleet'));
    expect(window.opened, 0);
  });

  testWidgets('asks in the window before it stops or pauses the fleet', (tester) async {
    await open(tester);
    for (final (index, (row, question)) in [
      ('Stop Fleet', 'Stop the fleet?'),
      ('Pause Fleet', 'Pause the fleet?'),
    ].indexed) {
      await choose(tester, row);
      expect(window.opened, index + 1);
      expect(find.text(question), findsOneWidget);
      await tester.tap(_button('Cancel'));
      await tester.pumpAndSettle();
      expect(tray.menu.label, 'kinhin, 4 runners');
    }
    await choose(tester, 'Pause Fleet');
    await tester.tap(_button('Pause Fleet'));
    await tester.pumpAndSettle();
    expect(tray.menu.label, 'kinhin, 4 runners, paused');
    await choose(tester, 'Resume Fleet');
    expect(find.byType(AppDialog), findsNothing);
    expect(tray.menu.label, 'kinhin, 4 runners');
  });

  testWidgets('never asks a second question about the fleet on top of the first', (tester) async {
    await open(tester);
    await choose(tester, 'Stop Fleet');
    for (final row in ['Stop Fleet', 'Pause Fleet', '  vm-a2 — warm']) {
      await choose(tester, row);
      expect(find.byType(AppDialog), findsOneWidget, reason: row);
      expect(find.text('Stop the fleet?'), findsOneWidget, reason: row);
    }
    // After the answer it asks again.
    await tester.tap(_button('Cancel'));
    await tester.pumpAndSettle();
    await choose(tester, '  vm-a2 — warm');
    expect(find.text('Delete vm-a2?'), findsOneWidget);
    await choose(tester, 'Stop Fleet');
    expect(find.text('Stop the fleet?'), findsNothing);
  });

  testWidgets('stops and starts the fleet', (tester) async {
    await open(tester);
    await choose(tester, 'Stop Fleet');
    await tester.tap(_button('Stop Fleet'));
    await tester.pumpAndSettle();
    final stopping = tray.menus.firstWhere((menu) => menu.label == 'kinhin, stopping');
    final rows = [...stopping.rows.whereType<TrayAction>()];
    expect(stopping.title, '⟳');
    expect(rows.take(3).map((row) => row.text), ['Kinhin', 'Stopping…', 'VMs']);
    expect(rows.firstWhere((row) => row.text == 'Stop Fleet').onChosen, isNull);
    expect((tray.menu.title, tray.menu.label), ('', 'kinhin, not running'));
    expect(tray.texts, containsAll([startsWith('Stopped — queue '), 'Start Fleet', 'VMs', '  (no VMs)']));
    tray.choose('Start Fleet');
    expect(tray.menu.label, 'kinhin, starting');
    await tester.pumpAndSettle();
    expect(tray.texts, contains('Stop Fleet'));
  });

  testWidgets('a fleet with nothing to do has no VMs', (tester) async {
    await open(tester, DemoFleet.idle);
    expect((tray.menu.title, tray.menu.label), ('', 'kinhin, 0 runners'));
    expect(tray.texts, contains('  (no VMs)'));
    expect(tray.texts, isNot(contains('(click a VM to delete it — confirms first)')));
  });

  testWidgets('a failure opens the window to be read', (tester) async {
    final client = await open(tester);
    client.failure = const DaemonNotRunning();
    await choose(tester, 'Pause Fleet');
    await tester.tap(_button('Pause Fleet'));
    await tester.pumpAndSettle();
    expect(window.opened, 1);
    expect(
      find.descendant(of: find.byType(AppDialog), matching: find.text("Couldn't pause the fleet")),
      findsOneWidget,
    );
    await tester.tap(_button('OK'));
    await tester.pumpAndSettle();
    expect(tray.menu.label, 'kinhin, not running');
    expect(
      tray.texts,
      containsAll([
        "Fleet not responding — the daemon isn't running",
        'background daemon',
        '  (no VMs)',
        "  Not scheduled — the daemon isn't running",
      ]),
    );
    expect(tray.texts, isNot(contains('Run Task')));
    expect(tray.texts, isNot(contains('Pause Fleet')));
    // Without the CLI in the app, to start then leads to the page that says how, and tells why it did not work.
    client.settings.cli = AppCli.missing;
    await tester.pump(const Duration(seconds: 16));
    shellOf(tester).select(Section.tasks);
    await choose(tester, 'Start Fleet');
    expect((shellOf(tester).section, window.opened), (Section.fleet, 3));
    expect(
      find.descendant(of: find.byType(AppDialog), matching: find.text("Couldn't start the fleet")),
      findsOneWidget,
    );
  });

  testWidgets('Start opens the page that says why there is no fleet', (tester) async {
    final daemon = RecordedDaemon('no_token');
    daemon.answers['start'] = {'error': 'no account has a token'};
    await openApp(
      tester,
      RpcKinhinClient(daemon),
      services: SystemServices(window: window, tray: tray),
    );
    shellOf(tester).select(Section.settings);
    await choose(tester, 'Start Fleet');
    // Once for the page, and once for the dialog with the failure.
    expect((shellOf(tester).section, window.opened), (Section.fleet, 2));
  });

  testWidgets('starts the daemon and then the fleet, and says why there is none', (tester) async {
    final client = await open(tester, DemoFleet.idle);
    client
      ..failure = const DaemonNotRunning()
      ..settings.cliProblem = 'launchctl failed';
    await tester.pump(const Duration(seconds: 5));
    shellOf(tester).select(Section.tasks);
    await choose(tester, 'Start Fleet');
    expect((shellOf(tester).section, window.opened), (Section.fleet, 1));
    expect(tray.texts, contains("⚠ kinhin couldn't start its background daemon: launchctl failed"));
    expect(find.byType(AppDialog), findsNothing, reason: 'the page says it');
    client.settings
      ..cliProblem = null
      ..cliTime = const Duration(seconds: 2);
    tray.choose('Start Fleet');
    await tester.pump(const Duration(seconds: 1));
    expect(isGrey('Start Fleet'), isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(tray.texts, contains('Stop Fleet'));
    expect(tray.texts, isNot(contains(startsWith('⚠ '))));
  });

  testWidgets('says that the daemon is another version', (tester) async {
    final client = await open(tester);
    client.settings.mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2');
    await tester.pump(const Duration(seconds: 16));
    expect(tray.texts, contains('⚠ The background daemon runs 1, this app is 2.'));
  });

  testWidgets('shows that the app works on the queue, and on anything else', (tester) async {
    await open(tester);
    final fleet = tester.element(find.byType(AppShell)).read<FleetController>();
    final account = fleet.value!.forges!.first;
    for (final (action, label) in [
      (() => fleet.requeue(account), 'kinhin, updating the queue'),
      (() => fleet.skip(account), 'kinhin, updating the queue'),
      (fleet.pause, 'kinhin, 4 runners'),
    ]) {
      unawaited(action());
      expect((tray.menu.title, tray.menu.label), ('⟳', label));
      await tester.pumpAndSettle();
      expect(tray.menu.title, isNot('⟳'));
    }
  });

  testWidgets('looks at once when the menu opens, and quickly until it closes', (tester) async {
    await open(tester);
    final fleet = tester.element(find.byType(AppShell)).read<FleetController>()..windowShown = false;
    var looks = 0;
    fleet.addListener(() => looks++);
    await tester.pump(const Duration(seconds: 11));
    expect(looks, 0);
    tray.turnMenu(isOpen: true);
    expect((fleet.menuOpen, fleet.windowShown), (true, false));
    await tester.pump(const Duration(milliseconds: 500));
    expect(looks, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(looks, 2);
    tray.turnMenu(isOpen: false);
    await tester.pump(const Duration(seconds: 11));
    expect(looks, 2);
  });

  testWidgets('opens the window at what was chosen', (tester) async {
    await open(tester);
    await choose(tester, 'Settings…');
    expect(shellOf(tester).section, Section.settings);
    await choose(tester, 'Open Tasks…');
    expect(shellOf(tester).section, Section.tasks);
    await choose(tester, 'Open Logs');
    expect((shellOf(tester).section, shellOf(tester).diagnosticsPane), (Section.diagnostics, DiagnosticsPane.logs));
    await choose(tester, 'Open Kinhin');
    expect(window.opened, 4);
    await choose(tester, 'Support kinhin…');
    expect(window.opened, 5);
    expect(find.byType(AppSheet), findsOneWidget);
    tray.choose('Quit');
    expect(window.hasQuit, isTrue);
  });

  testWidgets('asks in the window before it deletes a VM', (tester) async {
    await open(tester);
    await choose(tester, '  vm-a2 — warm');
    expect(window.opened, 1);
    expect(find.text('Delete vm-a2?'), findsOneWidget);
    expect(tray.texts, contains('  vm-a2 — warm'));
    await tester.tap(find.descendant(of: find.byType(AppDialog), matching: _button('Delete')));
    await tester.pumpAndSettle();
    expect(tray.texts, isNot(contains('  vm-a2 — warm')));
  });

  testWidgets('runs a task', (tester) async {
    await open(tester);
    await choose(tester, 'nightly-backup');
    expect(tray.texts, contains('  Running: nightly-backup · Sandbox user'));
    expect(window.opened, 0);
    // The task's run ends by itself.
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('an app that is not set up leads to the wizard', (tester) async {
    await open(tester, DemoFleet.setup);
    expect(find.byType(SetupWizard), findsOneWidget);
    expect(tray.texts.take(4), ['Kinhin', 'Needs setup — open the Setup tab', 'VMs', '  (no VMs)']);
    expect(tray.texts, isNot(contains('Stop Fleet')));
    tray.turnMenu(isOpen: true);
    final section = shellOf(tester).section;
    for (final (index, text) in ['Setup…', 'Settings…', 'Start Fleet'].indexed) {
      await choose(tester, text);
      expect((window.opened, shellOf(tester).section), (index + 1, section), reason: text);
      expect(find.byType(SetupWizard), findsOneWidget);
    }
  });

  testWidgets('opens the folder of the logs while the wizard is in the way', (tester) async {
    final desktop = FakeDesktop();
    final client = FakeKinhinClient(DemoFleet.setup);
    await openApp(
      tester,
      client,
      desktop: desktop,
      services: SystemServices(window: window, tray: tray),
    );
    await tester.pumpAndSettle();
    await choose(tester, 'Open Logs');
    expect(desktop.opened, ['/Users/me/Library/Application Support/Kinhin/logs']);
    expect(window.opened, 0);
    desktop.canOpen = false;
    await choose(tester, 'Open Logs');
    expect(window.opened, 1);
    expect(find.text('No app opened /Users/me/Library/Application Support/Kinhin/logs'), findsOneWidget);
    await tester.tap(_button('OK'));
    await tester.pumpAndSettle();
    client.failure = const DaemonTooOld();
    await choose(tester, 'Open Logs');
    expect(
      find.descendant(of: find.byType(AppDialog), matching: find.text("Couldn't open the logs folder")),
      findsOneWidget,
    );
  });

  testWidgets('speaks the language of the app', (tester) async {
    await open(tester);
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.de));
    await tester.pumpAndSettle();
    expect(tray.texts, contains('Flotte pausieren'));
  });

  test('a menu can become another one in place when only what its rows say differs', () {
    TrayMenu menu(List<TrayEntry> entries) => TrayMenu(label: '', entries: entries, onOpen: () {});
    final rows = [
      const TraySeparator(),
      const TrayAction('a', shortcut: 'q'),
      const TraySubmenu('b', [TrayAction('c')]),
    ];
    expect([for (final row in menu(rows).rows) row is TraySeparator], [true, false, false, false]);
    expect(
      menu(rows).hasShapeOf(
        menu([
          rows[0],
          TrayAction('x', onChosen: () {}, shortcut: 'q'),
          const TraySubmenu('y', [TrayAction('z')]),
        ]),
      ),
      isTrue,
    );
    for (final other in [
      menu([...rows, const TraySeparator()]),
      menu([rows[1], rows[0], rows[2]]),
      menu([rows[0], const TrayAction('a'), rows[2]]),
      menu([rows[0], rows[1], const TraySubmenu('b', [])]),
    ]) {
      expect(menu(rows).hasShapeOf(other), isFalse);
    }
  });

  test('two menus look the same when a user cannot tell them apart', () {
    TrayMenu menu(List<TrayEntry> entries, {String title = '', String label = ''}) =>
        TrayMenu(title: title, label: label, entries: entries, onOpen: () {});
    void act() {}
    final rows = [
      const TraySeparator(),
      TrayAction('a', onChosen: act, shortcut: 'q'),
      const TraySubmenu('b', [TrayAction('c')]),
    ];
    expect(menu(rows).looksLike(menu([rows[0], TrayAction('a', onChosen: () {}, shortcut: 'q'), rows[2]])), isTrue);
    for (final other in [
      menu(rows, title: '1'),
      menu(rows, label: 'x'),
      menu([...rows, const TraySeparator()]),
      menu([rows[1], rows[0], rows[2]]),
      menu([rows[0], const TrayAction('a', shortcut: 'q'), rows[2]]),
      menu([rows[0], TrayAction('a', onChosen: act), rows[2]]),
      menu([
        rows[0],
        rows[1],
        const TraySubmenu('b', [TrayAction('d')]),
      ]),
    ]) {
      expect(menu(rows).looksLike(other), isFalse);
    }
  });
}
