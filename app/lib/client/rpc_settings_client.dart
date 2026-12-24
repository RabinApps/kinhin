import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import 'rpc_ask.dart';
import 'settings_client.dart';

/// The Settings page of a daemon. It has only `telemetry_status` yet, and stores the tokens of webhooks. What is installed on this machine is no
/// daemon's to say: `LocalSettingsClient` does that.
final class RpcSettingsClient implements SettingsClient {
  /// Creates a client that calls over [_channel].
  const RpcSettingsClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<TelemetryStatus> telemetry() => _channel.ask(RpcMethod.telemetryStatus, TelemetryStatus.fromJson);

  @override
  Future<void> storeAlertToken(String account, String token) => _channel.call(
    RpcMethod.credentialSet,
    payload: CredentialSetRequest(webhook: account, token: token).toJson(),
  );

  /// It has no reset.
  @override
  Future<bool> canResetSandboxUsers() async => false;

  /// Nothing runs that it could stop.
  @override
  void cancelDaemonWork() {}

  /// Every other method: they all return futures.
  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}
