import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../../schema/workflow_test.dart';
import '../../state/jobs_controller.dart';
import '../../state/sheet_controllers.dart';
import '../../state/workflow_test_controller.dart';
import '../components/app_row.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/fields.dart';
import '../components/job_panel.dart';
import '../theme/colors.dart';
import '../words/common_words.dart';
import '../words/pipeline_words.dart';

/// Opens "Test a workflow": runs a workflow file on this machine before it goes to a forge.
Future<void> showWorkflowTest(BuildContext context) => showSheet<void>(
  context,
  (_) => ChangeNotifierProvider(
    create: (context) => context.read<SheetControllers>().workflowTest(),
    child: const _WorkflowTestSheet(),
  ),
);

class _WorkflowTestSheet extends StatefulWidget {
  const _WorkflowTestSheet();

  @override
  State<_WorkflowTestSheet> createState() => _WorkflowTestSheetState();
}

class _WorkflowTestSheetState extends State<_WorkflowTestSheet> {
  @override
  void initState() {
    super.initState();
    // There is nothing else to do here first, unless a test is already under way.
    if (context.read<JobsController>()[WorkflowTestController.place] == null) unawaited(_choose());
  }

  Future<void> _choose() async {
    final controller = context.read<WorkflowTestController>();
    final path = await context.read<Desktop>().chooseFile(extensions: const ['yml', 'yaml']);
    if (path != null && mounted) await controller.open(path);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WorkflowTestController>();
    // The rows and the buttons depend on whether the test runs.
    context.watch<JobsController>();
    final t = context.t;
    final words = t.tools.workflow;
    final file = controller.file;
    final report = controller.report;
    final running = controller.isRunning;
    return AppSheet(
      title: words.title,
      subtitle: file?.path ?? words.subtitle,
      maxWidth: 560,
      actions: [
        if (file != null && file.jobs.isNotEmpty)
          AppButton(report == null ? words.run : words.runAgain, onPressed: running ? null : controller.run),
        AppButton(words.done, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context)),
      ],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(words.choose, onPressed: running ? null : _choose),
        ),
        if (controller.failure case final failure?) Note(t.failureReason(failure), color: context.colors.error),
        if (file != null) ...[
          AppRow(title: words.name, value: file.name),
          if (file.jobs.isEmpty)
            Note(words.noJobs)
          else ...[
            FieldGrid(
              children: [
                AppSelect<String>(
                  label: words.job,
                  semanticLabel: words.jobLabel,
                  // The empty id stands for all jobs: a select has no choice for null.
                  value: controller.job ?? '',
                  options: {'': words.allJobs, ...file.jobs},
                  onChanged: running ? null : (job) => controller.job = job.isEmpty ? null : job,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final MapEntry(key: id, value: name) in file.jobs.entries)
                  if (controller.job == null || controller.job == id) _jobRow(context, name, report?.jobs[id]),
              ],
            ),
          ],
          if (report != null && !running) ..._result(context, report),
        ],
        const JobPanel(WorkflowTestController.place),
      ],
    );
  }

  Widget _jobRow(BuildContext context, String name, WorkflowJobResult? result) {
    final words = context.t.tools.workflow;
    final failed = result?.state == PipelineStepState.failed;
    return AppRow(
      title: name,
      error: failed ? context.t.pipeline.states.failed : null,
      value: switch (result) {
        null || WorkflowJobResult(state: PipelineStepState.pending) => words.pending,
        WorkflowJobResult(state: PipelineStepState.running) => words.running,
        WorkflowJobResult(:final state, :final duration) => [
          stageMark(state),
          if (duration == null) context.t.stageState(state) else context.t.exactTime(duration),
        ].join(' '),
      },
    );
  }

  /// A run that left something out proves less than a pass on a forge would, and says so.
  List<Widget> _result(BuildContext context, WorkflowReport report) {
    final words = context.t.tools.workflow;
    final failed = report.jobs.values.where((job) => job.state == PipelineStepState.failed).length;
    return [
      if (failed > 0)
        Note(words.failedJobs(n: failed), color: context.colors.error)
      else if (report.unsupported > 0)
        Note(words.partial(n: report.unsupported), color: context.colors.warn),
      if (report.notices.isNotEmpty) Note(report.notices.join('\n')),
    ];
  }
}
