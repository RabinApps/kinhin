import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'client/fake/fake_kinhin_client.dart';
import 'client/kinhin_client.dart';
import 'client/rpc_kinhin_client.dart';
import 'desktop/desktop.dart';
import 'desktop/system_desktop.dart';
import 'desktop/system_services.dart';
import 'i18n/translations.g.dart';
import 'models/app_version.dart';
import 'rpc/socket_channel.dart';
import 'rpc/support_directory.dart';
import 'state/accounts_controller.dart';
import 'state/app_preferences.dart';
import 'state/benchmarks_controller.dart';
import 'state/capacity_controller.dart';
import 'state/config_controller.dart';
import 'state/containers_controller.dart';
import 'state/eta_controller.dart';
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
import 'ui/pages/settings/language.dart';
import 'ui/shell/app_shell.dart';
import 'ui/system/alerts_host.dart';
import 'ui/system/intents_host.dart';
import 'ui/system/keep_awake_host.dart';
import 'ui/system/login_item_host.dart';
import 'ui/system/login_switch.dart';
import 'ui/system/menu_host.dart';
import 'ui/system/update_controller.dart';
import 'ui/system/window_host.dart';
import 'ui/theme/theme.dart';
import 'ui/tray/tray_host.dart';

/// The client for this run: the daemon, or with `KINHIN_DEMO=running` (any name in [DemoFleet]) a fleet in memory.
/// Only a debug build ([allowDemo]) has demos.
KinhinClient chooseClient({
  required HostOs os,
  required Map<String, String> environment,
  required String workingDirectory,
  required bool allowDemo,
}) {
  final demo = DemoFleet.values.asNameMap()[environment['KINHIN_DEMO']];
  if (allowDemo && demo != null) return FakeKinhinClient(demo);
  return RpcKinhinClient(
    SocketChannel(daemonSocketPath(os: os, environment: environment, workingDirectory: workingDirectory)),
  );
}

/// The app. This is the only place that creates the state objects and hands them to the widgets.
class KinhinApp extends StatelessWidget {
  /// Creates the app on [client]. Without [preferences] the user's choices end with the program.
  const KinhinApp({
    super.key,
    required this.client,
    this.desktop = const SystemDesktop(),
    this.version = const AppVersion(String.fromEnvironment('KINHIN_VERSION')),
    this.preferences,
    this.services = const SystemServices(),
  });

  /// How it reaches the daemon.
  final KinhinClient client;

  /// Opens links and chooses files.
  final Desktop desktop;

  /// The app's version, which the release build passes in as `--dart-define=KINHIN_VERSION=…`.
  final AppVersion version;

  /// Where the app keeps its own settings.
  final PreferencesStore? preferences;

  /// What it uses of the system: the menu bar, notifications and so on. Without any it is only a window.
  final SystemServices services;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider.value(value: desktop),
      Provider.value(value: services),
      Provider.value(value: version),
      ChangeNotifierProvider(create: (_) => AppPreferences(preferences ?? MemoryPreferencesStore())),
      ChangeNotifierProvider(create: (context) => _shellOf(context.read())),
      ChangeNotifierProvider(create: (_) => FleetController(client)..startPolling()),
      ChangeNotifierProvider(create: (_) => HostController(client.host)..startPolling()),
      // The rest start when a page that shows them does (`WhileShown`), and keep what they know when it closes.
      ChangeNotifierProvider(create: (_) => ConfigController(client.config)),
      ChangeNotifierProvider(create: (_) => JobsController(client.jobs)),
      ChangeNotifierProvider(create: (_) => ToolchainsController(client.toolchains)),
      ChangeNotifierProvider(create: (_) => IsolationController(client.isolation)),
      ChangeNotifierProvider(create: (_) => EtaController(client.pipelines)),
      Provider(create: (context) => SheetControllers(client.pipelines, context.read<JobsController>())),
      ChangeNotifierProvider(create: (_) => TelemetryController(client.settings)),
      ChangeNotifierProvider(
        create: (context) => SettingsController(client.settings, context.read(), context.read(), [
          context.read<FleetController>(),
          context.read<HostController>(),
          context.read<ConfigController>(),
        ]),
      ),
      ChangeNotifierProvider(create: (_) => LoginSwitch(services.loginItem)),
      // Its checks start with the app, whatever page is open.
      ChangeNotifierProvider(lazy: false, create: (_) => UpdateController(services.updater)),
      ChangeNotifierProvider(create: (_) => TasksController(client.tasks)),
      ChangeNotifierProvider(create: (_) => AccountsController(client.accounts)),
      ChangeNotifierProvider(create: (_) => SetupController(client.accounts)),
      ChangeNotifierProvider(create: (context) => RuntimesController(client.runtimes, context.read())),
      ChangeNotifierProvider(create: (context) => CapacityController(context.read())),
      ChangeNotifierProvider(create: (context) => SplitController(context.read(), context.read())),
      ChangeNotifierProvider(create: (_) => HealthController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => HealingController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => LogsController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => BenchmarksController(client.diagnostics)),
      ChangeNotifierProvider(create: (_) => ContainersController(client.diagnostics)),
    ],
    child: TranslationProvider(
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'kinhin',
          debugShowCheckedModeBanner: false,
          theme: kinhinTheme(Brightness.light),
          darkTheme: kinhinTheme(Brightness.dark),
          themeAnimationDuration: Duration.zero,
          locale: TranslationProvider.of(context).flutterLocale,
          supportedLocales: AppLocaleUtils.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: LanguageFollower(
            child: _WindowWatcher(child: _withServices(services, const LoginItemHost(child: AppShell()))),
          ),
        ),
      ),
    ),
  );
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
  return WindowHost(window, child: hosted);
}

/// The shell where the user left it. It writes each change back.
ShellModel _shellOf(AppPreferences preferences) {
  final shell = ShellModel(section: preferences.lastSection, sidebarFolded: preferences.sidebarFolded);
  shell.addListener(
    () => preferences
      ..lastSection = shell.section
      ..sidebarFolded = shell.sidebarFolded,
  );
  return shell;
}

/// Tells the fleet's poll whether the window is on screen.
class _WindowWatcher extends StatefulWidget {
  const _WindowWatcher({required this.child});

  final Widget child;

  @override
  State<_WindowWatcher> createState() => _WindowWatcherState();
}

class _WindowWatcherState extends State<_WindowWatcher> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    final fleet = context.read<FleetController>();
    _listener = AppLifecycleListener(
      onStateChange: (state) => fleet.watched = switch (state) {
        // Inactive is a window behind another one, which may still be in view.
        AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
