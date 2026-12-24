import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/tasks.dart';
import '../../../state/task_detail_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'task_card.dart';
import 'task_text.dart';

/// The newest runs of the open task. Choosing one shows its output.
class RunHistoryCard extends StatelessWidget {
  /// Creates the card.
  const RunHistoryCard(this.open, {super.key, required this.widthClass, required this.now, required this.onSelected});

  /// The most runs it shows.
  static const _shown = 10;

  /// The narrowest table.
  static const _roomForTable = 640.0;

  /// The task.
  final OpenTask open;

  /// The window's class.
  final WidthClass widthClass;

  /// The time that says which day is today.
  final DateTime now;

  /// Called with the id of the run that the user chooses.
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.history;
    final runs = open.detail.runs.take(_shown);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final table = constraints.maxWidth >= _roomForTable * scale;
        return AppCard(
          widthClass: widthClass,
          title: t.title,
          subtitle: t.subtitle,
          children: [
            if (runs.isEmpty) Note(t.none),
            if (table && runs.isNotEmpty)
              _row(scale, [
                ColumnName(t.started),
                ColumnName(t.trigger),
                ColumnName(t.duration),
                ColumnName(t.exit),
                ColumnName(t.result),
              ]),
            for (final run in runs) table ? _tableRow(context, run, scale) : _block(context, run),
          ],
        );
      },
    );
  }

  bool _isShown(TaskRunRecord run) => run.id == open.run?.id;

  String _duration(BuildContext context, TaskRunRecord run) => switch (run.endedAt) {
    final end? => context.t.runTime(end.toDateTime().difference(run.startedAt.toDateTime())),
    null => '—',
  };

  Widget _row(double scale, List<Widget> cells) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      spacing: 8,
      children: [
        for (final (index, cell) in cells.indexed)
          if (index == 0)
            Expanded(child: cell)
          else
            SizedBox(
              width: const [0.0, 144.0, 96.0, 64.0, 92.0][index] * scale,
              child: Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: cell),
            ),
      ],
    ),
  );

  Widget _tableRow(BuildContext context, TaskRunRecord run, double scale) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: _isShown(run),
      child: InkWell(
        onTap: () => onSelected(run.id),
        borderRadius: BorderRadius.circular(6),
        child: Ink(
          decoration: BoxDecoration(
            color: _isShown(run) ? context.colors.accent.withValues(alpha: 0.1) : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: _row(scale, [
            Text(context.dayAndTime(run.startedAt.local, now: now), style: text.labelLarge),
            AppBadge(context.t.triggerWord(run.trigger)),
            Text(_duration(context, run), style: text.bodySmall),
            Text(context.t.exitText(run), style: text.bodySmall),
            RunStateBadge(run.status),
          ]),
        ),
      ),
    );
  }

  Widget _block(BuildContext context, TaskRunRecord run) {
    final t = context.t;
    final exit = run.exitCode == null ? t.exitText(run) : t.tasks.history.exitCode(code: run.exitCode!);
    return Semantics(
      selected: _isShown(run),
      child: AppRow(
        highlighted: _isShown(run),
        title: context.dayAndTime(run.startedAt.local, now: now),
        lines: [
          t.tasks.history.line(trigger: t.triggerWord(run.trigger), duration: _duration(context, run), exit: exit),
        ],
        trailing: RunStateBadge(run.status),
        onTap: () => onSelected(run.id),
      ),
    );
  }
}
