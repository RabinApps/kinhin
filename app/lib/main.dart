import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'desktop/native_services.dart';
import 'desktop/system_services.dart';
import 'i18n/translations.g.dart';
import 'rpc/support_directory.dart';
import 'state/preferences_store.dart';

/// Runs the app. A test makes its own services with [makeServices], because it cannot load the system's.
void main({SystemServices Function() makeServices = nativeServices}) {
  WidgetsFlutterBinding.ensureInitialized();
  // Also follows the system when the user changes the language while the app runs.
  unawaited(LocaleSettings.useDeviceLocale());
  final os = HostOs.named(Platform.operatingSystem);
  final environment = Platform.environment;
  final workingDirectory = Directory.current.path;
  runApp(
    KinhinApp(
      client: chooseClient(os: os, environment: environment, workingDirectory: workingDirectory, allowDemo: kDebugMode),
      services: makeServices(),
      preferences: FilePreferencesStore(
        Directory(supportDirectory(os: os, environment: environment, workingDirectory: workingDirectory)),
      ),
    ),
  );
}
