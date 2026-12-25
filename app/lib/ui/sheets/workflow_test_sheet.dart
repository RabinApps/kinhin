import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../../state/job_places.dart';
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
    unawaited(_begin());
  }

  /// There is nothing else to do here first than to choose a file, unless a test is already under way.
  Future<void> _begin() async {
    if (!await context.read<WorkflowTestController>().resume() && mounted) await _choose();
  }

  Future<void> _choose() async {
    final controller = context.read<WorkflowTestController>();
    final path = await context.read<Desktop>().chooseFile(extensions: const ['yml', 'yaml']);
    if (path != null && mounted) await controller.open(path);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WorkflowTestController>();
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
                  options: {'': words.allJobs, for (final job in file.jobs) job.id: job.name},
                  onChanged: running ? null : (job) => controller.job = job.isEmpty ? null : job,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final job in file.jobs)
                  if (controller.job == null || controller.job == job.id)
                    _jobRow(context, job, report?.jobs.where((result) => result.id == job.id).firstOrNull),
              ],
            ),
          ],
          if (report != null && !running)
            ..._result(context, report)
          else if (file.jobs.isNotEmpty)
            Note(words.reach(folder: file.folder), color: context.colors.warn),
        ],
        const JobPanel(JobPlaces.workflow),
      ],
    );
  }

  Widget _jobRow(BuildContext context, WorkflowReadJob job, WorkflowTestJob? result) {
    final words = context.t.tools.workflow;
    final failed = result?.state == PipelineStepState.failed;
    return AppRow(
      title: job.name,
      lines: [?job.unsupported],
      error: failed ? context.t.pipeline.states.failed : null,
      value: switch (result) {
        null || WorkflowTestJob(state: PipelineStepState.pending) => words.pending,
        WorkflowTestJob(state: PipelineStepState.running) => words.running,
        WorkflowTestJob(:final state, :final durationSeconds) => [
          stageMark(state),
          if (durationSeconds == null)
            context.t.stageState(state)
          else
            context.t.exactTime(Duration(seconds: durationSeconds)),
        ].join(' '),
      },
    );
  }

  /// A run that left something out proves less than a pass on a forge would, and says so.
  List<Widget> _result(BuildContext context, WorkflowTestStatus report) {
    final words = context.t.tools.workflow;
    final failed = report.jobs.where((job) => job.state == PipelineStepState.failed).length;
    return [
      if (failed > 0)
        Note(words.failedJobs(n: failed), color: context.colors.error)
      else if (report.unsupportedSkips.isNotEmpty)
        Note(words.partial(n: report.unsupportedSkips.length), color: context.colors.warn),
      if ({...report.unsupportedSkips, ...report.notices} case final lines when lines.isNotEmpty)
        Note(lines.join('\n')),
    ];
  }
}
