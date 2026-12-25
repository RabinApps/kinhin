import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'client/fake/demo_script.dart';
import 'client/fake/fake_kinhin_client.dart';
import 'client/fake/scripted_client.dart';
import 'client/kinhin_client.dart';
import 'client/local_daemon.dart';
import 'client/rpc_kinhin_client.dart';
import 'desktop/desktop.dart';
import 'desktop/system_desktop.dart';
import 'desktop/system_services.dart';
import 'i18n/translations.g.dart';
import 'models/app_version.dart';
import 'rpc/rpc_failure.dart';
import 'rpc/socket_channel.dart';
import 'rpc/support_directory.dart';
import 'state/accounts_controller.dart';
import 'state/app_log.dart';
import 'state/app_preferences.dart';
import 'state/autostart_migration.dart';
import 'state/benchmarks_controller.dart';
import 'state/capacity_controller.dart';
import 'state/command_updates.dart';
import 'state/config_controller.dart';
import 'state/containers_controller.dart';
import 'state/daemon_controller.dart';
import 'state/daemon_problem.dart';
import 'state/eta_controller.dart';
import 'state/failure_record.dart';
import 'state/fleet_controller.dart';
import 'state/healing_controller.dart';
import 'state/health_controller.dart';
import 'state/host_controller.dart';
import 'state/isolation_controller.dart';
import 'state/jobs_controller.dart';
import 'state/logs_controller.dart';
import 'state/preferences_store.dart';
import 'state/runtimes_controller.dart';
import 'state/settings_controller.dart';
import 'state/setup_controller.dart';
import 'state/sheet_controllers.dart';
import 'state/shell_model.dart';
import 'state/split_controller.dart';
import 'state/tasks_controller.dart';
import 'state/telemetry_controller.dart';
import 'state/toolchains_controller.dart';
import 'state/update_controller.dart';
import 'ui/components/focus_marks.dart';
import 'ui/pages/settings/language.dart';
import 'ui/shell/app_shell.dart';
import 'ui/system/alerts_host.dart';
import 'ui/system/failure_host.dart';
import 'ui/system/intents_host.dart';
import 'ui/system/keep_awake_host.dart';
import 'ui/system/login_item_host.dart';
import 'ui/system/login_switch.dart';
import 'ui/system/menu_host.dart';
import 'ui/system/native_updates.dart';
import 'ui/system/window_host.dart';
import 'ui/theme/theme.dart';
import 'ui/tray/tray_host.dart';

/// The client for this run: the daemon, or with `KINHIN_DEMO` a fleet in memory. That is any name in [DemoFleet],
/// `launch`, or the path of a script that ends in `.json`; `KINHIN_DEMO_ORIGIN` (seconds since 1970) says when a script
/// starts. Only a debug build ([allowDemo]) has demos.
///
/// A demo that cannot be shown leads to no daemon at all: somebody who wants a demo must not act on the real fleet.
KinhinClient chooseClient({
  required HostOs os,
  required Map<String, String> environment,
  required String workingDirectory,
  required bool allowDemo,
  AppLog? log,
}) {
  final demo = environment['KINHIN_DEMO'] ?? '';
  if (demo.isNotEmpty && allowDemo) {
    try {
      final client = _demoClient(demo, environment);
      log?.info('app', 'demo mode (KINHIN_DEMO=$demo)');
      return client;
    } on FormatException catch (error) {
      final reason = 'KINHIN_DEMO=$demo: ${error.message}';
      log?.error('app', reason);
      return FakeKinhinClient(DemoFleet.unreachable)..failure = DaemonRefused(reason);
    }
  }
  if (demo.isNotEmpty) log?.warn('app', 'only a debug build has demos: KINHIN_DEMO is ignored');
  return RpcKinhinClient(
    SocketChannel(daemonSocketPath(os: os, environment: environment, workingDirectory: workingDirectory)),
  );
}

KinhinClient _demoClient(String demo, Map<String, String> environment) {
  if (DemoFleet.values.asNameMap()[demo] case final fleet?) return FakeKinhinClient(fleet);
  final isFile = demo.endsWith('.json');
  if (!isFile && demo != 'launch') {
    final known = ['launch', ...DemoFleet.values.map((fleet) => fleet.name)].join(', ');
    throw FormatException('unknown demo "$demo" (built in: $known; or pass a .json path)');
  }
  final origin = double.tryParse(environment['KINHIN_DEMO_ORIGIN'] ?? '');
  return ScriptedClient(
    isFile ? DemoScript.load(demo, home: environment['HOME'] ?? '') : DemoScript.launch,
    origin: origin == null ? null : DateTime.fromMillisecondsSinceEpoch((origin * 1000).round()),
  );
}

/// The app. This is the only place that creates the state objects and hands them to the widgets.
class KinhinApp extends StatelessWidget {
  /// Creates the app on [client]. Without [preferences] the user's choices end with the program.
  const KinhinApp({
    super.key,
    required this.client,
    this.local,
    this.desktop = const SystemDesktop(),
    this.version = const AppVersion(String.fromEnvironment('KINHIN_VERSION')),
    this.preferences,
    this.services = const SystemServices(),
    this.log,
    this.failures,
  });

  /// How it reaches the daemon.
  final KinhinClient client;

  /// The daemon on this machine, which the app also looks after. Without it the app only talks to the [client].
  final LocalDaemon? local;

  /// Opens links and chooses files.
  final Desktop desktop;

  /// The app's version, which the release build passes in as `--dart-define=KINHIN_VERSION=…`.
  final AppVersion version;

  /// Where the app keeps its own settings.
  final PreferencesStore? preferences;

  /// What it uses of the system: the menu bar, notifications and so on. Without any it is only a window.
  final SystemServices services;

  /// Where the app notes what it does; without one it notes nothing.
  final AppLog? log;

  /// What failed in the app.
  final FailureRecord? failures;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider.value(value: desktop),
      Provider.value(value: services),
      Provider.value(value: version),
      Provider(create: (_) => failures ?? FailureRecord(AppLog())),
      ChangeNotifierProvider(create: (_) => _preferencesOf(preferences ?? MemoryPreferencesStore(), log)),
      ChangeNotifierProvider(create: (context) => _shellOf(context.read(), log)),
      ChangeNotifierProvider(create: (_) => FleetController(client, log: log)..startPolling()),
      ChangeNotifierProvider(create: (_) => HostController(client.host)..startPolling()),
      ChangeNotifierProvider(
        create: (context) => SetupController(client.accounts, context.read(), context.read(), context.read()),
      ),
      // The rest start when a page that shows them does (`WhileShown`), and keep what they know when it closes.
      ChangeNotifierProvider(
        create: (context) =>
            ConfigController(client.config, [context.read<FleetController>(), context.read<HostController>()]),
      ),
      ChangeNotifierProvider(create: (_) => JobsController(local?.jobs ?? client.jobs)),
      ChangeNotifierProvider(create: (_) => ToolchainsController(client.toolchains)),
      ChangeNotifierProvider(create: (context) => IsolationController(client.isolation, context.read())),
      ChangeNotifierProvider(create: (_) => EtaController(client.pipelines)),
      Provider(create: (context) => SheetControllers(client.pipelines, context.read<JobsController>())),
      ChangeNotifierProvider(create: (_) => TelemetryController(client.settings)),
      ChangeNotifierProvider(
        create: (context) => SettingsController(
          local?.settings ?? client.settings,
          context.read(),
          context.read(),
          [
            context.read<FleetController>(),
            context.read<HostController>(),
            context.read<ConfigController>(),
            context.read<IsolationController>(),
          ],
          setup: context.read(),
          log: log,
        )..startPolling(),
      ),
      // It brings the daemon up whatever page is open.
      ChangeNotifierProvider(lazy: false, create: _daemonOf),
      ChangeNotifierProvider(create: (_) => LoginSwitch(services.loginItem, log: log)),
      // Its checks start with the app, whatever page is open.
      ChangeNotifierProvider<UpdateController>(
        lazy: false,
        create: (context) => switch (local?.updates) {
          final updates? => CommandUpdates(updates, context.read(), version: version.text, log: log),
          null => NativeUpdates(services.updater, log: log),
        },
      ),
      ChangeNotifierProvider(create: (_) => TasksController(client.tasks, log: log)),
      ChangeNotifierProvider(create: (_) => AccountsController(client.accounts, log: log)),
      ChangeNotifierProvider(create: (context) => RuntimesController(client.runtimes, context.read())),
      ChangeNotifierProvider(create: (context) => CapacityController(context.read(), context.read())),
      ChangeNotifierProvider(create: (context) => SplitController(context.read(), context.read())),
      ChangeNotifierProvider(create: (_) => HealthController(client.diagnostics, withoutDaemon: local?.doctor)),
      ChangeNotifierProvider(create: (_) => HealingController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => LogsController(client.diagnostics, log: log)),
      ChangeNotifierProvider(create: (_) => BenchmarksController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => ContainersController(client.diagnostics)),
    ],
    child: TranslationProvider(
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'Kinhin',
          debugShowCheckedModeBanner: false,
          theme: kinhinTheme(Brightness.light),
          darkTheme: kinhinTheme(Brightness.dark),
          themeAnimationDuration: Duration.zero,
          locale: TranslationProvider.of(context).flutterLocale,
          supportedLocales: AppLocaleUtils.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (_, child) => FocusMarks(child: child!),
          home: LanguageFollower(child: _withServices(services, const LoginItemHost(child: AppShell()))),
        ),
      ),
    ),
  );

  DaemonController _daemonOf(BuildContext context) {
    final local = this.local;
    final daemon = DaemonController(
      context.read(),
      context.read(),
      prepare: local == null ? null : ({required hasDaemon}) => _prepare(context.read(), local, hasDaemon: hasDaemon),
      log: log,
    );
    if (local != null) unawaited(daemon.launch(installs: local.installs));
    return daemon;
  }

  Future<DaemonProblem?> _prepare(AppPreferences preferences, LocalDaemon local, {required bool hasDaemon}) async =>
      switch (services.oldPreferences) {
        null => null,
        final old => moveAutostart(preferences, old.autostart, hasDaemon: hasDaemon, config: local.config, log: log),
      };
}

/// Puts [content] under the hosts of the [services] that are there. The window comes first: the others open it.
Widget _withServices(SystemServices services, Widget content) {
  final SystemServices(:window, :intents, :menu, :tray, :notifier, :keepAwake) = services;
  var hosted = content;
  if (keepAwake != null) hosted = KeepAwakeHost(keepAwake, child: hosted);
  if (intents != null) hosted = IntentsHost(intents, child: hosted);
  if (window == null) return hosted;
  if (notifier != null) hosted = AlertsHost(notifier, window: window, child: hosted);
  if (tray != null) hosted = TrayHost(tray, window: window, child: hosted);
  if (menu != null) hosted = MenuHost(menu, window: window, child: hosted);
  return WindowHost(
    window,
    child: FailureHost(window: window, child: hosted),
  );
}

AppPreferences _preferencesOf(PreferencesStore store, AppLog? log) {
  final preferences = AppPreferences(store);
  var mode = preferences.launchMode;
  preferences.addListener(() {
    if (preferences.launchMode == mode) return;
    mode = preferences.launchMode;
    log?.info('app', 'launch mode set to ${mode.name}');
  });
  return preferences;
}

/// The shell where the user left it. It writes each change back.
ShellModel _shellOf(AppPreferences preferences, AppLog? log) {
  final shell = ShellModel(section: preferences.lastSection, sidebarFolded: preferences.sidebarFolded);
  shell.addListener(() {
    if (shell.section != preferences.lastSection) log?.info('app', 'section → ${shell.section.name}');
    preferences
      ..lastSection = shell.section
      ..sidebarFolded = shell.sidebarFolded;
  });
  return shell;
}
