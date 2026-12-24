import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/workflow_controller.dart';
import '../../components/app_row.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';

/// Runs a workflow file on this machine, to try it before it is pushed. A run goes on when the sheet closes.
class WorkflowSheet extends StatefulWidget {
  /// Creates the sheet.
  const WorkflowSheet({super.key});

  @override
  State<WorkflowSheet> createState() => _WorkflowSheetState();
}

class _WorkflowSheetState extends State<WorkflowSheet> {
  /// The key of the run in the [JobsController].
  static const _place = 'workflow';

  @override
  void initState() {
    super.initState();
    // Without a file there is only one thing to do here.
    if (context.read<WorkflowController>().file == null) _choose().ignore();
  }

  Future<void> _choose() async {
    final workflow = context.read<WorkflowController>();
    final path = await context.read<Desktop>().chooseFile(extensions: const ['yml', 'yaml']);
    if (path != null) await workflow.open(path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics;
    final workflow = context.watch<WorkflowController>();
    final jobs = context.watch<JobsController>();
    final file = workflow.file;
    final run = jobs[_place];
    final running = run?.isRunning ?? false;
    return AppSheet(
      title: t.tools.workflowTitle,
      subtitle: file?.path ?? t.tools.workflowSubtitle,
      actions: [
        if (file != null && !running)
          AppButton(
            run == null ? t.workflow.run : t.workflow.runAgain,
            onPressed: () =>
                runAction(context, () => jobs.start(_place, workflow.request), failureTitle: t.workflow.startFailed),
          ),
        AppButton(t.workflow.done, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context)),
      ],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(t.tools.chooseWorkflow, onPressed: running ? null : _choose),
        ),
        if (workflow.failure case final failure?)
          Semantics(liveRegion: true, child: Note(context.t.failureReason(failure), color: context.colors.error)),
        if (file != null) ...[
          AppSelect<String>(
            label: t.workflow.job,
            // An id of a job is never empty, so this can stand for all.
            value: workflow.job ?? '',
            options: {'': t.workflow.allJobs, ...file.jobs},
            onChanged: running ? null : (job) => workflow.job = job.isEmpty ? null : job,
          ),
          Column(
            children: [
              AppRow(title: t.workflow.name, value: file.name),
              AppRow(title: t.workflow.jobs, value: file.jobs.values.join(', ')),
            ],
          ),
        ],
        const JobPanel(_place),
      ],
    );
  }
}
