import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import '../rpc/rpc_failure.dart';
import 'live_controller.dart';

/// The daemon's latest benchmark; [run] is null when there was none.
typedef LatestBenchmark = ({BenchmarkRunStatus? run});

/// Benchmarks: what to measure, the run under way whoever started it, and the reports of earlier runs.
final class BenchmarksController extends LiveController<LatestBenchmark> {
  /// Creates the controller.
  BenchmarksController(this._client) : super(watchedInterval: const Duration(seconds: 2));

  final DiagnosticsClient _client;
  Set<BenchmarkOptionsSuite> _suites = {
    BenchmarkOptionsSuite.boot,
    BenchmarkOptionsSuite.casual,
    BenchmarkOptionsSuite.xcode,
    BenchmarkOptionsSuite.large,
  };
  BenchmarkOptionsIntensity _intensity = BenchmarkOptionsIntensity.quick;
  List<BenchReportEntry>? _history;
  BenchmarkReport? _chosen;
  BenchmarkRunStatus? _ended;

  /// What to measure.
  Set<BenchmarkOptionsSuite> get suites => _suites;

  /// How thorough to be.
  BenchmarkOptionsIntensity get intensity => _intensity;
  set intensity(BenchmarkOptionsIntensity intensity) {
    _intensity = intensity;
    notify();
  }

  /// Adds [suite] to what to measure, or takes it out.
  void select(BenchmarkOptionsSuite suite, {required bool selected}) {
    _suites = selected ? {..._suites, suite} : ({..._suites}..remove(suite));
    notify();
  }

  /// Whether the choices make a run of half an hour.
  bool get isLong =>
      _suites.contains(BenchmarkOptionsSuite.toolchains) && _intensity == BenchmarkOptionsIntensity.thorough;

  /// Whether a benchmark runs.
  bool get isRunning => value?.run?.state == BenchmarkRunStatusState.running;

  /// Whether a benchmark can start.
  bool get canRun => canAct && !isRunning && _suites.isNotEmpty;

  /// The run that ended while the app watched, until the next one starts.
  BenchmarkRunStatus? get ended => _ended;

  /// The runs that left a report, the newest first. Empty when the daemon cannot list them.
  List<BenchReportEntry> get history => _history ?? const [];

  /// The report on screen: the one the user chose, or the latest.
  BenchmarkReport? get report => _chosen ?? value?.run?.report;

  /// The results on screen: those of the [report], or what a run without one has measured so far.
  List<BenchmarkSuiteResult> get results => report?.suites ?? value?.run?.progress.completed ?? const [];

  @override
  Future<LatestBenchmark> fetch() async {
    final before = value?.run;
    final run = await _client.benchmark();
    final runs = run?.state == BenchmarkRunStatusState.running;
    final isNew = run?.runId != before?.runId;
    if (runs && isNew) {
      _chosen = null;
      _ended = null;
    }
    // A short run may start and end between two looks.
    if (value != null && !runs && (isNew || isRunning)) {
      _chosen = null;
      _ended = run;
      _history = null;
    }
    if (_history == null) await _readHistory(showNewest: run == null);
    return (run: run);
  }

  /// A daemon that cannot list its reports still runs benchmarks.
  Future<void> _readHistory({required bool showNewest}) async {
    try {
      final history = await _client.benchmarkHistory();
      if (showNewest && history.isNotEmpty) _chosen = await _client.benchmarkReport(history.first.runId);
      _history = history;
    } on DaemonTooOld {
      _history = const [];
    } on RpcFailure {
      // The next look tries again.
    }
  }

  /// Starts a benchmark with the choices, which the user has confirmed.
  Future<void> start() => act(#start, () async {
    await _client.startBenchmark(
      BenchmarkOptions(
        // In the order of the page, not of the clicks.
        suites: BenchmarkOptionsSuite.known.where(_suites.contains).toList(),
        intensity: _intensity,
        allToolchains: _suites.contains(BenchmarkOptionsSuite.toolchains),
        toolchains: const [],
        confirmed: true,
        force: false,
        includeHost: false,
        keep: false,
      ),
    );
    _ended = null;
    _chosen = null;
  });

  /// Stops the benchmark that runs.
  Future<void> cancel() => act(#cancel, () => _client.cancelBenchmark(value!.run!.runId));

  /// Shows the saved report of the run [runId].
  Future<void> show(String runId) async {
    _chosen = await _client.benchmarkReport(runId);
    notify();
  }
}
