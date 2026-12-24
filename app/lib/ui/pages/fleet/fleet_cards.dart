import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../state/fleet_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../components/runtime_tile.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'fleet_actions.dart';
import 'fleet_text.dart';

/// The counters of the queue.
class QueueSummaryCard extends StatelessWidget {
  /// Creates the card.
  const QueueSummaryCard(this.overview, {super.key, required this.widthClass});

  /// The fleet.
  final FleetOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.summaryTitle(overview.status),
    children: [
      for (final line in context.t.summaryLines(overview))
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(line, style: Theme.of(context).textTheme.bodySmall),
        ),
    ],
  );
}

/// One runtime and its instances.
class RuntimeCard extends StatelessWidget {
  /// Creates the card.
  const RuntimeCard(this.lane, {super.key, required this.widthClass});

  /// The runtime.
  final RuntimeLane lane;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    leading: RuntimeTile(lane.runtime),
    title: context.t.runtimeName(lane.runtime),
    subtitle: context.t.laneSummary(lane),
    trailing: switch (lane.health) {
      final health? => Padding(padding: const EdgeInsets.all(6), child: StatusDot(context.colors.ofHealth(health))),
      null => null,
    },
    children: [for (final instance in lane.instances) _InstanceRow(instance, key: ValueKey(instance.id))],
  );
}

class _InstanceRow extends StatelessWidget {
  const _InstanceRow(this.instance, {super.key});

  final InstanceView instance;

  Future<void> _delete(BuildContext context) async {
    final t = context.t;
    final controller = context.read<FleetController>();
    final confirmed = await confirmDanger(
      context,
      title: t.fleet.deleteInstance.title(id: instance.id),
      message: t.fleet.deleteInstance.message,
      confirm: t.common.delete,
    );
    if (!confirmed || !context.mounted) return;
    await runFleetAction(
      context,
      () => controller.deleteInstance(instance.id),
      failureTitle: t.fleet.actionFailed.deleteInstance(id: instance.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    final detail = context.t.instanceDetail(instance);
    return _JobRow(
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: StatusDot(colors.ofHealth(instance.health)),
      ),
      title: instance.id,
      badge: AppBadge(
        context.t.phaseWord(instance.phase),
        color: switch (instance.health) {
          InstanceHealth.working || InstanceHealth.failed => colors.ofHealth(instance.health),
          _ => null,
        },
      ),
      lines: [if (detail.isNotEmpty) detail],
      error: instance.error,
      button: AppButton(context.t.common.delete, small: true, onPressed: canAct ? () => _delete(context) : null),
    );
  }
}

/// The jobs that run now.
class CurrentJobsCard extends StatelessWidget {
  /// Creates the card.
  const CurrentJobsCard(this.jobs, {super.key, required this.widthClass});

  /// The jobs.
  final List<CurrentJob> jobs;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.fleet.jobs.title,
    subtitle: jobs.isEmpty ? context.t.fleet.jobs.none : null,
    children: [
      for (final job in jobs)
        _JobRow(
          leading: RuntimeTile(job.runtime, small: true),
          title: context.t.currentJobTitle(job),
          lines: [context.t.currentJobPlace(job)],
        ),
    ],
  );
}

/// The jobs that wait, and "Run next".
class QueuedWorkCard extends StatelessWidget {
  /// Creates the card.
  const QueuedWorkCard(this.overview, {super.key, required this.widthClass});

  /// The fleet.
  final FleetOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.fleet.queue.title,
    subtitle: context.t.queueSummary(overview),
    children: [
      for (final job in overview.queue) _QueuedJobRow(job),
      if (overview.queueOverflow case final more when more > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(context.t.fleet.queue.more(n: more), style: Theme.of(context).textTheme.bodySmall),
        ),
    ],
  );
}

class _QueuedJobRow extends StatelessWidget {
  const _QueuedJobRow(this.job);

  final QueuedJob job;

  Widget? _button(BuildContext context) {
    final id = job.id;
    if (id == null) return null;
    final t = context.t.fleet;
    final controller = context.read<FleetController>();
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    final (label, action, failureTitle) = job.pinned
        ? (t.actions.clearNext, controller.unpinJob, t.actionFailed.unpinJob(name: job.name))
        : (t.actions.runNext, controller.pinJob, t.actionFailed.pinJob(name: job.name));
    return AppButton(
      label,
      small: true,
      onPressed: canAct ? () => runFleetAction(context, () => action(id), failureTitle: failureTitle) : null,
    );
  }

  @override
  Widget build(BuildContext context) => _JobRow(
    highlighted: job.pinned,
    leading: switch (job.runtime) {
      final runtime? => RuntimeTile(runtime, small: true),
      null => null,
    },
    title: job.name,
    badge: job.pinned ? AppBadge(context.t.fleet.queue.next, color: context.colors.accentText) : null,
    lines: context.t.queuedJobLines(job),
    button: _button(context),
  );
}

/// The row all three lists share: a mark, a name with a badge, lines below, and a button. The button is beside the text
/// where the row has the room, and under it where it has not.
class _JobRow extends StatelessWidget {
  const _JobRow({
    required this.title,
    required this.lines,
    this.leading,
    this.badge,
    this.error,
    this.button,
    this.highlighted = false,
  });

  /// The narrowest row that keeps its button beside the text.
  static const _roomForButton = 400.0;

  final Widget? leading;
  final String title;
  final Widget? badge;
  final List<String> lines;
  final String? error;
  final Widget? button;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return RowBox(
      highlighted: highlighted,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final beside = constraints.maxWidth >= _roomForButton;
          return Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: text.labelLarge),
                        ?badge,
                      ],
                    ),
                    for (final line in lines) Text(line, style: text.bodySmall),
                    if (error case final error?)
                      Text(error, style: text.bodySmall!.copyWith(color: context.colors.error)),
                    if (!beside)
                      if (button case final button?) Padding(padding: const EdgeInsets.only(top: 4), child: button),
                  ],
                ),
              ),
              if (beside) ?button,
            ],
          );
        },
      ),
    );
  }
}
