import 'dart:convert';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/app_intents.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/app_driver.dart';

/// A daemon that has the fleet's own methods and none of the newer ones.
final class _OldDaemon implements RpcChannel {
  _OldDaemon([DemoFleet demo = DemoFleet.idle]) : _fleet = FakeKinhinClient(demo);

  final FakeKinhinClient _fleet;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration? deadline}) async => switch (method) {
    RpcMethod.status => jsonDecode(jsonEncode(await _fleet.status(includeUsage: false))),
    RpcMethod.pause => await _fleet.pause().then((_) => null),
    _ => throw RpcFailure.refused('undecodable request'),
  };
}

Matcher _fails(String message) => throwsA(isA<IntentFailed>().having((failure) => failure.message, 'message', message));

void main() {
  late FakeAppIntents intents;
  late FakeAppWindow window;
  late FakeTray tray;
  setUp(() {
    intents = FakeAppIntents();
    window = FakeAppWindow();
    tray = FakeTray();
  });

  Future<FakeKinhinClient> open(
    WidgetTester tester, [
    DemoFleet demo = DemoFleet.running,
    AppLocale locale = AppLocale.en,
  ]) async {
    final client = FakeKinhinClient(demo);
    await openApp(
      tester,
      client,
      locale: locale,
      services: SystemServices(window: window, intents: intents, tray: tray),
    );
    return client;
  }

  testWidgets('each action answers with its sentence', (tester) async {
    await open(tester);
    final actions = intents.actions;
    expect(await actions.status(), 'The fleet is running. 4 of 6 VMs active. 4 jobs queued.');
    expect((await actions.instances()).entries.first, isA<MapEntry<String, String>>());
    expect(await actions.instances(), {
      'vm-a1': 'busy',
      'vm-a2': 'warm',
      'vm-b2': 'booting',
      'ctr-a1': 'busy',
      'ctr-b2': 'failed',
    });
    expect(await actions.diagnoseInstance('ctr-b2'), 'VM ctr-b2 failed. Last error: image not found: kinhin-linux.');
    expect(await actions.diagnoseInstance('gone'), 'No VM named gone is in the fleet.');
    expect(
      await actions.deleteInstance('ctr-b2', pauseFirst: true),
      'Deleted VM ctr-b2. The fleet is paused; auto-resume will release it when the queue is empty.',
    );
    expect(await actions.pause(), 'The fleet is already paused.');
    expect(await actions.resume(), 'Resumed.');
    expect(await actions.stop(), 'Stopped. No new VMs will start.');
    expect(await actions.start(), 'Started. Queued jobs can begin.');
    expect(await actions.setAutoResume(on: true), 'Auto-resume is already on.');
    expect(await actions.setAutoResume(on: false), 'Auto-resume is off. A pause holds until you resume the fleet.');
    expect(await actions.doctor(), 'Apple container: image not found: kinhin-linux');
  });

  testWidgets('without a VM nothing is asked of the daemon', (tester) async {
    await open(tester, DemoFleet.unreachable);
    expect(await intents.actions.deleteInstance(null, pauseFirst: true), 'No VM was chosen.');
    expect(await intents.actions.diagnoseInstance(null), 'No VM was chosen.');
  });

  testWidgets('the tray follows an action, and no window opens', (tester) async {
    final preferences = MemoryPreferencesStore();
    AppPreferences(preferences).launchMode = LaunchMode.menuBarOnly;
    await openApp(
      tester,
      FakeKinhinClient(DemoFleet.idle),
      preferences: preferences,
      services: SystemServices(window: window, intents: intents, tray: tray),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    expect(tray.texts, contains('Pause Fleet'));
    final pausing = intents.actions.pause();
    await tester.pump();
    expect(await pausing, startsWith('Paused.'));
    expect(tray.texts, contains('Resume Fleet'));
    expect((window.isOpen, window.opened), (false, 0));
  });

  testWidgets('a failure is told in the words of the app, and opens no window', (tester) async {
    final client = await open(tester);
    client.failure = const DaemonNotRunning();
    await expectLater(intents.actions.status(), _fails("Fleet not responding — the daemon isn't running"));
    client.failure = null;
    client.connection.failOnce = const DaemonRefused('the forge does not answer');
    await expectLater(intents.actions.instances(), _fails('the forge does not answer'));
    expect(window.opened, 0);
  });

  testWidgets('before setup is finished it says so', (tester) async {
    await open(tester, DemoFleet.setup);
    await expectLater(intents.actions.start(), _fails("kinhin isn't set up yet. Open kinhin to finish setup."));
  });

  testWidgets('a second stop at the same time is refused', (tester) async {
    await open(tester);
    final first = intents.actions.stop();
    final second = expectLater(
      intents.actions.stop(),
      _fails('The fleet is already starting or stopping. Try again in a moment.'),
    );
    expect(await first, startsWith('Stopped.'));
    await second;
  });

  testWidgets('a VM that cannot be deleted says that the fleet stays paused', (tester) async {
    await openApp(tester, RpcKinhinClient(_OldDaemon(DemoFleet.running)), services: SystemServices(intents: intents));
    final id = (await intents.actions.instances()).keys.first;
    await expectLater(
      intents.actions.deleteInstance(id, pauseFirst: true),
      throwsA(isA<IntentFailed>().having((failure) => failure.message, 'message', endsWith(t.intents.vm.stillPaused))),
    );
    expect(await intents.actions.pause(), 'The fleet is already paused.');
  });

  testWidgets('a daemon without the newer methods does the rest', (tester) async {
    await openApp(tester, RpcKinhinClient(_OldDaemon()), services: SystemServices(intents: intents));
    expect(await intents.actions.pause(), startsWith('Paused.'));
    final tooOld = _fails('This action needs a newer daemon. Update the daemon to use it.');
    await expectLater(intents.actions.setAutoResume(on: true), tooOld);
    await expectLater(intents.actions.doctor(), tooOld);
  });

  testWidgets('speaks the language of the app, also when it changes later', (tester) async {
    await open(tester, DemoFleet.stopped, AppLocale.de);
    expect(await intents.actions.status(), 'Die Flotte ist gestoppt.');
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.fr));
    expect(await intents.actions.status(), 'La flotte est arrêtée.');
    await tester.pump(const Duration(seconds: 1));
  });
}
