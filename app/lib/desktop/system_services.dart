import 'app_intents.dart';
import 'app_menu.dart';
import 'app_restart.dart';
import 'app_window.dart';
import 'keep_awake.dart';
import 'login_item.dart';
import 'notifier.dart';
import 'old_preferences.dart';
import 'tray.dart';
import 'updater.dart';

/// What the app uses of the system besides its window's content. A part that is null is not there, and the app does
/// without it.
final class SystemServices {
  /// Creates the services.
  const SystemServices({
    this.window,
    this.intents,
    this.menu,
    this.tray,
    this.notifier,
    this.keepAwake,
    this.loginItem,
    this.updater,
    this.restart,
    this.oldPreferences,
  });

  /// The window.
  final AppWindow? window;

  /// The actions in Shortcuts and Siri of macOS.
  final AppIntents? intents;

  /// The app's menus in the menu bar of macOS.
  final AppMenu? menu;

  /// The menu bar or tray.
  final Tray? tray;

  /// Notifications.
  final Notifier? notifier;

  /// Keeps the machine awake.
  final KeepAwake? keepAwake;

  /// Opens the app at login.
  final LoginItem? loginItem;

  /// Updates the app.
  final Updater? updater;

  /// Starts the app again after an update. Sparkle does that itself on macOS.
  final AppRestart? restart;

  /// What the SwiftUI app stored (macOS only).
  final OldPreferences? oldPreferences;
}
