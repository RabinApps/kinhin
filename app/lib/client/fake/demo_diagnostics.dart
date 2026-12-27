import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/doctor_report.dart';

/// The checks of the design's Health and Isolation frames.
const demoReport = DoctorReport(
  demoReply,
  registryCache: RegistryCacheCheck(
    running: true,
    address: '127.0.0.1:5000',
    folder: '~/Library/Caches/kinhin/registry',
    bytes: 1200000000,
    ttl: '168h',
    brokenEntries: 3,
  ),
);

/// The part of [demoReport] that daemons have in their answer.
const demoReply = DoctorReply(
  toolchainCache: DoctorReplyToolchainCache(
    root: '/Users/me/Library/Application Support/kinhin/toolchain-cache',
    sharedWithRunners: true,
    totalBytes: 2400000000,
  ),
  auth: DoctorReplyAuth(accounts: [], allGood: true, forges: []),
  blockedTasks: [],
  capacity: DoctorReplyCapacity(
    bindingConstraint: 'memory',
    fits: true,
    jobSlots: 8,
    maxConcurrent: 6,
    runnersPerVmIgnored: false,
  ),
  checks: [
    DoctorReplyCheck(id: 'clt', title: 'Command Line Tools', ok: true, detail: 'Installed · 16.1'),
    DoctorReplyCheck(id: 'tart', title: 'Tart', ok: true, detail: '0.31.0'),
    DoctorReplyCheck(
      id: 'container-image',
      title: 'Apple container',
      ok: false,
      detail: 'image not found: kinhin-linux',
    ),
  ],
  container: DoctorReplyContainer(
    ok: true,
    state: 'ready',
    image: 'kinhin-linux',
    imageFound: false,
    fix: 'kinhin image prepare --container --target kinhin-linux',
  ),
  diskPressure: DoctorReplyDiskPressure(freeGb: 8, instanceDiskGb: 50, reserveGb: 20, runtime: 'tart'),
  dockerAvailability: DoctorReplyDockerAvailability(installed: false, supported: true),
  host: DoctorReplyHost(arm64: true, freeDiskGb: 210, logicalCores: 10, memoryGb: 32),
  imagePrune: DoctorReplyImagePrune(command: 'kinhin image prune', count: 2, reclaimGb: 3),
  imageTotalGb: {'tart': 45, 'container': 4},
  install: DoctorReplyInstall(
    path: '/opt/homebrew/Cellar/kinhin-cli/1.0.0/bin/kinhin',
    source: 'formula',
    version: '1.0.0',
    warnings: [],
  ),
  notChecked: [],
  ready: false,
  sandbox: DoctorReplySandbox(
    checks: [
      IsolationEngineCheck(name: 'srt', ok: true, detail: '0.0.83'),
      IsolationEngineCheck(name: 'Node.js', ok: true, detail: '22.14'),
      IsolationEngineCheck(name: 'ripgrep', ok: true, detail: '14.1'),
    ],
    hostWouldBlock: [],
    ok: true,
    required: true,
  ),
  security: DoctorReplySecurity(
    insecureHttpAccounts: [],
    isolation: DoctorReplySecurityIsolation(
      overrides: {},
      runnerSandbox: false,
      sharedGuestsWithoutRunnerUsers: ['bitbucket'],
      unisolated: ['legacy-script', 'route acme/legacy'],
      untrustedDefault: 'strict',
    ),
    ok: true,
    refusedAccounts: [],
    sharedCacheWritable: false,
    softnetEnabled: true,
    softnetInstalled: true,
    softnetRequired: true,
    warnings: [],
  ),
  storage: DoctorReplyStorage(
    ok: false,
    paths: [
      DoctorReplyStoragePath(
        key: 'container_app_root',
        path: '/Volumes/Slow/container',
        ok: false,
        problem: 'the volume does not have ownership enabled',
        fix: 'run `sudo diskutil enableOwnership /Volumes/Slow`',
      ),
    ],
  ),
  tart: DoctorReplyTart(ok: true, repairCommands: [], state: 'healthy'),
  tartBaseImage: DoctorReplyTartBaseImage(
    ok: true,
    pinned: false,
    reference: 'ghcr.io/cirruslabs/macos-tahoe-base:latest',
    state: 'known',
    warning: "tag 'latest' is mutable. Pin a digest so rebuilds are reproducible.",
  ),
);

ReferenceDate _ago(DateTime now, Duration age) => ReferenceDate.fromDateTime(now.subtract(age));

/// The healing events of the design's Health frame at [now].
List<HealingEvent> demoHealingEvents(DateTime now) {
  HealingEvent event(
    String id,
    HealingEventOutcome outcome,
    HealingSignalKind kind,
    String detail,
    Duration age, {
    String? explanation,
  }) => HealingEvent(
    id: id,
    outcome: outcome,
    detail: detail,
    signal: HealingSignal(kind: kind, detail: detail),
    source: explanation == null ? HealingEventSource.playbook : HealingEventSource.advisor,
    explanation: explanation,
    createdAt: _ago(now, age),
    updatedAt: _ago(now, age),
  );
  return [
    event(
      'h-3',
      HealingEventOutcome.pending,
      HealingSignalKind.diskPressure,
      'Free 3.2 GB by removing 2 unused images.',
      const Duration(minutes: 2),
      explanation: 'The images take the most space, and no job has used them for a month.',
    ),
    event(
      'h-2',
      HealingEventOutcome.surfaced,
      HealingSignalKind.setupCheck,
      'Docker Desktop is not running — start it.',
      const Duration(minutes: 9),
    ),
    event(
      'h-1',
      HealingEventOutcome.succeeded,
      HealingSignalKind.imageStale,
      'Rebuilt a stale derived image for acme/web.',
      const Duration(hours: 3),
    ),
  ];
}

/// The lines of the design's Logs frame, the last one a moment before [now].
List<LogEntry> demoLog(DateTime now) => [
  for (final (index, (level, component, message, age)) in const [
    ('info', 'fleet', 'runner vm-a1 started', 220),
    ('info', 'fleet', 'job acme/web build picked up', 141),
    ('warn', 'forge', 'forge poll slow (2.4s)', 49),
    ('error', 'image', 'image not found: kinhin-linux', 7),
  ].indexed)
    LogEntry(
      seq: index + 1,
      level: level,
      component: component,
      message: message,
      timestamp: _ago(now, Duration(seconds: age)),
    ),
];

BenchmarkStep _step(String name, double ms, {double? spread, double? throughput}) => BenchmarkStep(
  name: name,
  durationMs: ms,
  minMs: spread == null ? null : ms - spread,
  maxMs: spread == null ? null : ms + spread,
  samples: 3,
  throughput: throughput,
);

/// What a benchmark on the demo's machine measures, in the order it measures it. The boot times are those of the
/// design's Benchmarks frame.
final demoSuites = [
  BenchmarkSuiteResult(
    name: 'boot',
    runtime: 'tart',
    platform: 'macOS',
    status: BenchmarkOutcome.ran,
    notes: const [],
    steps: [_step('clone', 6200), _step('boot to ready', 41000)],
  ),
  BenchmarkSuiteResult(
    name: 'boot',
    runtime: 'appleContainer',
    status: BenchmarkOutcome.ran,
    notes: const [],
    steps: [_step('start', 4100)],
  ),
  BenchmarkSuiteResult(
    name: 'boot',
    runtime: 'docker',
    status: BenchmarkOutcome.ran,
    notes: const [],
    steps: [_step('start', 2700)],
  ),
  const BenchmarkSuiteResult(
    name: 'boot',
    runtime: 'host',
    status: BenchmarkOutcome.skipped,
    skipReason: 'nothing to boot',
    notes: [],
    steps: [],
  ),
  BenchmarkSuiteResult(
    name: 'casual',
    runtime: 'tart',
    platform: 'macOS',
    status: BenchmarkOutcome.ran,
    notes: const [],
    steps: [
      _step('write 1 GB', 820, spread: 40, throughput: 1310000000),
      _step('git clone', 2300, spread: 300),
      _step('swift build', 96000, spread: 2000),
      const BenchmarkStep(name: 'network', durationMs: 0, skipped: true, note: 'no server given'),
    ],
  ),
  const BenchmarkSuiteResult(
    name: 'xcode',
    runtime: 'tart',
    platform: 'macOS',
    status: BenchmarkOutcome.failed,
    error: 'the base image has no Xcode',
    notes: [],
    steps: [],
  ),
  const BenchmarkSuiteResult(
    name: 'toolchains',
    runtime: 'docker',
    platform: 'linux/arm64',
    status: BenchmarkOutcome.ran,
    notes: [],
    steps: [],
    toolchains: [
      ToolchainBenchRow(
        tool: 'node@22',
        runtime: 'docker',
        platform: 'linux/arm64',
        installer: 'mise',
        status: BenchmarkOutcome.ran,
        installMs: 8400,
        verifyMs: 60,
        workloadMs: 3100,
      ),
      ToolchainBenchRow(
        tool: 'go@1.23',
        runtime: 'docker',
        platform: 'linux/arm64',
        installer: 'mise',
        status: BenchmarkOutcome.ran,
        installMs: 11200,
        verifyMs: 35,
        workloadMs: 5200,
      ),
      ToolchainBenchRow(
        tool: 'flutter',
        runtime: 'docker',
        platform: 'linux/arm64',
        installer: 'script',
        status: BenchmarkOutcome.failed,
        note: 'no build for this processor',
      ),
    ],
  ),
];

/// [date] as the reports write it.
Iso8601Date reportDate(DateTime date) => Iso8601Date.fromJson('${date.toUtc().toIso8601String().substring(0, 19)}Z');

/// The report of the run [runId], which started at [startedAt] and measured [suites].
BenchmarkReport demoBenchmark(String runId, DateTime startedAt, List<BenchmarkSuiteResult> suites) => BenchmarkReport(
  runId: runId,
  startedAt: reportDate(startedAt),
  finishedAt: reportDate(startedAt.add(const Duration(minutes: 6))),
  intensity: 'quick',
  kinhinVersion: '1.8.0',
  host: const BenchmarkReportHost(
    arm64: true,
    chip: 'Apple M2 Max',
    cores: 12,
    freeDiskGb: 210,
    memoryGb: 32,
    os: 'macOS 26.1',
  ),
  setup: const BenchmarkReportSetup(
    image: 'kinhin-macos-15',
    runtimes: ['tart', 'appleContainer', 'docker'],
    softnet: true,
    vmCpu: 4,
    vmMemoryGb: 8,
  ),
  suites: suites,
);

/// The containers of the design's Containers frame, by tool.
Map<RuntimeId, List<ContainersListReplyContainer>> demoContainers() => {
  RuntimeId.appleContainer: [
    const ContainersListReplyContainer(
      id: 'c1',
      managed: true,
      name: 'ctr-a1',
      image: 'kinhin-linux',
      state: 'running',
      pool: 'big',
      usage: ResourceUsage(cpuPercent: 80, memoryUsedMb: 2048, memoryLimitMb: 4096),
    ),
    const ContainersListReplyContainer(
      id: 'c2',
      managed: false,
      name: 'postgres-dev',
      image: 'postgres:16',
      state: 'running',
      status: 'up 3 days',
    ),
  ],
  RuntimeId.docker: [
    const ContainersListReplyContainer(
      id: 'd1',
      managed: false,
      name: 'redis-test',
      image: 'redis:7',
      state: 'exited',
      status: 'Exited (0) 2 days ago',
    ),
  ],
};
