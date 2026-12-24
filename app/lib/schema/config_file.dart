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
  });

  /// Where it is on the daemon's machine.
  final String path;

  /// Its text, for the editor. Where it is [masked] it has the [mask], which the daemon puts right when the text comes back.
  final String text;

  /// Changes with every change of the file. An edit names the one it was made for.
  final String revision;

  /// The settings; null when the file cannot be read as settings, or when the daemon [lacksSettings]. A file that the
  /// daemon refuses for its [problem] can have them all the same.
  final Config? config;

  /// Why the daemon does not use the file, in its words.
  final String? problem;

  /// Whether the daemon hid something in [text] that gives access, such as the address of a webhook.
  final bool masked;

  /// Whether the daemon can change the file.
  final bool editable;

  /// Whether the daemon is too old to say what the settings are, although the file loads.
  bool get lacksSettings => config == null && problem == null;

  /// Whether there is no file yet. An edit makes the first one.
  bool get isMissing => revision == _none;

  /// The settings to go on from: those of the file, or of an empty one where none [isMissing]. Null when there is a file
  /// that cannot be read.
  Config? get draft => config ?? (isMissing && problem != null ? const Config() : null);

  /// The revision of a file that is not there.
  static const _none = 'none';

  /// What the daemon writes in the place of a secret, in [text] and in [config].
  static const mask = '[REDACTED]';
}

/// What came of a change that the daemon accepted.
final class SavedConfig {
  /// Creates the answer.
  const SavedConfig(this.file, {this.isChanged = true, this.reloadProblem});

  /// The file as it is now.
  final ConfigFile file;

  /// Whether something was written. The file may have said it already.
  final bool isChanged;

  /// Why the fleet goes on with the config it had, although the new one was saved; null when it uses the new one.
  final String? reloadProblem;
}

/// A list of `config.yaml` whose entries have names. The name of a route is its pattern.
typedef ConfigList = ConfigEditRequestEditList;

/// One change to `config.yaml`, in the daemon's words (docs/rpc-protocol.md, "Editing the config"). The daemon changes
/// only the lines that it is about, so comments and order survive.
///
/// The values are by key, with dots between the levels: `docker.min_idle`. A value is a bool, a whole number, text, a list
/// of texts, or shares by name. Null removes the key, so that its default applies again. An entry of a list is
/// named and never counted: its place may be another one by now.
sealed class ConfigEdit {
  const ConfigEdit();
}

/// Sets keys from the top level of the file. A runtime that is switched on for the first time gets the usual values.
final class SetValues extends ConfigEdit {
  /// Creates the edit.
  const SetValues(this.values);

  /// The keys and what they become.
  final Map<String, Object?> values;
}

/// Adds an entry at the end of a list.
final class AddEntry extends ConfigEdit {
  /// Creates the edit.
  const AddEntry(this.list, this.name, [this.values = const {}]);

  /// The list.
  final ConfigList list;

  /// The name of the entry, which no other one has.
  final String name;

  /// Its keys. A null says nothing here.
  final Map<String, Object?> values;
}

/// Changes an entry of a list. What [values] do not name stays.
final class UpdateEntry extends ConfigEdit {
  /// Creates the edit.
  const UpdateEntry(this.list, this.name, this.values, {this.newName});

  /// The list.
  final ConfigList list;

  /// The name that the entry has.
  final String name;

  /// The keys and what they become.
  final Map<String, Object?> values;

  /// The name it gets; null to keep the one it has.
  final String? newName;
}

/// Removes an entry from a list, and the list with its last entry.
final class RemoveEntry extends ConfigEdit {
  /// Creates the edit.
  const RemoveEntry(this.list, this.name);

  /// The list.
  final ConfigList list;

  /// The name of the entry.
  final String name;
}
