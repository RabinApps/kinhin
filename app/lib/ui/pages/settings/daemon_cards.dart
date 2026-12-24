import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../../schema/settings.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/settings_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'app_cards.dart';

/// Says that the daemon's program is gone, or that it is another version than the app and what helps.
List<Widget> daemonBanners(BuildContext context, {required WidthClass widthClass}) {
  final t = context.t.settings.daemon;
  final settings = context.watch<SettingsController>();
  final color = context.colors.warn;
  final mismatch = settings.value?.mismatch;
  AppButton button(String label, Future<void> Function() action) => AppButton(
    label,
    small: true,
    onPressed: settings.canAct ? () => runAction(context, action, failureTitle: t.restartFailed) : null,
  );
  return [
    if (settings.value?.daemonBinaryMissing ?? false) AppBanner(t.binaryMissing, widthClass: widthClass, color: color),
    if (mismatch != null)
      AppBanner(
        switch (mismatch.daemonVersion) {
          null => t.olderBuild(app: mismatch.appVersion),
          final version => t.mismatch(daemon: version, app: mismatch.appVersion),
        },
        widthClass: widthClass,
        color: color,
        action: switch (mismatch.fix) {
          MismatchFix.restart => button(t.restart, settings.restartDaemon),
          MismatchFix.reinstall => button(t.useThisCopy, settings.installDaemon),
          null => null,
        },
      ),
  ];
}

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
    final installed = settings.value?.daemonInstalled;
    AppButton button(String label, VoidCallback action) => AppButton(label, onPressed: settings.canAct ? action : null);
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: onMac ? t.subtitleMac : t.subtitle,
      children: [
        if (installed != null) AppRow(title: t.installed, value: installed ? t.yes : t.no),
        AppRow(title: t.running, value: running ? t.serving : t.notServing),
        // Without an answer from the CLI in the app, nothing can be done.
        if (installed != null)
          CardButtons(
            buttons: [
              if (installed) ...[
                button(t.restart, () => runAction(context, settings.restartDaemon, failureTitle: t.restartFailed)),
                button(t.uninstall, () => _uninstall(context)),
              ] else
                button(t.install, () => runAction(context, settings.installDaemon, failureTitle: t.installFailed)),
            ],
          ),
        if (switch (settings.pending) {
              InstallationAction.installDaemon => t.installing,
              InstallationAction.uninstallDaemon => t.uninstalling,
              InstallationAction.restartDaemon => t.restarting,
              _ => null,
            }
            case final progress?)
          Semantics(liveRegion: true, child: Note(progress)),
        if (installed ?? false) Note(t.uninstallHint),
      ],
    );
  }
}

/// The sandbox users of a Mac, and their removal.
class SandboxCard extends StatelessWidget {
  /// Creates the card for [users].
  const SandboxCard(this.users, {super.key, required this.widthClass});

  /// The users.
  final SandboxUsers users;

  /// The window's class.
  final WidthClass widthClass;

  Future<void> _uninstall(BuildContext context) async {
    final t = context.t.settings.sandbox;
    final settings = context.read<SettingsController>();
    final window = Navigator.of(context).context;
    final sure = await confirmDanger(window, title: t.confirmTitle, message: t.confirmMessage, confirm: t.confirm);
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
          for (final problem in users.problems) Note(problem, color: colors.error),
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
