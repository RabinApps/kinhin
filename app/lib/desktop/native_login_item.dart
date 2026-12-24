import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import 'login_item.dart';
import 'mac_login_item.dart';
import 'xdg_login_item.dart';

/// The login items of this system. Only the installed app can be one: a debug build would open instead of it.
///
/// This and [_WindowsLoginItem] only call the system, so they are left out of the coverage gate
/// (coverage-exclusions.json).
LoginItem nativeLoginItem() {
  if (Platform.isWindows) return _WindowsLoginItem();
  // macOS has the list for an app itself since 13.
  if (Platform.isMacOS) return MacLoginItem(isSupported: kReleaseMode && native.LaunchAtLogin.isSupported());
  final item = XdgLoginItem.of(
    Platform.environment,
    executable: Platform.resolvedExecutable,
    isSupported: kReleaseMode,
  );
  // A file that cannot be written stays as it was, and the desktop skips it.
  if (item.isSupported) item.follow().ignore();
  return item;
}

/// The Run key of the registry.
final class _WindowsLoginItem implements LoginItem {
  _WindowsLoginItem() {
    // The key has the path of the app, which may have moved since. This is a no to what the user turned off in Task
    // Manager, because that is not enabled.
    if (isSupported && _item!.isEnabled) _item.enable();
  }

  // The app's id, as on Linux.
  final _item = native.LaunchAtLogin.createWithIdAndDisplayName('com.RabinApps.kinhin_app', 'kinhin');

  @override
  bool get isSupported => kReleaseMode && _item != null;

  @override
  Future<LoginItemState> state() async => LoginItemState.from(_item!.isEnabled);

  @override
  Future<void> turn({required bool on}) async {
    // nativeapi does not say why.
    if (!(on ? _item!.enable() : _item!.disable())) throw const LoginItemRefused('HKCU\\…\\CurrentVersion\\Run');
  }
}
