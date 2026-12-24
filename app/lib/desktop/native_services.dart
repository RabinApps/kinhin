import 'native_login_item.dart';
import 'native_tray.dart';
import 'native_window.dart';
import 'system_services.dart';

/// What the app uses of the system it runs on.
SystemServices nativeServices() =>
    SystemServices(window: NativeWindow(), tray: NativeTray(), loginItem: nativeLoginItem());
