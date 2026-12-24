import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'i18n/translations.g.dart';
import 'rpc/support_directory.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Also follows the system when the user changes the language while the app runs.
  unawaited(LocaleSettings.useDeviceLocale());
  runApp(
    KinhinApp(
      client: chooseClient(
        os: HostOs.named(Platform.operatingSystem),
        environment: Platform.environment,
        workingDirectory: Directory.current.path,
        allowDemo: kDebugMode,
      ),
    ),
  );
}
