import '../client/config_client.dart';
import '../schema/config_file.dart';
import 'live_controller.dart';

/// `config.yaml`, shared by every page that shows or changes a setting.
final class ConfigController extends LiveController<ConfigFile> {
  /// Creates the controller of the file behind [_client].
  ConfigController(this._client);

  final ConfigClient _client;

  @override
  Future<ConfigFile> fetch() => _client.read();

  /// Makes [edits] to the file as it was last read. When someone else changed it since, this throws `ConfigChanged` and
  /// reads the file again; what the user typed is still theirs to apply.
  Future<void> edit(List<ConfigEdit> edits) => act(#edit, () => _client.edit(value!.revision, edits));

  /// Replaces the text of the file, which was read at [revision].
  Future<void> replace(String revision, String text) => act(#replace, () => _client.replace(revision, text));

  /// Why [text] would not load; null when it would.
  Future<String?> validate(String text) => _client.validate(text);
}
