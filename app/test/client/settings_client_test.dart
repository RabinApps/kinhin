import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _Channel implements RpcChannel {
  Object? answer;
  RpcMethod? called;
  Object? payload;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    called = method;
    this.payload = payload;
    return answer;
  }
}

void main() {
  test('asks the daemon for its telemetry, and knows what it lacks', () async {
    final channel = _Channel();
    final client = RpcKinhinClient(channel).settings;
    final sent = jsonDecode(jsonEncode(await FakeKinhinClient(DemoFleet.idle).settings.telemetry())) as Object?;
    channel.answer = sent;
    expect(jsonDecode(jsonEncode(await client.telemetry())), sent);
    expect(channel.called, RpcMethod.telemetryStatus);
    channel.answer = {'enabled': 'yes'};
    expect(client.telemetry(), throwsA(isA<UnreadableAnswer>()));
    await client.storeAlertToken('slack', 'secret');
    expect(
      [channel.called, channel.payload],
      [
        RpcMethod.credentialSet,
        {'webhook': 'slack', 'token': 'secret'},
      ],
    );
    client.cancelDaemonWork();
    expect(await client.canResetSandboxUsers(), isFalse);
    for (final call in [
      () => client.testAlert('a'),
      () => client.resetPlan(ResetScope.all),
      client.installation,
      client.installCommandLineTool,
      client.installDaemon,
      client.uninstallDaemon,
      client.restartDaemon,
      client.isDaemonStarting,
      client.lastDaemonError,
    ]) {
      expect(call(), throwsA(isA<DaemonTooOld>()));
    }
  });

  group('the fake', () {
    late FakeKinhinClient client;
    setUp(() => client = FakeKinhinClient(DemoFleet.running));

    Future<void> reset(ResetScope scope) async {
      // The area exists once it was used, as in the app.
      await client.settings.resetPlan(scope);
      final id = await client.jobs.start(JobRequest(JobKind.reset, arguments: {'scope': scope.name}));
      while ((await client.jobs.status(id, fromLine: 0)).state == JobState.running) {}
    }

    test('a plan changes nothing and names what goes', () async {
      for (final scope in ResetScope.values) {
        expect((await client.settings.resetPlan(scope)).removes, isNotEmpty);
      }
      expect((await client.config.read()).config!.accounts, hasLength(4));
      expect(await client.settings.canResetSandboxUsers(), isTrue);
      client.host.system = HostSystem.linux;
      expect((await client.settings.resetPlan(ResetScope.all)).removes.join(), isNot(contains('sandbox')));
      expect((await client.settings.installation()).sandboxUsers, isNull);
      expect(await client.settings.canResetSandboxUsers(), isFalse);
    });

    test('a reset takes only its scope', () async {
      await client.settings.storeAlertToken('ops', 'secret');
      await reset(ResetScope.sandbox);
      expect(client.settings.sandboxUsers!.installed, isFalse);
      expect(client.settings.tokenAccounts, {'ops'});
      await reset(ResetScope.config);
      expect((await client.config.read()).config!.accounts, isNull);
      expect(((await client.host.info()).setupComplete, client.settings.tokenAccounts.length), (false, 0));
      expect(client.settings.daemonInstalled, isTrue);
    });

    test('without the daemon, only the CLI answers', () async {
      await client.settings.uninstallDaemon();
      expect(client.settings.telemetry(), throwsA(isA<DaemonNotRunning>()));
      expect((await client.settings.installation()).daemonInstalled, isFalse);
      await client.settings.installDaemon();
      expect((await client.settings.telemetry()).enabled, isTrue);
    });
  });
}
