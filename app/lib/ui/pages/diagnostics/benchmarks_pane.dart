import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/benchmark_results.dart';
import '../../../state/benchmarks_controller.dart';
import '../../../state/fleet_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'benchmark_cards.dart';
import 'diagnostics_text.dart';
import 'pane_frame.dart';

/// Measures how fast the machine boots, builds and installs, and shows what it found.
class BenchmarksPane extends StatelessWidget {
  /// Creates the pane.
  const BenchmarksPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<BenchmarksController>();
    final widthClass = frame.widthClass;
    final results = BenchmarkResults(controller.results);
    return frame.cards(
      context,
      banners: connectionBanners(context, [controller], widthClass: widthClass),
      columns: [
        [
          _SetupCard(widthClass: widthClass),
          if (controller.value?.run case final run? when controller.isRunning)
            AppCard(
              widthClass: widthClass,
              title: context.t.diagnostics.benchmarks.running,
              children: [
                AppRow(
                  title: progressLine(run.progress),
                  value: context.t.shortTime(Duration(seconds: run.elapsedSeconds.round())),
                ),
              ],
            ),
        ],
        [
          if (results.boots.isNotEmpty) BootCard(results, widthClass: widthClass),
          for (final suite in results.steps) StepsCard(suite, widthClass: widthClass),
          for (final suite in results.toolchains) ToolchainsCard(suite, widthClass: widthClass),
        ],
        [if (controller.history.isNotEmpty) _HistoryCard(widthClass: widthClass)],
      ],
    );
  }
}

/// What to measure, and Run or Cancel.
class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.widthClass});

  final WidthClass widthClass;

  /// Asks first, because a benchmark pauses the fleet.
  Future<void> _run(BuildContext context) async {
    final t = context.t.diagnostics.benchmarks;
    final onMac = context.isOnMac;
    final controller = context.read<BenchmarksController>();
    final fleet = context.read<FleetController>();
    await fleet.refresh();
    if (!context.mounted) return;
    final live = [
      for (final record in fleet.value?.records ?? const <VmRecord>[])
        if (record.phase != VmPhase.deleting && record.phase != VmPhase.failed) record,
    ].length;
    final confirmed = await confirmDanger(
      context,
      title: t.confirmTitle,
      message: [
        if (live > 0)
          (onMac ? t.confirmLive(n: live) : t.confirmLiveMachine(n: live))
        else
          (onMac ? t.confirmIdle : t.confirmIdleMachine),
        if (controller.isLong) t.toolchainsWarning,
      ].join('\n\n'),
      confirm: t.confirm,
      kind: ButtonKind.primary,
    );
    if (confirmed && context.mounted) await runAction(context, controller.start, failureTitle: t.startFailed);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics;
    final colors = context.colors;
    final controller = context.watch<BenchmarksController>();
    final report = controller.report;
    final running = controller.isRunning;
    final suites = {
      BenchmarkOptionsSuite.boot: (t.suites.boot, t.suites.bootDetail),
      BenchmarkOptionsSuite.casual: (t.suites.casual, t.suites.casualDetail),
      BenchmarkOptionsSuite.xcode: (t.suites.xcode, t.suites.xcodeDetail),
      BenchmarkOptionsSuite.large: (t.suites.large, t.suites.largeDetail),
      BenchmarkOptionsSuite.toolchains: (t.suites.toolchains, t.suites.toolchainsDetail),
      BenchmarkOptionsSuite.video: (t.suites.video, t.suites.videoDetail),
    };
    return AppCard(
      widthClass: widthClass,
      title: t.benchmarks.title,
      subtitle: context.onMac ? t.benchmarks.subtitleMac : t.benchmarks.subtitleMachine,
      children: [
        if (report != null)
          Note(
            t.benchmarks.lastRun(
              when: context.t.ago(report.finishedAt.toDateTime(), DateTime.now()),
              chip: report.host.chip,
            ),
          ),
        const SizedBox(height: 10),
        FieldGrid(
          children: [
            for (final MapEntry(key: suite, value: (name, detail)) in suites.entries)
              AppCheckbox(
                name,
                detail: detail,
                value: controller.suites.contains(suite),
                onChanged: running ? null : (selected) => controller.select(suite, selected: selected),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              AppSegments<BenchmarkOptionsIntensity>(
                value: controller.intensity,
                options: {
                  BenchmarkOptionsIntensity.quick: t.benchmarks.quick,
                  BenchmarkOptionsIntensity.thorough: t.benchmarks.thorough,
                },
                onChanged: running ? null : (intensity) => controller.intensity = intensity,
              ),
              if (running)
                AppButton(
                  context.t.common.cancel,
                  onPressed: controller.canAct
                      ? () => runAction(context, controller.cancel, failureTitle: t.benchmarks.cancelFailed)
                      : null,
                )
              else
                AppButton(
                  t.benchmarks.run,
                  kind: ButtonKind.primary,
                  onPressed: controller.canRun ? () => _run(context) : null,
                ),
            ],
          ),
        ),
        if (controller.isLong) Note(t.benchmarks.toolchainsWarning, color: colors.warn),
        if (controller.ended case final ended?)
          switch (ended.state) {
            BenchmarkRunStatusState.finished => Note(t.benchmarks.finished, color: colors.ok),
            BenchmarkRunStatusState.cancelled => Note(t.benchmarks.cancelled),
            _ => Note(t.benchmarks.failed(reason: ended.error ?? ''), color: colors.error),
          },
      ],
    );
  }
}

/// The saved reports. A click shows one.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.widthClass});

  final WidthClass widthClass;

  /// As many as the page lists; the daemon keeps more.
  static const _shown = 10;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.benchmarks;
    final controller = context.watch<BenchmarksController>();
    final words = MaterialLocalizations.of(context);
    return AppCard(
      widthClass: widthClass,
      title: t.history,
      subtitle: t.historyHint,
      children: [
        for (final BenchReportEntry(:runId, :startedAt) in controller.history.take(_shown))
          AppRow(
            title:
                '${words.formatMediumDate(startedAt.toDateTime().toLocal())}, '
                '${TimeOfDay.fromDateTime(startedAt.toDateTime().toLocal()).format(context)}',
            value: context.t.ago(startedAt.toDateTime(), DateTime.now()),
            highlighted: runId == controller.report?.runId,
            onTap: () => runAction(context, () => controller.show(runId), failureTitle: t.readFailed),
          ),
      ],
    );
  }
}
