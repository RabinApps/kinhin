import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import 'rpc_ask.dart';
import 'toolchains_client.dart';

/// The toolchains of a daemon's repositories.
final class RpcToolchainsClient implements ToolchainsClient {
  /// Creates a client that calls over [_channel].
  const RpcToolchainsClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<ToolchainsOverviewReply> overview() =>
      _channel.ask(RpcMethod.toolchainsOverview, ToolchainsOverviewReply.fromJson);

  @override
  Future<List<ToolchainsInspection>> inspectRepos() async {
    final reply = await _channel.ask(
      RpcMethod.toolchainsInspect,
      ToolchainsInspectReply.fromJson,
      payload: const ToolchainsInspectRequest().toJson(),
      // The daemon asks the forges for at most 100 seconds (docs/rpc-protocol.md).
      deadline: const Duration(minutes: 2),
    );
    return reply.repos;
  }
}
