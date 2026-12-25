import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_restart.dart';
import '../../desktop/system_services.dart';
import '../../i18n/translations.g.dart';
import '../../state/daemon_controller.dart';
import '../../state/jobs_controller.dart';
import '../components/app_dialog.dart';
import '../components/basics.dart';

/// Ends the app and starts it again, so that it is the version on the disk. It asks first when that would stop something
/// that the app does itself. Nothing ends when the next copy does not start.
Future<void> restartApp(BuildContext context) async {
  final t = context.t.settings.updates;
  final SystemServices(:restart, :window) = context.read<SystemServices>();
  if (restart == null || window == null) return;
  if (context.read<JobsController>().isAtWork || context.read<DaemonController>().isBusy) {
    final goesOn = await confirmDanger(
      context,
      title: t.restartTitle,
      message: t.restartMessage,
      confirm: t.restart,
      kind: ButtonKind.primary,
    );
    if (!goesOn) return;
  }
  try {
    await restart.startNext();
  } on AppRestartFailure catch (failure) {
    if (context.mounted) {
      await showFailure(
        context,
        title: t.restartFailed,
        message: t.restartByHand(reason: failure.reason),
      );
    }
    return;
  }
  window.quit();
}
