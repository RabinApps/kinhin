import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/fake/fake_isolation_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/copy_button.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/components/sandbox_removal.dart';
import 'package:kinhin_app/ui/pages/settings/settings_page.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

Finder _buttonIn(String row, String label) =>
    find.descendant(of: find.widgetWithText(AppRow, row), matching: _button(label));

Finder _switchOf(String row) => find.descendant(of: find.widgetWithText(AppRow, row), matching: find.byType(Switch));

Finder _field(String label) =>
    find.descendant(of: find.widgetWithText(AppTextField, label), matching: find.byType(TextField));

/// The button of the dialog or sheet on top.
Finder _onTop(String label) => _button(label).last;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, Finder button) => tester.widget<AppButton>(button).onPressed != null;

/// Lets a change of the telemetry reach the exporters.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Future<Config> _configOf(FakeKinhinClient client) async => (await client.config.read()).config!;

/// A daemon that is there and knows none of the new methods.
final class _OldDaemon implements RpcChannel {
  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async =>
      throw RpcFailure.refused('undecodable request');
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  Future<void> open(WidgetTester tester, {KinhinClient? on, Size size = const Size(1000, 900)}) async {
    await openApp(tester, on ?? client, size: size, desktop: desktop);
    await goTo(tester, Section.settings);
  }

  AppPreferences preferencesOf(WidgetTester tester) => tester.element(find.byType(AppShell)).read<AppPreferences>();

  testWidgets('shows the settings of the demo', (tester) async {
    await open(tester);
    for (final text in const [
      'Start the fleet at login',
      '/opt/homebrew/bin/kinhin',
      'Telemetry is on, exporting metrics, traces.',
      'Exported by the daemon.',
      'http://127.0.0.1:9464/metrics',
      'No export problems reported.',
      'slack · https://hooks.slack.com · warning+ · all events',
      'Serving the fleet',
      'Sandbox users',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('/services/'), findsNothing, reason: 'the path of a webhook is a secret');
  });

  testWidgets('opens files and links, and says when it cannot', (tester) async {
    await open(tester);
    await _tap(tester, _button('Open config file'));
    await _tap(tester, _button('Open logs folder'));
    await _tap(tester, _button('Report an issue'));
    expect(desktop.opened, [
      '/Users/me/.kinhin/config.yaml',
      '/Users/me/Library/Application Support/Kinhin/logs',
      'https://github.com/RabinApps/kinhin/issues/new/choose',
    ]);
    desktop.canOpen = false;
    await _tap(tester, _button('Open config file'));
    expect(find.text("Couldn't open it"), findsOneWidget);
  });

  testWidgets('the support sheet opens each way to help', (tester) async {
    await open(tester);
    await _tap(tester, _button('Support kinhin…'));
    for (final channel in const ['GitHub Sponsors', 'PayPal', 'Buy Me a Coffee', 'Become a sponsor']) {
      await _tap(tester, find.text(channel));
    }
    expect(desktop.opened, [
      'https://github.com/sponsors/RabinApps',
      'https://www.paypal.com/donate/?hosted_button_id=YEJ37WF4Q3HPC',
      'https://buymeacoffee.com/rabinapps',
      'mailto:support@rabinapps.com?subject=kinhin%20sponsorship',
    ]);
    await _tap(tester, _button('Close'));
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('a chosen language is kept, and shown at once', (tester) async {
    // The other languages load like files do, so they need real time. Loaded here, the app finds it ready.
    await tester.runAsync(() => LocaleSettings.instance.loadLocale(AppLocale.de));
    await open(tester);

    await _tap(tester, find.text('Same as the system'));
    await _tap(tester, find.text('Deutsch').last);
    await tester.pumpAndSettle();
    expect(preferencesOf(tester).language, 'de');
    expect(find.text('Einstellungen'), findsWidgets);
    preferencesOf(tester).language = null;
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
  });

  testWidgets('says when the language could not be saved', (tester) async {
    await tester.pumpWidget(KinhinApp(client: client, desktop: desktop, preferences: _FullDisk()));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await goTo(tester, Section.settings);
    preferencesOf(tester).language = 'en';
    await tester.pumpAndSettle();
    expect(find.textContaining('it could not be saved: disk full'), findsOneWidget);
  });

  testWidgets('the fleet starts at login, or not', (tester) async {
    await open(tester);
    await _tap(tester, _switchOf('Start the fleet at login'));
    expect((await _configOf(client)).autostart, const Toggle.ofBool(false));
    client.config.check = (_) => 'config.yaml: no';
    await _tap(tester, _switchOf('Start the fleet at login'));
    expect(find.text('Config change not applied'), findsOneWidget);
    expect((await _configOf(client)).autostart, const Toggle.ofBool(false));
  });

  testWidgets('the command line tool says what it is, and can be linked', (tester) async {
    client.settings.commandLine = const CommandLineTool(CommandLineState.notInstalled, path: '/usr/local/bin');
    await open(tester);
    expect(find.text('Links the command into /usr/local/bin.'), findsOneWidget);
    client.settings.cliProblem = 'read-only';
    await _tap(tester, _button('Install command line tool'));
    expect(find.text("Couldn't create the link"), findsOneWidget);
    await _tap(tester, _button('OK'));
    client.settings.cliProblem = null;
    Future<void> look() async {
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
    }

    await look();
    await _tap(tester, _button('Install command line tool'));
    expect(find.text('/opt/homebrew/bin/kinhin'), findsOneWidget);
    for (final (tool, text) in const [
      (CommandLineTool(CommandLineState.otherCopy, path: '/x/kinhin'), 'Use this copy'),
      (
        CommandLineTool(CommandLineState.foreign, path: '/x/kinhin', source: 'npm'),
        '/x/kinhin (npm). kinhin leaves it as it is.',
      ),
      (CommandLineTool(CommandLineState.foreign, path: '/x/kinhin'), '/x/kinhin. kinhin leaves it as it is.'),
      (
        CommandLineTool(CommandLineState.noWritableFolder),
        'No writable folder: /opt/homebrew/bin, /usr/local/bin or ~/.local/bin.',
      ),
      (CommandLineTool(CommandLineState.needsMove), 'Move kinhin to your Applications folder first.'),
      (CommandLineTool(CommandLineState.notBundled), 'Available in the installed kinhin.app.'),
      (
        CommandLineTool(CommandLineState.installed, path: '~/.local/bin/kinhin', needsPath: true),
        "Add ~/.local/bin to your PATH if Terminal can't find kinhin.",
      ),
    ]) {
      client.settings.commandLine = tool;
      await look();
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  group('telemetry', () {
    testWidgets('turns off and on', (tester) async {
      await open(tester);
      await _tap(tester, _switchOf('Send telemetry'));
      expect(find.text('Telemetry turned off in config.yaml.'), findsOneWidget);
      expect(tester.widget<Switch>(_switchOf('Send telemetry')).onChanged, isNull, reason: 'the change settles');
      await _settle(tester);
      expect(find.text('Telemetry is off.'), findsOneWidget);
      expect(find.text('Prometheus URL'), findsNothing);
      await _tap(tester, _switchOf('Send telemetry'));
      expect(find.text('Telemetry turned on in config.yaml.'), findsOneWidget);
      await _settle(tester);
      expect(find.text('Telemetry is on, exporting metrics, traces.'), findsOneWidget);
    });

    testWidgets('saves and clears the Prometheus address', (tester) async {
      await open(tester);
      Future<String?> saved() async => (await _configOf(client)).telemetry?.prometheusListen?.value as String?;
      await _tap(tester, _button('Save'));
      expect(find.text('Prometheus address saved in config.yaml.'), findsNothing, reason: 'nothing was changed');
      client.config.check = (_) => 'telemetry.prometheus_listen is not an address';
      await tester.enterText(_field('Prometheus address'), 'nonsense');
      await _tap(tester, _button('Save'));
      expect(find.textContaining('Not saved — telemetry.prometheus_listen'), findsOneWidget);
      expect(find.text('nonsense'), findsOneWidget, reason: 'to be corrected');
      expect(await saved(), '127.0.0.1:9464');
      client.config.check = (_) => null;
      await tester.enterText(_field('Prometheus address'), '127.0.0.1:9999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _settle(tester);
      expect(find.text('Prometheus address saved in config.yaml.'), findsOneWidget);
      expect(await saved(), '127.0.0.1:9999');
      await tester.enterText(_field('Prometheus address'), ' ');
      await _tap(tester, _button('Save'));
      await _settle(tester);
      expect(find.text('Prometheus endpoint removed from config.yaml.'), findsOneWidget);
      expect(await saved(), isNull);
    });

    testWidgets('what was typed survives a breakpoint, and Refresh drops it', (tester) async {
      await open(tester);
      await tester.enterText(_field('Prometheus address'), '1.2.3.4:5');
      await resize(tester, const Size(400, 900));
      expect(find.text('1.2.3.4:5'), findsOneWidget);
      await _tap(tester, _button('Refresh').first);
      expect(find.text('1.2.3.4:5'), findsNothing);
    });

    testWidgets('says what is wrong', (tester) async {
      client.settings.exportProblem = (
        'connection refused',
        DateTime.now().subtract(const Duration(minutes: 2, seconds: 5)),
        3,
      );
      await open(tester);
      expect(find.text('Export problem 2m ago (3 so far): connection refused'), findsOneWidget);
      client.settings.exportProblem = (
        'connection refused',
        DateTime.now().subtract(const Duration(hours: 1, minutes: 1, seconds: 5)),
        3,
      );
      await _settle(tester);
      expect(find.text('Last export problem 1h 1m ago (3 so far): connection refused'), findsOneWidget);
      client.settings.canExport = false;
      await _settle(tester);
      expect(find.textContaining('OTEL_SDK_DISABLED'), findsOneWidget);
      client.failure = const DaemonNotRunning();
      await _settle(tester);
      expect(find.text('Telemetry is turned on in config.yaml and starts with the fleet.'), findsOneWidget);
      client.failure = const DaemonRefused('busy');
      await _settle(tester);
      expect(find.text("Couldn't read the daemon's telemetry status: busy"), findsOneWidget);
    });
  });

  group('alerts', () {
    testWidgets('turn on and off, and say why not', (tester) async {
      await open(tester);
      await _tap(tester, _switchOf('Send alerts'));
      expect(find.text('Alerts turned off in config.yaml.'), findsOneWidget);
      await _tap(tester, _switchOf('Send alerts'));
      expect(find.text('Alerts turned on in config.yaml.'), findsOneWidget);
      client.config.check = (_) => 'alerts.enabled needs a webhook';
      await _tap(tester, _switchOf('Send alerts'));
      expect(find.text('Not saved — alerts.enabled needs a webhook'), findsOneWidget);
    });

    testWidgets('a test arrives, or says why not', (tester) async {
      await open(tester);
      await _tap(tester, _buttonIn('slack-ops', 'Test'));
      expect(find.text('Test alert sent to slack-ops.'), findsOneWidget);
      expect(client.settings.tested, ['slack-ops']);
      client.settings.unreachableWebhooks['slack-ops'] = 'HTTP 404';
      await _tap(tester, _buttonIn('slack-ops', 'Test'));
      expect(find.text('Test to slack-ops failed — HTTP 404'), findsOneWidget);
    });

    testWidgets('a webhook can be removed, and then there is none', (tester) async {
      await open(tester);
      await _tap(tester, _buttonIn('slack-ops', 'Remove'));
      expect(find.text('Webhook slack-ops removed.'), findsOneWidget);
      expect(find.text('No webhooks yet. Add one to start receiving alerts.'), findsOneWidget);
    });

    testWidgets('the event types of a webhook are in columns, each name on one line', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add webhook…'));
      await _tap(tester, find.text('All event types'));
      Rect box(String label) => tester.getRect(find.widgetWithText(AppCheckbox, label));
      for (final width in [350.0, 1000.0]) {
        await resize(tester, Size(width, 900));
        final line = box('All event types').height;
        final boxes = [for (final event in ConfigAlertsWebhookEvent.known) box(event.raw)];
        expect(boxes.map((it) => it.height), everyElement(moreOrLessEquals(line)), reason: 'at $width');
        expect({for (final it in boxes) it.left}, hasLength(greaterThan(1)), reason: 'at $width');
      }
    });

    testWidgets('a new webhook goes to the file, and its token does not', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add webhook…'));
      await tester.enterText(_field('Name'), 'ops');
      await tester.enterText(_field('URL'), 'https://chat.example.com/hook/123');
      await tester.enterText(_field('Token'), 'very-secret');
      await _tap(tester, find.widgetWithText(InkWell, 'generic'));
      await _tap(tester, find.text('discord').last);
      await _tap(tester, find.widgetWithText(InkWell, 'Default'));
      await _tap(tester, find.text('critical').last);
      await _tap(tester, find.text('All event types'));
      for (final event in ConfigAlertsWebhookEvent.known) {
        await _tap(tester, find.widgetWithText(AppCheckbox, event.raw));
      }
      await _tap(tester, _onTop('Add'));
      expect(find.text('Pick at least one event type, or choose all of them.'), findsOneWidget);
      await _tap(tester, find.widgetWithText(AppCheckbox, 'disk'));
      client.config.check = (_) => 'alerts.webhooks[1].url must be https';
      await _tap(tester, _onTop('Add'));
      expect(find.text('alerts.webhooks[1].url must be https'), findsOneWidget);
      expect(find.text('ops'), findsOneWidget, reason: 'the fields keep what was typed');
      expect(client.settings.tokenAccounts, isEmpty);
      client.config.check = (_) => null;
      await _tap(tester, _onTop('Add'));
      expect(find.text('Webhook ops saved.'), findsOneWidget);
      expect(find.text('discord · https://chat.example.com · critical+ · disk'), findsOneWidget);
      expect(client.settings.tokenAccounts, {'ops'});
      expect((await client.config.read()).text, isNot(contains('very-secret')));
    });

    testWidgets('an edit keeps the address, and a lost token is said', (tester) async {
      await open(tester);
      await _tap(tester, _buttonIn('slack-ops', 'Edit'));
      expect(find.text('Edit webhook'), findsOneWidget);
      expect(find.text('Leave empty to keep the stored URL'), findsOneWidget);
      await tester.enterText(_field('Name'), 'ops');
      await tester.enterText(_field('Token'), 'secret');
      client.settings.tokenProblem = 'the Keychain is locked';
      await _tap(tester, _onTop('Save'));
      expect(find.text('Webhook saved, but the token could not be stored — the Keychain is locked'), findsOneWidget);
      await _tap(tester, _button('OK'));
      expect(find.byType(AppSheet), findsNothing);
      expect((await _configOf(client)).alerts!.webhooks!.single.url, 'https://hooks.slack.com/services/T0/B0/x');
      await _tap(tester, _buttonIn('ops', 'Edit'));
      await _tap(tester, _onTop('Cancel'));
      expect(find.byType(AppSheet), findsNothing);
    });

    testWidgets('a sheet cannot be saved while the file does not load', (tester) async {
      await open(tester);
      await _tap(tester, _button('Add webhook…'));
      client.config.problem = 'line 3: bad indentation';
      await _settle(tester);
      await _tap(tester, _onTop('Add'));
      expect(find.text('Another change is still being saved — try again in a moment.'), findsOneWidget);
      await _tap(tester, _onTop('Cancel'));
      expect(find.textContaining('config.yaml has a problem — line 3: bad indentation'), findsOneWidget);
      expect(_enabled(tester, _button('Add webhook…')), isFalse);
      expect(tester.widget<Switch>(_switchOf('Send alerts')).onChanged, isNull);
    });
  });

  group('the daemon', () {
    testWidgets('is restarted, also when it does not answer', (tester) async {
      client.failure = const DaemonNotRunning();
      await open(tester);
      expect(find.text('Not serving'), findsOneWidget);
      client.settings.cliProblem = 'launchctl failed';
      await _tap(tester, _button('Restart daemon'));
      expect(find.text("Couldn't restart the daemon"), findsOneWidget);
      await _tap(tester, _button('OK'));
      client.settings.cliProblem = null;
      await tester.pump(const Duration(seconds: 16));
      await _tap(tester, _button('Restart daemon'));
      expect(find.text('Serving the fleet'), findsOneWidget);
    });

    testWidgets('says what is being done to it, and takes nothing else on', (tester) async {
      client.settings.cliTime = const Duration(seconds: 5);
      await open(tester);
      Future<void> expectWork(String words) async {
        expect(find.text(words), findsOneWidget);
        final buttons = find.ancestor(of: find.textContaining('daemon'), matching: find.byType(AppButton));
        expect(buttons, findsWidgets);
        for (final button in tester.widgetList<AppButton>(buttons)) {
          expect(button.onPressed, isNull, reason: button.label);
        }
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text(words), findsNothing);
      }

      await _tap(tester, _button('Restart daemon'));
      await expectWork('Restarting the daemon…');
      await _tap(tester, _button('Uninstall daemon…'));
      await _tap(tester, _onTop('Uninstall'));
      await expectWork('Uninstalling the daemon…');
      await _tap(tester, _button('Install daemon…'));
      await expectWork('Installing the daemon…');
    });

    testWidgets('is removed after a question, and installed again', (tester) async {
      await open(tester);
      await _tap(tester, _button('Uninstall daemon…'));
      await _tap(tester, _onTop('Cancel'));
      expect(client.settings.daemonInstalled, isTrue);
      await _tap(tester, _button('Uninstall daemon…'));
      await _tap(tester, _onTop('Uninstall'));
      expect(client.settings.daemonInstalled, isFalse);
      expect(find.text('Not serving'), findsOneWidget);
      await _tap(tester, _button('Install daemon…'));
      expect(find.text('Serving the fleet'), findsOneWidget);
    });

    testWidgets('of another version is said, with what helps', (tester) async {
      Future<void> look(String? daemon, String app, [MismatchFix? fix]) async {
        client.settings.mismatch = DaemonMismatch(daemonVersion: daemon, appVersion: app, fix: fix);
        await tester.pump(const Duration(seconds: 16));
        await tester.pumpAndSettle();
      }

      await open(tester);
      await look('0.9.1', '0.9.2');
      expect(
        find.textContaining('The background daemon runs 0.9.1, this app is 0.9.2.\nRun kinhin daemon install'),
        findsOneWidget,
      );
      expect(_button('Restart daemon'), findsOneWidget, reason: 'only the one in the card');
      await look(null, '0.9.2', MismatchFix.reinstall);
      expect(find.text('The background daemon runs an older build than this app (0.9.2).'), findsOneWidget);
      await _tap(tester, _button('Use this app’s copy'));
      expect(find.textContaining('older build'), findsNothing);
      client.settings.daemonBinaryMissing = true;
      await look('1', '2', MismatchFix.restart);
      expect(find.textContaining('its binary is missing'), findsOneWidget);
      await _tap(tester, _button('Restart daemon').first);
      expect(find.textContaining('its binary is missing'), findsNothing);
    });
  });

  group('the daemon card', () {
    testWidgets('stops what it does when asked to', (tester) async {
      client.settings.cliTime = const Duration(minutes: 5);
      await open(tester);
      expect(_button('Cancel'), findsNothing);
      await _tap(tester, _button('Restart daemon'));
      await _tap(tester, _button('Cancel'));
      expect(find.text('Restarting the daemon…'), findsNothing);
      expect(_button('Cancel'), findsNothing);
      expect(find.byType(AppDialog), findsNothing, reason: 'the user knows');
      await tester.pump(const Duration(minutes: 5));
    });

    testWidgets('has no buttons in a build without the CLI, and says how to start one', (tester) async {
      client.settings.cli = AppCli.missing;
      client.failure = const DaemonNotRunning();
      await open(tester);
      for (final label in const ['Start daemon', 'Restart daemon', 'Install daemon…', 'Uninstall daemon…']) {
        expect(_button(label), findsNothing, reason: label);
      }
      expect(find.textContaining("can't install the background daemon. Run kinhin daemon in"), findsNWidgets(2));
    });

    testWidgets('installs nothing from a disk image', (tester) async {
      client.settings
        ..cli = AppCli.needsMove
        ..daemonInstalled = false;
      client.failure = const DaemonNotRunning();
      await open(tester);
      expect(_button('Install daemon…'), findsNothing);
      expect(_button('Start daemon'), findsNothing);
      expect(find.textContaining('move kinhin to your Applications folder'), findsNWidgets(2));
    });

    testWidgets('leaves out the command where the app cannot link it', (tester) async {
      client.settings.commandLine = null;
      await open(tester);
      expect(find.text('Command line tool'), findsNothing);
      expect(find.text('Files'), findsOneWidget);
    });
  });

  group('the sandbox users', () {
    /// What was put on the clipboard.
    List<Object?> listen(WidgetTester tester) {
      final copied = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text']);
        return null;
      });
      return copied;
    }

    testWidgets('are removed by a command in Terminal, and not by the app', (tester) async {
      await open(tester);
      final copied = listen(tester);
      expect(find.textContaining('until kinhin sandbox setup runs again'), findsOneWidget);
      expect(find.textContaining('asks for your administrator password and cannot be undone'), findsOneWidget);
      await _tap(tester, find.descendant(of: find.byType(SandboxUsersRemoval), matching: find.byType(CopyButton)));
      expect(copied, [r'sudo "$(command -v kinhin)" sandbox uninstall']);
      expect(client.jobs.requests, isEmpty);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('that are missing can be installed, and there is nothing to remove', (tester) async {
      client.isolation.users = sandboxUsers(installed: false, ok: false, fix: 'sudo kinhin sandbox setup');
      await open(tester);
      final copied = listen(tester);
      expect(find.textContaining("The sandbox users aren't installed."), findsOneWidget);
      expect(find.byType(SandboxUsersRemoval), findsNothing);
      await _tap(tester, _button('Copy command'));
      expect(copied, ['sudo kinhin sandbox setup']);
    });

    testWidgets('may need a repair', (tester) async {
      client.isolation.users = sandboxUsers(
        ok: false,
        problems: ['node cannot be run'],
        fix: 'sudo kinhin sandbox setup',
      );
      await open(tester);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('node cannot be run'), findsOneWidget);
      expect(find.text('Repair them in Terminal (one command):'), findsOneWidget);
    });

    testWidgets('that nobody can look at are not called fine', (tester) async {
      client.isolation.isUnknown = true;
      await open(tester);
      expect(find.text('Not checked'), findsOneWidget);
      expect(find.textContaining('so they may still be on this Mac'), findsOneWidget);
      expect(find.byType(SandboxUsersRemoval), findsOneWidget);
    });

    testWidgets('are not there on Linux, and nothing speaks of a Mac', (tester) async {
      client.host.system = HostSystem.linux;
      await open(tester);
      expect(find.text('Sandbox users'), findsNothing);
      expect(find.byType(SandboxUsersRemoval), findsNothing);
      expect(find.textContaining('LaunchAgent'), findsNothing);
      expect(find.textContaining('Keychain'), findsNothing);
      await _tap(tester, _button('Reset kinhin…'));
      expect(find.text('Sandbox users'), findsNothing);
      expect(find.text('Everything'), findsOneWidget);
    });
  });

  group('reset', () {
    /// Goes to the last question.
    Future<void> goToWord(WidgetTester tester, String scope, {void Function()? onPlan}) async {
      await _tap(tester, _button('Reset kinhin…'));
      expect(_enabled(tester, _onTop('Continue')), isFalse, reason: 'nothing is chosen yet');
      await _tap(tester, find.widgetWithText(ChoiceBox, scope));
      await _tap(tester, _onTop('Continue'));
      if (scope == 'Everything') {
        expect(find.text('Remove sandbox users too?'), findsOneWidget);
        await _tap(tester, _onTop('Remove them'));
      }
      expect(find.text('Reset kinhin — $scope?'), findsOneWidget);
      onPlan?.call();
      await _tap(tester, _onTop('Continue'));
    }

    testWidgets('each question can be answered with no', (tester) async {
      await open(tester);
      await _tap(tester, _button('Reset kinhin…'));
      await _tap(tester, _onTop('Cancel'));
      client.settings.planProblems = ['could not list Tart VMs'];
      await _tap(tester, _button('Reset kinhin…'));
      await _tap(tester, find.widgetWithText(ChoiceBox, 'Config & credentials'));
      await _tap(tester, _onTop('Continue'));
      expect(find.text('• delete /Users/me/.kinhin/config.yaml'), findsOneWidget);
      expect(find.text('could not list Tart VMs'), findsOneWidget);
      await _tap(tester, _onTop('Cancel'));
      await goToWord(tester, 'Everything');
      await _tap(tester, _onTop('Cancel'));
      expect(client.jobs.requests, isEmpty);
      expect(_enabled(tester, _button('Reset kinhin…')), isTrue);
    });

    testWidgets('of everything asks about the sandbox users', (tester) async {
      await open(tester);
      await _tap(tester, _button('Reset kinhin…'));
      await _tap(tester, find.widgetWithText(ChoiceBox, 'Everything'));
      await _tap(tester, _onTop('Continue'));
      expect(find.textContaining('also removes the kinhin sandbox users (_kinhinsb*)'), findsOneWidget);
      await _tap(tester, _onTop('Cancel'));
      expect(find.byType(AppDialog), findsNothing);
      expect(client.jobs.requests, isEmpty);
    });

    testWidgets('of everything does not ask about them on Linux', (tester) async {
      client.host.system = HostSystem.linux;
      await open(tester);
      await _tap(tester, _button('Reset kinhin…'));
      await _tap(tester, find.widgetWithText(ChoiceBox, 'Everything'));
      await _tap(tester, _onTop('Continue'));
      expect(find.text('Remove sandbox users too?'), findsNothing);
      expect(find.text('Reset kinhin — Everything?'), findsOneWidget);
    });

    testWidgets('only the exact word erases', (tester) async {
      await open(tester);
      await goToWord(tester, 'Daemon');
      final word = find.byType(TextField).last;
      for (final wrong in const ['', 'Reset', 'reset ', 'rese']) {
        await tester.enterText(word, wrong);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(_enabled(tester, _button('Erase')), isFalse, reason: wrong);
      }
      expect(client.jobs.requests, isEmpty);
      await tester.enterText(word, 'reset');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 500));
      expect(client.jobs.requests.single.kind, JobKind.reset);
      expect(client.jobs.requests.single.arguments, {'scope': 'daemon'});
      expect(_enabled(tester, _button('Reset kinhin…')), isFalse, reason: 'it runs');
      await _settle(tester);
      expect(client.settings.daemonInstalled, isFalse);
      expect(find.text('Done.'), findsWidgets);
    });

    testWidgets('of the settings also forgets the preferences, and setup starts again', (tester) async {
      await open(tester);
      preferencesOf(tester).sidebarFolded = true;
      await goToWord(tester, 'Config & credentials');
      await tester.enterText(find.byType(TextField).last, 'reset');
      await tester.pump();
      await _tap(tester, _button('Erase'));
      await _settle(tester);
      expect(preferencesOf(tester).sidebarFolded, isFalse);
      expect(find.byType(SetupWizard), findsOneWidget);
      expect(find.byType(SettingsPage), findsNothing);
    });

    testWidgets('that fails keeps the preferences and says why', (tester) async {
      client.jobs.errors[JobKind.reset] = 'the Keychain is locked';
      await open(tester);
      preferencesOf(tester).sidebarFolded = true;
      await goToWord(tester, 'Everything');
      await tester.enterText(find.byType(TextField).last, 'reset');
      await tester.pump();
      await _tap(tester, _button('Erase'));
      await _settle(tester);
      expect(find.text('It failed: the Keychain is locked'), findsOneWidget);
      expect(preferencesOf(tester).sidebarFolded, isTrue);
    });

    testWidgets('of the sandbox users alone says which command does it, and starts nothing', (tester) async {
      await open(tester);
      await _tap(tester, _button('Reset kinhin…'));
      expect(find.byType(ChoiceBox), findsNWidgets(4));
      await _tap(tester, find.widgetWithText(ChoiceBox, 'Sandbox users'));
      await _tap(tester, _onTop('Continue'));
      final dialog = find.byType(AppDialog);
      expect(find.descendant(of: dialog, matching: find.byType(SandboxUsersRemoval)), findsOneWidget);
      await _tap(tester, _onTop('Close'));
      expect(dialog, findsNothing);
      expect(client.jobs.requests, isEmpty);
    });

    testWidgets('of everything offers the command for the sandbox users before it starts', (tester) async {
      const byHand =
          'Only an administrator can remove the sandbox users. If they are left behind, run this in Terminal:';
      await open(tester);
      await goToWord(
        tester,
        'Everything',
        onPlan: () {
          expect(find.text(byHand), findsOneWidget);
          expect(find.text(r'sudo "$(command -v kinhin)" sandbox uninstall'), findsAtLeast(1));
        },
      );
      await _tap(tester, _onTop('Cancel'));
      await goToWord(tester, 'Daemon', onPlan: () => expect(find.text(byHand), findsNothing));
    });

    testWidgets('needs a plan', (tester) async {
      await open(tester);
      await _tap(tester, _button('Reset kinhin…'));
      await _tap(tester, find.widgetWithText(ChoiceBox, 'Everything'));
      client.connection.failOnce = const DaemonTimedOut(Duration(seconds: 60));
      await _tap(tester, _onTop('Continue'));
      expect(find.text("Couldn't reset kinhin"), findsOneWidget);
    });
  });

  testWidgets('a daemon without the new methods leaves what works', (tester) async {
    await open(tester, on: RpcKinhinClient(_OldDaemon()));
    expect(find.textContaining('This page needs a newer daemon.'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Support kinhin…'), findsOneWidget);
    expect(tester.widget<Switch>(_switchOf('Start the fleet at login')).onChanged, isNull);
    for (final title in const ['Files', 'Alerts', 'Command line tool', 'Reset', 'Installed']) {
      expect(find.text(title), findsNothing, reason: title);
    }
    expect(_button('Restart daemon'), findsNothing);
  });

  FakeKinhinClient full() => FakeKinhinClient(DemoFleet.running)
    ..settings.mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2', fix: MismatchFix.restart)
    ..settings.commandLine = const CommandLineTool(CommandLineState.notInstalled, path: '/usr/local/bin')
    ..isolation.users = sandboxUsers(ok: false, problems: ['node cannot be run'], fix: 'sudo kinhin sandbox setup');
  Future<void> tapNth(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openReset(WidgetTester tester) async {
    await goTo(tester, Section.settings);
    await tapNth(tester, find.byWidgetPredicate((it) => it is AppButton && it.kind == ButtonKind.danger));
  }

  Future<void> openPlan(WidgetTester tester) async {
    await openReset(tester);
    await tapNth(tester, find.byType(ChoiceBox).last);
    await tapNth(tester, find.byWidgetPredicate((it) => it is AppButton && it.kind == ButtonKind.primary));
  }

  testLayout('Settings', full, open: (tester) => goTo(tester, Section.settings));
  testLayout(
    'Add webhook',
    full,
    open: (tester) async {
      await goTo(tester, Section.settings);
      final edit = find.descendant(of: find.widgetWithText(AppRow, 'slack-ops'), matching: find.byType(AppButton));
      await tapNth(tester, edit.first);
      await tapNth(tester, find.byType(AppCheckbox).first);
    },
  );
  testLayout(
    'Support kinhin',
    full,
    open: (tester) async {
      await goTo(tester, Section.settings);
      final buttons = find.descendant(of: find.byType(SettingsPage), matching: find.byType(AppButton));
      await tapNth(tester, buttons.last);
    },
  );
  testLayout('The scope of a reset', full, open: openReset);
  testLayout('The plan of a reset', full, open: openPlan);
  testLayout(
    'The word of a reset',
    full,
    open: (tester) async {
      await openPlan(tester);
      await tapNth(tester, find.byWidgetPredicate((it) => it is AppButton && it.kind == ButtonKind.danger).last);
    },
  );
}

/// A store that cannot save.
final class _FullDisk implements PreferencesStore {
  @override
  Map<String, Object?> read() => {};

  @override
  void write(Map<String, Object?> values) => throw const FileSystemException('disk full');
}
