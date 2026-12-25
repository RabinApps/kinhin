import 'dart:math';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_overview.dart';
import '../../../schema/host_info.dart';
import '../../../schema/tasks.dart';
import '../../../state/host_controller.dart';
import '../../../state/shell_model.dart';
import '../../../state/tasks_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'task_card.dart';
import 'task_text.dart';

/// The three tiles over the list: the next run, the last day, and what is running.
class TaskTiles extends StatelessWidget {
  /// Creates the tiles.
  const TaskTiles(this.list, {super.key, required this.widthClass, required this.now});

  /// The narrowest row of three tiles.
  static const _roomForThree = 600.0;

  /// The tasks.
  final TaskListReply list;

  /// The window's class.
  final WidthClass widthClass;

  /// The time that "in 12 min" counts from.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final tiles = t.tasks.tiles;
    final overview = TaskOverview(list);
    final docker = overview.running[TaskListReplyTaskPlace.docker]!;
    final sandboxed = overview.runningSandboxed;
    final unisolated = overview.running[TaskListReplyTaskPlace.unisolated]!;
    final places = context.onMac
        ? tiles.places(
            sandboxed: sandboxed,
            vm: overview.running[TaskListReplyTaskPlace.virtualMachine]!,
            unisolated: unisolated,
          )
        : tiles.placesMachine(sandboxed: sandboxed, unisolated: unisolated);
    final parts = [
      (
        tiles.nextRun,
        switch (overview.next?.nextRun) {
          final time? => t.untilText(time.local, now: now),
          null => '—',
        },
        overview.next?.task.name ?? '—',
      ),
      (tiles.lastDay, tiles.succeeded(n: list.succeeded), tiles.failedMissed(failed: list.failed, missed: list.missed)),
      (
        tiles.runningNow,
        tiles.tasks(n: overview.runningCount),
        [
          if (overview.waitingCount > 0) tiles.waiting(n: overview.waitingCount),
          places,
          // Most machines never run a task in Docker, so it is only named while one does.
          if (docker > 0) tiles.docker(n: docker),
        ].join(' · '),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= _roomForThree
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  for (final (name, value, detail) in parts)
                    Expanded(
                      child: PlainCard(widthClass: widthClass, child: _Tile(name, value, detail)),
                    ),
                ],
              ),
            )
          : PlainCard(
              widthClass: widthClass,
              child: Column(
                children: [
                  for (final (index, (name, value, detail)) in parts.indexed) ...[
                    if (index > 0) Divider(height: 17, color: context.colors.line),
                    _TileRow(name, value, detail),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.name, this.value, this.detail);

  final String name;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          ColumnName(name),
          Text(value, style: text.headlineSmall),
          Text(detail, style: text.bodySmall),
        ],
      ),
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow(this.name, this.value, this.detail);

  /// The narrowest row with the name beside the value, at the normal text size.
  static const _roomBeside = 240.0;

  final String name;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: LayoutBuilder(
        // With large text in a small window the words would be broken in two.
        builder: (context, constraints) => constraints.maxWidth < MediaQuery.textScalerOf(context).scale(_roomBeside)
            ? SizedBox(width: double.infinity, child: _Tile(name, value, detail))
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(flex: 2, child: ColumnName(name)),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(value, style: text.titleMedium, textAlign: TextAlign.end),
                        Text(detail, style: text.bodySmall, textAlign: TextAlign.end),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// All tasks: a table where it has the room, otherwise one block per task.
class TaskListCard extends StatelessWidget {
  /// Creates the card. [openTask] is the name of the one that is open beside it.
  const TaskListCard(this.list, {super.key, required this.widthClass, required this.now, this.openTask});

  /// The narrowest table.
  static const _roomForTable = 700.0;

  /// The tasks.
  final TaskListReply list;

  /// The window's class.
  final WidthClass widthClass;

  /// The time that "in 12 min" counts from.
  final DateTime now;

  /// The open task.
  final String? openTask;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.list;
    final onMac = context.select((HostController host) => host.value?.system == HostSystem.macos);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Larger text needs wider columns.
        final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final table = constraints.maxWidth >= _roomForTable * scale;
        return ActionCard(
          widthClass: widthClass,
          title: t.title,
          subtitle: t.subtitle,
          action: AppButton(
            context.t.common.refresh,
            semanticLabel: context.t.common.about(action: context.t.common.refresh, name: t.title),
            small: true,
            onPressed: context.read<TasksController>().refresh,
          ),
          children: [
            if (table)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _Columns(
                  scale: scale,
                  name: ColumnName(t.task),
                  place: ColumnName(t.isolation),
                  next: ColumnName(t.nextRun),
                  last: ColumnName(t.lastRun),
                  enabled: ColumnName(t.on),
                ),
              ),
            for (final task in list.tasks)
              table
                  ? _TableRow(task, key: ValueKey(task.task.name), now: now, scale: scale)
                  : _BlockRow(task, key: ValueKey(task.task.name), now: now, open: task.task.name == openTask),
            for (final task in list.tasks)
              if (task.place == TaskListReplyTaskPlace.unisolated)
                Note(t.unisolated(name: task.task.name), color: context.colors.warn)
              else if (task.place == TaskListReplyTaskPlace.unavailable)
                Note(
                  // The daemon knows why. Of a Mac with strict Docker so does the app, in the user's language.
                  onMac && task.task.level == ConfigTaskIsolation.strict && task.task.runsIn == ConfigTaskRuntime.docker
                      ? t.cannotRunMac(name: task.task.name)
                      : [t.cannotRun(name: task.task.name), ?task.placeProblem].join('\n'),
                  color: context.colors.warn,
                ),
          ],
        );
      },
    );
  }
}

/// The columns of the table, for its names and for each row.
class _Columns extends StatelessWidget {
  const _Columns({
    required this.scale,
    required this.name,
    required this.place,
    required this.next,
    required this.last,
    required this.enabled,
    this.action,
  });

  final double scale;
  final Widget name;
  final Widget place;
  final Widget next;
  final Widget last;
  final Widget enabled;
  final Widget? action;

  /// How a run can end, and the ones that have not.
  static const _states = [
    null,
    TaskRunRecordStatus.running,
    TaskRunRecordStatus.succeeded,
    TaskRunRecordStatus.failed,
    TaskRunRecordStatus.timedOut,
    TaskRunRecordStatus.cancelled,
    TaskRunRecordStatus.skipped,
    TaskRunRecordStatus.missed,
  ];

  /// The width of the longest of [words] in [style].
  static double _widest(BuildContext context, Iterable<String> words, TextStyle style) {
    final painter = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context));
    var widest = 0.0;
    for (final word in words) {
      painter
        ..text = TextSpan(text: word, style: style)
        ..layout();
      widest = max(widest, painter.width);
    }
    painter.dispose();
    return widest.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    // Wider than designed where the words of a language need it, with the padding of a badge and of a button.
    final states = _widest(context, [..._states.map(t.runStateWord), t.tasks.states.waiting], text.labelMedium!) + 18;
    final button = _widest(context, [t.tasks.runNow], text.labelLarge!) + 28;
    Widget cell(double width, Widget? child, {double least = 0}) => SizedBox(
      width: max(width * scale, least),
      child: Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: child),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: name),
          cell(116, place),
          cell(74, next),
          cell(88, last, least: states),
          cell(40, enabled),
          SizedBox(
            width: max(108 * scale, button),
            child: Align(alignment: AlignmentDirectional.centerEnd, heightFactor: 1, child: action),
          ),
        ],
      ),
    );
  }
}

/// The switch of a task's schedule.
class TaskSwitch extends StatelessWidget {
  /// Creates the switch.
  const TaskSwitch(this.task, {super.key});

  /// The task.
  final TaskListReplyTask task;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks;
    final controller = context.read<TasksController>();
    final canAct = context.select((TasksController tasks) => tasks.canAct);
    final name = task.task.name;
    return AppSwitch(
      label: t.list.schedule(name: name),
      value: task.enabled,
      onChanged: canAct
          ? (enabled) => runAction(
              context,
              () => controller.setEnabled(name, enabled: enabled),
              failureTitle: t.failures.enabled(name: name),
            )
          : null,
    );
  }
}

/// Runs a task now.
class RunNowButton extends StatelessWidget {
  /// Creates the button. [onStarted] is called when the daemon took the run.
  const RunNowButton(
    this.task, {
    super.key,
    this.label,
    this.kind = ButtonKind.plain,
    this.small = false,
    this.onStarted,
  });

  /// The task.
  final TaskListReplyTask task;

  /// The label, "Run now" without one.
  final String? label;

  /// How much it stands out.
  final ButtonKind kind;

  /// Whether it is in a row.
  final bool small;

  /// What happens next.
  final VoidCallback? onStarted;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks;
    final controller = context.read<TasksController>();
    final canAct = context.select((TasksController tasks) => tasks.canAct);
    final name = task.task.name;
    return AppButton(
      label ?? t.runNow,
      semanticLabel: label == null ? t.runNamed(name: name) : null,
      kind: kind,
      small: small,
      onPressed: canAct && task.place != TaskListReplyTaskPlace.unavailable
          ? () async {
              final started = await runAction(
                context,
                () => controller.run(name),
                failureTitle: t.failures.run(name: name),
              );
              if (started) onStarted?.call();
            }
          : null,
    );
  }
}

String _scheduleLine(BuildContext context, TaskListReplyTask task) => task.enabled
    ? context.t.scheduleText(
        task.task.schedule,
        localZone: context.select((TasksController tasks) => tasks.value?.localTimeZone),
      )
    : context.t.tasks.list.disabled;

String _nextRun(BuildContext context, TaskListReplyTask task, DateTime now) => switch (task.nextRun) {
  final time? => context.t.untilText(time.local, now: now),
  null => '—',
};

class _TableRow extends StatelessWidget {
  const _TableRow(this.task, {super.key, required this.now, required this.scale});

  final TaskListReplyTask task;
  final DateTime now;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = task.task.name;
    Widget line(String words, TextStyle? style) => Tooltip(
      message: words,
      excludeFromSemantics: true,
      child: Text(words, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: context.colors.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => context.read<ShellModel>().showTask(name),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _Columns(
                scale: scale,
                name: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    line(name, text.labelLarge!.copyWith(color: task.enabled ? null : context.colors.textMuted)),
                    line(_scheduleLine(context, task), text.bodySmall),
                  ],
                ),
                place: PlaceBadge(task.place),
                next: Text(_nextRun(context, task, now), style: text.bodySmall),
                last: RunStateBadge(task.lastRun),
                enabled: TaskSwitch(task),
                action: RunNowButton(task, small: true),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow(this.task, {super.key, required this.now, required this.open});

  final TaskListReplyTask task;
  final DateTime now;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final isolationLine = t.tasks.list.line(
      place: t.placeWord(task.place),
      next: _nextRun(context, task, now),
      last: t.runWord(task.lastRun),
    );
    final danger = task.place == TaskListReplyTaskPlace.unisolated;
    final warns = task.place == TaskListReplyTaskPlace.unavailable;
    return AppRow(
      highlighted: open,
      title: task.task.name,
      lines: [_scheduleLine(context, task), if (!danger && !warns) isolationLine],
      warning: warns ? isolationLine : null,
      error: danger ? isolationLine : null,
      trailing: TaskSwitch(task),
      buttons: [RunNowButton(task, small: true)],
      onTap: () => context.read<ShellModel>().showTask(task.task.name),
    );
  }
}
