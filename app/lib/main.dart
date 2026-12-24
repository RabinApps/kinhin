import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'desktop/native_services.dart';
import 'desktop/only_copy.dart';
import 'desktop/system_services.dart';
import 'i18n/translations.g.dart';
import 'rpc/support_directory.dart';
import 'state/preferences_store.dart';

/// Runs the app. A test makes its own services with [makeServices], because it cannot load the system's.
/// When another [copy] runs already, this one goes with [leave].
Future<void> main({
  SystemServices Function() makeServices = nativeServices,
  OnlyCopy? copy,
  void Function(int) leave = exit,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Also follows the system when the user changes the language while the app runs.
  unawaited(LocaleSettings.useDeviceLocale());
  final os = HostOs.named(Platform.operatingSystem);
  final environment = Platform.environment;
  final workingDirectory = Directory.current.path;
  final directory = Directory(supportDirectory(os: os, environment: environment, workingDirectory: workingDirectory));
  final services = makeServices();
  if (!await (copy ?? OnlyCopy(directory)).claim(onOpen: () => services.window?.open())) return leave(0);
  runApp(
    KinhinApp(
      client: chooseClient(os: os, environment: environment, workingDirectory: workingDirectory, allowDemo: kDebugMode),
      services: services,
      preferences: FilePreferencesStore(directory),
    ),
  );
}
