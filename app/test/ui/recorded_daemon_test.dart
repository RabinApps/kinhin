import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/pages/accounts/forge_picker.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/shell/navigation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

const _tooOld = 'This page needs a newer daemon. Update the daemon to use it.';

Finder _banner(String text) => find.descendant(of: find.byType(AppBanner), matching: find.textContaining(text));

Finder save() => find.widgetWithText(AppButton, 'Save');

/// A daemon from before the setup wizard.
RecordedDaemon _withoutSetup(String name) {
  final daemon = RecordedDaemon(name);
  const ['setup_status', 'runtimes_status', 'credential_status'].forEach(daemon.answers.remove);
  return daemon;
}

/// The whole app on the daemons that there are, which have some methods and not others.
void main() {
  /// Visits every page and pane.
  Future<void> visitAll(WidgetTester tester) async {
    for (final section in Section.values) {
      await goTo(tester, section);
      expect(tester.takeException(), isNull, reason: section.name);
    }
    await goTo(tester, Section.diagnostics);
    for (final pane in DiagnosticsPane.values) {
      shellOf(tester).showDiagnostics(pane);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: pane.name);
    }
  }

  const setups = ['no_config', 'no_accounts'];
  for (final (name, daemon) in [
    for (final name in recordings)
      if (!setups.contains(name)) (name, RecordedDaemon.new),
    for (final name in setups) (name, _withoutSetup),
    ('tasks', (_) => RecordedDaemon.withTasks()),
  ]) {
    testWidgets('$name: every page opens, at the smallest size too', (tester) async {
      await openApp(tester, RpcKinhinClient(daemon(name)), size: const Size(1000, 1200));
      await tester.pumpAndSettle();
      expect(find.byType(SetupWizard), findsNothing);
      await visitAll(tester);
      await resize(tester, const Size(350, 500));
      await visitAll(tester);
    });
  }

  for (final name in setups) {
    testWidgets('$name: the wizard opens, and each step of it, at the smallest size too', (tester) async {
      final daemon = RecordedDaemon(name);
      daemon.answers['config_edit'] = RecordedDaemon('edits').answers['saved'];
      await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 1200));
      await tester.pumpAndSettle();
      for (final size in const [Size(1000, 1200), Size(350, 500)]) {
        await resize(tester, size);
        expect(find.textContaining('Step 1 of 3'), findsOneWidget);
        await press(tester, buttonNamed('Skip for now'));
        expect(find.textContaining('the Docker daemon is not reachable'), findsOneWidget);
        await press(tester, buttonNamed('Skip for now'));
        expect(find.textContaining('Step 3 of 3'), findsOneWidget);
        expect(canPress(tester, 'Start fleet'), isFalse);
        await press(tester, buttonNamed('Back'));
        await press(tester, buttonNamed('Back'));
        expect(tester.takeException(), isNull);
      }
      expect(find.byType(AppBanner), findsNothing);
    });
  }

  testWidgets('the wizard says what the forge said, and that a token is there', (tester) async {
    final daemon = RecordedDaemon('no_config');
    final tokens = RecordedDaemon('tokens').answers;
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 1600));
    await tester.pumpAndSettle();
    await press(tester, find.widgetWithText(ForgeChip, 'Gitea'));
    await typeInto(tester, 'Gitea server address', 'http://127.0.0.1:9');
    await typeInto(tester, 'Gitea access token', 'invented');
    final connect = find.byWidgetPredicate((it) => it is AppButton && it.label == 'Connect');
    daemon.answers['forge_probe'] = tokens['not_answering'];
    await press(tester, connect);
    expect(
      find.textContaining(RegExp("^Gitea can't be reached at this address, .*\nGitea did not answer: ", dotAll: true)),
      findsOneWidget,
    );
    daemon.answers['forge_probe'] = RecordedDaemon('signals').answers['token_refused'];
    await press(tester, connect);
    expect(find.textContaining('Gitea answers, but refuses this token.'), findsOneWidget);
    expect(daemon.calls.map((call) => call.$1), isNot(contains('credential_set')));

    daemon.answers['forge_probe'] = {
      'payload': {
        'repositories': ['acme/api'],
      },
    };
    daemon.answers['credential_set'] = tokens['set'];
    daemon.answers['credential_status'] = tokens['present'];
    await press(tester, connect);
    expect(find.text('invented'), findsNothing);
    expect(find.widgetWithText(AppButton, 'Replace'), findsOneWidget);
    // Without a file there is no fleet that could use it, which the wizard is there for.
    expect(find.textContaining('config not found'), findsNothing);
  });

  testWidgets('a start that is tried again, a config.yaml changed by hand, and a run that waits', (tester) async {
    final signals = RecordedDaemon('signals').answers;
    final daemon = RecordedDaemon.withTasks()
      ..answers['status'] = signals['blocked']
      ..answers['start'] = signals['start_refused']
      ..answers['reload_config'] = signals['reloaded']
      ..answers['task_list'] = signals['waiting_list']
      ..answers['task_detail'] = signals['waiting_detail'];
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 1600));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gitea did not answer'), findsOneWidget);
    expect(find.textContaining('kinhin tries to start again by itself at '), findsOneWidget);
    await press(tester, find.widgetWithText(AppButton, 'Start'));
    expect(find.textContaining('the fleet did not start: '), findsOneWidget);
    await press(tester, find.widgetWithText(AppButton, 'OK'));
    expect(find.textContaining('config.yaml was changed outside the app'), findsNothing);
    daemon.answers['status'] = signals['changed'];
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    daemon.answers['status'] = signals['blocked'];
    await press(tester, find.widgetWithText(AppButton, 'Use the new settings'));
    expect(daemon.calls.map((call) => call.$1), contains('reload_config'));
    expect(find.textContaining('config.yaml was changed outside the app'), findsNothing);

    await goTo(tester, Section.tasks);
    expect(find.textContaining('1 waiting · '), findsOneWidget);
    shellOf(tester).showTask('boxed');
    await tester.pumpAndSettle();
    expect(find.textContaining('Waiting for a free slot · since '), findsOneWidget);
    expect(find.textContaining('this Linux host fits 1'), findsOneWidget);
  });

  testWidgets('a job at work has its load and its estimates', (tester) async {
    final daemon = RecordedDaemon('live');
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 2400));
    await tester.pumpAndSettle();
    for (final text in const [
      '≈ 43s to clear 1 queued job',
      'From 2 finished jobs · last 30 days',
      'High confidence',
      '≈ 13s left',
      '≈ 43s left',
      'c-pack · CPU 1% · RAM 0.0/1 GB',
      'Host · CPU 1% · RAM 0.7/15.7 GB',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    // What is left counts from the start of the job, which was long ago in a recording.
    final job = (daemon.payload('pipeline_detail')['jobs']! as List<Object?>).single! as Map<String, Object?>;
    job['startedAt'] = ReferenceDate.fromDateTime(DateTime.now()).seconds;
    await tester.tap(find.widgetWithText(AppButton, 'Pipeline'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppSheet), matching: find.textContaining(RegExp(r'≈ \d+s left$'))),
      findsOneWidget,
    );
  });

  testWidgets('telemetry shows where it goes, and what failed last', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon.withTasks()), size: const Size(1000, 3000));
    await goTo(tester, Section.settings);
    expect(find.text('Telemetry is on, exporting logs, metrics, traces.'), findsOneWidget);
    expect(find.text('http://127.0.0.1:9/v1/traces'), findsOneWidget);
    expect(find.text('http://127.0.0.1:19465/metrics'), findsOneWidget);
    expect(find.textContaining('metrics not sent to http://127.0.0.1:9/v1/metrics'), findsOneWidget);
  });

  testWidgets('telemetry of a daemon without it says so, and not that it is off', (tester) async {
    final daemon = RecordedDaemon('ready')..answers.remove('telemetry_status');
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 3000));
    await goTo(tester, Section.settings);
    expect(find.textContaining("Couldn't read the daemon's telemetry status"), findsOneWidget);
    expect(find.text('Telemetry is off.'), findsNothing);
  });

  testLayout(
    'Settings with real telemetry',
    () => RpcKinhinClient(RecordedDaemon.withTasks()),
    open: (tester) => goTo(tester, Section.settings),
  );

  testLayout(
    'Tasks of the Rust daemon',
    () => RpcKinhinClient(RecordedDaemon.withTasks()),
    open: (tester) => goTo(tester, Section.tasks),
  );

  testWidgets('a daemon without the new methods keeps what it has', (tester) async {
    final swift = RecordedDaemon('ready');
    for (final method in ['host_info', 'config_get', 'config_validate', 'doctor']) {
      swift.answers.remove(method);
    }
    await openApp(tester, RpcKinhinClient(swift));
    await tester.pumpAndSettle();
    expect(find.byType(Navigation), findsOneWidget);
    expect(find.byType(AppBanner), findsNothing, reason: 'the fleet needs none of them');
    await visitAll(tester);
    await goTo(tester, Section.runtimes);
    expect(_banner(_tooOld), findsOneWidget);
  });

  testWidgets('a system and a runtime that the app does not know do not break a page', (tester) async {
    final daemon = RecordedDaemon('ready');
    daemon.payload('host_info')
      ..['system'] = 'freebsd'
      ..['runtimes'] = ['jails'];
    await openApp(tester, RpcKinhinClient(daemon));
    await visitAll(tester);
  });

  testWidgets('settings that the daemon does not give are not shown as if they were off', (tester) async {
    final older = RecordedDaemon('ready')..payload('config_get').remove('config');
    await openApp(tester, RpcKinhinClient(older), size: const Size(1000, 2400));
    await goTo(tester, Section.settings);
    expect(_banner(_tooOld), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Open config file'), findsOneWidget);
    expect(find.text('Send alerts'), findsNothing);
    await goTo(tester, Section.runtimes);
    expect(_banner(_tooOld), findsOneWidget);
  });

  testWidgets('settings are shown and saved, also when the fleet does not take them', (tester) async {
    final daemon = RecordedDaemon('webhook');
    daemon.answers['config_edit'] = RecordedDaemon('edits').answers['not_reloaded'];
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 2400));
    await goTo(tester, Section.runtimes);
    expect(find.text('Fleet capacity'), findsOneWidget);
    await goTo(tester, Section.settings);
    final row = find.ancestor(of: find.text('Send alerts'), matching: find.byType(AppRow));
    daemon.answers['status'] = RecordedDaemon('not_in_use').answers['status'];
    await tester.tap(find.descendant(of: row, matching: find.byType(AppSwitch)));
    await tester.pumpAndSettle();
    final (_, request) = daemon.calls.singleWhere((call) => call.$1 == 'config_edit');
    expect((request! as Map)['revision'], daemon.payload('config_get')['revision']);
    expect((request as Map)['edits'], [
      {
        'action': 'set',
        'values': [
          {'key': 'alerts.enabled', 'flag': false},
        ],
      },
    ]);
    expect(_banner('previous config'), findsOneWidget);
    expect(_banner('this config asks for more: warm_pool'), findsOneWidget);
  });

  testWidgets('without a fleet no page speaks of an earlier config', (tester) async {
    final daemon = RecordedDaemon('no_token');
    daemon.answers['config_edit'] = RecordedDaemon('edits').answers['not_reloaded'];
    await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 2400));
    final config = tester.element(find.byType(AppShell)).read<ConfigController>();
    await config.edit(const [
      SetValues({'warm_pool': 1}),
    ]);
    expect(config.reloadProblem, contains('warm_pool'));
    for (final section in Section.values) {
      await goTo(tester, section);
      expect(_banner('previous config'), findsNothing, reason: section.name);
    }
  });

  testWidgets('an app that was started again still knows that the fleet does not use its file', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('not_in_use')), size: const Size(1000, 2400));
    for (final page in [Section.fleet, Section.accounts, Section.runtimes, Section.isolation, Section.settings]) {
      await goTo(tester, page);
      expect(_banner('config.yaml is not in use: '), findsOneWidget, reason: page.name);
      expect(_banner('asks for more: warm_pool'), findsOneWidget, reason: page.name);
    }
  });

  testWidgets('without a fleet the page says why once, and leads to what is missing', (tester) async {
    // One without a config opens the wizard, unless its daemon is too old for that.
    Future<void> open(String name, String reason) async {
      await tester.pumpWidget(const SizedBox());
      await openApp(tester, RpcKinhinClient(_withoutSetup(name)));
      await tester.pumpAndSettle();
      expect(_banner(reason), findsOneWidget, reason: name);
    }

    Finder button(String label) =>
        find.descendant(of: find.byType(AppBanner), matching: find.widgetWithText(AppButton, label));

    for (final (name, reason) in [('no_accounts', 'no forge ready'), ('no_token', 'no account has a token')]) {
      await open(name, reason);
      await tester.tap(button('Accounts'));
      await tester.pumpAndSettle();
      expect(shellOf(tester).section, Section.accounts);
    }
    for (final (name, reason) in [('broken_config', 'must be Int'), ('unsupported', 'more: warm_pool')]) {
      await open(name, reason);
      await tester.tap(button('Edit YAML…'));
      await tester.pumpAndSettle();
      expect(save(), findsOneWidget);
    }
    // Only the wizard writes the first file, so there is nowhere to go.
    await open('no_config', 'config not found');
    expect(find.descendant(of: find.byType(AppBanner), matching: find.byType(AppButton)), findsNothing);
  });

  Future<void> openEditor(WidgetTester tester) async {
    await goTo(tester, Section.runtimes);
    await tester.tap(find.widgetWithText(AppButton, 'Edit YAML…'));
    await tester.pumpAndSettle();
  }

  testWidgets('a config that does not load says why once, and is repaired in the editor', (tester) async {
    final daemon = RecordedDaemon('broken_config');
    daemon.answers['config_edit'] = RecordedDaemon('edits').answers['text_refused'];
    await openApp(tester, RpcKinhinClient(daemon));
    await tester.pumpAndSettle();
    expect(_banner('docker.max_slots must be Int'), findsOneWidget);
    expect(find.textContaining('still using the previous config'), findsNothing);
    await openEditor(tester);
    expect(find.textContaining('[REDACTED] stands for a hidden value.'), findsOneWidget);
    final field = find.descendant(of: find.byType(AppTextField), matching: find.byType(TextField));
    final repaired = '${daemon.payload('config_get')['text']}# repaired\n';
    await tester.enterText(field, repaired);
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(find.textContaining('unclosed bracket'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, repaired);

    daemon.answers['config_edit'] = RecordedDaemon('edits').answers['saved'];
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(find.byType(AppTextField), findsNothing);
    // The host page asks about the file itself. A text with masks is not the file.
    expect(daemon.calls.where((call) => call.$1 == 'config_validate').map((call) => call.$2), everyElement(isNull));
    final (_, request) = daemon.calls.lastWhere((call) => call.$1 == 'config_edit');
    expect(request, {'revision': daemon.payload('config_get')['revision'], 'text': repaired});
  });

  testWidgets('a config that does not load opens in the own editor when the daemon cannot change it', (tester) async {
    final desktop = FakeDesktop();
    final daemon = RecordedDaemon('broken_config');
    (daemon.payload('ping')['capabilities']! as List<Object?>).remove('config_edit');
    await openApp(tester, RpcKinhinClient(daemon), desktop: desktop);
    await openEditor(tester);
    expect(find.byType(AppTextField), findsNothing);
    expect(desktop.opened, ['/home/me/.local/share/kinhin/config.yaml']);
    expect(daemon.calls.map((call) => call.$1), isNot(contains('config_edit')));
  });

  group('healing', () {
    final recorded = RecordedDaemon('healing').answers;

    Future<void> open(WidgetTester tester, RecordedDaemon daemon) async {
      await openApp(tester, RpcKinhinClient(daemon), size: const Size(1000, 1800));
      await goTo(tester, Section.diagnostics);
      shellOf(tester).showDiagnostics(DiagnosticsPane.health);
      await tester.pumpAndSettle();
    }

    testWidgets('a fix that waits is approved, and what came of it is shown', (tester) async {
      final daemon = RecordedDaemon('ready');
      daemon.answers['healing_status'] = recorded['waiting'];
      daemon.answers['healing_approve'] = recorded['approved'];
      await open(tester, daemon);
      expect(find.textContaining('install host needs approval'), findsOneWidget);
      daemon.answers['healing_status'] = recorded['running'];
      await tester.tap(find.widgetWithText(AppButton, 'Approve'));
      await tester.pumpAndSettle();
      final id = ((RecordedDaemon('healing').payload('waiting')['events']! as List).single as Map)['id'];
      final (_, request) = daemon.calls.singleWhere((call) => call.$1 == 'healing_approve');
      expect(request, {'id': id});
      expect(find.text('approved: install host'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Approve'), findsNothing);
      daemon.answers['healing_status'] = recorded['done'];
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('tcp connect error: Connection refused'), findsOneWidget);
    });

    testWidgets('a fix that no longer waits says so', (tester) async {
      final daemon = RecordedDaemon('ready');
      daemon.answers['healing_status'] = recorded['waiting'];
      daemon.answers['healing_dismiss'] = recorded['closed'];
      await open(tester, daemon);
      await tester.tap(find.widgetWithText(AppButton, 'Dismiss'));
      await tester.pumpAndSettle();
      expect(find.textContaining('is failed, not waiting on you'), findsOneWidget);
    });

    testWidgets('without a fleet the pane says why, and still shows the checks', (tester) async {
      await open(tester, _withoutSetup('no_accounts'));
      expect(_banner('the daemon has no fleet yet'), findsOneWidget);
      expect(find.text('Healing'), findsNothing);
      expect(find.text('Not checked'), findsOneWidget);
    });
  });

  testWidgets('the health page names what was not checked', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('ready')), size: const Size(1000, 1400));
    await goTo(tester, Section.diagnostics);
    shellOf(tester).showDiagnostics(DiagnosticsPane.health);
    await tester.pumpAndSettle();
    expect(find.text('Not checked'), findsOneWidget);
    expect(find.textContaining('Toolchain cache, '), findsNothing);
    expect(find.textContaining('This daemon does not check: Unused images'), findsOneWidget);
    expect(find.text('Toolchain cache'), findsNothing);
    shellOf(tester).showDiagnostics(DiagnosticsPane.isolation);
    await tester.pumpAndSettle();
    expect(find.text('not checked by this daemon'), findsNWidgets(2));
    expect(find.textContaining('not tried on a physical machine yet'), findsOneWidget);
  });

  testWidgets('the isolation pane names the routes and tasks without isolation', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('strict')), size: const Size(1000, 1400));
    await goTo(tester, Section.diagnostics);
    shellOf(tester).showDiagnostics(DiagnosticsPane.isolation);
    await tester.pumpAndSettle();
    expect(find.text('report'), findsOneWidget);
    expect(find.textContaining('bubblewrap: not installed'), findsOneWidget);
  });

  testWidgets('each account that strict refuses says why, on Accounts and on Isolation', (tester) async {
    await openApp(tester, RpcKinhinClient(RecordedDaemon('strict_accounts')), size: const Size(1000, 3000));
    for (final section in const [Section.accounts, Section.isolation]) {
      await goTo(tester, section);
      expect(find.textContaining('strict Bitbucket jobs run only in Tart VMs'), findsOneWidget, reason: section.name);
      expect(find.textContaining('192.168.1.5 is on this machine or a private network'), findsOneWidget);
    }
  });

  for (final (name, isReady) in const [('ready', false), ('sandbox_ready', true)]) {
    testWidgets('the sandbox of Linux in the recording $name', (tester) async {
      await openApp(tester, RpcKinhinClient(RecordedDaemon(name)), size: const Size(1000, 3000));
      await goTo(tester, Section.isolation);
      expect(find.textContaining('sudo apt-get install -y bubblewrap socat'), isReady ? findsNothing : findsOneWidget);
      expect(find.textContaining("Sandboxed tasks can't start"), isReady ? findsNothing : findsOneWidget);
      expect(find.text('not installed'), isReady ? findsNothing : findsNWidgets(3));
      expect(find.text('the sandbox holds ✓'), isReady ? findsOneWidget : findsNothing);
      // Also with everything in place it says how little was tried.
      expect(find.textContaining('No physical Linux machine was tried yet'), findsOneWidget);
      expect(find.textContaining('Tested live'), findsNothing);
      expect(find.textContaining('Mac'), findsNothing);
      expect(find.text('Allow tasks sandboxed as you'), findsNothing);
    });
  }

  for (final pane in const [DiagnosticsPane.health, DiagnosticsPane.isolation]) {
    for (final name in const ['strict', 'host_route']) {
      testLayout(
        'Diagnostics, ${pane.name}, of the recording $name',
        () => RpcKinhinClient(RecordedDaemon(name)),
        open: (tester) async {
          await goTo(tester, Section.diagnostics);
          shellOf(tester).showDiagnostics(pane);
          await tester.pumpAndSettle();
        },
      );
    }
  }
}
