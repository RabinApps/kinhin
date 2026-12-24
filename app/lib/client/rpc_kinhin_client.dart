import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import 'kinhin_client.dart';

/// The client that talks to a daemon.
final class RpcKinhinClient implements KinhinClient {
  /// Creates a client that calls over [_channel].
  const RpcKinhinClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<FleetStatus> status({required bool includeUsage}) async {
    final answer = await _channel.call(RpcMethod.status, payload: StatusRequest(includeUsage: includeUsage).toJson());
    try {
      return FleetStatus.fromJson(answer);
    } on FormatException catch (error) {
      throw UnreadableAnswer('status: ${error.message}');
    }
  }

  @override
  Future<void> start() => _channel.call(RpcMethod.start);

  @override
  Future<void> stop() => _channel.call(RpcMethod.stop);

  @override
  Future<void> pause() => _channel.call(RpcMethod.pause);

  @override
  Future<void> resume() => _channel.call(RpcMethod.resume);

  @override
  Future<void> deleteVm(String id) => _channel.call(RpcMethod.deleteVm, payload: VmDeleteRequest(id: id).toJson());

  @override
  Future<void> pinQueuedJob(String id) =>
      _channel.call(RpcMethod.pinQueuedJob, payload: QueuedJobRequest(id: id).toJson());

  @override
  Future<void> unpinQueuedJob(String id) =>
      _channel.call(RpcMethod.unpinQueuedJob, payload: QueuedJobRequest(id: id).toJson());
}
