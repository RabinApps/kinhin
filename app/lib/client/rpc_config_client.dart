import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'config_client.dart';
import 'rpc_ask.dart';

/// `config.yaml` of a daemon. An older one gives the text without the settings, or cannot change the file: then the
/// [ConfigFile] says so.
final class RpcConfigClient implements ConfigClient {
  /// Creates a client that calls over [_channel].
  const RpcConfigClient(this._channel);

  final RpcChannel _channel;

  @override
  Future<ConfigFile> read() async => _file(await _channel.ask(RpcMethod.configGet, ConfigReply.fromJson));

  Future<ConfigFile> _file(ConfigReply reply) async => ConfigFile(
    path: reply.path,
    text: reply.text,
    revision: reply.revision,
    config: reply.config,
    problem: reply.problem,
    masked: reply.masked,
    // The settings came after `config_edit`. A file that does not load has none, so there only the daemon can tell.
    editable: reply.config != null || (reply.problem != null && await _canEdit()),
  );

  Future<bool> _canEdit() async {
    final reply = await _channel.ask(RpcMethod.ping, PingReply.fromJson);
    return reply.capabilities?.contains(RpcMethod.configEdit.raw) ?? false;
  }

  @override
  Future<ConfigValidation> validate(String text) => _channel.ask(
    RpcMethod.configValidate,
    ConfigValidation.fromJson,
    payload: ConfigValidateRequest(text: text).toJson(),
  );

  @override
  Future<SavedConfig> edit(String revision, List<ConfigEdit> edits) =>
      _change(ConfigEditRequest(revision: revision, edits: [for (final edit in edits) _request(edit)]));

  @override
  Future<SavedConfig> replace(String revision, String text) =>
      _change(ConfigEditRequest(revision: revision, text: text));

  @override
  Future<void> reload() async => await _channel.call(RpcMethod.reloadConfig);

  Future<SavedConfig> _change(ConfigEditRequest request) async {
    final reply = await _channel.ask(
      RpcMethod.configEdit,
      ConfigEditReply.fromJson,
      // Down to plain values, as the channel sends them.
      payload: jsonDecode(jsonEncode(request)),
    );
    if (reply.outcome == ConfigEditReplyOutcome.conflict) throw const ConfigChanged();
    return SavedConfig(
      await _file(reply.config),
      isChanged: reply.outcome == ConfigEditReplyOutcome.saved,
      reloadProblem: reply.reloadProblem,
    );
  }

  static ConfigEditRequestEdit _request(ConfigEdit edit) => switch (edit) {
    SetValues(:final values) => ConfigEditRequestEdit(action: ConfigEditRequestEditAction.set, values: _values(values)),
    AddEntry(:final list, :final name, :final values) => ConfigEditRequestEdit(
      action: ConfigEditRequestEditAction.add,
      list: list,
      name: name,
      values: _values(values),
    ),
    UpdateEntry(:final list, :final name, :final newName, :final values) => ConfigEditRequestEdit(
      action: ConfigEditRequestEditAction.update,
      list: list,
      name: name,
      newName: newName,
      values: _values(values),
    ),
    RemoveEntry(:final list, :final name) => ConfigEditRequestEdit(
      action: ConfigEditRequestEditAction.remove,
      list: list,
      name: name,
    ),
  };

  static List<ConfigEditRequestEditValue> _values(Map<String, Object?> values) => [
    for (final MapEntry(:key, :value) in values.entries)
      switch (value) {
        null => ConfigEditRequestEditValue(key: key),
        final bool flag => ConfigEditRequestEditValue(key: key, flag: flag),
        final int number => ConfigEditRequestEditValue(key: key, number: number),
        final String text => ConfigEditRequestEditValue(key: key, text: text),
        final List<String> list => ConfigEditRequestEditValue(key: key, list: list),
        final Map<String, double> shares => ConfigEditRequestEditValue(key: key, shares: shares),
        _ => throw ArgumentError.value(value, key, 'not a value that config_edit takes'),
      },
  ];
}
