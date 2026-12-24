import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../schema/config_file.dart';
import '../../../state/config_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'account_level.dart';
import 'isolation_text.dart';

/// Writes one setting, and says why when that does not work. Null while no setting can be written.
void Function(ConfigEdit)? _editor(BuildContext context) {
  final controller = context.watch<ConfigController>();
  if (!controller.canAct) return null;
  return (edit) =>
      runAction(context, () => controller.edit([edit]), failureTitle: context.t.isolation.saveFailed).ignore();
}

/// What `isolation:` does to the runners of CI jobs.
class JobsCard extends StatelessWidget {
  /// Creates the card.
  const JobsCard(
    this.overview, {
    super.key,
    required this.widthClass,
    required this.onMac,
    required this.gvisorInstalled,
    this.isUnchecked = false,
  });

  /// The settings.
  final IsolationOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  /// Whether gVisor is there; null when that was not checked.
  final bool? gvisorInstalled;

  /// Whether nobody can say more, so that a null [gvisorInstalled] stays one.
  final bool isUnchecked;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.jobs;
    final colors = context.colors;
    Widget badge(IsolationMode mode, [String? word]) => AppBadge(
      word ?? mode.name,
      color: switch (mode) {
        IsolationMode.strict => colors.ok,
        IsolationMode.shared => null,
        IsolationMode.none => colors.error,
      },
    );
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        AppRow(
          title: t.fleet.withoutTicks,
          trailing: switch (overview.fleetMode) {
            final mode? => badge(mode),
            null => badge(IsolationMode.strict, t.unset),
          },
        ),
        for (final entry in overview.overrides)
          AppRow(
            title: entry.isRoute ? t.route(pattern: entry.pattern) : t.project(pattern: entry.pattern),
            trailing: badge(entry.mode),
          ),
        AppRow(
          title: 'runner_sandbox',
          lines: [overview.runnerSandboxIdle ? t.runnerSandboxIdle : t.runnerSandbox],
          trailing: overview.runnerSandbox ? AppBadge(t.on, color: colors.accentText) : AppBadge(t.off),
        ),
        AppRow(
          title: t.gvisor,
          lines: [t.gvisorDetail],
          // The app cannot change it: only the file says so.
          trailing: AppSwitch(label: t.gvisor, value: overview.gvisor, onChanged: null),
        ),
        if (isUnchecked && gvisorInstalled == null)
          Note(t.gvisorNotChecked.withoutTicks, color: colors.warn)
        // Found and turned on: there is nothing to say.
        else if (!overview.gvisor || gvisorInstalled != true)
          Note(
            context.t.gvisorReason(installed: gvisorInstalled, onMac: onMac),
            color: colors.warn,
          ),
        Note(t.unsetMeans.withoutTicks),
        Note(t.olderServers),
      ],
    );
  }
}

/// The level of each account.
class AccountsCard extends StatelessWidget {
  /// Creates the card.
  const AccountsCard(this.overview, {super.key, required this.widthClass, required this.refused});

  /// The settings.
  final IsolationOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  /// The accounts that get no runner.
  final List<AccountIsolation> refused;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.accounts;
    final edit = _editor(context);
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        for (final account in overview.accounts) ...[
          AppRow(
            key: ValueKey(account.name),
            title: account.name,
            lines: [context.t.isolationForge(account.forge)],
            trailing: LevelPicker(
              account,
              fleetMode: overview.fleetMode,
              onChanged: edit == null ? null : (mode) => edit(levelEdit(account.name, mode)),
            ),
          ),
          if (refused.contains(account)) RefusalNote(overview, account),
        ],
        Note(t.trust.withoutTicks),
      ],
    );
  }
}

/// How many runners share a VM, and what that means.
class RunnersCard extends StatelessWidget {
  /// Creates the card.
  const RunnersCard(this.overview, {super.key, required this.widthClass});

  /// The settings.
  final IsolationOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.runners;
    final colors = context.colors;
    final edit = _editor(context);
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      trailing: switch (overview.sharing) {
        RunnerSharing.off => AppBadge(context.t.isolation.jobs.off),
        RunnerSharing.shared || RunnerSharing.strictShared => AppBadge(context.t.isolation.jobs.on, color: colors.warn),
        RunnerSharing.heldByAccounts || RunnerSharing.heldWithoutMacVm => AppBadge(t.held, color: colors.warn),
      },
      children: [
        const SizedBox(height: 10),
        AppStepper(
          label: t.label,
          value: overview.runnersPerVm,
          min: 1,
          max: 8,
          onChanged: edit == null ? null : (count) => edit(SetValues({'runners_per_vm': count})),
        ),
        Note(t.help),
        if (context.t.runnerSharingText(overview) case final text?) Note(text, color: colors.warn),
      ],
    );
  }
}
