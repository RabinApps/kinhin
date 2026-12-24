import 'dart:io';

import 'channel_app_menu.dart';
import 'native_tray.dart';
import 'native_window.dart';
import 'system_services.dart';

/// What the app uses of the system it runs on.
SystemServices nativeServices() =>
    SystemServices(window: NativeWindow(), menu: Platform.isMacOS ? ChannelAppMenu() : null, tray: NativeTray());
