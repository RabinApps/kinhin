import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/tasks.dart';
import '../../../state/task_checker.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/moment.dart';
import 'task_text.dart';

/// How a check goes, with the button that stops it, and what it found: one row per tool, the result, and the end of the
/// output of a run that failed.
class CheckResult extends StatelessWidget {
  /// Creates the result of [checker]; [never] is shown while there is none.
  const CheckResult(this.checker, {super.key, required this.never, this.isCurrent = true});

  /// The check.
  final TaskChecker checker;

  /// What to say before the first check.
  final String never;

  /// False when the report is about something else than what is on screen, and must not be shown.
  final bool isCurrent;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: checker,
    builder: (context, _) {
      final t = context.t;
      final colors = context.colors;
      return switch (checker) {
        TaskChecker(isRunning: true, :final silence) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Semantics(liveRegion: true, child: Note(t.tasks.check.running)),
            if (silence != null)
              Semantics(
                liveRegion: true,
                child: Note(t.tasks.check.silent(reason: t.failureReason(silence)), color: colors.warn),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                t.tasks.check.cancel,
                small: true,
                busy: checker.isStopping,
                onPressed: checker.isStopping ? null : checker.stop,
              ),
            ),
          ],
        ),
        TaskChecker(:final failure?) when isCurrent => Note(_failure(t, failure), color: colors.error),
        TaskChecker(:final report?) when isCurrent => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final tool in report.tools) _tool(context, tool),
            Note(t.checkSummary(report), color: report.passed ? colors.ok : colors.error),
            if (t.checkReason(report) case final reason?) Note(reason, color: colors.error),
            Note(t.tasks.check.checked(time: context.moment(report.checkedAt.local))),
            if (!report.passed && report.logTail.isNotEmpty) CodeBox(report.logTail.join('\n'), followEnd: true),
          ],
        ),
        _ => Note(never),
      };
    },
  );

  static Widget _tool(BuildContext context, TaskCheckResultTool tool) {
    final words = context.t.toolText(tool);
    // In Narrow the answer is under the name, where a missing tool needs its colour to be seen.
    final alarm =
        tool.state == TaskCheckResultToolState.missing && WidthClass.of(MediaQuery.sizeOf(context).width).isNarrow;
    return AppRow(title: tool.command, value: alarm ? null : words, error: alarm ? words : null);
  }

  static String _failure(Translations t, RpcFailure failure) =>
      failure is DaemonRefused ? failure.message : t.tasks.check.failed(reason: t.failureReason(failure));
}
