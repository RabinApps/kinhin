import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';

/// Reads and changes `config.yaml`. Only the daemon touches the file.
abstract interface class ConfigClient {
  /// The file as it is now.
  Future<ConfigFile> read();

  /// Makes all [edits], or none, and has the fleet use the result. Throws `ConfigChanged` when the file is no longer at
  /// [revision], and `DaemonRefused` when an edit cannot be made or the result would not load.
  Future<SavedConfig> edit(String revision, List<ConfigEdit> edits);

  /// Whether [text] would load as the file, and what to know about it. Not for a text with [ConfigFile.mask]: only
  /// [replace] puts the hidden values back.
  Future<ConfigValidation> validate(String text);

  /// Replaces the whole file, which must be [ConfigFile.editable]. What is hidden in [text] stays as it is in the file.
  /// Fails like [edit].
  Future<SavedConfig> replace(String revision, String text);

  /// Has the fleet use the file as it is now, also after somebody else changed it. Jobs that run go on. Throws
  /// `DaemonRefused` when the fleet cannot take it; it keeps the settings from before then.
  Future<void> reload();
}
