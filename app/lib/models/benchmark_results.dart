import 'package:kinhin_schema/kinhin_schema.dart';

/// The columns of the toolchains table.
enum ToolchainColumn {
  /// The tool's name.
  tool,

  /// The time to install it.
  install,

  /// The time to check it.
  verify,

  /// The time to build something with it.
  workload,
}

/// The results of a benchmark, by the card they go to.
final class BenchmarkResults {
  /// Sorts [suites].
  BenchmarkResults(List<BenchmarkSuiteResult> suites)
    : boots = [
        for (final suite in suites)
          if (suite.name == BenchmarkOptionsSuite.boot.raw) suite,
      ],
      steps = [
        for (final suite in suites)
          if (suite.name != BenchmarkOptionsSuite.boot.raw && suite.toolchains == null) suite,
      ],
      toolchains = [
        for (final suite in suites)
          if (suite.toolchains != null) suite,
      ];

  /// The boot times, one entry for each runtime. They share a card, to compare them.
  final List<BenchmarkSuiteResult> boots;

  /// The suites that are a list of steps.
  final List<BenchmarkSuiteResult> steps;

  /// The suites with a table of tools.
  final List<BenchmarkSuiteResult> toolchains;

  /// How many times each boot was measured; null when that differs or is not known.
  int? get bootSamples {
    final samples = {
      for (final suite in boots)
        for (final step in suite.steps) step.samples,
    };
    return samples.length == 1 ? samples.single : null;
  }
}

/// [rows] in the order of [column]. Tools without a time are last, or first when it goes down.
List<ToolchainBenchRow> sortToolchains(
  List<ToolchainBenchRow> rows, {
  required ToolchainColumn column,
  required bool ascending,
}) {
  int compareTimes(double? a, double? b) => (a ?? double.infinity).compareTo(b ?? double.infinity);
  final sorted = List.of(rows)
    ..sort((a, b) {
      final order = switch (column) {
        ToolchainColumn.tool => 0,
        ToolchainColumn.install => compareTimes(a.installMs, b.installMs),
        ToolchainColumn.verify => compareTimes(a.verifyMs, b.verifyMs),
        ToolchainColumn.workload => compareTimes(a.workloadMs, b.workloadMs),
      };
      return order != 0 ? order : a.tool.compareTo(b.tool);
    });
  return ascending ? sorted : sorted.reversed.toList();
}

/// Where a benchmark is: "boot › docker › exec-ready". These are names of measurements, the same in every language.
String progressLine(BenchmarkProgress progress) =>
    [if (progress.phase != 'running') progress.phase, ?progress.suite, ?progress.runtime, ?progress.step].join(' › ');
