import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../models/fleet_overview.dart';
import '../../rpc/rpc_failure.dart';
import '../../schema/settings.dart';
import '../../state/config_controller.dart';
import '../../state/daemon_controller.dart';
import '../../state/daemon_problem.dart';
import '../../state/fleet_controller.dart';
import '../../state/settings_controller.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import '../words/common_words.dart';
import 'app_banner.dart';
import 'basics.dart';
import 'run_action.dart';

/// What is being done to the daemon; null when nothing is.
String? daemonProgress(BuildContext context) {
  final t = context.t.settings.daemon;
  return switch (context.watch<SettingsController>().pending) {
    InstallationAction.installDaemon => t.installing,
    InstallationAction.uninstallDaemon => t.uninstalling,
    InstallationAction.restartDaemon => t.restarting,
    _ => null,
  };
}

/// That the daemon does not answer, why, and the button that helps: Start for one that is not there, Restart for one that
/// hangs. While the app is at work on the daemon it says that instead.
///
/// A page can give its own [message], and what to do [otherwise] when neither button helps.
Widget notRespondingBanner(
  BuildContext context,
  RpcFailure failure, {
  required WidthClass widthClass,
  String? message,
  Widget? otherwise,
}) {
  final t = context.t;
  final daemon = context.watch<DaemonController>();
  final settings = context.watch<SettingsController>();
  final installation = settings.value;
  final problem = daemon.problem;
  if (daemon.isBusy) {
    return Semantics(
      liveRegion: true,
      child: Text(daemonProgress(context) ?? t.shell.connecting, style: Theme.of(context).textTheme.bodySmall),
    );
  }
  final isDown = failure is DaemonNotRunning;
  final hangs = failure is DaemonTimedOut || failure is UnreadableAnswer;
  // One that is starting only needs its time.
  final canStart = isDown && daemon.canStart && problem is! DaemonStillStarting;
  final canRestart = hangs && settings.canAct && installation!.daemonInstalled && installation.cli != AppCli.missing;
  return AppBanner(
    [
      message ?? t.shell.notResponding(reason: t.failureReason(failure)),
      if (problem != null)
        t.daemonProblem(problem)
      else if (isDown)
        ...switch (installation?.cli) {
          // Null is not known yet.
          AppCli.ready || null => const <String>[],
          AppCli.needsMove => [t.daemonStart.needsMove],
          AppCli.missing => [t.fleet.notes.startDaemon.withoutTicks],
        },
    ].join('\n'),
    widthClass: widthClass,
    color: context.colors.error,
    action: canStart
        ? AppButton(t.daemonStart.start, small: true, onPressed: daemon.start)
        : canRestart
        ? AppButton(
            t.settings.daemon.restart,
            small: true,
            onPressed: () => runAction(context, settings.restartDaemon, failureTitle: t.settings.daemon.restartFailed),
          )
        : otherwise,
  );
}

/// The button that brings the daemon to the app's version; null when the app cannot, or nothing differs.
Widget? daemonUpdateButton(BuildContext context) {
  final t = context.t.settings.daemon;
  final settings = context.watch<SettingsController>();
  AppButton button(String label, Future<void> Function() action) => AppButton(
    label,
    small: true,
    onPressed: settings.canAct ? () => runAction(context, action, failureTitle: t.restartFailed) : null,
  );
  return switch (settings.value?.mismatch?.fix) {
    MismatchFix.restart => button(t.restart, settings.restartDaemon),
    MismatchFix.reinstall => button(t.useThisCopy, settings.installDaemon),
    null => null,
  };
}

/// Says that the daemon's program is gone, or that it is another version than the app and what helps.
List<Widget> daemonBanners(BuildContext context, {required WidthClass widthClass}) {
  final t = context.t;
  final installation = context.watch<SettingsController>().value;
  final color = context.colors.warn;
  return [
    if (installation?.daemonBinaryMissing ?? false)
      AppBanner(t.settings.daemon.binaryMissing.withoutTicks, widthClass: widthClass, color: color),
    if (installation?.mismatch case final mismatch?)
      AppBanner(
        [t.daemonMismatch(mismatch), if (mismatch.fix == null) t.fleet.notes.updateDaemon.withoutTicks].join('\n'),
        widthClass: widthClass,
        color: color,
        action: daemonUpdateButton(context),
      ),
  ];
}

/// Says that a change of `config.yaml` was saved and is not in use, and why, until one is. Nothing without a fleet: then
/// no earlier config is in use, and the fleet's last error says what is wrong.
List<Widget> notAppliedBanner(BuildContext context, {required WidthClass widthClass}) {
  final problem = context.select((ConfigController config) => config.reloadProblem);
  final withoutFleet = context.select((FleetController fleet) => hasNoFleet(fleet.value));
  return [
    if (problem != null && !withoutFleet)
      AppBanner(
        context.t.fleet.notes.configProblem(reason: problem),
        widthClass: widthClass,
        color: context.colors.error,
      ),
  ];
}
