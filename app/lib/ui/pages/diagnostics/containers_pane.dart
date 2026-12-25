import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/container_listing.dart';
import '../../../state/containers_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import 'diagnostics_text.dart';
import 'pane_frame.dart';

/// Every container and volume on the machine, also those that kinhin did not make.
class ContainersPane extends StatefulWidget {
  /// Creates the pane.
  const ContainersPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  State<ContainersPane> createState() => _ContainersPaneState();
}

class _ContainersPaneState extends State<ContainersPane> {
  /// What was deleted last, in words.
  String? _deleted;

  String _toolName(RuntimeId tool) {
    final t = context.t.diagnostics.containers;
    return tool == RuntimeId.appleContainer ? t.appleContainer : t.docker;
  }

  Future<bool> _change(ContainerItem container, ContainerAction action) => runAction(
    context,
    () => context.read<ContainersController>().change(container, action),
    failureTitle: context.t.diagnostics.containers.actionFailed(name: container.name),
  );

  /// To stop a runner cancels its job, so that asks first. Any other container just stops.
  Future<void> _interrupt(ContainerItem container, ContainerAction action) async {
    final t = context.t.diagnostics.containers;
    final stops = action == ContainerAction.stop;
    final confirmed =
        !container.isRunner ||
        await confirmDanger(
          context,
          title: stops ? t.stopTitle(name: container.name) : t.restartTitle(name: container.name),
          message: stops ? t.stopMessage : t.restartMessage,
          confirm: stops ? t.stop : t.restart,
        );
    if (confirmed && mounted) await _change(container, action);
  }

  Future<void> _delete(ContainerItem container) async {
    final t = context.t.diagnostics.containers;
    final name = container.name;
    final confirmed = await confirmDanger(
      context,
      title: t.deleteTitle(name: name),
      message: switch ((container.isRunning, container.isRunner)) {
        (false, false) => t.deleteMessage(name: name),
        (true, false) => t.deleteRunning(name: name),
        (false, true) => t.deleteRunner(name: name),
        (true, true) => t.deleteRunningRunner(name: name),
      },
      confirm: context.t.common.delete,
    );
    if (!confirmed || !mounted) return;
    if (await _change(container, ContainerAction.delete) && mounted) setState(() => _deleted = t.deleted(name: name));
  }

  Future<void> _deleteVolume(String name) async {
    final t = context.t.diagnostics.containers;
    final confirmed = await confirmDanger(
      context,
      title: t.deleteVolumeTitle(name: name),
      message: t.deleteVolumeMessage,
      confirm: context.t.common.delete,
    );
    if (!confirmed || !mounted) return;
    final done = await runAction(
      context,
      () => context.read<ContainersController>().deleteVolume(name),
      failureTitle: t.actionFailed(name: name),
    );
    if (done && mounted) setState(() => _deleted = t.deletedVolume(name: name));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.containers;
    final controller = context.watch<ContainersController>();
    final widthClass = widget.frame.widthClass;
    final listing = controller.listing;
    final tool = controller.tool;
    final canAct = controller.canAct;
    final possible = [if (context.onMac) RuntimeId.appleContainer, RuntimeId.docker];
    // Without any, all stay in view, so that the page can say how to install one.
    final tools = controller.installed.isEmpty ? possible : possible.where(controller.installed.contains);
    final installed = listing != null && listing.installed.contains(listing.tool);
    AppButton button(String label, String name, Future<void> Function() action) =>
        AppButton(label, semanticLabel: name, small: true, onPressed: canAct ? action : null);
    return widget.frame.cards(
      context,
      banners: connectionBanners(context, [controller], widthClass: widthClass),
      columns: [
        [
          // Until the daemon has answered there is nothing to choose, and a banner says why it does not.
          if (tool != null)
            AppCard(
              widthClass: widthClass,
              title: t.tool,
              children: [
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AppSegments(
                        value: tool,
                        options: {for (final tool in tools) tool: _toolName(tool)},
                        onChanged: controller.select,
                      ),
                      AppButton(context.t.common.refresh, onPressed: controller.refresh),
                    ],
                  ),
                ),
                if (listing != null && !installed)
                  Note(
                    context.onMac
                        ? t.notInstalledMac(tool: _toolName(listing.tool))
                        : t.notInstalledMachine(tool: _toolName(listing.tool)),
                    color: context.colors.warn,
                  ),
                if (_deleted case final deleted?)
                  Semantics(liveRegion: true, child: Note(deleted, color: context.colors.ok)),
              ],
            ),
          if (installed)
            AppCard(
              widthClass: widthClass,
              title: t.title,
              children: [
                if (listing.containers.isEmpty) Note(t.none),
                for (final container in listing.containers)
                  AppRow(
                    key: ValueKey(container.id),
                    title: container.name,
                    lines: [
                      [
                        container.image,
                        if (container.pool case final pool?) context.t.fleet.lane.pool(name: pool),
                        if (container.status.isEmpty) container.state else container.status,
                      ].join(' · '),
                      context.t.load(container.usage),
                    ],
                    buttons: [
                      if (container.isRunning) ...[
                        button(
                          t.stop,
                          t.stopNamed(name: container.name),
                          () => _interrupt(container, ContainerAction.stop),
                        ),
                        button(
                          t.restart,
                          t.restartNamed(name: container.name),
                          () => _interrupt(container, ContainerAction.restart),
                        ),
                      ] else
                        button(
                          t.start,
                          t.startNamed(name: container.name),
                          () => _change(container, ContainerAction.start),
                        ),
                      button(t.delete, t.deleteNamed(name: container.name), () => _delete(container)),
                    ],
                  ),
              ],
            ),
        ],
        [
          if (installed)
            AppCard(
              widthClass: widthClass,
              title: t.volumes,
              children: [
                if (listing.volumes.isEmpty) Note(t.noVolumes),
                for (final volume in listing.volumes)
                  AppRow(
                    key: ValueKey(volume),
                    title: volume,
                    buttons: [button(t.delete, t.deleteVolumeNamed(name: volume), () => _deleteVolume(volume))],
                  ),
              ],
            ),
        ],
      ],
    );
  }
}
