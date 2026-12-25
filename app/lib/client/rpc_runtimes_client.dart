import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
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

  @override
  Future<PinnedImage> pinImage(String reference) async {
    final reply = await _channel.ask(
      RpcMethod.pinImage,
      PinImageReply.fromJson,
      payload: PinImageRequest(reference: reference).toJson(),
    );
    return PinnedImage(reference: reply.reference, message: reply.message);
  }
}
