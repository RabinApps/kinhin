import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'client/fake/fake_kinhin_client.dart';
import 'client/kinhin_client.dart';
import 'client/rpc_kinhin_client.dart';
import 'desktop/desktop.dart';
import 'desktop/system_desktop.dart';
import 'i18n/translations.g.dart';
import 'models/app_version.dart';
import 'rpc/socket_channel.dart';
import 'rpc/support_directory.dart';
import 'state/config_controller.dart';
import 'state/eta_controller.dart';
import 'state/fleet_controller.dart';
import 'state/host_controller.dart';
import 'state/isolation_controller.dart';
import 'state/jobs_controller.dart';
import 'state/sheet_controllers.dart';
import 'state/shell_model.dart';
import 'state/toolchains_controller.dart';
import 'ui/shell/app_shell.dart';
import 'ui/theme/theme.dart';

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
  /// Creates the app on [client].
  const KinhinApp({
    super.key,
    required this.client,
    this.desktop = const SystemDesktop(),
    this.version = const AppVersion(String.fromEnvironment('KINHIN_VERSION')),
  });

  /// How it reaches the daemon.
  final KinhinClient client;

  /// Opens links and chooses files.
  final Desktop desktop;

  /// The app's version, which the release build passes in as `--dart-define=KINHIN_VERSION=…`.
  final AppVersion version;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider.value(value: desktop),
      Provider.value(value: version),
      ChangeNotifierProvider(create: (_) => ShellModel()),
      ChangeNotifierProvider(create: (_) => FleetController(client)..startPolling()),
      ChangeNotifierProvider(create: (_) => HostController(client.host)..startPolling()),
      // The rest start when a page that shows them does (`WhileShown`), and keep what they know when it closes.
      ChangeNotifierProvider(create: (_) => ConfigController(client.config)),
      ChangeNotifierProvider(create: (_) => JobsController(client.jobs)),
      ChangeNotifierProvider(create: (_) => ToolchainsController(client.toolchains)),
      ChangeNotifierProvider(create: (_) => IsolationController(client.isolation)),
      ChangeNotifierProvider(create: (_) => EtaController(client.pipelines)),
      Provider(create: (context) => SheetControllers(client.pipelines, context.read<JobsController>())),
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
          home: const _WindowWatcher(child: AppShell()),
        ),
      ),
    ),
  );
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
