import 'dart:io';

import 'app_restart.dart';
import 'channel_app_intents.dart';
import 'channel_app_menu.dart';
import 'channel_old_preferences.dart';
import 'channel_updater.dart';
import 'keep_awake.dart';
import 'native_login_item.dart';
import 'native_notifier.dart';
import 'native_tray.dart';
import 'native_window.dart';
import 'process_keep_awake.dart';
import 'system_services.dart';
import 'windows_keep_awake.dart';

/// What the app uses of the system it runs on.
SystemServices nativeServices() => SystemServices(
  window: NativeWindow(),
  intents: Platform.isMacOS ? const ChannelAppIntents() : null,
  menu: Platform.isMacOS ? ChannelAppMenu() : null,
  tray: NativeTray(),
  notifier: NativeNotifier(),
  keepAwake: _keepAwake(),
  loginItem: nativeLoginItem(),
  updater: Platform.isMacOS ? const ChannelUpdater() : null,
  restart: Platform.isMacOS ? null : ProcessAppRestart(Platform.resolvedExecutable, pid),
  oldPreferences: Platform.isMacOS ? const ChannelOldPreferences() : null,
);

KeepAwake _keepAwake() {
  if (Platform.isWindows) return WindowsKeepAwake();
  return ProcessKeepAwake(Platform.isMacOS ? (_) => caffeinate(pid) : systemdInhibit);
}
