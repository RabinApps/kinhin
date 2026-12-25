import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/login_item.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/runtimes/strict_sharing.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/words/runtimes_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

/// What only a Mac has. That a sandbox is "not a VM boundary" is said on every machine: it warns, and names no VM.
final _macWords = RegExp(
  r'(?<!not a )\bVMs?\b|kinhin\.app|\bTerminal\b|[Mm]enu bar|\bMacs?\b|Keychain|LaunchAgent|Finder|Applications folder|Homebrew',
);

/// Every text in [value], at any depth.
Iterable<String> _strings(Object? value) => switch (value) {
  final String text => [text],
  final List<Object?> list => list.expand(_strings),
  final Map<Object?, Object?> map => map.values.expand(_strings),
  _ => const [],
};

/// On Linux and Windows the fleet runs in containers, so the app speaks of instances there, and names nothing of a Mac.
void main() {
  /// The Mac words on the screen that are not from [daemon] itself.
  void expectNoMacWords(RecordedDaemon daemon, String where, {Iterable<String> more = const []}) {
    final said = _strings(daemon.answers).where(_macWords.hasMatch).toSet();
    final shown = [
      for (final text in find.byType(Text).evaluate().map((it) => it.widget as Text)) ?text.data,
      for (final tip in find.byType(Tooltip).evaluate().map((it) => it.widget as Tooltip)) ?tip.message,
      ...more,
    ];
    final wrong = [
      for (final text in shown)
        if (said.fold(text, (left, own) => left.replaceAll(own, '')) case final own when _macWords.hasMatch(own)) text,
    ];
    expect(wrong, isEmpty, reason: where);
  }

  for (final (name, daemon) in [
    for (final name in const ['live', 'strict', 'strict_accounts', 'host_route', 'sandbox_ready'])
      (name, () => RecordedDaemon(name)),
    ('tasks', RecordedDaemon.withTasks),
  ]) {
    testWidgets('$name: no page names what only a Mac has', (tester) async {
      final it = daemon();
      final tray = FakeTray();
      await openApp(
        tester,
        RpcKinhinClient(it),
        size: const Size(1200, 3000),
        services: SystemServices(window: FakeAppWindow(), tray: tray),
      );
      await tester.pumpAndSettle();
      for (final section in Section.values) {
        await goTo(tester, section);
        expectNoMacWords(it, section.name);
      }
      await goTo(tester, Section.diagnostics);
      for (final pane in DiagnosticsPane.values) {
        shellOf(tester).showDiagnostics(pane);
        await tester.pumpAndSettle();
        expectNoMacWords(it, pane.name);
      }
      expectNoMacWords(it, 'tray', more: tray.texts);
      expect(tray.texts, contains('Instances'));
    });
  }

  testWidgets('nor does the wizard', (tester) async {
    final daemon = RecordedDaemon('no_config');
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1200, 3000));
    await tester.pumpAndSettle();
    expect(find.byType(SetupWizard), findsOneWidget);
    for (var step = 1; step <= 3; step++) {
      expectNoMacWords(daemon, 'step $step');
      if (step < 3) await press(tester, buttonNamed('Skip for now'));
    }
  });

  testWidgets('nor do the questions, the capacity and the tasks', (tester) async {
    final daemon = RecordedDaemon.withTasks();
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1200, 3000));
    await goTo(tester, Section.settings);
    for (final button in tester.widgetList<AppButton>(find.byType(AppButton)).toList()) {
      if (button.onPressed == null || !const {'Uninstall…', 'Reset…'}.contains(button.label)) continue;
      button.onPressed!();
      await tester.pumpAndSettle();
      expectNoMacWords(daemon, button.label);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }
    await goTo(tester, Section.tasks);
    await press(tester, find.widgetWithText(AppButton, 'New Task…').first);
    for (final mode in tester.widgetList<ChoiceBox>(find.byType(ChoiceBox)).toList()) {
      mode.onTap?.call();
      await tester.pumpAndSettle();
      expectNoMacWords(daemon, 'new task');
    }
  });

  group('the words for', () {
    final atLogin = find.descendant(
      of: find.widgetWithText(AppRow, 'Launch kinhin at login'),
      matching: find.byType(Switch),
    );
    late FakeKinhinClient client;
    setUp(() => client = FakeKinhinClient(DemoFleet.running)..host.system = HostSystem.linux);

    Future<void> open(WidgetTester tester, Section section, {SystemServices? services}) async {
      await openApp(
        tester,
        client,
        size: const Size(1200, 3000),
        desktop: FakeDesktop(),
        services: services ?? const SystemServices(),
      );
      await goTo(tester, section);
    }

    testWidgets('an instance: deleting it, its jobs and the pinned ones', (tester) async {
      await open(tester, Section.fleet);
      await press(tester, buttonNamed('Delete').first);
      expect(find.text('This stops the instance and removes it. Any job running on it is cancelled.'), findsOneWidget);
      await press(tester, buttonNamed('Cancel'));
      expect(find.textContaining('Pinned jobs get priority for the next free instance slot'), findsOneWidget);
      await press(tester, buttonNamed('Run next').first);
      expect(find.textContaining('gets priority for the next free instance.'), findsOneWidget);
      await press(tester, find.text('vm-a1'));
      expect(find.textContaining('this instance'), findsOneWidget);
      client.pipelines.ended.add('ctr-a1');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await press(tester, find.text('ctr-a1'));
      expect(find.text('No job is running on this instance.'), findsOneWidget);
    });

    testWidgets('the capacity, and what is wrong with it', (tester) async {
      await open(tester, Section.runtimes);
      for (final label in const ['Most instances at once', 'Jobs per instance', 'Each instance']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Fresh instance for every job (recommended)'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await press(tester, find.byTooltip('Most instances at once: less'));
      }
      expect(find.textContaining('Exceeds most instances at once (1)'), findsWidgets);
      expect(find.textContaining('more than most instances at once (1)'), findsWidgets);
    });

    testWidgets('what helps by hand', (tester) async {
      client.runtimes.installed.remove(RuntimeId.docker);
      client.jobs.errors[JobKind.installTool] = 'brew exited with code 1';
      await open(tester, Section.runtimes);
      await press(tester, buttonNamed('Install…').last);
      await press(tester, buttonNamed('Install').last);
      for (var second = 0; second < 4; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('You can also run this in a terminal: '), findsOneWidget);
    });

    testWidgets('a benchmark, which asks', (tester) async {
      await open(tester, Section.diagnostics);
      shellOf(tester).showDiagnostics(DiagnosticsPane.benchmarks);
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Run…'));
      expect(find.textContaining('live instances. It is paused while the benchmark runs'), findsOneWidget);
    });

    testWidgets('a benchmark of an idle fleet', (tester) async {
      client = FakeKinhinClient(DemoFleet.stopped)..host.system = HostSystem.linux;
      await open(tester, Section.diagnostics);
      shellOf(tester).showDiagnostics(DiagnosticsPane.benchmarks);
      await tester.pumpAndSettle();
      await press(tester, buttonNamed('Run…'));
      expect(find.textContaining('The benchmark creates temporary containers and removes them'), findsOneWidget);
    });

    testWidgets('Settings: the daemon and the command', (tester) async {
      client.settings
        ..daemonBinaryMissing = true
        ..mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2')
        ..commandLine = const CommandLineTool(CommandLineState.installed, path: '~/.local/bin/kinhin', needsPath: true);
      await open(tester, Section.settings);
      expect(find.textContaining('the background daemon is installed but its binary is missing'), findsOneWidget);
      expect(find.textContaining('Run kinhin daemon install in a terminal'), findsOneWidget);
      expect(find.text('Use kinhin in a terminal.'), findsOneWidget);
      expect(find.textContaining("if your terminal can't find kinhin"), findsOneWidget);
      await press(tester, buttonNamed('Uninstall daemon…'));
      expect(find.textContaining('its instances are deleted'), findsOneWidget);
      await press(tester, buttonNamed('Cancel').last);
      for (final (state, text) in const [
        (CommandLineState.noWritableFolder, 'No writable folder: /usr/local/bin or ~/.local/bin.'),
        (CommandLineState.notBundled, 'Available in the installed app.'),
      ]) {
        client.settings.commandLine = CommandLineTool(state);
        await tester.pump(const Duration(seconds: 16));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
      }
    });

    testWidgets('the launch: a system tray, or a desktop without one', (tester) async {
      final tray = FakeTray();
      final login = FakeLoginItem()..failure = const LoginItemRefused('read-only file system');
      final services = SystemServices(window: FakeAppWindow(), tray: tray, loginItem: login);
      await open(tester, Section.settings, services: services);
      expect(find.text('Window + system tray'), findsOneWidget);
      expect(find.text('Opens a fleet window and keeps the ○ in the system tray.'), findsOneWidget);
      await press(tester, find.text('Window only'));
      expect(find.textContaining('no system tray icon'), findsOneWidget);
      await press(tester, atLogin);
      expect(find.text('kinhin could not be set to open at login: read-only file system'), findsOneWidget);
    });

    testWidgets('the launch where kinhin cannot be opened at login, nor shown in a tray', (tester) async {
      final services = SystemServices(window: FakeAppWindow(), loginItem: FakeLoginItem(isSupported: false));
      await open(tester, Section.settings, services: services);
      expect(find.text('Applies to the installed app.'), findsOneWidget);
      expect(find.textContaining('This desktop shows no system tray icons.'), findsOneWidget);
    });

    testWidgets('an app that still opens at login', (tester) async {
      final login = FakeLoginItem(on: true)..failure = const LoginItemRefused('read-only file system');
      await open(
        tester,
        Section.settings,
        services: SystemServices(window: FakeAppWindow(), loginItem: login),
      );
      await press(tester, atLogin);
      expect(find.text('kinhin still opens at login: read-only file system'), findsOneWidget);
    });

    testWidgets('no instances in the tray', (tester) async {
      client = FakeKinhinClient(DemoFleet.stopped)..host.system = HostSystem.linux;
      final tray = FakeTray();
      await open(
        tester,
        Section.fleet,
        services: SystemServices(window: FakeAppWindow(), tray: tray),
      );
      expect(tray.texts, contains('  (no instances)'));
    });
  });

  test('several jobs on an instance under strict', () {
    final t = AppLocale.en.buildSync();
    expect(
      t.strictSharingText(const NoMacOsVm(), onMac: false),
      'Held at 1: under strict, every container takes one job.',
    );
    expect(
      t.strictSharingText(const HeldByAccounts([('acct', 'gitlab')]), onMac: false),
      "Held at 1: acct (gitlab) can't share a strict instance, so every container takes one job.",
    );
  });

  for (final section in const [Section.fleet, Section.settings, Section.tasks]) {
    testLayout(
      '${section.name} on Linux, with a system tray',
      () => FakeKinhinClient(DemoFleet.running)..host.system = HostSystem.linux,
      services: () => SystemServices(window: FakeAppWindow(), tray: FakeTray(), loginItem: FakeLoginItem()),
      open: (tester) => goTo(tester, section),
    );
  }
}
