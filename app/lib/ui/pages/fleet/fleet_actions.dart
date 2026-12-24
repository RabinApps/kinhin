import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../state/fleet_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import 'fleet_text.dart';

/// Does [action], and shows [failureTitle] with the reason when the daemon does not.
Future<void> runFleetAction(
  BuildContext context,
  Future<void> Function() action, {
  required String failureTitle,
}) async {
  try {
    await action();
  } on RpcFailure catch (failure) {
    if (!context.mounted) return;
    await showFailure(context, title: failureTitle, message: context.t.failureReason(failure));
  }
}

/// The page's buttons: Start for a stopped fleet, otherwise Stop with Pause or Resume.
List<Widget> fleetActions(BuildContext context) {
  final controller = context.read<FleetController>();
  final (canAct, status) = context.select((FleetController fleet) => (fleet.canAct, fleet.status));
  if (status == null) return const [];
  final t = context.t.fleet;
  AppButton button(String label, Future<void> Function() action, String failureTitle, {bool primary = false}) =>
      AppButton(
        label,
        kind: primary ? ButtonKind.primary : ButtonKind.plain,
        onPressed: canAct ? () => runFleetAction(context, action, failureTitle: failureTitle) : null,
      );
  if (!status.running) return [button(t.actions.start, controller.start, t.actionFailed.start, primary: true)];
  return [
    if (status.paused)
      button(t.actions.resume, controller.resume, t.actionFailed.resume, primary: true)
    else
      button(t.actions.pause, controller.pause, t.actionFailed.pause),
    button(t.actions.stop, controller.stop, t.actionFailed.stop),
  ];
}
