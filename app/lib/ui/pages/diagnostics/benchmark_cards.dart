import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/benchmark_results.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'diagnostics_text.dart';

/// The words of a benchmark's results. The names of phases and steps are the same in every language.
extension on Translations {
  /// The runtime a suite ran in, with its system unless the name says it: "Docker · linux/arm64".
  String place(BenchmarkSuiteResult suite) {
    final runtime = runtimeName(RuntimeId(suite.runtime));
    return switch (suite.platform) {
      final platform? when !runtime.contains(platform) => '$runtime · $platform',
      _ => runtime,
    };
  }

  /// The title of a suite's card: "Casual — macOS (Tart)".
  String suiteTitle(BenchmarkSuiteResult suite) {
    final names = diagnostics.suites;
    final name = switch (BenchmarkOptionsSuite(suite.name)) {
      BenchmarkOptionsSuite.casual => names.casual,
      BenchmarkOptionsSuite.xcode => names.xcode,
      BenchmarkOptionsSuite.large => names.large,
      BenchmarkOptionsSuite.toolchains => names.toolchains,
      BenchmarkOptionsSuite.video => names.video,
      final other => other.raw,
    };
    return '$name — ${place(suite)}';
  }

  /// Why a suite has no numbers; null when it ran.
  String? problem(BenchmarkSuiteResult suite) => switch (suite.status) {
    BenchmarkOutcome.skipped => diagnostics.benchmarks.skipped(reason: suite.skipReason ?? ''),
    BenchmarkOutcome.failed => diagnostics.benchmarks.failed(reason: suite.error ?? ''),
    _ => null,
  };
}

Color? _problemColor(BuildContext context, BenchmarkSuiteResult suite) =>
    suite.status == BenchmarkOutcome.failed ? context.colors.error : null;

/// How long each runtime took to boot, in one card to compare them.
class BootCard extends StatelessWidget {
  /// Creates the card.
  const BootCard(this.results, {super.key, required this.widthClass});

  /// The results.
  final BenchmarkResults results;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final samples = results.bootSamples;
    return AppCard(
      widthClass: widthClass,
      title: t.diagnostics.benchmarks.comparison,
      subtitle: samples == null ? t.diagnostics.benchmarks.median : t.diagnostics.benchmarks.medianOf(n: samples),
      children: [
        for (final suite in results.boots)
          for (final step in suite.steps)
            AppRow(title: '${t.place(suite)} · ${step.name}', value: measuredTime(step.durationMs)),
        for (final suite in results.boots)
          if (t.problem(suite) case final problem?)
            Note('${t.place(suite)}: $problem', color: _problemColor(context, suite)),
      ],
    );
  }
}

/// The steps of one suite with their times.
class StepsCard extends StatelessWidget {
  /// Creates the card.
  const StepsCard(this.suite, {super.key, required this.widthClass});

  /// The suite.
  final BenchmarkSuiteResult suite;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      widthClass: widthClass,
      title: t.suiteTitle(suite),
      children: [
        if (t.problem(suite) case final problem?) Note(problem, color: _problemColor(context, suite)),
        for (final step in suite.steps)
          AppRow(
            title: step.name,
            value: step.skipped ?? false ? t.diagnostics.benchmarks.stepSkipped : measuredTime(step.durationMs),
            lines: [
              [
                if (step case BenchmarkStep(:final minMs?, :final maxMs?, :final samples?) when samples > 1)
                  '${measuredTime(minMs)} – ${measuredTime(maxMs)}',
                if (step.throughput case final throughput?)
                  t.diagnostics.benchmarks.throughput(size: fileSize(throughput)),
                ?step.note,
              ].join(' · '),
            ],
          ),
      ],
    );
  }
}

/// The table of one suite's tools. A click on a column's name sorts by it, and a second one turns the order around.
class ToolchainsCard extends StatefulWidget {
  /// Creates the card.
  const ToolchainsCard(this.suite, {super.key, required this.widthClass});

  /// The suite.
  final BenchmarkSuiteResult suite;

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<ToolchainsCard> createState() => _ToolchainsCardState();
}

class _ToolchainsCardState extends State<ToolchainsCard> {
  ToolchainColumn _column = ToolchainColumn.tool;
  bool _ascending = true;

  void _sortBy(ToolchainColumn column) => setState(() {
    _ascending = column != _column || !_ascending;
    _column = column;
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.benchmarks;
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final rows = sortToolchains(widget.suite.toolchains!, column: _column, ascending: _ascending);
    String time(double? milliseconds) => milliseconds == null ? '—' : measuredTime(milliseconds);
    Widget cell(String words, {Color? color}) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 20, top: 5, bottom: 5),
      child: Text(words, style: text.bodySmall!.copyWith(color: color ?? colors.text)),
    );
    Widget header(ToolchainColumn column, String name) => Semantics(
      button: true,
      label: t.sortBy(column: name),
      excludeSemantics: true,
      onTap: () => _sortBy(column),
      child: InkWell(
        onTap: () => _sortBy(column),
        child: cell([name, if (column == _column) _ascending ? '↑' : '↓'].join(' '), color: colors.textMuted),
      ),
    );
    return AppCard(
      widthClass: widget.widthClass,
      title: context.t.suiteTitle(widget.suite),
      children: [
        const SizedBox(height: 6),
        // The table keeps its columns in a narrow window, and scrolls inside the card.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            children: [
              TableRow(
                children: [
                  header(ToolchainColumn.tool, t.tool),
                  header(ToolchainColumn.install, t.install),
                  header(ToolchainColumn.verify, t.verify),
                  header(ToolchainColumn.workload, t.workload),
                ],
              ),
              for (final row in rows)
                TableRow(
                  children: [
                    cell(row.tool, color: row.status == BenchmarkOutcome.failed ? colors.error : null),
                    cell(time(row.installMs)),
                    cell(time(row.verifyMs)),
                    cell(time(row.workloadMs)),
                  ],
                ),
            ],
          ),
        ),
        for (final row in rows)
          if (row.note ?? row.skipReason case final note?) Note('${row.tool}: $note'),
      ],
    );
  }
}
