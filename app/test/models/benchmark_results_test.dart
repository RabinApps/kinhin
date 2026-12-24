import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_app/models/benchmark_results.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

ToolchainBenchRow _row(String tool, {double? install, double? verify, double? workload}) => ToolchainBenchRow(
  tool: tool,
  runtime: 'docker',
  platform: 'linux/arm64',
  installer: 'mise',
  status: BenchmarkOutcome.ran,
  installMs: install,
  verifyMs: verify,
  workloadMs: workload,
);

BenchmarkSuiteResult _boot(List<int?> samples) => BenchmarkSuiteResult(
  name: 'boot',
  runtime: 'docker',
  status: BenchmarkOutcome.ran,
  notes: const [],
  steps: [for (final count in samples) BenchmarkStep(name: 'start', durationMs: 1, samples: count)],
);

void main() {
  test('each suite goes to its card', () {
    final results = BenchmarkResults(demoSuites);
    expect(results.boots.map((suite) => suite.runtime), ['tart', 'appleContainer', 'docker', 'host']);
    expect(results.steps.map((suite) => suite.name), ['casual', 'xcode']);
    expect(results.toolchains.map((suite) => suite.name), ['toolchains']);
  });

  test('tells how often the boots were measured when that is the same for all', () {
    expect(BenchmarkResults(demoSuites).bootSamples, 3);
    expect(
      BenchmarkResults([
        _boot([3, 5]),
      ]).bootSamples,
      isNull,
    );
    expect(
      BenchmarkResults([
        _boot([null]),
      ]).bootSamples,
      isNull,
    );
    expect(BenchmarkResults([]).bootSamples, isNull);
  });

  test('sorts the tools, and those without a time are last', () {
    final rows = [
      _row('node', install: 2, verify: 1, workload: 3),
      _row('flutter'),
      _row('go', install: 1, verify: 2, workload: 4),
    ];
    List<String> sorted(ToolchainColumn column, {bool ascending = true}) => [
      for (final row in sortToolchains(rows, column: column, ascending: ascending)) row.tool,
    ];
    expect(sorted(ToolchainColumn.tool), ['flutter', 'go', 'node']);
    expect(sorted(ToolchainColumn.tool, ascending: false), ['node', 'go', 'flutter']);
    expect(sorted(ToolchainColumn.install), ['go', 'node', 'flutter']);
    expect(sorted(ToolchainColumn.verify), ['node', 'go', 'flutter']);
    expect(sorted(ToolchainColumn.workload), ['node', 'go', 'flutter']);
  });

  test('says where a run is', () {
    expect(
      progressLine(
        const BenchmarkProgress(phase: 'running', suite: 'boot', runtime: 'docker', step: 'exec-ready', completed: []),
      ),
      'boot › docker › exec-ready',
    );
    expect(progressLine(const BenchmarkProgress(phase: 'preparing', completed: [])), 'preparing');
  });
}
