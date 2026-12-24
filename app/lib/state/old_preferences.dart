import 'dart:async';
import 'dart:io';

import 'app_log.dart';
import 'app_preferences.dart';
import 'preferences_store.dart';

/// Takes the launch mode of the SwiftUI app over into [store], once. [readLaunchMode] gives its name there.
///
/// The login item belongs to the app's bundle id, so there is nothing to take over for it. What the SwiftUI app stored
/// about starting the fleet goes into `config.yaml` before the first daemon is installed: `moveAutostart`.
Future<void> takeOldPreferences(
  PreferencesStore store,
  Future<String?> Function() readLaunchMode, {
  required AppLog log,
}) async {
  final values = store.read();
  if (values[AppPreferences.oldTakenKey] == true) return;
  try {
    // The app must open also when nobody answers.
    final name = await readLaunchMode().timeout(const Duration(seconds: 2));
    final mode = _modes[name];
    // What the user chose in this app is newer.
    if (mode != null) values.putIfAbsent(AppPreferences.launchModeKey, () => mode.name);
    store.write({...values, AppPreferences.oldTakenKey: true});
    if (mode != null) log.info('app', 'took over the launch mode $name');
  } on FileSystemException catch (error) {
    log.warn('app', 'could not store the old preferences: ${error.message}');
  } on Exception catch (error) {
    log.warn('app', 'could not read the old preferences, the next start tries again: $error');
  }
}

/// `LaunchMode` in the SwiftUI app, by its stored name.
const _modes = {
  'mainWindowAndMenuBar': LaunchMode.windowAndMenuBar,
  'mainWindowOnly': LaunchMode.windowOnly,
  'menuBarOnly': LaunchMode.menuBarOnly,
};
