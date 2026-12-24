import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/window_place.dart';
import 'preferences_store.dart';
import 'shell_model.dart';

/// What the app shows of itself.
enum LaunchMode {
  /// A window and the item in the menu bar.
  windowAndMenuBar,

  /// Only a window; closing it quits the app.
  windowOnly,

  /// Only the item in the menu bar, until the user opens the window.
  menuBarOnly,
}

/// Which releases the app offers as updates.
enum UpdateChannel {
  /// Finished releases.
  stable,

  /// Releases to try, too.
  beta,
}

/// The app's own settings. The daemon has no part in them, so they are not in `config.yaml`.
///
/// A value that this version does not know reads as the default, and stays in the store until it is changed.
final class AppPreferences extends ChangeNotifier {
  /// Reads the preferences from [_store].
  AppPreferences(this._store) : _values = _store.read();

  final PreferencesStore _store;
  final Map<String, Object?> _values;
  String? _problem;

  /// Why the last change could not be saved, in the system's words; null when it was. The change holds until the app
  /// quits.
  String? get problem => _problem;

  /// What the app shows of itself.
  LaunchMode get launchMode => _named(LaunchMode.values, 'launchMode') ?? LaunchMode.windowAndMenuBar;
  set launchMode(LaunchMode mode) => _set('launchMode', mode.name);

  /// Whether the system opens the app at login.
  bool get launchAtLogin => _values['launchAtLogin'] == true;
  set launchAtLogin(bool launch) => _set('launchAtLogin', launch);

  /// Which releases it offers.
  UpdateChannel get updateChannel => _named(UpdateChannel.values, 'updateChannel') ?? UpdateChannel.stable;
  set updateChannel(UpdateChannel channel) => _set('updateChannel', channel.name);

  /// The code of the language the user chose, such as `de`; null for the system's.
  String? get language => switch (_values['language']) {
    final String code => code,
    _ => null,
  };
  set language(String? code) => _set('language', code);

  /// The page that was open last.
  Section get lastSection => _named(Section.values, 'lastSection') ?? Section.fleet;
  set lastSection(Section section) => _set('lastSection', section.name);

  /// Whether the user folded the sidebar to its icons.
  bool get sidebarFolded => _values['sidebarFolded'] == true;
  set sidebarFolded(bool folded) => _set('sidebarFolded', folded);

  /// Where the window was; null when it never moved.
  WindowPlace? get windowPlace => WindowPlace.fromJson(_values['window']);
  set windowPlace(WindowPlace? place) => _set('window', place?.toJson());

  /// Forgets everything, as if the app had never run.
  void reset() {
    _values.clear();
    _save();
  }

  T? _named<T extends Enum>(List<T> values, String key) => values.asNameMap()[_values[key]];

  void _set(String key, Object? value) {
    if (_values[key] == value) return;
    value == null ? _values.remove(key) : _values[key] = value;
    _save();
  }

  void _save() {
    try {
      _store.write(_values);
      _problem = null;
    } on FileSystemException catch (error) {
      _problem = error.osError?.message ?? error.message;
    }
    notifyListeners();
  }
}
