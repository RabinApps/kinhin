import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/host_info.dart';
import '../../../schema/runtimes_status.dart';
import '../../../state/job_places.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../components/runtime_tile.dart';
import '../../sheets/install_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';
import 'container_card.dart';
import 'docker_card.dart';
import 'save_settings.dart';
import 'tart_card.dart';

/// What the cards of the runtimes show, collected once by the page.
final class RuntimesView {
  /// Creates the view.
  const RuntimesView({required this.settings, required this.host, required this.status, required this.enabled});

  /// The settings in the file.
  final RuntimeSettings settings;

  /// The daemon's machine.
  final HostInfo host;

  /// The tools; null until they were looked at.
  final RuntimesStatus? status;

  /// Whether the settings can be changed now.
  final bool enabled;
}

/// One runtime: whether it is on, its tool, its images and its limits.
class RuntimeSettingsCard extends StatelessWidget {
  /// Creates the card of [runtime].
  const RuntimeSettingsCard(this.runtime, this.view, {super.key, required this.widthClass});

  /// The narrowest card with its badges beside the title.
  static const _roomForBadges = 600.0;

  /// Which one.
  final RuntimeId runtime;

  /// What there is to show.
  final RuntimesView view;

  /// The window's class.
  final WidthClass widthClass;

  static bool _needsAttention(RuntimeTool tool) =>
      tool.status.health == RuntimeToolHealth.broken ||
      tool.status.health == RuntimeToolHealth.ready && tool.status.problem != null;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final colors = context.colors;
    final isHost = runtime == RuntimeId.host;
    final on = view.settings.stateOf(runtime) == PoolState.on;
    final tool = view.status?.tools[runtime];
    final badges = [
      if (isHost)
        AppBadge(words.card.unisolated, color: colors.error)
      else if (on && tool != null)
        switch (tool.status.health) {
          // A tool that answers can still lack something, such as Apple container its kernel.
          RuntimeToolHealth.ready when tool.status.problem == null => AppBadge(words.card.ready, color: colors.ok),
          RuntimeToolHealth.missing => AppBadge(words.card.missing(tool: t.toolName(runtime)), color: colors.error),
          _ => AppBadge(words.card.needsAttention, color: colors.warn),
        },
      if (on && defaultRuntimeOf(view.settings, view.host.runtimes) == runtime)
        AppBadge(words.card.kDefault, color: colors.accentText),
    ];
    final onMac = view.host.system == HostSystem.macos;
    return LayoutBuilder(
      builder: (context, constraints) {
        final beside = constraints.maxWidth >= _roomForBadges;
        return AppCard(
          widthClass: widthClass,
          leading: RuntimeTile(runtime),
          title: t.runtimeCardTitle(runtime, view.host),
          subtitle: isHost
              ? (onMac ? words.host.detailMac : words.host.detailOther)
              : on && tool != null && tool.status.labels.isNotEmpty
              ? words.labels(labels: tool.status.labels.join(', '))
              : null,
          badges: beside ? const [] : badges,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (beside) ...badges,
              if (!isHost) _Switch(runtime, view, on: on),
            ],
          ),
          children: [
            if (isHost) ...[Note(words.host.noSwitch), if (!onMac) Note(words.host.rights, color: colors.warn)],
            if (on && tool != null && _needsAttention(tool) && tool.serviceRunning != false) _ProblemRow(tool),
            if (!isHost && tool != null && (on || !tool.installed)) _ToolRow(runtime, tool, view),
            if (on)
              switch (runtime) {
                RuntimeId.tart => TartSettings(view),
                RuntimeId.appleContainer => ContainerPoolSettings(view),
                RuntimeId.docker => DockerLimits(view),
                _ => const SizedBox.shrink(),
              },
          ],
        );
      },
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch(this.runtime, this.view, {required this.on});

  final RuntimeId runtime;
  final RuntimesView view;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.card;
    final missing = !(view.status?.tools[runtime]?.installed ?? true);
    final blocked = switch (runtime) {
      _ when on => canSwitchOff(runtime, view.settings, view.host.runtimes) ? null : words.staysOn,
      RuntimeId.appleContainer when missing => words.installContainerFirst,
      RuntimeId.docker when missing => words.dockerOptional,
      _ => null,
    };
    final control = AppSwitch(
      label: words.enable(name: t.runtimeCardTitle(runtime, view.host)),
      value: on,
      onChanged: blocked == null && view.enabled
          ? (on) => saveSettings(context, (now) => switchEdits(runtime, now, on: on))
          : null,
    );
    return blocked == null ? control : Tooltip(message: blocked, child: control);
  }
}

/// What the daemon says is wrong with a tool that is there.
class _ProblemRow extends StatelessWidget {
  const _ProblemRow(this.tool);

  final RuntimeTool tool;

  @override
  Widget build(BuildContext context) {
    final t = context.t.runtimesPage.card;
    final controller = context.read<RuntimesController>();
    return AppRow(
      title: tool.status.problem ?? t.needsAttention,
      buttons: [
        if (tool.status.appPath case final app?)
          AppButton(
            t.openDocker,
            small: true,
            onPressed: () async {
              if (await context.read<Desktop>().openPath(app)) return controller.refresh();
              if (context.mounted) await showFailure(context, title: t.openDockerFailed, message: app);
            },
          ),
      ],
    );
  }
}

/// The tool behind the runtime: whether it is there, and the way to get it.
class _ToolRow extends StatelessWidget {
  const _ToolRow(this.runtime, this.tool, this.view);

  final RuntimeId runtime;
  final RuntimeTool tool;
  final RuntimesView view;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage.tool;
    final controller = context.watch<RuntimesController>();
    final free = controller.canAct && !controller.busy;
    final stopped = tool.serviceRunning == false;
    return Column(
      children: [
        AppRow(
          title: runtime == RuntimeId.appleContainer ? words.containerService : runtime.raw,
          lines: [
            [?tool.status.source, ?tool.status.path].join(' · '),
          ],
          value: switch (tool) {
            RuntimeTool(installed: true) when stopped => words.serviceStopped,
            RuntimeTool(installed: true, serviceRunning: true) => '${words.installed} · ${words.serviceRunning}',
            RuntimeTool(installed: true) => words.installed,
            RuntimeTool(status: RuntimeToolStatus(:final blocked?)) => words.unsupported(reason: blocked),
            RuntimeTool(:final missingPath?) => words.missingPath(path: missingPath),
            _ => words.notInstalled,
          },
          buttons: [
            if (!tool.installed && tool.status.blocked == null)
              AppButton(
                words.install,
                small: true,
                semanticLabel: context.t.common.about(action: words.install, name: context.t.runtimeName(runtime)),
                onPressed: free
                    ? () => showInstall(context, runtime, view.status!, tartImage: view.settings.image)
                    : null,
              ),
            if (stopped && controller.canStartService(runtime))
              AppButton(
                words.startService,
                small: true,
                semanticLabel: context.t.common.about(action: words.startService, name: context.t.runtimeName(runtime)),
                onPressed: free
                    ? () => runAction(context, controller.startContainerService, failureTitle: words.startFailed)
                    : null,
              ),
          ],
        ),
        JobPanel(
          JobPlaces.install(runtime),
          commandOf: (request) => tool.status.installOptions
              .where((option) => option.method == request.arguments['method'])
              .firstOrNull
              ?.command,
        ),
      ],
    );
  }
}
