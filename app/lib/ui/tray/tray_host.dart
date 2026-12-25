import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_window.dart';
import '../../desktop/desktop.dart';
import '../../desktop/tray.dart';
import '../../i18n/translations.g.dart';
import '../../models/app_version.dart';
import '../../models/fleet_overview.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/app_preferences.dart';
import '../../state/config_controller.dart';
import '../../state/daemon_controller.dart';
import '../../state/fleet_controller.dart';
import '../../state/host_controller.dart';
import '../../state/logs_controller.dart';
import '../../state/settings_controller.dart';
import '../../state/setup_controller.dart';
import '../../state/shell_model.dart';
import '../../state/tasks_controller.dart';
import '../../state/update_controller.dart';
import '../components/app_dialog.dart';
import '../components/on_mac.dart';
import '../components/run_action.dart';
import '../pages/fleet/fleet_actions.dart' as fleet_actions;
import '../sheets/support_sheet.dart';
import '../system/restart_app.dart';
import '../words/common_words.dart';
import 'tray_menu.dart';

/// Keeps the menu bar or tray in step with the fleet, for as long as the app runs and the user wants an item there.
///
/// A hidden window draws no frames, so this listens to the controllers itself instead of being rebuilt by them.
class TrayHost extends StatefulWidget {
  /// Creates the host.
  const TrayHost(this.tray, {super.key, required this.window, required this.child});

  /// The menu bar or tray.
  final Tray tray;

  /// The window that its rows open.
  final AppWindow window;

  /// What is in the window.
  final Widget child;

  @override
  State<TrayHost> createState() => _TrayHostState();
}

class _TrayHostState extends State<TrayHost> implements TrayActions {
  /// How often it asks for the tasks, which nothing else does while their page is closed.
  static const _taskInterval = Duration(seconds: 30);

  late final FleetController _fleet = context.read<FleetController>();
  late final ConfigController _config = context.read<ConfigController>();
  late final SetupController _setup = context.read<SetupController>();
  late final TasksController _tasks = context.read<TasksController>();
  late final DaemonController _daemon = context.read<DaemonController>();
  late final SettingsController _settings = context.read<SettingsController>();
  late final AppPreferences _preferences = context.read<AppPreferences>();
  late final UpdateController _updates = context.read<UpdateController>();
  late final Listenable _sources = Listenable.merge([
    _fleet, _config, _setup, _tasks, _preferences, _updates, _daemon, _settings, context.read<HostController>(), //
  ]);
  late final Timer _taskTimer;
  late Translations _words;
  TrayMenu? _shown;

  bool get _needsSetup => _setup.isNeeded ?? false;

  @override
  void initState() {
    super.initState();
    _sources.addListener(_update);
    widget.tray.listen(_turned);
    unawaited(_tasks.refresh());
    _taskTimer = Timer.periodic(_taskInterval, (_) => unawaited(_tasks.refresh()));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _words = context.t;
    _update();
  }

  /// The menu shows the fleet, so it needs fresh numbers when it opens, and again and again until it closes.
  void _turned({required bool isOpen}) {
    _fleet.menuOpen = isOpen;
    if (!isOpen) return;
    unawaited(_tasks.refresh());
    if (_needsSetup) return;
    // They tell together that the fleet does not use its file.
    unawaited(_fleet.refresh());
    unawaited(_config.refresh());
  }

  void _update() {
    if (_preferences.launchMode == LaunchMode.windowOnly) {
      if (_shown != null) widget.tray.remove();
      _shown = null;
      return;
    }
    final menu = trayMenu(
      _words,
      fleet: _fleet,
      config: _config,
      mismatch: _updates.isReplacing ? null : _settings.value?.mismatch,
      daemonProblem: _daemon.problem,
      isDaemonBusy: _daemon.isBusy,
      tasks: _tasks.value,
      needsSetup: _needsSetup,
      version: context.read<AppVersion>(),
      updates: _updates,
      actions: this,
      now: DateTime.now(),
      onMac: context.isOnMac,
    );
    if (_shown case final shown? when shown.looksLike(menu)) return;
    _shown = menu;
    widget.tray.show(menu);
  }

  /// Does [action]. A failure needs the window, to be read in.
  Future<void> _run(Future<void> Function() action, String failureTitle) => runAction(context, () async {
    try {
      await action();
    } on RpcFailure {
      open();
      rethrow;
    }
  }, failureTitle: failureTitle);

  /// Opens the window where [go] leads. The wizard stays until setup is done, and the app goes on from the Fleet page.
  void _openAt(void Function(ShellModel shell) go) {
    if (!_needsSetup) go(context.read<ShellModel>());
    open();
  }

  @override
  void open() => widget.window.open();

  @override
  void openSettings() => _openAt((shell) => shell.select(Section.settings));

  @override
  void openSetup() => open();

  @override
  void openTasks() => _openAt((shell) => shell.select(Section.tasks));

  @override
  void openLogs() =>
      _needsSetup ? unawaited(_openLogsFolder()) : _openAt((shell) => shell.showDiagnostics(DiagnosticsPane.logs));

  Future<void> _openLogsFolder() async {
    final desktop = context.read<Desktop>();
    String problem;
    try {
      final folder = await context.read<LogsController>().folder();
      if (await desktop.openPath(folder)) return;
      problem = _words.diagnostics.logs.notOpened(path: folder);
    } on RpcFailure catch (failure) {
      problem = _words.failureReason(failure);
    }
    open();
    if (mounted) await showFailure(context, title: _words.diagnostics.logs.openFailed, message: problem);
  }

  @override
  void update() => _updates.hasOwnWindows ? unawaited(_updates.check()) : openSettings();

  @override
  void restart() {
    open();
    unawaited(restartApp(context));
  }

  @override
  void openSupport() {
    open();
    unawaited(showSupport(context));
  }

  @override
  void start() {
    // The window says what is missing: the rest of setup, or what becomes of the daemon.
    if (_needsSetup) return open();
    if (_fleet.failure != null || hasNoFleet(_fleet.value)) _openAt((shell) => shell.select(Section.fleet));
    unawaited(_run(_daemon.startFleet, _words.fleet.actionFailed.start));
  }

  @override
  void stop() {
    open();
    unawaited(fleet_actions.stopFleet(context));
  }

  @override
  void pause() {
    open();
    unawaited(fleet_actions.pauseFleet(context));
  }

  @override
  void resume() => unawaited(_run(_fleet.resume, _words.fleet.actionFailed.resume));

  @override
  void deleteInstance(String id) {
    open();
    unawaited(fleet_actions.deleteInstance(context, id));
  }

  @override
  void runTask(String name) => unawaited(_run(() => _tasks.run(name), _words.tray.runFailed));

  @override
  void quit() => widget.window.quit();

  @override
  void dispose() {
    _taskTimer.cancel();
    _sources.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
