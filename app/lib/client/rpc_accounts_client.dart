import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import 'accounts_client.dart';
import 'rpc_ask.dart';

/// The tokens of a daemon, and what its machine has to run jobs on. An older daemon has none of these methods.
final class RpcAccountsClient implements AccountsClient {
  /// Creates a client that calls over [_channel].
  const RpcAccountsClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<List<StoredCredential>> credentialStatus() async =>
      (await _channel.ask(RpcMethod.credentialStatus, CredentialStatusReply.fromJson)).credentials;

  @override
  Future<String?> setCredential(ForgeId forge, String name, String token) async => (await _channel.ask(
    RpcMethod.credentialSet,
    CredentialSetReply.fromJson,
    payload: CredentialSetRequest(forge: forge, name: name, token: token).toJson(),
  )).problem;

  @override
  Future<void> deleteCredential(ForgeId forge, String name) => _channel.call(
    RpcMethod.credentialDelete,
    payload: CredentialDeleteRequest(forge: forge, name: name).toJson(),
  );

  @override
  Future<ForgeProbeReply> probeForge(ForgeProbeRequest request) =>
      _channel.ask(RpcMethod.forgeProbe, ForgeProbeReply.fromJson, payload: request.toJson());

  @override
  Future<SetupStatusReply> setupStatus() => _channel.ask(RpcMethod.setupStatus, SetupStatusReply.fromJson);
}
