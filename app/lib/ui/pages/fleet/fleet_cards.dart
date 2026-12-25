import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../schema/host_info.dart';
import '../../../schema/queue_eta.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/host_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/runtime_tile.dart';
import '../../sheets/pipeline_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/moment.dart';
import '../../words/pipeline_words.dart';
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
      for (final line in context.t.summaryLines(overview, clock: context.clock))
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
      final health? => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: FirstLineMark(
          style: Theme.of(context).textTheme.titleMedium!,
          child: StatusDot(context.colors.ofHealth(health)),
        ),
      ),
      null => null,
    },
    children: [
      for (final instance in lane.instances) _InstanceRow(instance, lane.runtime, key: ValueKey(instance.id)),
      if (lane.runtime == RuntimeId.host && lane.instances.isNotEmpty) const _HostWarning(),
    ],
  );
}

/// Jobs on the host have nothing around them.
class _HostWarning extends StatelessWidget {
  const _HostWarning();

  @override
  Widget build(BuildContext context) {
    final warning = context.t.fleet.lane.hostWarning;
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    return Note(onMac ? warning.mac : warning.other, color: context.colors.warn);
  }
}

class _InstanceRow extends StatelessWidget {
  const _InstanceRow(this.instance, this.runtime, {super.key});

  final InstanceView instance;
  final RuntimeId runtime;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    final detail = context.t.instanceDetail(instance);
    void open() => showPipeline(context, instance.id, runtime: runtime);
    return AppRow(
      onClick: instance.hasPipeline ? open : null,
      leading: FirstLineMark(
        style: Theme.of(context).textTheme.labelLarge!,
        hasBadge: true,
        child: StatusDot(colors.ofHealth(instance.health)),
      ),
      title: instance.id,
      badge: Wrap(
        spacing: 6,
        runSpacing: 2,
        children: [
          AppBadge(
            context.t.phaseWord(instance.phase),
            color: switch (instance.health) {
              InstanceHealth.working || InstanceHealth.failed => colors.ofHealth(instance.health),
              _ => null,
            },
          ),
          if (context.t.isolationWord(runtime) case final word?)
            AppBadge(
              word,
              color: switch (runtime) {
                RuntimeId.docker => colors.accentText,
                RuntimeId.host => colors.error,
                _ => colors.ok,
              },
            ),
        ],
      ),
      lines: [if (detail.isNotEmpty) detail],
      error: instance.error,
      buttons: [
        if (instance.hasPipeline)
          AppButton(
            context.t.fleet.actions.pipeline,
            small: true,
            semanticLabel: context.t.fleet.actionNamed.pipeline(id: instance.id),
            onPressed: open,
          ),
        AppButton(
          context.t.common.delete,
          small: true,
          semanticLabel: context.t.common.deleteNamed(name: instance.id),
          onPressed: canAct ? () => deleteInstance(context, instance.id) : null,
        ),
      ],
    );
  }
}

/// The jobs that run now.
class CurrentJobsCard extends StatelessWidget {
  /// Creates the card.
  const CurrentJobsCard(this.jobs, {super.key, required this.widthClass, this.eta});

  /// The most that a job's place takes of its row: a runtime's name and a short instance name on one line.
  static const _placeWidth = 300.0;

  /// The jobs.
  final List<CurrentJob> jobs;

  /// The window's class.
  final WidthClass widthClass;

  /// When each job will be done.
  final QueueEta? eta;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.fleet.jobs.title,
    subtitle: jobs.isEmpty ? context.t.fleet.jobs.none : null,
    children: [for (final job in jobs) _row(context, job)],
  );

  Widget _row(BuildContext context, CurrentJob job) {
    final place = context.t.currentJobPlace(job);
    final left = switch (eta?.running[(instance: job.instance, runner: job.runner)]) {
      final left? when left.inSeconds > 0 => context.t.timeLeft(left),
      _ => null,
    };
    // One column has the room to put the time after the name, and the default window also the place on the same line.
    final inOneLine = widthClass == WidthClass.regular;
    final besideName = inOneLine || widthClass == WidthClass.compact;
    return AppRow(
      leading: RuntimeTile(job.runtime, small: true),
      title: context.t.currentJobTitle(job),
      badge: left != null && besideName ? Text(left, style: Theme.of(context).textTheme.bodySmall) : null,
      trailing: inOneLine
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _placeWidth),
              child: Text(
                place,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.textMuted),
              ),
            )
          : null,
      lines: [if (!inOneLine) place, if (left != null && !besideName) left],
      buttons: [
        AppButton(
          context.t.fleet.actions.viewJob,
          small: true,
          semanticLabel: context.t.fleet.actionNamed.viewJob(name: context.t.currentJobTitle(job)),
          onPressed: () => showPipeline(context, job.instance, runtime: job.runtime),
        ),
      ],
    );
  }
}
