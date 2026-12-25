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
    required String failureTitle,
  }) {
    final busy = pending == action;
    final (label, spoken) = busy ? working : idle;
    return AppButton(
      label,
      semanticLabel: spoken,
      busy: busy,
      kind: action == FleetAction.start || action == FleetAction.resume ? ButtonKind.primary : ButtonKind.plain,
      onPressed: canAct ? () => runAction(context, act, failureTitle: failureTitle) : null,
    );
  }

  if (!status.running) {
    return [
      button(
        FleetAction.start,
        controller.start,
        idle: (t.actions.start, words.start),
        working: (t.state.starting, words.starting),
        failureTitle: t.actionFailed.start,
      ),
      if (startRetry(status) != null)
        button(
          FleetAction.stop,
          controller.stop,
          idle: (t.actions.stopTrying, words.stopTrying),
          working: (t.state.stopping, words.stopping),
          failureTitle: t.actionFailed.stop,
        ),
    ];
  }
  final pause = (t.actions.pause, words.pause);
  final resume = (t.actions.resume, words.resume);
  return [
    if (status.paused)
      button(FleetAction.resume, controller.resume, idle: resume, working: resume, failureTitle: t.actionFailed.resume)
    else
      button(FleetAction.pause, controller.pause, idle: pause, working: pause, failureTitle: t.actionFailed.pause),
    button(
      FleetAction.stop,
      controller.stop,
      idle: (t.actions.stop, words.stop),
      working: (t.state.stopping, words.stopping),
      failureTitle: t.actionFailed.stop,
    ),
  ];
}

/// Removes the instance [id] once the user has confirmed it. Returns whether it is gone.
Future<bool> deleteInstance(BuildContext context, String id) async {
  final t = context.t;
  final controller = context.read<FleetController>();
  final confirmed = await confirmDanger(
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
