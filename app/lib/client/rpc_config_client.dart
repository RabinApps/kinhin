import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'config_client.dart';
import 'rpc_ask.dart';

/// `config.yaml` of a daemon. No daemon has the settings in its answer yet, nor methods that change the file:
/// a [ConfigFile] from here has no settings and is not editable.
final class RpcConfigClient implements ConfigClient {
  /// Creates a client that calls over [_channel].
  const RpcConfigClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<ConfigFile> read() async {
    final reply = await _channel.ask(RpcMethod.configGet, ConfigReply.fromJson);
    return ConfigFile(
      path: reply.path,
      text: reply.text,
      revision: reply.revision,
      problem: reply.problem,
      masked: reply.masked,
      editable: false,
    );
  }

  @override
  Future<ConfigValidation> validate(String text) => _channel.ask(
    RpcMethod.configValidate,
    ConfigValidation.fromJson,
    payload: ConfigValidateRequest(text: text).toJson(),
  );

  @override
  Future<ConfigFile> edit(String revision, List<ConfigEdit> edits) async => throw const DaemonTooOld();

  @override
  Future<ConfigFile> replace(String revision, String text) async => throw const DaemonTooOld();
}
