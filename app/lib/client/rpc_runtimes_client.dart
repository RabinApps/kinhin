import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/runtimes_status.dart';
import 'rpc_ask.dart';
import 'runtimes_client.dart';

/// The tools of a daemon's machine.
final class RpcRuntimesClient implements RuntimesClient {
  /// Creates a client that calls over [_channel].
  const RpcRuntimesClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<RuntimesStatus> runtimesStatus() async =>
      RuntimesStatus.of(await _channel.ask(RpcMethod.runtimesStatus, RuntimesStatusReply.fromJson));

  /// No daemon can do this yet. The service and the images of Tart are a Mac's.
  @override
  Future<void> startContainerService() async => throw const DaemonTooOld();

  /// No daemon can do this yet, as [startContainerService].
  @override
  Future<PinnedImage> pinImage(String reference) async => throw const DaemonTooOld();
}
