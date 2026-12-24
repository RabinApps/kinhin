import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_updater.dart';
import 'package:kinhin_app/desktop/login_item.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/accounts.dart';
import 'package:kinhin_app/state/accounts_controller.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/failure_record.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/settings_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/system/failure_host.dart';
import 'package:kinhin_app/ui/system/login_switch.dart';
import 'package:kinhin_app/ui/system/update_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late FakeKinhinClient client;
  late FakeAppWindow window;
  late AppLog log;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    window = FakeAppWindow();
    log = AppLog();
  });

  Future<BuildContext> open(WidgetTester tester, {SystemServices? services, FailureRecord? failures}) async {
    await tester.pumpWidget(
      KinhinApp(
        client: client,
        desktop: FakeDesktop(),
        services: services ?? SystemServices(window: window),
        log: log,
        failures: failures,
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await tester.pumpAndSettle();
    return tester.element(find.byType(AppShell));
  }

  List<String> lines() => [for (final line in log.entries) '[${line.level}] ${line.message}'];

  testWidgets('notes what the app does, and what does not work', (tester) async {
    final context = await open(tester);
    context.read<ShellModel>().select(Section.runtimes);
    context.read<AppPreferences>().launchMode = LaunchMode.windowOnly;
    client.failure = const DaemonRefused('no, token=abcdef');
    final fleet = context.read<FleetController>();
    await expectLater(fleet.pause(), throwsA(isA<DaemonRefused>()));
    await fleet.refresh();
    client.failure = null;
    await fleet.refresh();
    expect(lines(), [
      '[info] attached to the daemon',
      '[info] section → runtimes',
      '[info] launch mode set to windowOnly',
      '[warn] fleet poll failed: DaemonRefused: no, token=[REDACTED]',
      '[error] pause failed: DaemonRefused: no, token=[REDACTED]',
      '[info] attached to the daemon',
    ]);
  });

  testWidgets('never shows a token that the user gave the app', (tester) async {
    final context = await open(tester);
    final accounts = context.read<AccountsController>();
    await accounts.saveToken(ForgeId.github, 'github', 'plain words 1');
    await accounts.probe(
      const AccountTarget(forge: ForgeId.github, name: 'github'),
      token: 'plain words 2',
    );
    await context.read<SettingsController>().storeAlertToken('slack', 'plain words 3');
    expect(log.clean('plain words 1, plain words 2, plain words 3'), '[REDACTED], [REDACTED], [REDACTED]');
    await tester.pumpAndSettle();
  });

  group('the last run failed:', () {
    late Directory folder;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('kinhin-failure');
      FailureRecord(AppLog(), folder).note(StateError('one'), null);
    });
    tearDown(() => folder.deleteSync(recursive: true));

    testWidgets('the app says so in its window, and forgets it when the user quits', (tester) async {
      final failures = FailureRecord(log, folder)..note(StateError('of this run'), null);
      await open(tester, failures: failures);
      final dialog = find.byType(AppDialog);
      expect(find.descendant(of: dialog, matching: find.text('kinhin hit a problem')), findsOneWidget);
      expect(
        find.text(
          'kinhin crashed unexpectedly:\n\nBad state: one\n\n'
          'Logs: /Users/me/Library/Application Support/Kinhin/logs',
        ),
        findsOneWidget,
      );
      expect(window.opened, 1);
      window.quit();
      expect(folder.listSync(), isEmpty);
    });

    testWidgets('also when nobody knows the folder', (tester) async {
      client.failure = const DaemonTooOld();
      await open(tester, failures: FailureRecord(log, folder));
      expect(find.textContaining('Logs: ~/Library/Application Support/Kinhin/logs/'), findsOneWidget);
    });
  });

  test('notes what an updater and the list of login items say', () async {
    final updater = FakeUpdater();
    final updates = UpdateController(updater, log: log);
    await pumpEventQueue();
    updater
      ..finish()
      ..finish(failure: 'offline');
    updates.dispose();
    final item = FakeLoginItem();
    final login = LoginSwitch(item, log: log);
    await login.turn(on: true);
    await login.turn(on: false);
    item.failure = const LoginItemNeedsApproval();
    await login.turn(on: true);
    item.failure = const LoginItemRefused('no');
    await login.turn(on: false);
    login.dispose();
    expect(lines(), [
      '[error] update check failed: offline',
      '[info] launch-at-login: registered main-app login item',
      '[info] launch-at-login: removed main-app login item',
      '[warn] launch-at-login: registered; waiting for approval in System Settings',
      '[error] launch-at-login unregister failed: no',
    ]);
  });

  test('an error that nothing handled is noted, and reported as before', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final before = (FlutterError.onError, PlatformDispatcher.instance.onError);
    addTearDown(() {
      FlutterError.onError = before.$1;
      PlatformDispatcher.instance.onError = before.$2;
    });
    final reported = <Object>[];
    FlutterError.onError = (details) => reported.add(details.exception);
    watchFailures(FailureRecord(log));
    FlutterError.reportError(FlutterErrorDetails(exception: StateError('in a widget')));
    expect(PlatformDispatcher.instance.onError!(StateError('in a future'), StackTrace.empty), isFalse);
    expect(reported, hasLength(1));
    expect(lines(), ['[error] unhandled: Bad state: in a widget', '[error] unhandled: Bad state: in a future']);
  });
}
