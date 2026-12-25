import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../kinhin_client.dart';
import 'demo_config.dart';
import 'fake_accounts_client.dart';
import 'fake_config_client.dart';
import 'fake_connection.dart';
import 'fake_diagnostics_client.dart';
import 'fake_host_client.dart';
import 'fake_isolation_client.dart';
import 'fake_jobs_client.dart';
import 'fake_pipelines_client.dart';
import 'fake_runtimes_client.dart';
import 'fake_settings_client.dart';
import 'fake_tasks_client.dart';
import 'fake_toolchains_client.dart';

/// The situations a [FakeKinhinClient] can start in. `KINHIN_DEMO` takes one of these names in a debug build.
enum DemoFleet {
  /// Serving jobs on three runtimes, with work waiting. The content of the design's Fleet frame.
  running,

  /// Running with nothing to do.
  idle,

  /// Paused by the user.
  paused,

  /// Not started.
  stopped,

  /// No daemon answers.
  unreachable,

  /// Never set up: the wizard.
  setup,
}

/// A daemon in memory: it keeps a small fleet that the actions really change. For tests, screenshots and demos.
final class FakeKinhinClient implements KinhinClient {
  /// Creates a fleet in the situation [demo]. [now] dates its jobs.
  FakeKinhinClient(DemoFleet demo, {DateTime Function() now = DateTime.now})
    : _now = now,
      _started = now(),
      _running = demo != DemoFleet.stopped && demo != DemoFleet.setup,
      _paused = demo == DemoFleet.paused {
    if (demo == DemoFleet.unreachable) failure = const DaemonNotRunning();
    host.setupComplete = demo != DemoFleet.setup;
    if (demo == DemoFleet.running || demo == DemoFleet.paused) {
      _records.addAll(_demoRecords());
      _queue.addAll(_demoQueue());
    }
    if (demo == DemoFleet.setup) {
      config.settings = demoSetupConfig();
      accounts.stored.clear();
    }
    jobs.onSucceeded.add(accounts.onJobSucceeded);
  }

  final DateTime Function() _now;
  final DateTime _started;
  final List<VmRecord> _records = [];
  final List<FleetJobsReportEntry> _queue = [];
  bool _running;
  bool _paused;

  /// The connection all its areas share; it can be told to fail.
  final FakeConnection connection = FakeConnection();

  /// While set, every call fails with it.
  RpcFailure? get failure => connection.failure;
  set failure(RpcFailure? failure) => connection.failure = failure;

  @override
  late final FakeHostClient host = FakeHostClient(connection);

  @override
  late final FakeConfigClient config = FakeConfigClient(connection);

  @override
  late final FakeJobsClient jobs = FakeJobsClient(connection);

  @override
  late final FakeTasksClient tasks = FakeTasksClient(connection);

  @override
  late final FakeAccountsClient accounts = FakeAccountsClient(connection);

  @override
  late final FakeToolchainsClient toolchains = FakeToolchainsClient(connection);

  @override
  late final FakeRuntimesClient runtimes = FakeRuntimesClient(connection, config: config, jobs: jobs);

  @override
  late final FakeIsolationClient isolation = FakeIsolationClient(connection);

  @override
  late final FakeDiagnosticsClient diagnostics = FakeDiagnosticsClient(connection);

  @override
  late final FakeSettingsClient settings = FakeSettingsClient(
    connection,
    config: config,
    host: host,
    isolation: isolation,
    jobs: jobs,
  );

  @override
  late final FakePipelinesClient pipelines = FakePipelinesClient(connection, _records, _queue, jobs, now: _now);

  /// The disk warning in the status; null once space is free again.
  String? diskPressureNotice = 'Disk is almost full — new VMs are held until space frees up.';

  /// The note about an image that is being made; null when none is.
  String? imageNotice = 'Baking image for acme/api (go@1.22.5), using base meanwhile';

  /// While set, the fleet does not start, for this reason.
  String? startProblem;

  /// Whether a fleet that runs goes on with its settings when it is started again.
  bool keepsOldConfig = false;

  /// The error in the status; null when all is well.
  String? lastError;

  /// Further problems in the status, such as an image that is missing.
  List<FleetStatusAlert> alerts = const [];

  /// What `isolation: strict` refuses, as the daemon lists it; null when that is nothing.
  String? strictRefuses;

  /// The accounts the fleet serves.
  List<AttachedForge> forges = const [
    AttachedForge(account: 'github', attributesByRepo: false, forge: ForgeId.github),
    AttachedForge(account: 'gitlab', attributesByRepo: false, forge: ForgeId.gitlab),
  ];

  ReferenceDate _ago(Duration age) => ReferenceDate.fromDateTime(_started.subtract(age));

  @override
  Future<FleetStatus> status({required bool includeUsage}) async {
    connection.check();
    final busy = _records.where((record) => record.phase == VmPhase.busy);
    return FleetStatus(
      running: _running,
      paused: _paused,
      autoResume: true,
      queueDepth: _queue.length,
      desired: _running ? 4 : 0,
      capacityCap: 6,
      jobCapacity: 8,
      capacityByRuntime: const {'tart': '2', 'appleContainer': '4', 'docker': '2'},
      diskPressureNotice: _records.isEmpty ? null : diskPressureNotice,
      imageNotice: _records.isEmpty ? null : imageNotice,
      forges: forges,
      queuePolledAt: ReferenceDate.fromDateTime(_now().subtract(const Duration(seconds: 42))),
      currentPollInterval: 5,
      queueByRepo: _count(_queue.map((job) => job.repo!)),
      runningByRepo: _count(busy.expand((record) => record.repos!)),
      queuedJobs: List.of(_queue),
      records: List.of(_records),
      lastError: lastError ?? strictRefusal,
      runningTasks: runningTasks,
      startRetryAt: _running ? null : startRetryAt,
      configChanged: config.isChanged,
      healing: diagnostics.healingSnapshot,
      alerts: switch (config.notInUse) {
        final reason? => [FleetStatusAlert(source: 'config', message: 'config.yaml is not in use: $reason')],
        null => switch (strictRefusal) {
          final message? => [FleetStatusAlert(source: 'isolation', message: message)],
          null => alerts,
        },
      },
      updatedAt: ReferenceDate.fromDateTime(_now()),
    );
  }

  /// How many runs of tasks are going, which a restart of the daemon waits for.
  int runningTasks = 0;

  /// When a start that was blocked is tried again; null when it is not.
  ReferenceDate? startRetryAt;

  /// The daemon's message about [strictRefuses].
  String? get strictRefusal => switch (strictRefuses) {
    final entries? =>
      'isolation: strict refuses $entries; jobs that need strict wait there '
          '(kinhin doctor says why; isolation: shared lets them run)',
    null => null,
  };

  static Map<String, int> _count(Iterable<String> names) {
    final counts = <String, int>{};
    for (final name in names) {
      counts.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  @override
  Future<void> start() async {
    connection.check();
    if (startProblem case final problem?) throw DaemonRefused(problem);
    if (!keepsOldConfig) config.onFleetStarted();
    host.setupComplete = true;
    _running = true;
  }

  @override
  Future<void> stop() async {
    connection.check();
    _running = false;
    startRetryAt = null;
    _paused = false;
    _records.clear();
  }

  @override
  Future<void> pause() async {
    connection.check();
    _paused = true;
  }

  @override
  Future<void> resume() async {
    connection.check();
    _paused = false;
  }

  @override
  Future<void> deleteVm(String id) async {
    connection.check();
    final before = _records.length;
    _records.removeWhere((record) => record.id == id);
    if (_records.length == before) throw DaemonRefused("'$id' is not a VM managed by kinhin");
    for (final containers in diagnostics.containersOf.values) {
      containers.removeWhere((container) => container.managed && container.name == id);
    }
  }

  @override
  Future<void> pinQueuedJob(String id, {int? index}) => _setPinned(id, pinned: true, place: index);

  @override
  Future<void> unpinQueuedJob(String id) => _setPinned(id, pinned: false);

  /// Pinned jobs come first, in the order the user gave them. The others keep their order in the queue.
  Future<void> _setPinned(String id, {required bool pinned, int? place}) async {
    connection.check();
    final index = _queue.indexWhere((job) => job.id == id);
    if (index < 0) throw DaemonRefused("no queued job matches '$id'");
    final job = FleetJobsReportEntry.fromJson({..._queue.removeAt(index).toJson(), 'pinned': pinned});
    final pins = _queue.where((job) => job.pinned!).length;
    final before = pinned
        ? place ?? pins
        : _queue.where((other) => other.pinned! || other.position! < job.position!).length;
    _queue.insert(before, job);
  }

  List<VmRecord> _demoRecords() {
    VmRecord record(
      String id,
      RuntimeId runtime,
      VmPhase phase, {
      String? pool,
      List<RunningJobStamp>? jobs,
      ResourceUsage? usage,
      String? error,
    }) => VmRecord(
      id: id,
      runtime: runtime.raw,
      phase: phase,
      pool: pool,
      repos: jobs == null ? null : {for (final job in jobs) job.repo!}.toList(),
      runningJobs: jobs,
      usage: usage,
      error: error,
      createdAt: _ago(const Duration(minutes: 12)),
      updatedAt: _ago(Duration.zero),
    );
    RunningJobStamp job(String runner, String name, String repo) =>
        RunningJobStamp(runner: runner, job: name, repo: repo, startedAt: _ago(const Duration(seconds: 130)));
    return [
      record(
        'vm-a1',
        RuntimeId.tart,
        VmPhase.busy,
        jobs: [job('vm-a1', 'build', 'acme/web')],
        usage: const ResourceUsage(cpuPercent: 120, memoryUsedMb: 3277, memoryLimitMb: 8192),
      ),
      record('vm-a2', RuntimeId.tart, VmPhase.warm),
      record('vm-b2', RuntimeId.tart, VmPhase.booting),
      record(
        'ctr-a1',
        RuntimeId.appleContainer,
        VmPhase.busy,
        pool: 'big',
        jobs: [job('ctr-a1-1', 'test', 'acme/api'), job('ctr-a1-2', 'lint', 'acme/api')],
        usage: const ResourceUsage(cpuPercent: 90, memoryUsedMb: 1434, memoryLimitMb: 4096),
      ),
      record('ctr-b2', RuntimeId.appleContainer, VmPhase.failed, error: 'image not found: kinhin-linux'),
    ];
  }

  List<FleetJobsReportEntry> _demoQueue() {
    FleetJobsReportEntry job(int position, String name, String repo, RuntimeId pool, Duration age, {bool? pinned}) =>
        FleetJobsReportEntry(
          id: 'job-$position',
          position: position,
          name: name,
          repo: repo,
          forge: 'github',
          pool: pool.raw,
          pinned: pinned ?? false,
          enqueuedAt: _ago(age),
        );
    return [
      job(1, 'e2e', 'acme/web', RuntimeId.tart, const Duration(minutes: 8), pinned: true),
      job(2, 'build', 'acme/web', RuntimeId.tart, const Duration(minutes: 4)),
      job(3, 'test', 'acme/api', RuntimeId.appleContainer, const Duration(minutes: 2)),
      job(4, 'deploy', 'acme/infra', RuntimeId.docker, const Duration(seconds: 40)),
    ];
  }
}
