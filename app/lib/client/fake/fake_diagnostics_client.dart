import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/container_listing.dart';
import '../../schema/doctor_report.dart';
import '../../schema/video_project.dart';
import '../../schema/workflow_file.dart';
import '../diagnostics_client.dart';
import 'demo_diagnostics.dart';
import 'fake_connection.dart';

/// The Diagnostics page, in memory.
final class FakeDiagnosticsClient implements DiagnosticsClient {
  /// Creates it on [connection].
  FakeDiagnosticsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// What the checks find.
  DoctorReport report = demoReport;

  /// What the Keychain repair comes to.
  CredentialRepair repair = const CredentialRepair(total: 3, restored: 3, verified: true);

  /// Whether healing is on.
  bool healingEnabled = true;

  /// Whether safe fixes run by themselves.
  bool healingAutomatic = true;

  /// Who advises on problems that no rule covers.
  String? healingAdvisor = 'Claude Haiku';

  /// The journal, the newest first.
  late List<HealingEvent> healingEvents = demoHealingEvents(DateTime.now());

  /// The log.
  late List<LogEntry> log = demoLog(DateTime.now());

  /// The benchmark under way or the last one.
  BenchmarkRunStatus? run;

  /// Why the next benchmark fails; null when it works.
  String? benchmarkError;

  /// Every benchmark that was asked for, for tests.
  final List<BenchmarkOptions> benchmarksStarted = [];

  /// The saved reports, the newest first.
  late List<BenchmarkReport> reports = [
    demoBenchmark('bench-1', DateTime.now().subtract(const Duration(hours: 2, minutes: 6)), demoSuites),
    demoBenchmark('bench-0', DateTime.now().subtract(const Duration(days: 3)), demoSuites.take(3).toList()),
  ];

  /// The tools that are installed.
  List<RuntimeId> containerTools = [RuntimeId.appleContainer, RuntimeId.docker];

  final Map<RuntimeId, List<ContainerItem>> _containers = demoContainers();
  final List<String> _volumes = ['pgdata'];
  final Map<String, List<String>> _videos = {};

  @override
  Future<DoctorReport> doctor() async {
    connection.check();
    return report;
  }

  @override
  Future<CredentialRepair> repairCredentials() async {
    connection.check();
    return repair;
  }

  @override
  Future<HealingSnapshot> healing() async {
    connection.check();
    return HealingSnapshot(
      enabled: healingEnabled,
      automatic: healingAutomatic,
      advisor: healingAdvisor,
      events: List.of(healingEvents),
    );
  }

  @override
  Future<void> approveHealing(String id) => _close(id, HealingEventOutcome.succeeded);

  @override
  Future<void> dismissHealing(String id) => _close(id, HealingEventOutcome.dismissed);

  Future<void> _close(String id, HealingEventOutcome outcome) async {
    connection.check();
    final index = healingEvents.indexWhere((event) => event.id == id);
    if (index < 0) throw DaemonRefused("no healing event '$id'");
    healingEvents[index] = HealingEvent.fromJson({
      ...healingEvents[index].toJson(),
      'signal': healingEvents[index].signal.toJson(),
      'outcome': outcome.raw,
      'updatedAt': ReferenceDate.fromDateTime(DateTime.now()).seconds,
    });
  }

  /// Writes a line to the log.
  void addLog(String message, {String level = 'info', String component = 'fleet'}) => log.add(
    LogEntry(
      seq: log.length + 1,
      level: level,
      component: component,
      message: message,
      timestamp: ReferenceDate.fromDateTime(DateTime.now()),
    ),
  );

  @override
  Future<List<LogEntry>> logs() async {
    connection.check();
    return List.of(log);
  }

  @override
  Future<String> logsFolder() async {
    connection.check();
    return '/Users/me/Library/Application Support/Kinhin/logs';
  }

  @override
  Future<void> startBenchmark(BenchmarkOptions options) async {
    connection.check();
    benchmarksStarted.add(options);
    run = _look('bench-${benchmarksStarted.length + 1}', DateTime.now(), const []);
  }

  List<BenchmarkSuiteResult> get _planned {
    final wanted = benchmarksStarted.last.suites.map((suite) => suite.raw).toSet();
    return demoSuites.where((suite) => wanted.contains(suite.name)).toList();
  }

  BenchmarkRunStatus _look(
    String id,
    DateTime startedAt,
    List<BenchmarkSuiteResult> completed, {
    BenchmarkRunStatusState state = BenchmarkRunStatusState.running,
    BenchmarkReport? report,
    String? error,
  }) {
    final next = _planned.elementAtOrNull(completed.length);
    return BenchmarkRunStatus(
      runId: id,
      startedAt: reportDate(startedAt),
      state: state,
      elapsedSeconds: completed.length * 24,
      progress: BenchmarkProgress(
        phase: next == null ? 'cleanup' : 'running',
        suite: next?.name,
        runtime: next?.runtime,
        step: next?.steps.firstOrNull?.name,
        completed: completed,
      ),
      report: report,
      error: error,
    );
  }

  /// Each look finds one more suite measured, and the last look ends the run.
  @override
  Future<BenchmarkRunStatus?> benchmark() async {
    connection.check();
    final now = run;
    if (now == null || now.state != BenchmarkRunStatusState.running) return now;
    final startedAt = now.startedAt.toDateTime();
    if (benchmarkError case final error?) {
      run = _look(now.runId, startedAt, const [], state: BenchmarkRunStatusState.failed, error: error);
    } else if (now.progress.completed.length < _planned.length) {
      run = _look(now.runId, startedAt, _planned.take(now.progress.completed.length + 1).toList());
    } else {
      final report = demoBenchmark(now.runId, startedAt, _planned);
      reports.insert(0, report);
      run = _look(now.runId, startedAt, _planned, state: BenchmarkRunStatusState.finished, report: report);
    }
    // The answer is the picture before this step, so a test sees each one.
    return now;
  }

  @override
  Future<void> cancelBenchmark(String runId) async {
    connection.check();
    final now = run;
    if (now?.runId != runId) throw DaemonRefused("no benchmark run '$runId'");
    run = _look(runId, now!.startedAt.toDateTime(), now.progress.completed, state: BenchmarkRunStatusState.cancelled);
  }

  @override
  Future<Map<String, DateTime>> benchmarkHistory() async {
    connection.check();
    return {for (final report in reports) report.runId: report.startedAt.toDateTime()};
  }

  @override
  Future<BenchmarkReport> benchmarkReport(String runId) async {
    connection.check();
    return reports.firstWhere((report) => report.runId == runId);
  }

  @override
  Future<ContainerListing> containers(RuntimeId? tool) async {
    connection.check();
    final chosen = tool ?? containerTools.firstOrNull ?? RuntimeId.docker;
    final installed = containerTools.contains(chosen);
    return ContainerListing(
      tool: chosen,
      installed: List.of(containerTools),
      containers: [if (installed) ..._containers[chosen]!],
      volumes: [if (installed && chosen == RuntimeId.docker) ..._volumes],
    );
  }

  @override
  Future<void> changeContainer(RuntimeId tool, String id, ContainerAction action) async {
    connection.check();
    final items = _containers[tool]!;
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0) throw DaemonRefused("no container '$id'");
    if (action == ContainerAction.delete) {
      items.removeAt(index);
      return;
    }
    final item = items[index];
    items[index] = ContainerItem(
      id: id,
      name: item.name,
      image: item.image,
      pool: item.pool,
      state: action == ContainerAction.stop ? 'stopped' : 'running',
    );
  }

  @override
  Future<void> deleteVolume(RuntimeId tool, String name) async {
    connection.check();
    _volumes.remove(name);
  }

  /// Any file is the design's workflow, except one that is called `broken.yml`.
  @override
  Future<WorkflowFile> readWorkflow(String path) async {
    connection.check();
    if (path.endsWith('broken.yml')) throw const DaemonRefused('line 3: expected a mapping');
    return WorkflowFile(path: path, name: 'Build', jobs: const {'build': 'build', 'test': 'test', 'lint': 'lint'});
  }

  /// A repository has the videos that were made here.
  @override
  Future<VideoProjects> videos(String repository) async {
    connection.check();
    return VideoProjects(
      repository: repository,
      outputFolder: '$repository/.kinhin/videos/out',
      videos: List.of(_videos[repository] ?? const []),
    );
  }

  @override
  Future<void> createVideo(String repository, String name) async {
    connection.check();
    final names = _videos.putIfAbsent(repository, () => []);
    if (names.contains(name)) throw DaemonRefused("'$name' already exists");
    names.add(name);
  }

  @override
  Future<MusicResults> searchMusic(String query) async {
    connection.check();
    return const MusicResults(demoMusic, warning: 'freesound did not answer');
  }

  /// The video's file takes the first track. The second one stands for a file that cannot be changed.
  @override
  Future<AddedMusic> addMusic(String repository, String video, String trackId) async {
    connection.check();
    final track = demoMusic.firstWhere((track) => track.id == trackId);
    return AddedMusic(track.title, snippet: track == demoMusic.first ? null : 'music:\n  file: music/$trackId.mp3');
  }
}
