import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/sandbox_status.dart';
import 'isolation_client.dart';
import 'rpc_ask.dart';

/// The sandbox of a daemon. A daemon that does not name `isolation_status` fails with [DaemonTooOld].
final class RpcIsolationClient implements IsolationClient {
  /// Creates a client that calls over [_channel].
  const RpcIsolationClient(this._channel);

  final RpcChannel _channel;

  /// The daemon says each time what it can do: another one may take its place.
  @override
  Future<SandboxStatus> sandbox() async {
    final known = (await _channel.ask(RpcMethod.ping, PingReply.fromJson)).capabilities ?? const [];
    if (!known.contains(RpcMethod.isolationStatus.raw)) throw const DaemonTooOld();
    return SandboxStatus(
      await _channel.ask(RpcMethod.isolationStatus, IsolationStatusReply.fromJson),
      canAllowOwnUser: known.contains(RpcMethod.allowOwnUserSandbox.raw),
    );
  }

  @override
  Future<void> allowOwnUser({required bool allowed}) => _channel.call(
    RpcMethod.allowOwnUserSandbox,
    payload: AllowOwnUserSandboxRequest(allowed: allowed).toJson(),
    // macOS gives an administrator five minutes to answer (docs/rpc-protocol.md), and only then the daemon does.
    deadline: const Duration(minutes: 6),
  );
}
