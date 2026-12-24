import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'desktop/native_tray.dart';
import 'desktop/tray.dart';
import 'i18n/translations.g.dart';
import 'rpc/support_directory.dart';
import 'state/preferences_store.dart';

/// Runs the app. A test makes its own tray with [makeTray], because it has no menu bar.
void main({Tray Function() makeTray = NativeTray.new}) {
  WidgetsFlutterBinding.ensureInitialized();
  // Also follows the system when the user changes the language while the app runs.
  unawaited(LocaleSettings.useDeviceLocale());
  final os = HostOs.named(Platform.operatingSystem);
  final environment = Platform.environment;
  final workingDirectory = Directory.current.path;
  runApp(
    KinhinApp(
      client: chooseClient(os: os, environment: environment, workingDirectory: workingDirectory, allowDemo: kDebugMode),
      tray: makeTray(),
      preferences: FilePreferencesStore(
        Directory(supportDirectory(os: os, environment: environment, workingDirectory: workingDirectory)),
      ),
    ),
  );
}
