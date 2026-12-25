import 'package:kinhin_schema/kinhin_schema.dart';

import '../../desktop/tray.dart';
import '../../i18n/translations.g.dart';
import '../../models/app_version.dart';
import '../../models/fleet_overview.dart';
import '../../schema/settings.dart';
import '../../schema/tasks.dart';
import '../../state/config_controller.dart';
import '../../state/daemon_problem.dart';
import '../../state/fleet_controller.dart';
import '../../state/update_controller.dart';
import '../pages/fleet/fleet_text.dart';
import '../pages/tasks/task_text.dart';
import '../words/common_words.dart';
import 'tray_text.dart';

/// What the rows of the menu do.
abstract interface class TrayActions {
  /// Brings the window to the front.
  void open();

  /// Opens Settings.
  void openSettings();

  /// Opens the setup wizard.
  void openSetup();

  /// Opens Tasks.
  void openTasks();

  /// Opens the logs, or their folder while the wizard is the whole window.
  void openLogs();

  /// Opens what installs the release that waits: the updater, or Settings where the system has none.
  void update();

  /// Restarts the app, because another version is installed than the one that runs.
  void restart();

  /// Opens the ways to support kinhin.
  void openSupport();

  /// Starts the fleet, or leads to what is missing for it.
  void start();

  /// Stops the fleet.
  void stop();

  /// Pauses the fleet.
  void pause();

  /// Ends a pause.
  void resume();

  /// Asks whether to delete the instance [id].
  void deleteInstance(String id);

  /// Runs the task [name] now.
  void runTask(String name);

  /// Ends the app.
  void quit();
}

const _queueActions = {FleetAction.requeue, FleetAction.skip, FleetAction.pinJob, FleetAction.unpinJob};

/// The menu for what the app knows now.
TrayMenu trayMenu(
  Translations t, {
  required FleetController fleet,
  required ConfigController config,
  required DaemonMismatch? mismatch,
  required DaemonProblem? daemonProblem,
  required bool isDaemonBusy,
  required TaskListReply? tasks,
  required bool needsSetup,
  required AppVersion version,
  required UpdateController updates,
  required TrayActions actions,
  required DateTime now,
  required bool onMac,
}) {
  final state = fleet.state;
  // What the daemon said last is old while it does not answer.
  final status = fleet.failure == null ? fleet.value : null;
  final overview = status == null ? null : FleetOverview(status, now: now);
  final instances = [for (final lane in overview?.lanes ?? const <RuntimeLane>[]) ...lane.instances];
  final active = status == null ? 0 : activeCount(status);
  // Setup comes first: the wizard is the whole window until it is done.
  final canAct = fleet.canAct && !needsSetup;
  TrayAction control(String text, void Function() choose, String key) =>
      TrayAction(text, onChosen: canAct ? choose : null, shortcut: key);

  return TrayMenu(
    onOpen: actions.open,
    title: switch (state) {
      _ when fleet.pending != null => '⟳',
      FleetState.paused => '⏸',
      FleetState.running when active > 0 => '$active',
      _ => '',
    },
    label: switch (state) {
      _ when _queueActions.contains(fleet.pending) => t.tray.label.updatingQueue,
      FleetState.starting => t.tray.label.starting,
      FleetState.stopping => t.tray.label.stopping,
      FleetState.running => t.tray.label.running(n: active),
      FleetState.paused => t.tray.label.paused(n: active),
      FleetState.checking || FleetState.unreachable || FleetState.stopped => t.tray.label.notRunning,
    },
    entries: [
      const TrayAction('Kinhin'),
      for (final line in t.trayStatus(
        state: state,
        status: status,
        failure: fleet.failure,
        needsSetup: needsSetup,
        problems: [
          if (daemonProblem != null) t.daemonProblem(daemonProblem),
          if (mismatch != null) t.daemonMismatch(mismatch),
          if (hasNoFleet(status)) ?status!.lastError else ?t.configWarning(status, reason: config.notInUse),
          if (fleet.hasNewConfig && config.pending == null) t.fleet.notes.configChanged,
        ],
        now: now,
      ))
        TrayAction(line),
      const TraySeparator(),
      TrayAction(onMac ? t.tray.instances : t.tray.instancesMachine),
      if (instances.isEmpty) TrayAction(onMac ? t.tray.noInstances : t.tray.noInstancesMachine),
      for (final instance in instances)
        TrayAction(_instanceText(t, instance), onChosen: canAct ? () => actions.deleteInstance(instance.id) : null),
      if (instances.isNotEmpty) TrayAction(onMac ? t.tray.deleteHint : t.tray.deleteHintMachine),
      if (tasks != null && tasks.tasks.isNotEmpty) ...[
        const TraySeparator(),
        ..._taskRows(t, tasks, scheduled: fleet.failure == null, actions: actions, now: now),
      ],
      const TraySeparator(),
      TrayAction(t.tray.open, onChosen: actions.open),
      if (needsSetup) TrayAction(t.tray.setup, onChosen: actions.openSetup),
      TrayAction(t.tray.settings, onChosen: actions.openSettings, shortcut: ','),
      const TraySeparator(),
      if (needsSetup || status == null || !status.running)
        // Also while the daemon does not answer: then it leads to what is missing.
        TrayAction(t.tray.start, onChosen: fleet.pending == null && !isDaemonBusy ? actions.start : null, shortcut: 's')
      else ...[
        control(t.tray.stop, actions.stop, 'k'),
        if (status.paused) control(t.tray.resume, actions.resume, 'r') else control(t.tray.pause, actions.pause, 'p'),
      ],
      const TraySeparator(),
      if (updates.pendingVersion case final newer?) TrayAction(t.tray.update(version: newer), onChosen: actions.update),
      if (updates.state case UpdateInstalled(version: final installed))
        TrayAction(t.tray.restart(version: installed), onChosen: actions.restart),
      if (version.text.isNotEmpty)
        TrayAction(
          updates.canUpdate && updates.pendingVersion == null && updates.state is! UpdateInstalled
              ? t.tray.upToDate(version: version.text)
              : t.tray.version(version: version.text),
        ),
      TrayAction(t.tray.logs, onChosen: actions.openLogs),
      TrayAction(t.tray.support, onChosen: actions.openSupport),
      const TraySeparator(),
      TrayAction(t.tray.quit, onChosen: actions.quit, shortcut: 'q'),
    ],
  );
}

/// "  vm-a1 — busy — acme/web · build", and what is wrong with it.
String _instanceText(Translations t, InstanceView instance) {
  final detail = t.instanceDetail(instance);
  final error = instance.error;
  return [
    '  ${instance.id} — ${t.phaseWord(instance.phase)}',
    if (detail.isNotEmpty) ' — $detail',
    if (error != null) ' ⚠︎ ${error.length > 40 ? '${error.substring(0, 40)}…' : error}',
  ].join();
}

/// What runs, what is next, what failed last, and a way to run each task.
Iterable<TrayEntry> _taskRows(
  Translations t,
  TaskListReply list, {
  required bool scheduled,
  required TrayActions actions,
  required DateTime now,
}) sync* {
  yield TrayAction(t.sections.tasks);
  if (scheduled) {
    for (final task in list.tasks) {
      final (name, place) = (task.task.name, t.placeWord(task.place));
      if (task.workingRuns > 0) yield TrayAction(t.tray.taskRunning(name: name, place: place));
      if (task.waitingRuns > 0) yield TrayAction(t.tray.taskWaiting(name: name, place: place));
    }
    final next = [
      for (final task in list.tasks)
        if (task.nextRun case final at? when task.enabled) (task.task.name, at.local),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    if (next.firstOrNull case (final name, final at)?) {
      yield TrayAction(
        t.tray.taskNext(
          name: name,
          when: t.untilText(at, now: now),
        ),
      );
    }
    final failed = [
      for (final task in list.tasks)
        if (task.lastRun case final run? when run.hasFailed) run,
    ]..sort((a, b) => b.startedAt.toDateTime().compareTo(a.startedAt.toDateTime()));
    if (failed.firstOrNull case final run?) {
      final at = run.startedAt.local;
      yield TrayAction(t.tray.taskFailed(name: run.task, time: t.clock(at.hour, at.minute)));
    }
    yield TraySubmenu(t.tray.runTask, [
      for (final task in list.tasks)
        TrayAction(
          task.task.name,
          onChosen: task.place == TaskListReplyTaskPlace.unavailable ? null : () => actions.runTask(task.task.name),
        ),
    ]);
  } else {
    yield TrayAction(t.tray.notScheduled);
  }
  yield TrayAction(t.tray.openTasks, onChosen: actions.openTasks, shortcut: 't');
}
