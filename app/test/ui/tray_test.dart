import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/desktop/tray.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';

import '../support/app_driver.dart';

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

  testWidgets('says what the fleet does, what runs and what the tasks do', (tester) async {
    await open(tester);
    expect((tray.menu.title, tray.menu.label), ('4', 'kinhin, 4 runners'));
    expect(tray.texts, [
      'kinhin',
      'Running — Queue 4 · Desired 4 · Cap 6 · 8 job slots',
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
      'Open kinhin',
      'Settings…',
      'Stop Fleet',
      'Pause Fleet',
      'Open Logs',
      'Support kinhin…',
      'Quit',
    ]);
    expect([isGrey('kinhin'), isGrey('VMs'), isGrey('Stop Fleet'), isGrey('Quit')], [true, true, false, false]);
  });

  testWidgets('follows the fleet while the window is hidden, and only then gives a new menu', (tester) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final before = tray.menus.length;
    await tester.pump(const Duration(seconds: 40));
    expect(tray.menus, hasLength(before));
    tray.choose('Pause Fleet');
    await tester.pump(const Duration(seconds: 1));
    expect((tray.menu.title, tray.menu.label), ('⏸', 'kinhin, 4 runners, paused'));
    expect(tray.texts, contains('Resume Fleet'));
    expect(window.opened, 0);
    tray.choose('Resume Fleet');
    await tester.pump(const Duration(seconds: 1));
    expect(tray.texts, contains('Pause Fleet'));
  });

  testWidgets('stops and starts the fleet', (tester) async {
    await open(tester);
    tray.choose('Stop Fleet');
    expect((tray.menu.title, tray.menu.label, isGrey('Stop Fleet')), ('⟳', 'kinhin, stopping', true));
    await tester.pumpAndSettle();
    expect((tray.menu.title, tray.menu.label), ('', 'kinhin, not running'));
    expect(tray.texts, containsAll(['Stopped', 'Start Fleet']));
    expect(tray.texts, isNot(contains('VMs')));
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
    expect(window.opened, 1);
    expect(
      find.descendant(of: find.byType(AppDialog), matching: find.text("Couldn't pause the fleet")),
      findsOneWidget,
    );
    await tester.tap(_button('OK'));
    await tester.pumpAndSettle();
    expect(tray.menu.label, 'kinhin, not running');
    expect(tray.texts, containsAll(['Not responding', "  Not scheduled — the daemon isn't running"]));
    expect(tray.texts, isNot(contains('Run Task')));
    expect(isGrey('Pause Fleet'), isTrue);
  });

  testWidgets('opens the window at what was chosen', (tester) async {
    await open(tester);
    await choose(tester, 'Settings…');
    expect(shellOf(tester).section, Section.settings);
    await choose(tester, 'Open Tasks…');
    expect(shellOf(tester).section, Section.tasks);
    await choose(tester, 'Open Logs');
    expect((shellOf(tester).section, shellOf(tester).diagnosticsPane), (Section.diagnostics, DiagnosticsPane.logs));
    await choose(tester, 'Open kinhin');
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
    expect(tray.texts, contains('Needs setup'));
    for (final text in ['Settings…', 'Start Fleet', 'Stop Fleet', 'Open Logs']) {
      expect(tray.texts, isNot(contains(text)));
    }
    await choose(tester, 'Setup…');
    expect(window.opened, 1);
  });

  testWidgets('speaks the language of the app', (tester) async {
    await open(tester);
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.de));
    await tester.pumpAndSettle();
    expect(tray.texts, contains('Flotte pausieren'));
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
