import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import 'settings_client.dart';

/// The Settings page of a daemon. It has only `telemetry_status` yet. What is installed on this machine is no
/// daemon's to say: `LocalSettingsClient` does that.
final class RpcSettingsClient implements SettingsClient {
  /// Creates a client that calls over [_channel].
  const RpcSettingsClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<TelemetryStatus> telemetry() async {
    final answer = await _channel.call(RpcMethod.telemetryStatus);
    try {
      return TelemetryStatus.fromJson(answer);
    } on FormatException catch (error) {
      throw UnreadableAnswer('telemetry_status: ${error.message}');
    }
  }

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
