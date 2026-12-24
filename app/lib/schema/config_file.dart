import 'package:kinhin_schema/kinhin_schema.dart';

/// `config.yaml` as the daemon read it.
final class ConfigFile {
  /// Creates the answer.
  const ConfigFile({
    required this.path,
    required this.text,
    required this.revision,
    this.config,
    this.problem,
    this.masked = false,
    this.editable = true,
  }) : assert(config == null || problem == null, 'a file that loads has no problem');

  /// Where it is on the daemon's machine.
  final String path;

  /// Its text, for the editor. It is not the whole truth when it is [masked].
  final String text;

  /// Changes with every change of the file. An edit names the one it was made for.
  final String revision;

  /// The settings; null when the file does not load, or when the daemon [lacksSettings].
  final Config? config;

  /// Why the file does not load, in the daemon's words.
  final String? problem;

  /// Whether the daemon hid something in [text] that gives access, such as the address of a webhook.
  final bool masked;

  /// Whether the daemon can change the file.
  final bool editable;

  /// Whether the daemon is too old to say what the settings are, although the file loads.
  bool get lacksSettings => config == null && problem == null;

  /// Whether a text made from [text] can become the file. Saving a [masked] one would destroy what it hides.
  bool get replaceable => editable && !masked;
}

/// One change to `config.yaml`. The daemon makes it line by line, so comments and order survive.
///
/// [path] leads to the value, with the names of the file: `['docker', 'min_idle']`, or `['accounts', 0, 'scope']` for an
/// entry of a list. An index one past the end adds an entry.
sealed class ConfigEdit {
  const ConfigEdit(this.path);

  /// Names and list indexes.
  final List<Object> path;
}

/// Writes a value: text, a number, a bool, or a list or map of them.
final class SetValue extends ConfigEdit {
  /// Creates the edit.
  const SetValue(super.path, this.value);

  /// What to write.
  final Object value;
}

/// Removes a key or a list entry, so that the default applies again. No error when it is not there.
final class RemoveValue extends ConfigEdit {
  /// Creates the edit.
  const RemoveValue(super.path);
}
