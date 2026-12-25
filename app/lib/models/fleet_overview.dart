import 'package:kinhin_schema/kinhin_schema.dart';

/// How an instance is doing, which decides its colour.
enum InstanceHealth {
  /// Has a job, or is ready for one.
  working,

  /// Kept warm, waiting to be claimed.
  waiting,

  /// Being made.
  starting,

  /// Something is wrong with it.
  failed,

  /// Going away, or in a phase this version does not know.
  other,
}

/// One instance, reduced to what its row shows.
final class InstanceView {
  InstanceView._(VmRecord record)
    : id = record.id,
      phase = record.phase,
      pool = _nonEmpty(record.pool),
      repos = record.repos ?? const [],
      jobs = [for (final stamp in _runningJobs(record)) stamp.job],
      cpuPercent = record.usage?.cpuPercent?.round(),
      memoryUsedMb = record.usage?.memoryUsedMb,
      memoryLimitMb = record.usage?.memoryLimitMb,
      error = record.error,
      hasPipeline = record.phase == VmPhase.busy || _runningJobs(record).isNotEmpty;

  /// The name: `vm-a1`.
  final String id;

  /// The phase, which a newer daemon may name in a way this version does not know.
  final VmPhase phase;

  /// The named container pool it belongs to.
  final String? pool;

  /// The repositories it serves right now.
  final List<String> repos;

  /// The names of the jobs on it.
  final List<String> jobs;

  /// CPU use, where 100 is one core.
  final int? cpuPercent;

  /// Memory in use.
  final int? memoryUsedMb;

  /// The memory it may use.
  final int? memoryLimitMb;

  /// What went wrong, in the daemon's words.
  final String? error;

  /// Whether it has a job, and so a pipeline to look at.
  final bool hasPipeline;

  /// How it is doing. An error outweighs the phase.
  InstanceHealth get health => error != null
      ? InstanceHealth.failed
      : switch (phase) {
          VmPhase.busy || VmPhase.ready => InstanceHealth.working,
          VmPhase.warm => InstanceHealth.waiting,
          VmPhase.cloning || VmPhase.booting || VmPhase.registering => InstanceHealth.starting,
          VmPhase.failed => InstanceHealth.failed,
          _ => InstanceHealth.other,
        };
}

/// One runtime with the instances it runs. No instances means that it is idle.
final class RuntimeLane {
  const RuntimeLane._(this.runtime, this.cap, this.instances);

  /// The runtime.
  final RuntimeId runtime;

  /// The most instances it may have; null when the fleet has one pool, or the runtime is no longer configured.
  final int? cap;

  /// Its instances, in the daemon's order.
  final List<InstanceView> instances;

  /// The health its dot shows: the worst news first; null while idle.
  InstanceHealth? get health {
    for (final health in const [InstanceHealth.failed, InstanceHealth.working, InstanceHealth.starting]) {
      if (instances.any((instance) => instance.health == health)) return health;
    }
    return instances.firstOrNull?.health;
  }
}

/// One job that runs now. An instance with several runners has a row for each busy one.
final class CurrentJob {
  const CurrentJob._({
    required this.runner,
    required this.instance,
    required this.runtime,
    required this.phase,
    this.name,
    this.repo,
  });

  /// The instance it runs on.
  final String instance;

  /// The runner in that instance.
  final String runner;

  /// Whether the instance has several runners, so that [runner] says more than [instance].
  bool get hasRunner => runner != instance;

  /// Where that instance runs.
  final RuntimeId runtime;

  /// The instance's phase.
  final VmPhase phase;

  /// The job's name; null while the forge has not said which job a busy instance has.
  final String? name;

  /// Its repository.
  final String? repo;
}

/// One job that waits.
final class QueuedJob {
  const QueuedJob._({
    required this.name,
    required this.pinned,
    required this.position,
    required this.forge,
    this.id,
    this.repo,
    this.runtime,
    this.waited,
    this.pinPlace,
    this.unservable,
  });

  /// The key for pinning it; null from a daemon that cannot pin.
  final String? id;

  /// The job's name.
  final String name;

  /// Its place in the line of the jobs that are not pinned, from 1. Meaningless for a pinned job, which left that line.
  final int position;

  /// The forge it comes from.
  final ForgeId forge;

  /// Its repository.
  final String? repo;

  /// Where it will run; null when the daemon does not say.
  final RuntimeId? runtime;

  /// How long it has waited.
  final Duration? waited;

  /// Whether the user asked to run it next.
  final bool pinned;

  /// Its place among the pinned jobs, from 0; null when it is not pinned. The first one's runtime gets the next VM.
  final int? pinPlace;

  /// Why no runner here can take it, in the daemon's words; null when one can.
  final String? unservable;
}

/// A [FleetStatus], arranged for the Fleet page. Typed data only: the widgets choose the words and the colours.
final class FleetOverview {
  /// Arranges [status] as seen at [now].
  factory FleetOverview(FleetStatus status, {required DateTime now}) {
    final queued = status.queuedJobs ?? const [];
    final waiting = switch (status.queueByForge) {
      final counts? => counts.values.fold(0, (sum, count) => sum + count),
      null => queued.length,
    };
    return FleetOverview._(
      status: status,
      lanes: _lanes(status),
      currentJobs: [for (final record in status.records) ..._currentJobs(record)],
      queue: _queue(queued, now),
      queueTotal: waiting,
      pinnedTotal: queued.where((job) => job.pinned ?? false).length,
      queueAge: _since(status.queuePolledAt, now),
      budgetBackAt: switch (status.rateLimitResetAt?.toDateTime()) {
        // An older daemon also sends the time while it is merely idle.
        final reset? when status.pollSlowdown == budgetLow && reset.isAfter(now) => reset,
        _ => null,
      },
    );
  }

  const FleetOverview._({
    required this.status,
    required this.lanes,
    required this.currentJobs,
    required this.queue,
    required this.queueTotal,
    required this.pinnedTotal,
    required this.queueAge,
    required this.budgetBackAt,
  });

  /// The accounts with waiting jobs, which are the ones with something to requeue or skip. An account that the daemon did
  /// not count, such as one whose forge did not answer, is there as long as anything waits.
  List<AttachedForge> get accountsWithQueue => [
    for (final account in status.forges ?? const <AttachedForge>[])
      if ((status.queueByForge?[account.account] ?? queueTotal) > 0) account,
  ];

  /// The daemon's word for looking less often because a forge allows few more requests.
  static const budgetLow = 'API budget low';

  /// How many waiting jobs the page lists. The rest are counted.
  static const queueRows = 8;

  /// The status this was made from, for the plain numbers.
  final FleetStatus status;

  /// A lane for each configured runtime, and for any other that still has instances, in a fixed order.
  final List<RuntimeLane> lanes;

  /// The jobs that run now.
  final List<CurrentJob> currentJobs;

  /// The first waiting jobs: pinned ones first, then the oldest.
  final List<QueuedJob> queue;

  /// All waiting jobs. The daemon lists only some of a long queue, but counts them all.
  final int queueTotal;

  /// The waiting jobs that the user pinned.
  final int pinnedTotal;

  /// How old the queue's numbers are; null before the first look at a forge.
  final Duration? queueAge;

  /// When a forge allows more requests again, while the daemon looks less often because few are left.
  final DateTime? budgetBackAt;

  /// The waiting jobs that [queue] leaves out.
  int get queueOverflow => queueTotal > queue.length ? queueTotal - queue.length : 0;
}

List<RuntimeLane> _lanes(FleetStatus status) {
  final caps = {
    for (final MapEntry(:key, :value) in (status.capacityByRuntime ?? const {}).entries)
      RuntimeId(key): int.tryParse(value),
  };
  final instances = <RuntimeId, List<InstanceView>>{};
  for (final record in status.records) {
    instances.putIfAbsent(_runtimeOf(record.runtime), () => []).add(InstanceView._(record));
  }
  // A fleet with one pool names its runtime instead of a cap for each.
  final configured = caps.isEmpty ? {_runtimeOf(status.runtime)} : caps.keys.toSet();
  final all = configured.union(instances.keys.toSet());
  return [
    for (final runtime in [...RuntimeId.known.where(all.contains), ...all.where((runtime) => !runtime.isKnown)])
      RuntimeLane._(runtime, caps[runtime], instances[runtime] ?? const []),
  ];
}

/// Records from before there were several runtimes name none, and ran on Tart.
RuntimeId _runtimeOf(String? raw) => raw == null ? RuntimeId.tart : RuntimeId(raw);

/// The jobs on an instance. A daemon from before `runningJobs` names at most one, in `job`.
List<RunningJobStamp> _runningJobs(VmRecord record) => switch ((record.runningJobs, record.job)) {
  (final stamps?, _) when stamps.isNotEmpty => stamps,
  (_, final job?) => [RunningJobStamp(runner: record.id, job: job, repo: _nonEmpty(record.repos?.join(', ')))],
  _ => const [],
};

Iterable<CurrentJob> _currentJobs(VmRecord record) {
  CurrentJob row({String? runner, String? name, String? repo}) => CurrentJob._(
    runner: runner ?? record.id,
    instance: record.id,
    runtime: _runtimeOf(record.runtime),
    phase: record.phase,
    name: name,
    repo: repo,
  );
  final stamps = _runningJobs(record);
  // The runtime's card already says busy, so this list must not say that nothing runs.
  if (stamps.isEmpty && record.phase == VmPhase.busy) return [row()];
  return stamps.map((stamp) => row(runner: stamp.runner, name: stamp.job, repo: stamp.repo));
}

/// The daemon lists the pinned jobs first, in their order.
List<QueuedJob> _queue(List<FleetJobsReportEntry> jobs, DateTime now) {
  // A pinned job leaves the line, so the jobs behind it move up one place.
  final left = [
    for (final job in jobs)
      if (job.pinned ?? false) ?job.position,
  ];
  int position(FleetJobsReportEntry job, int index) {
    final place = job.position ?? index + 1;
    return place - left.where((pinned) => pinned < place).length;
  }

  return [
    for (final (index, job) in jobs.take(FleetOverview.queueRows).indexed)
      _queuedJob(job, now, index, position: position(job, index)),
  ];
}

QueuedJob _queuedJob(FleetJobsReportEntry job, DateTime now, int index, {required int position}) => QueuedJob._(
  position: position,
  forge: ForgeId(job.forge),
  id: job.id,
  name: job.name,
  repo: job.repo,
  runtime: job.pool == null ? null : RuntimeId(job.pool!),
  waited: _since(job.enqueuedAt, now),
  pinned: job.pinned ?? false,
  pinPlace: job.pinned ?? false ? index : null,
  unservable: job.unservable,
);

/// The time from [date] to [now]. The two clocks may differ a little, so it is never negative.
Duration? _since(ReferenceDate? date, DateTime now) {
  if (date == null) return null;
  final age = now.difference(date.toDateTime());
  return age.isNegative ? Duration.zero : age;
}

String? _nonEmpty(String? text) => text == null || text.isEmpty ? null : text;

/// Why the fleet goes on with an older `config.yaml` than the one that is there, in the daemon's words; null when it does
/// not.
String? configAlert(FleetStatus? status) =>
    status?.alerts?.where((alert) => alert.source == 'config').firstOrNull?.message;

/// The last error of the fleet. A problem with the file is none: the daemon repeats it there, and [configAlert] has it.
String? fleetError(FleetStatus? status) => status?.lastError == configAlert(status) ? null : status?.lastError;

/// When the fleet that could not start tries again by itself; null when it does not, so that only the user can help.
DateTime? startRetry(FleetStatus? status) =>
    status == null || status.running ? null : status.startRetryAt?.toDateTime().toLocal();

/// Whether the [fleetError] is about what `isolation:` keeps from starting, so that the Isolation page helps.
bool isIsolationError(FleetStatus? status) => (status?.alerts ?? const []).any(
  (alert) => const {'isolation', 'host-sandbox'}.contains(alert.source) && alert.message == status?.lastError,
);

/// Why jobs wait that the fleet would run otherwise, in the daemon's words: an image that is not on the machine, a machine
/// that is too small for one instance, or no runner that fits. The [fleetError] is not repeated.
List<String> waitingReasons(FleetStatus? status) => [
  for (final FleetStatusAlert(:source, :message) in status?.alerts ?? const [])
    if (const {'tart-image', 'container-image', 'no-room', 'unservable-jobs'}.contains(source.split(':').first) &&
        message != status?.lastError)
      message,
];

/// Whether the [fleetError] is about an account's token, so that the Accounts page helps.
bool isTokenError(FleetStatus? status) =>
    (status?.alerts ?? const []).any((alert) => alert.source == 'credentials' && alert.message == status?.lastError);

/// Whether the daemon runs without a fleet, because it could not load the settings or the tokens. Then the last error
/// says why.
bool hasNoFleet(FleetStatus? status) =>
    status != null && !status.running && (status.alerts ?? const []).any((alert) => alert.source == 'startup');
