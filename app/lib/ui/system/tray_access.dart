import '../../desktop/tray.dart';

/// Whether the user can get at the app through [tray]. A desktop that gives no answer, or a broken one, shows no item:
/// a window too many is better than an app that nobody can reach.
Future<bool> canReachTray(Tray? tray) async {
  if (tray == null) return false;
  try {
    return await tray.isReachable().timeout(const Duration(seconds: 2));
  } on Object {
    // The D-Bus package throws a String for an address that it does not know.
    return false;
  }
}
