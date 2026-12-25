import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../schema/background_job.dart';
import '../../state/jobs_controller.dart';
import '../theme/colors.dart';
import '../words/common_words.dart';
import 'basics.dart';
import 'code_box.dart';
import 'on_mac.dart';
import 'run_action.dart';

/// The long work of one [place] in the app: how far it is, its output, and Cancel. Nothing when it has none.
class JobPanel extends StatelessWidget {
  /// Creates the panel.
  const JobPanel(this.place, {super.key, this.commandOf});

  /// The key the job was started with.
  final Object place;

  /// The command that does by hand what the job did, to offer it when the job failed; null when there is none.
  final String? Function(JobRequest request)? commandOf;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JobsController>();
    final job = controller[place];
    if (job == null) return const SizedBox.shrink();
    final t = context.t;
    final colors = context.colors;
    final (words, color) = switch (job.state) {
      JobState.running => (t.jobs.running, null),
      JobState.succeeded => (t.jobs.succeeded, colors.ok),
      JobState.failed => (
        [
          t.jobs.failed(reason: job.error ?? ''),
          if (job.command ?? commandOf?.call(job.request) case final command? when command.isNotEmpty)
            context.onMac ? t.jobs.byHand(command: command) : t.jobs.byHandMachine(command: command),
        ].join(),
        colors.error,
      ),
      JobState.cancelled => (t.jobs.cancelled, null),
    };
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              Expanded(
                child: Semantics(liveRegion: true, child: Note(words, color: color)),
              ),
              if (job.isRunning)
                AppButton(
                  t.common.cancel,
                  small: true,
                  onPressed: () =>
                      runAction(context, () => controller.cancel(place), failureTitle: t.jobs.cancelFailed),
                )
              else
                AppButton(
                  t.common.dismiss,
                  semanticLabel: t.common.about(action: t.common.dismiss, name: words),
                  small: true,
                  onPressed: () => controller.dismiss(place),
                ),
            ],
          ),
          if (job.failure case final failure? when job.isRunning)
            Note(t.jobs.lost(reason: t.failureReason(failure)), color: colors.warn),
          if (job.progress case final progress? when job.isRunning)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ShareBar(progress, label: t.jobs.running),
            ),
          if (job.lines.isNotEmpty) CodeBox(job.lines.join('\n'), maxHeight: 160, followEnd: true),
        ],
      ),
    );
  }
}
