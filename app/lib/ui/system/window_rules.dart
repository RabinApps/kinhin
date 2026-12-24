import '../../state/app_preferences.dart';

/// Whether the window opens when the app starts. It also does where the user could not open it later.
bool opensAtLaunch(LaunchMode mode, {required bool canComeBack}) => mode != LaunchMode.menuBarOnly || !canComeBack;

/// Whether closing the window only hides it. Otherwise it ends the app, which nobody could reach any more.
bool hidesOnClose(LaunchMode mode, {required bool canComeBack}) => mode != LaunchMode.windowOnly && canComeBack;

/// Whether the app is in the Dock of macOS. The same as `activationPolicy` in the Swift app.
bool isInDock(LaunchMode mode, {required bool isOpen}) => isOpen || mode != LaunchMode.menuBarOnly;
