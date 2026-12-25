import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/app_version.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/app_update.dart';
import '../../../state/command_updates.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/update_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/open_target.dart';
import '../../system/restart_app.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/moment.dart';

/// Which version this is, whether there is a newer one, and the button that checks for it or installs it. On macOS the
/// windows of Sparkle do the rest; elsewhere the card itself shows how an installation goes.
class UpdatesCard extends StatelessWidget {
  /// Creates the card.
  const UpdatesCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.updates;
    final updates = context.watch<UpdateController>();
    final state = updates.state;
    final version = context.read<AppVersion>().text;
    final current = version.isEmpty ? t.unversioned : version;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        Semantics(
          liveRegion: true,
          child: AppRow(
            title: switch (state) {
              UpdateIdle(:final lastChecked?) => t.lastChecked(current: current, when: context.moment(lastChecked)),
              NoUpdater() || UpdateIdle() => t.version(current: current),
              UpdateChecking() => t.checking(current: current),
              UpToDate(:final lastChecked?) => t.upToDateSince(current: current, when: context.moment(lastChecked)),
              UpToDate() => t.upToDate(current: current),
              UpdateAvailable(:final version) => t.available(version: version, current: current),
              UpdateInstalling(step: UpdateStep.restart) => context.t.settings.daemon.restarting,
              UpdateInstalling(step: UpdateStep.download || UpdateStep.verify, :final version) => t.downloading(
                version: version,
              ),
              UpdateInstalling(:final version) => t.installing(version: version),
              UpdateInstalled(:final version) => t.installed(version: version),
              UpdateFailed(:final failure) => t.failed(reason: context.t.failureReason(failure).withoutTicks),
            },
            lines: switch (state) {
              NoUpdater() => [t.elsewhere],
              UpdateAvailable(problem: CliStopped()) => [t.cancelled],
              UpdateAvailable(canInstall: false, command: null) => [t.elsewhere],
              UpdateAvailable(canInstall: false, :final needsDownload) => [
                if (needsDownload) t.byPackage else t.byCommand,
              ],
              UpdateInstalling(step: UpdateStep.install) => [t.cannotStop],
              UpdateInstalling(step: UpdateStep.restart) => [?_waits(context)],
              _ => const [],
            },
            warning: switch (state) {
              UpdateInstalled(:final daemonProblem?) => t.daemonOld(reason: daemonProblem.withoutTicks),
              _ => null,
            },
            error: switch (state) {
              UpdateAvailable(:final problem?) when problem is! CliStopped => t.notInstalled(
                reason: context.t.failureReason(problem).withoutTicks,
              ),
              _ => null,
            },
            buttons: [
              // Under the command there is more room for them.
              if (_commandOf(state) == null) ..._buttons(context, updates),
            ],
          ),
        ),
        if (_commandOf(state) case final command?) ...[
          CodeBox(command),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CopyButton(command, name: t.title),
              ..._buttons(context, updates),
            ],
          ),
        ],
        if (state is UpdateInstalling)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ShareBar(
              state.step == UpdateStep.download ? state.fraction ?? 0 : 1,
              label: t.installing(version: state.version),
            ),
          ),
        if (updates is CommandUpdates && updates.canUpdate)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: AppCheckbox(t.automatic, value: updates.isAutomatic, onChanged: (on) => updates.isAutomatic = on),
          ),
      ],
    );
  }

  static String? _commandOf(UpdateState state) => switch (state) {
    UpdateAvailable(canInstall: false, :final command) => command,
    _ => null,
  };

  static List<Widget> _buttons(BuildContext context, UpdateController updates) {
    final t = context.t.settings.updates;
    final state = updates.state;
    final check = AppButton(t.check, small: true, onPressed: state is UpdateChecking ? null : updates.check);
    return switch (state) {
      NoUpdater() => const [],
      UpdateInstalled() => [
        AppButton(t.restart, small: true, kind: ButtonKind.primary, onPressed: () => restartApp(context)),
      ],
      UpdateInstalling(:final canStop, :final isStopping) => [
        if (updates is CommandUpdates && (canStop || isStopping))
          AppButton(context.t.common.cancel, small: true, busy: isStopping, onPressed: canStop ? updates.cancel : null),
      ],
      UpdateAvailable() when updates is! CommandUpdates => [
        AppButton(t.install, small: true, onPressed: updates.check),
      ],
      UpdateAvailable(:final canInstall, :final version) => [
        if (canInstall)
          AppButton(
            t.install,
            small: true,
            kind: ButtonKind.primary,
            onPressed: () => _install(context, updates as CommandUpdates, version),
          )
        else
          AppButton(t.releasePage, small: true, onPressed: () => openAddress(context, '$_releases/tag/v$version')),
        check,
      ],
      _ => [check],
    };
  }

  static const _releases = 'https://github.com/RabinApps/kinhin/releases';

  static Future<void> _install(BuildContext context, CommandUpdates updates, String version) async {
    final t = context.t;
    final words = t.settings.updates;
    final goesOn = await confirmDanger(
      context,
      title: words.confirmTitle(version: version),
      message: [words.confirmMessage, ?_waits(context)].join('\n'),
      confirm: t.setup.install.confirm,
      kind: ButtonKind.primary,
    );
    if (goesOn) await updates.install();
  }

  /// That the daemon does not restart while tasks run, because that would end them.
  static String? _waits(BuildContext context) {
    final running = context.read<FleetController>().value?.runningTasks ?? 0;
    return running == 0 ? null : context.t.settings.updates.waits(n: running);
  }
}
