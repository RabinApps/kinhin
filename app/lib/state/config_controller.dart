import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/config_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'live_controller.dart';

/// `config.yaml`, shared by every page that shows or changes a setting.
final class ConfigController extends LiveController<ConfigFile> {
  /// Creates the controller of the file behind [_client].
  ConfigController(this._client);

  final ConfigClient _client;

  @override
  Future<ConfigFile> fetch() => _client.read();

  @override
  bool get answersInPart => value?.lacksSettings ?? false;

  /// Makes [edits] to the file as it was last read. When someone else changed it since, this throws `ConfigChanged` and
  /// reads the file again; what the user typed is still theirs to apply.
  Future<void> edit(List<ConfigEdit> edits) => act(#edit, () => _client.edit(value!.revision, edits));

  /// Replaces the text of the file, which was read at [revision]. A file that is not [ConfigFile.replaceable] stays as it
  /// is, and this throws [DaemonTooOld].
  Future<void> replace(String revision, String text) => act(#replace, () async {
    if (!value!.replaceable) throw const DaemonTooOld();
    await _client.replace(revision, text);
  });

  /// Whether [text] would load, and what to know about it.
  Future<ConfigValidation> validate(String text) => _client.validate(text);
}
