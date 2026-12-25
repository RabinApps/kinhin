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

/// The app's own settings. The daemon has no part in them, so they are not in `config.yaml`.
///
/// A value that this version does not know reads as the default, and stays in the store until it is changed.
final class AppPreferences extends ChangeNotifier {
  /// Reads the preferences from [_store].
  AppPreferences(this._store) : _values = _store.read();

  /// Where the [launchMode] is stored, by its name.
  static const launchModeKey = 'launchMode';

  /// Whether the preferences of the SwiftUI app were taken over.
  static const oldTakenKey = 'oldPreferencesTaken';

  static const _autostartKey = 'autostartMoved';

  final PreferencesStore _store;
  final Map<String, Object?> _values;
  String? _problem;

  /// Why the last change could not be saved, in the system's words; null when it was. The change holds until the app
  /// quits.
  String? get problem => _problem;

  /// What the app shows of itself.
  LaunchMode get launchMode => _named(LaunchMode.values, launchModeKey) ?? LaunchMode.windowAndMenuBar;
  set launchMode(LaunchMode mode) => _set(launchModeKey, mode.name);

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

  /// Whether what the SwiftUI app stored about starting the fleet is in `config.yaml`.
  bool get autostartMoved => _values[_autostartKey] == true;
  set autostartMoved(bool moved) => _set(_autostartKey, moved);

  /// Whether the user began the setup and has not finished it.
  bool get isSettingUp => _values['settingUp'] == true;
  set isSettingUp(bool on) => _set('settingUp', on ? true : null);

  /// Whether the app looks for updates once a day. On macOS Sparkle has this choice, and stores it itself.
  bool get checksForUpdates => _values['checksForUpdates'] != false;
  set checksForUpdates(bool on) => _set('checksForUpdates', on ? null : false);

  /// When it was last found out whether there is an update; null when never. Not on macOS either.
  DateTime? get lastUpdateCheck => switch (_values['lastUpdateCheck']) {
    final String time => DateTime.tryParse(time)?.toLocal(),
    _ => null,
  };
  set lastUpdateCheck(DateTime? time) => _set('lastUpdateCheck', time?.toUtc().toIso8601String());

  /// The release that the user already knows of.
  String? get announcedUpdate => switch (_values['announcedUpdate']) {
    final String version => version,
    _ => null,
  };
  set announcedUpdate(String? version) => _set('announcedUpdate', version);

  /// Where the window was; null when it never moved.
  WindowPlace? get windowPlace => WindowPlace.fromJson(_values['window']);
  set windowPlace(WindowPlace? place) => _set('window', place?.toJson());

  /// Called after a [reset], to undo what the app itself set up in the system.
  void Function()? onReset;

  /// Forgets everything, as if the app had never run. The SwiftUI app's preferences do not come back either.
  void reset() {
    _values.removeWhere((key, _) => key != oldTakenKey && key != _autostartKey);
    _save();
    onReset?.call();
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
