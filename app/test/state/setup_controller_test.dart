import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/accounts_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/not_in_daemon.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/setup_controller.dart';

void main() {
  late FakeKinhinClient client;
  late HostController host;
  late AppPreferences preferences;
  late SetupController setup;
  late FleetController fleet;

  void serve(DemoFleet demo, {bool isSettingUp = false, AccountsClient? accounts}) {
    client = FakeKinhinClient(demo);
    host = HostController(client.host);
    fleet = FleetController(client);
    preferences = AppPreferences(MemoryPreferencesStore());
    if (isSettingUp) preferences.isSettingUp = true;
    setup = SetupController(accounts ?? client.accounts, host, fleet, preferences);
    for (final controller in [setup, fleet, host]) {
      addTearDown(controller.dispose);
    }
  }

  Future<void> look() async {
    await host.refresh();
    await pumpEventQueue();
  }

  (bool?, bool) state() => (setup.isNeeded, preferences.isSettingUp);

  test('a daemon with a fleet needs no setup', () async {
    serve(DemoFleet.running);
    expect(state(), (null, false));
    await look();
    expect(state(), (false, false));
    client.host.setupComplete = false;
    await look();
    expect(state(), (false, false), reason: 'the user removed the last account; the pages say what is missing');
  });

  test('a daemon without settings needs one, until the user finishes it', () async {
    serve(DemoFleet.setup);
    await look();
    expect(state(), (true, true));
    client.host.setupComplete = true;
    await look();
    expect(state(), (true, true), reason: 'the daemon could start a fleet, and the user did not say so yet');
    setup.finished();
    expect(state(), (false, false));
  });

  test('an unfinished setup goes on after a restart of the app', () async {
    serve(DemoFleet.stopped, isSettingUp: true);
    await look();
    expect(state(), (true, true));
  });

  test('a setup that was finished in a terminal is over', () async {
    serve(DemoFleet.idle, isSettingUp: true);
    await look();
    expect(state(), (false, false));
  });

  test('the first answer of a daemon that starts late decides, without the slow poll of the machine', () async {
    serve(DemoFleet.unreachable);
    await fleet.refresh();
    expect(state(), (null, false));
    client
      ..failure = null
      ..host.setupComplete = false;
    await fleet.refresh();
    await pumpEventQueue();
    expect(state(), (true, true));
  });

  test('nothing is decided while the daemon does not answer', () async {
    serve(DemoFleet.unreachable, isSettingUp: true);
    expect(await setup.lookNow(), isFalse);
    expect(state(), (null, true));
    client.failure = null;
    final answer = look();
    client.failure = const DaemonNotRunning();
    await answer;
    expect(host.value, isNotNull);
    expect(state(), (null, true), reason: 'the fleet did not answer');
  });

  test('a request from outside waits for the answer', () async {
    serve(DemoFleet.setup);
    expect(await setup.lookNow(), isTrue);
    serve(DemoFleet.running);
    expect(await setup.lookNow(), isFalse);
  });

  test('a daemon without the wizard shows the app, and a newer one the wizard', () async {
    final daemon = _Upgradable();
    serve(DemoFleet.setup, accounts: daemon);
    await look();
    expect(state(), (false, false));
    daemon.now = client.accounts;
    await look();
    expect(state(), (false, false));
    client.host.daemonVersion = '99.0.0';
    await look();
    expect(state(), (true, true));
  });

  test('a reset begins it again, although the old fleet still runs', () async {
    serve(DemoFleet.running);
    await look();
    await setup.startOver();
    expect(state(), (true, true));
    await look();
    expect(state(), (true, true));
  });

  test('an answer after its end changes nothing', () async {
    serve(DemoFleet.running);
    final other = SetupController(client.accounts, host, FleetController(client), preferences);
    final begin = other.startOver();
    other.dispose();
    await begin;
    expect((other.isNeeded, preferences.isSettingUp), (null, false));
  });
}

/// A daemon that gets the methods later.
final class _Upgradable implements AccountsClient {
  AccountsClient now = const NotInDaemon();

  @override
  dynamic noSuchMethod(Invocation invocation) => now.setupStatus();
}
