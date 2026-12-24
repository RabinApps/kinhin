import 'package:flutter/services.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../schema/host_info.dart';
import '../../../schema/settings.dart';
import '../../../state/daemon_controller.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/daemon_banners.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'app_cards.dart';

/// The background daemon: whether it is there, and what can be done with it.
class DaemonCard extends StatelessWidget {
  /// Creates the card.
  const DaemonCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  Future<void> _uninstall(BuildContext context) async {
    final t = context.t.settings.daemon;
    final settings = context.read<SettingsController>();
    // The page is built anew when the window crosses a breakpoint; its navigator stays.
    final window = Navigator.of(context).context;
    final sure = await confirmDanger(window, title: t.confirmTitle, message: t.confirmMessage, confirm: t.confirm);
    if (sure && window.mounted) await runAction(window, settings.uninstallDaemon, failureTitle: t.uninstallFailed);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.daemon;
    final settings = context.watch<SettingsController>();
    final running = context.select((FleetController fleet) => fleet.failure == null && fleet.value != null);
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    final installation = settings.value;
    final progress = daemonProgress(context);
    AppButton button(String label, VoidCallback action) => AppButton(label, onPressed: settings.canAct ? action : null);
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: onMac ? t.subtitleMac : t.subtitle,
      children: [
        if (installation != null) AppRow(title: t.installed, value: installation.daemonInstalled ? t.yes : t.no),
        AppRow(title: t.running, value: running ? t.serving : t.notServing),
        // Without the CLI in the app, nothing can be done.
        if (installation != null && installation.cli != AppCli.missing)
          CardButtons(
            buttons: [
              if (installation.daemonInstalled) ...[
                button(t.restart, () => runAction(context, settings.restartDaemon, failureTitle: t.restartFailed)),
                button(t.uninstall, () => _uninstall(context)),
              ] else if (installation.cli == AppCli.ready)
                button(t.install, () => runAction(context, settings.installDaemon, failureTitle: t.installFailed)),
              if (progress != null)
                AppButton(context.t.common.cancel, onPressed: context.read<DaemonController>().cancel),
            ],
          ),
        if (progress != null) Semantics(liveRegion: true, child: Note(progress)),
        if (installation?.cli == AppCli.missing) Note(context.t.fleet.notes.startDaemon.withoutTicks),
        if (installation case Installation(cli: AppCli.needsMove, daemonInstalled: false))
          Note(context.t.daemonStart.needsMove, color: context.colors.warn),
        if (installation case Installation(cli: != AppCli.missing, daemonInstalled: true)) Note(t.uninstallHint),
      ],
    );
  }
}

/// The sandbox users of a Mac, and their removal.
class SandboxCard extends StatelessWidget {
  /// Creates the card for [users].
  const SandboxCard(this.users, {super.key, required this.widthClass});

  /// The users.
  final IsolationUsers users;

  /// The window's class.
  final WidthClass widthClass;

  Future<void> _uninstall(BuildContext context) async {
    final t = context.t.settings.sandbox;
    final settings = context.read<SettingsController>();
    final window = Navigator.of(context).context;
    final sure = await confirmDanger(
      window,
      title: t.confirmTitle,
      message: t.confirmMessage.withoutTicks,
      confirm: t.confirm,
    );
    if (!sure || !window.mounted) return;
    await runAction(window, () => settings.reset(ResetScope.sandbox), failureTitle: t.uninstallFailed);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.sandbox;
    final colors = context.colors;
    final settings = context.watch<SettingsController>();
    context.watch<JobsController>();
    final fix = users.fix;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        AppRow(
          title: t.users,
          value: switch (users.state) {
            SandboxUsersState.ready => t.ready,
            SandboxUsersState.notInstalled => t.notInstalled,
            SandboxUsersState.needsAttention => t.needsAttention,
          },
        ),
        if (users.state != SandboxUsersState.ready) ...[
          Note(users.state == SandboxUsersState.notInstalled ? t.missing : t.broken, color: colors.warn),
          for (final problem in users.allProblems) Note(problem, color: colors.error),
          if (fix != null) ...[
            Note(users.state == SandboxUsersState.notInstalled ? t.installWith : t.repairWith),
            CodeBox(fix),
            CardButtons(
              buttons: [
                AppButton(t.copyCommand, small: true, onPressed: () => Clipboard.setData(ClipboardData(text: fix))),
              ],
            ),
          ],
        ],
        if (users.installed) ...[
          Note(t.uninstallHint),
          CardButtons(
            buttons: [AppButton(t.uninstall, onPressed: settings.resetting ? null : () => _uninstall(context))],
          ),
        ],
        const JobPanel(ResetScope.sandbox),
      ],
    );
  }
}

/// That nobody could look at the sandbox users of this Mac.
class UnknownSandboxCard extends StatelessWidget {
  /// Creates the card.
  const UnknownSandboxCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.sandbox;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        AppRow(
          title: t.users,
          trailing: AppBadge(t.notChecked, color: context.colors.warn),
        ),
        Note(t.unknown, color: context.colors.warn),
      ],
    );
  }
}
