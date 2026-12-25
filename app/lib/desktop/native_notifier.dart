import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path/path.dart' as path;

import 'notice_text.dart';
import 'notifier.dart';
import 'shown_notices.dart';

/// The real notifications. Every line here calls the system, so no test can run it: it is left out of the coverage gate
/// (coverage-exclusions.json) and holds nothing that could be decided elsewhere.
final class NativeNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _shown = ShownNotices(DateTime.now().millisecondsSinceEpoch ~/ 1000);
  Future<void> _last = Future.value();

  /// One after the other, so that they come in order.
  @override
  Future<void> show(Notice notice) => _last = _last.then((_) => _guarded(notice));

  /// The plugin throws errors as well as exceptions, and where Linux has no session bus some of them reach nobody who
  /// waits. A system without notifications is no reason to stop, so all of them end here. What a click does is the app's
  /// own work, so it runs outside.
  Future<void> _guarded(Notice notice) {
    final onClick = Zone.current.bindUnaryCallbackGuarded(_shown.open);
    final done = Completer<void>();
    runZonedGuarded(
      () => unawaited(_show(notice, onClick).whenComplete(done.complete)),
      (error, _) => log('could not show a notification', name: 'kinhin', error: error),
    );
    return done.future;
  }

  Future<void> _show(Notice notice, void Function(String? id) onClick) async {
    // This sets it up once, or again after it failed.
    await _plugin.initialize(
      settings: _settings,
      onDidReceiveNotificationResponse: (response) => onClick(response.payload),
    );
    if (!await _isAllowed()) return;
    final body = notice.body.withoutControls;
    final id = _shown.add(notice);
    await _plugin.show(id: id, title: notice.title, body: await _readsMarkup() ? body.asMarkup : body, payload: '$id');
  }

  /// macOS asks the user the first time, and answers from memory after that. The other systems do not ask.
  Future<bool> _isAllowed() async {
    final mac = _plugin.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>();
    return mac == null || (await mac.requestPermissions(alert: true, sound: true) ?? false);
  }

  Future<bool> _readsMarkup() async {
    final linux = _plugin.resolvePlatformSpecificImplementation<LinuxFlutterLocalNotificationsPlugin>();
    return linux != null && (await linux.getCapabilities()).bodyMarkup;
  }

  static final _settings = InitializationSettings(
    // Asking for nothing here keeps macOS quiet until the first notification.
    macOS: const DarwinInitializationSettings(
      requestAlertPermission: false,
      requestSoundPermission: false,
      requestBadgePermission: false,
      defaultPresentBadge: false,
    ),
    linux: LinuxInitializationSettings(defaultActionName: 'Open', defaultIcon: AssetsLinuxIcon(_icon)),
    windows: WindowsInitializationSettings(
      appName: 'Kinhin',
      appUserModelId: 'com.RabinApps.kinhinApp',
      // Windows finds the app of a click by this. It must never change, and no other app may use it.
      guid: 'adbfc208-0978-4496-b4f8-ef64936a15b1',
      iconPath: path.joinAll([
        path.dirname(Platform.resolvedExecutable),
        'data',
        'flutter_assets',
        ..._icon.split('/'),
      ]),
    ),
  );

  static const _icon = 'assets/icons/app.png';
}
