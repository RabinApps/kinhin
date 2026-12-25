import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_window.dart';
import '../../desktop/notifier.dart';
import '../../i18n/translations.g.dart';
import '../../state/command_updates.dart';
import '../../state/daemon_controller.dart';
import '../../state/fleet_alerts.dart';
import '../../state/fleet_controller.dart';
import '../../state/host_controller.dart';
import '../../state/setup_controller.dart';
import '../../state/shell_model.dart';
import '../../state/task_alerts.dart';
import '../../state/tasks_controller.dart';
import '../../state/update_controller.dart';
import '../pages/tasks/task_text.dart';
import '../words/common_words.dart';

/// Tells the user what happened to the fleet, the tasks and the app's updates while nobody was looking, for as long as the app runs.
///
/// A hidden window draws no frames, so this listens to them itself, and takes the words of the language at that
/// moment instead of those of the last frame.
class AlertsHost extends StatefulWidget {
  /// Creates the host.
  const AlertsHost(this.notifier, {super.key, required this.window, required this.child});

  /// Shows the notifications.
  final Notifier notifier;

  /// The window that a click opens.
  final AppWindow window;

  /// What is in the window.
  final Widget child;

  @override
  State<AlertsHost> createState() => _AlertsHostState();
}

class _AlertsHostState extends State<AlertsHost> {
  final FleetAlerts _alerts = FleetAlerts();
  final TaskAlerts _taskAlerts = TaskAlerts();
  late final FleetController _fleet = context.read<FleetController>();
  late final TasksController _tasks = context.read<TasksController>();
  late final DaemonController _daemon = context.read<DaemonController>();
  late final HostController _host = context.read<HostController>();
  late final SetupController _setup = context.read<SetupController>();
  late final UpdateController _updates = context.read<UpdateController>();
  late final ShellModel _shell = context.read<ShellModel>();

  @override
  void initState() {
    super.initState();
    _fleet.addListener(_observe);
    _tasks.addListener(_observeTasks);
    _updates.addListener(_observeUpdates);
  }

  /// The updater of macOS tells of a release in a window of its own.
  void _observeUpdates() {
    final updates = _updates;
    if (updates is! CommandUpdates) return;
    if (updates.takeNews() case final version?) {
      unawaited(
        widget.notifier.show(
          Notice(
            title: t.system.updateFound(version: version),
            body: t.system.updateHint,
            onOpened: () => _open((shell) => shell.select(Section.settings)),
          ),
        ),
      );
    }
  }

  void _observe() {
    // Until setup is finished there is no fleet to miss.
    if (_setup.isNeeded ?? false) return;
    final FleetController(:failure, :value) = _fleet;
    // A daemon that is being replaced comes back, or its step ends and says so.
    if (failure != null && (_daemon.isBusy || _updates.state is UpdateInstalling)) return;
    for (final alert in _alerts.observe(status: value, failure: failure)) {
      unawaited(widget.notifier.show(_notice(alert)));
    }
  }

  /// `TrayHost` asks for the tasks twice a minute, also while no page shows them.
  void _observeTasks() {
    final list = _tasks.value;
    if (list == null || _tasks.failure != null) return;
    for (final run in _taskAlerts.observe(list)) {
      final isMissed = run.status == TaskRunRecordStatus.missed;
      unawaited(
        widget.notifier.show(
          Notice(
            title: isMissed ? t.system.taskMissed(name: run.task) : t.system.taskFailed(name: run.task),
            body: t.runMessage(run),
            onOpened: () => _open((shell) => shell.showTask(run.task)),
          ),
        ),
      );
    }
  }

  Notice _notice(FleetAlert alert) => switch (alert) {
    FleetNeedsAttention(:final error, :final isRejectedToken) => Notice(
      title: t.system.needsAttention,
      body: error,
      onOpened: () => _open((shell) {
        final lacksToken = _host.value?.setupProblem == SetupProblem.noToken;
        shell.select(isRejectedToken || lacksToken ? Section.accounts : Section.fleet);
      }),
    ),
    FleetNotResponding(:final failure) => Notice(
      title: t.system.notResponding,
      body: t.failureReason(failure),
      onOpened: () => _open((shell) => shell.select(Section.fleet)),
    ),
    FleetFixedProblem(:final detail) => Notice(
      title: t.system.fixedProblem,
      body: detail,
      onOpened: () => _open((shell) => shell.showDiagnostics(DiagnosticsPane.health)),
    ),
  };

  void _open(void Function(ShellModel shell) go) {
    // A notification can outlive the window.
    if (!mounted) return;
    go(_shell);
    widget.window.open();
  }

  @override
  void dispose() {
    _fleet.removeListener(_observe);
    _tasks.removeListener(_observeTasks);
    _updates.removeListener(_observeUpdates);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
