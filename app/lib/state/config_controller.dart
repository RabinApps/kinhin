import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/config_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'live_controller.dart';

/// `config.yaml`, shared by every page that shows or changes a setting.
final class ConfigController extends LiveController<ConfigFile> {
  /// Creates the controller of the file behind [_client]. A saved change can also change what the [_others] know: the
  /// daemon may have built a new fleet for it.
  ConfigController(this._client, [this._others = const []]);

  final ConfigClient _client;
  final List<LiveController<Object>> _others;
  String? _reloadProblem;

  @override
  Future<ConfigFile> fetch() => _client.read();

  @override
  bool get answersInPart => value?.lacksSettings ?? false;

  /// Why the fleet does not use the file as it is: it does not load, or the fleet could not take over the last change that
  /// was saved here. Null when it uses it, as far as is known.
  String? get notInUse => value?.problem ?? _reloadProblem;

  /// Why the last change that was saved is not in use; null once a later one is.
  String? get reloadProblem => _reloadProblem;

  /// Forgets the [reloadProblem], because the fleet began again with the file as it is.
  void fleetBeganAgain() {
    if (_reloadProblem == null) return;
    _reloadProblem = null;
    notify();
  }

  /// Makes [edits] to the file as it was last read. When someone else changed it since, this throws `ConfigChanged` and
  /// reads the file again; what the user typed is still theirs to apply.
  Future<void> edit(List<ConfigEdit> edits) => _save(#edit, () => _client.edit(value!.revision, edits));

  /// Replaces the text of the file, which was read at [revision]. A file that is not [ConfigFile.editable] stays as it
  /// is, and this throws [DaemonTooOld].
  Future<void> replace(String revision, String text) => _save(#replace, () {
    if (!value!.editable) throw const DaemonTooOld();
    return _client.replace(revision, text);
  });

  /// Whether [reload] is under way.
  bool get isReloading => pending == #reload;

  /// Has the fleet use the file as it is, after somebody changed it outside the app.
  Future<void> reload() => act(#reload, () async {
    await _client.reload();
    _reloadProblem = null;
    unawaited(Future.wait([for (final other in _others) other.refresh()]));
  });

  Future<void> _save(Object action, Future<SavedConfig> Function() save) => act(action, () async {
    final saved = await save();
    if (!saved.isChanged) return;
    _reloadProblem = saved.reloadProblem;
    unawaited(Future.wait([for (final other in _others) other.refresh()]));
  });

  /// Whether [text] would load, and what to know about it. Null when nobody can say: a text with a hidden value is not
  /// the text of the file, and only [replace] puts the value back.
  Future<ConfigValidation?> validate(String text) async =>
      text.contains(ConfigFile.mask) ? null : await _client.validate(text);
}
