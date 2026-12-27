import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'client/local_daemon.dart';
import 'client/rpc_kinhin_client.dart';
import 'desktop/native_services.dart';
import 'desktop/only_copy.dart';
import 'desktop/process_cli.dart';
import 'desktop/system_services.dart';
import 'i18n/translations.g.dart';
import 'rpc/daemon_channel.dart';
import 'rpc/support_directory.dart';
import 'state/app_log.dart';
import 'state/failure_record.dart';
import 'state/log_file.dart';
import 'state/old_preferences.dart';
import 'state/preferences_store.dart';
import 'ui/system/failure_host.dart';

/// Runs the app. A test makes its own services with [makeServices], because it cannot load the system's.
/// When another copy runs already ([makeCopy]), this one goes with [leave]. The [environment] says where kinhin keeps its files.
/// With `--after` and the number of a process in [arguments] it takes the place of that copy, after an update.
Future<void> main(
  List<String> arguments, {
  SystemServices Function() makeServices = nativeServices,
  OnlyCopy Function(Directory folder, {int? after}) makeCopy = OnlyCopy.new,
  void Function(int) leave = exit,
  Map<String, String>? environment,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Also follows the system when the user changes the language while the app runs.
  final locale = LocaleSettings.useDeviceLocale();
  final os = HostOs.named(Platform.operatingSystem);
  environment ??= Platform.environment;
  final workingDirectory = Directory.current.path;
  final directory = Directory(supportDirectory(os: os, environment: environment, workingDirectory: workingDirectory));
  final services = makeServices();
  final copy = makeCopy(directory, after: OnlyCopy.afterIn(arguments));
  if (!await copy.claim(onOpen: () => services.window?.open())) return leave(0);
  final log = AppLog(file: LogFile(Directory.fromUri(directory.absolute.uri.resolve('logs')), 'kinhin-app.log'));
  final failures = FailureRecord(log, directory);
  watchFailures(failures);
  log.info('main', 'the app starts');
  final preferences = FilePreferencesStore(directory);
  if (services.oldPreferences case final old?) await takeOldPreferences(preferences, old.launchMode, log: log);
  // The alert keeps the words that it opens with.
  if (failures.last != null) await locale;
  final channel = daemonChannel(
    os: os,
    path: daemonSocketPath(os: os, environment: environment, workingDirectory: workingDirectory),
    cli: bundledCliPath(
      system: Platform.operatingSystem,
      executable: Platform.resolvedExecutable,
      environment: environment,
      allowOverride: kDebugMode,
    ),
  );
  final client = chooseClient(channel: channel, environment: environment, allowDemo: kDebugMode, log: log);
  runApp(
    KinhinApp(
      client: client,
      // A demo has no daemon to look after.
      local: client is! RpcKinhinClient
          ? null
          : LocalDaemon.onThisMachine(
              client,
              channel,
              system: Platform.operatingSystem,
              environment: environment,
              executable: Platform.resolvedExecutable,
              isDebug: kDebugMode,
              supportDirectory: directory.absolute.path,
              version: const String.fromEnvironment('KINHIN_VERSION'),
            ),
      services: services,
      preferences: preferences,
      log: log,
      failures: failures,
    ),
  );
}
