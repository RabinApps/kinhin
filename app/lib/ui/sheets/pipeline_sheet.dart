import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../../models/stage_timing.dart';
import '../../schema/pipeline.dart';
import '../../state/pipeline_controller.dart';
import '../../state/sheet_controllers.dart';
import '../components/app_dialog.dart';
import '../components/app_row.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/code_box.dart';
import '../components/line_icon.dart';
import '../components/live.dart';
import '../components/on_mac.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import '../words/common_words.dart';
import '../words/pipeline_words.dart';

/// Shows the pipeline of the job on [instance], which runs on [runtime]: its jobs, their steps, and what they print.
/// The times count to [now].
Future<void> showPipeline(
  BuildContext context,
  String instance, {
  required RuntimeId runtime,
  DateTime Function() now = DateTime.now,
}) => showSheet<void>(
  context,
  (_) => ChangeNotifierProvider(
    create: (context) => context.read<SheetControllers>().pipeline(instance),
    child: Builder(
      builder: (context) =>
          WhileShown(controllers: [context.read<PipelineController>()], child: _PipelineSheet(runtime, now)),
    ),
  ),
);

class _PipelineSheet extends StatefulWidget {
  const _PipelineSheet(this.runtime, this.now);

  final RuntimeId runtime;
  final DateTime Function() now;

  @override
  State<_PipelineSheet> createState() => _PipelineSheetState();
}

class _PipelineSheetState extends State<_PipelineSheet> {
  /// The times go on between two looks at the pipeline.
  late final Timer _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _openInBrowser(Uri address) async {
    final t = context.t.pipeline;
    if (await context.read<Desktop>().openLink(address) || !mounted) return;
    await showFailure(context, title: t.openFailed, message: '$address');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PipelineController>();
    final t = context.t;
    final pipeline = controller.pipeline;
    final job = controller.job;
    final view = _View(context, controller, widget.runtime, widget.now());
    final (title, subtitle, children) = switch (pipeline) {
      null => (t.pipeline.title, null, [view.empty()]),
      _ when job == null => view.jobs(pipeline),
      _ when controller.stage == null => view.steps(pipeline, job),
      _ => view.output(pipeline, job),
    };
    final narrow = WidthClass.of(MediaQuery.sizeOf(context).width).isNarrow;
    return PopScope(
      // In Narrow the arrow at the top is the way back, so it goes up one level at a time.
      canPop: !narrow || job == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) controller.back();
      },
      child: AppSheet(
        title: title,
        subtitle: subtitle,
        maxWidth: 620,
        actions: [
          if (job != null)
            AppButton(
              controller.stage == null ? t.pipeline.allJobs : t.pipeline.steps,
              icon: LineIcon.back,
              onPressed: controller.back,
            ),
          if (_webAddress(job?.url ?? pipeline?.detail.url) case final address?)
            AppButton(t.pipeline.openInBrowser, onPressed: () => _openInBrowser(address)),
          AppButton(t.common.close, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context)),
        ],
        children: children,
      ),
    );
  }
}

/// Only addresses of the web are opened: the text comes from a forge.
Uri? _webAddress(String? text) {
  final address = Uri.tryParse(text ?? '');
  return address != null && (address.isScheme('https') || address.isScheme('http')) && address.host.isNotEmpty
      ? address
      : null;
}

typedef _Content = (String title, String? subtitle, List<Widget> children);

/// What the sheet shows at each level, at one moment.
final class _View {
  _View(this.context, this.controller, this.runtime, this.now);

  final BuildContext context;
  final PipelineController controller;
  final RuntimeId runtime;
  final DateTime now;

  late final t = context.t;

  Widget _problem(String text) => Note(text, color: context.colors.error);

  Widget empty() => switch (controller) {
    PipelineController(:final failure?) => _problem(t.failureReason(failure)),
    PipelineController(value: null) => Note(t.pipeline.loading),
    _ => Note(context.onMac ? t.pipeline.none : t.pipeline.noneMachine),
  };

  _Content jobs(Pipeline pipeline) {
    final detail = pipeline.detail;
    final sha = detail.sha;
    final from = [?detail.repository, ?detail.ref, if (sha != null) sha.length > 7 ? sha.substring(0, 7) : sha];
    return (
      t.pipeline.heading(forge: t.forgeName(detail.forge), title: detail.title),
      from.isEmpty ? null : from.join(' · '),
      [
        ..._news(),
        if (detail.granularity == PipelineGranularity.job && controller.value!.endedAt == null)
          Note(t.pipeline.jobsOnly(forge: t.forgeName(detail.forge))),
        _rows([
          for (final job in detail.jobs)
            _stage(
              job.name,
              job.state,
              _timing(pipeline, job),
              lines: [
                [
                  t.stageState(job.state),
                  if (job.isCurrent) context.onMac ? t.pipeline.thisVm : t.pipeline.thisVmMachine,
                ].join(' · '),
              ],
              onTap: () => controller.openJob(job.id),
            ),
        ]),
      ],
    );
  }

  _Content steps(Pipeline pipeline, PipelineJob job) => (
    t.pipeline.stepsHeading(job: job.name),
    null,
    [
      ..._news(),
      if (job.steps.isEmpty) Note(t.pipeline.noSteps(forge: t.forgeName(pipeline.detail.forge))),
      _rows([
        AppRow(title: t.pipeline.wholeJob, onTap: controller.openOutput),
        for (final (index, step) in job.steps.indexed)
          _stage(
            step.name,
            step.state,
            _stepTiming(pipeline, job, index),
            onTap: () => controller.openOutput(step: index),
          ),
      ]),
      if (job.steps.isNotEmpty) Note(t.pipeline.stepsNote),
    ],
  );

  _Content output(Pipeline pipeline, PipelineJob job) {
    final detail = pipeline.detail;
    final step = controller.step;
    final state = step?.state ?? job.state;
    final timing = step == null ? _timing(pipeline, job) : _stepTiming(pipeline, job, controller.stage!.step!);
    final output = controller.output;
    final log = output?.log;
    final text = log?.text ?? '';
    final forge = t.forgeName(detail.forge);
    return (
      t.pipeline.heading(
        forge: forge,
        title:
            step?.name ??
            (detail.repository == null ? job.name : t.pipeline.jobHeading(job: job.name, repo: detail.repository!)),
      ),
      [
        switch (timing.elapsed) {
          final elapsed? when state == PipelineStepState.running => t.pipeline.runningFor(time: t.exactTime(elapsed)),
          final elapsed? => '${t.stageState(state)} · ${t.exactTime(elapsed)}',
          null => t.stageState(state),
        },
        if (timing.sinceFinish case final since?)
          since.inSeconds < 3 ? t.pipeline.finishedNow : t.pipeline.finishedAgo(time: t.shortTime(since)),
        if (timing.left case final left?) t.timeLeft(left),
      ].join(' · '),
      [
        ..._news(),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                [
                  t.pipeline.runner(name: job.runnerName ?? controller.instance),
                  t.runtimeName(runtime),
                  ?detail.repository,
                ].join(' · '),
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.textMuted),
              ),
            ),
            if (state == PipelineStepState.running && controller.value!.endedAt == null)
              AppBadge(t.pipeline.live, color: context.colors.ok),
          ],
        ),
        if (output?.failure case final failure?) _problem(t.failureReason(failure)),
        if (text.isNotEmpty)
          CodeBox(text.trimRight(), maxHeight: 320, followEnd: true)
        else if (output?.failure == null)
          Note(switch (output) {
            null => t.pipeline.loadingOutput,
            _ when state == PipelineStepState.pending => t.pipeline.notStarted,
            _ when log != null => t.pipeline.noOutput,
            _ when step == null => t.pipeline.noJobOutput(forge: forge),
            _ => t.pipeline.noStepOutput(forge: forge),
          }),
        if (log?.truncated ?? false) Note(t.pipeline.truncated),
      ],
    );
  }

  /// What is wrong, or that the job is over.
  List<Widget> _news() => [
    if (controller.failure case final failure?) _problem(t.failureReason(failure)),
    if (controller.value!.endedAt != null) Note(t.pipeline.ended),
  ];

  StageTiming _timing(Pipeline pipeline, PipelineJob job) => StageTiming(
    state: job.state,
    startedAt: job.startedAt,
    finishedAt: job.finishedAt,
    typical: pipeline.typical[(job: job.id, step: null)],
    now: controller.clockFor(job.state, now),
  );

  StageTiming _stepTiming(Pipeline pipeline, PipelineJob job, int index) {
    final step = job.steps[index];
    return StageTiming(
      state: step.state,
      startedAt: step.startedAt,
      finishedAt: step.finishedAt,
      typical: pipeline.typical[(job: job.id, step: index)],
      now: controller.clockFor(step.state, now),
    );
  }

  /// The rows bring their own space between them.
  Widget _rows(List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);

  Widget _stage(
    String name,
    PipelineStepState state,
    StageTiming timing, {
    List<String> lines = const [],
    required VoidCallback onTap,
  }) {
    final time = [
      if (state == PipelineStepState.pending) t.pipeline.waiting,
      if (timing.elapsed case final elapsed?) t.exactTime(elapsed),
      if (timing.left case final left?) t.timeLeft(left),
    ].join(' · ');
    final failed = state == PipelineStepState.failed;
    return AppRow(
      title: name,
      lines: failed ? const [] : lines,
      error: failed ? t.stageState(state) : null,
      value: '${stageMark(state)} $time'.trim(),
      onTap: onTap,
    );
  }
}
