import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';

/// Reads and changes `config.yaml`. Only the daemon touches the file.
abstract interface class ConfigClient {
  /// The file as it is now.
  Future<ConfigFile> read();

  /// Makes all [edits], or none. Throws `ConfigChanged` when the file is no longer at [revision], and `DaemonRefused`
  /// when the result would not load. The fleet restarts if it has to.
  Future<ConfigFile> edit(String revision, List<ConfigEdit> edits);

  /// Whether [text] would load as the file, and what to know about it.
  Future<ConfigValidation> validate(String text);

  /// Replaces the whole file, which must be [ConfigFile.replaceable]. Fails like [edit].
  Future<ConfigFile> replace(String revision, String text);
}
