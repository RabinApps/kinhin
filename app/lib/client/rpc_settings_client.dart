import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import 'settings_client.dart';

/// The Settings page of a daemon. It has only `telemetry_status` yet, and the app has no CLI in it yet.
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

  /// Every other method: they all return futures.
  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}
