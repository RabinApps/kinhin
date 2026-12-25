import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../state/fleet_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';

/// The page's buttons: Start for a stopped fleet, with a way to end its own attempts to start, otherwise Stop with
/// Pause or Resume. The one that is at work shows it.
List<Widget> fleetActions(BuildContext context) {
  final controller = context.read<FleetController>();
  final (canAct, status, pending) = context.select(
    (FleetController fleet) => (fleet.canAct, fleet.value, fleet.pending),
  );
  if (status == null) return const [];
  final t = context.t.fleet;
  final words = t.actionNamed;
  AppButton button(
    FleetAction action,
    Future<void> Function() act, {
    required (String label, String spoken) idle,
    required (String label, String spoken) working,
  }) {
    final busy = pending == action;
    final (label, spoken) = busy ? working : idle;
    return AppButton(
      label,
      semanticLabel: spoken,
      busy: busy,
      kind: action == FleetAction.start || action == FleetAction.resume ? ButtonKind.primary : ButtonKind.plain,
      onPressed: canAct ? act : null,
    );
  }

  if (!status.running) {
    return [
      button(
        FleetAction.start,
        () => runAction(context, controller.start, failureTitle: t.actionFailed.start),
        idle: (t.actions.start, words.start),
        working: (t.state.starting, words.starting),
      ),
      if (startRetry(status) != null)
        button(
          FleetAction.stop,
          // It has no instances and no jobs yet, so there is nothing to ask about.
          () => runAction(context, controller.stop, failureTitle: t.actionFailed.stop),
          idle: (t.actions.stopTrying, words.stopTrying),
          working: (t.state.stopping, words.stopping),
        ),
    ];
  }
  final pause = (t.actions.pause, words.pause);
  final resume = (t.actions.resume, words.resume);
  return [
    if (status.paused)
      button(
        FleetAction.resume,
        () => runAction(context, controller.resume, failureTitle: t.actionFailed.resume),
        idle: resume,
        working: resume,
      )
    else
      button(FleetAction.pause, () => pauseFleet(context), idle: pause, working: pause),
    button(
      FleetAction.stop,
      () => stopFleet(context),
      idle: (t.actions.stop, words.stop),
      working: (t.state.stopping, words.stopping),
    ),
  ];
}

/// Stops the fleet once the user has confirmed it. The actions of Shortcuts do not ask, because they run unattended.
Future<void> stopFleet(BuildContext context) {
  final t = context.t.fleet;
  return _askThenAct(
    context,
    context.read<FleetController>().stop,
    title: t.stopFleet.title,
    message: t.stopFleet.message,
    confirm: t.stopFleet.confirm,
    kind: ButtonKind.danger,
    failureTitle: t.actionFailed.stop,
  );
}

/// Pauses the fleet once the user has confirmed it. A resume takes it back, so that one does not ask.
Future<void> pauseFleet(BuildContext context) {
  final t = context.t.fleet;
  return _askThenAct(
    context,
    context.read<FleetController>().pause,
    title: t.pauseFleet.title,
    message: t.pauseFleet.message,
    confirm: t.pauseFleet.confirm,
    kind: ButtonKind.primary,
    failureTitle: t.actionFailed.pause,
  );
}

Future<void> _askThenAct(
  BuildContext context,
  Future<void> Function() act, {
  required String title,
  required String message,
  required String confirm,
  required ButtonKind kind,
  required String failureTitle,
}) async {
  final confirmed = await _confirmOnce(context, title: title, message: message, confirm: confirm, kind: kind);
  if (!confirmed || !context.mounted) return;
  if (context.read<FleetController>().pending != null) {
    // A shortcut was quicker. The controller would drop this action, and the user said yes, so say why nothing happens.
    return showFailure(context, title: failureTitle, message: context.t.intents.failed.busy);
  }
  await runAction(context, act, failureTitle: failureTitle);
}

/// [confirmDanger], but a no without asking while another question about the fleet is open: the menu of the tray can
/// still be used then, and must not open a second one on top.
Future<bool> _confirmOnce(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  ButtonKind kind = ButtonKind.danger,
}) async {
  final controller = context.read<FleetController>();
  if (controller.isConfirming) return false;
  controller.isConfirming = true;
  try {
    return await confirmDanger(context, title: title, message: message, confirm: confirm, kind: kind);
  } finally {
    controller.isConfirming = false;
  }
}

/// Removes the instance [id] once the user has confirmed it. Returns whether it is gone.
Future<bool> deleteInstance(BuildContext context, String id) async {
  final t = context.t;
  final controller = context.read<FleetController>();
  final confirmed = await _confirmOnce(
    context,
    title: t.fleet.deleteInstance.title(id: id),
    message: context.isOnMac ? t.fleet.deleteInstance.message : t.fleet.deleteInstance.messageMachine,
    confirm: t.common.delete,
  );
  if (!confirmed || !context.mounted) return false;
  return runAction(
    context,
    () => controller.deleteInstance(id),
    failureTitle: t.fleet.actionFailed.deleteInstance(id: id),
  );
}
