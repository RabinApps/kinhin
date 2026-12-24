import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../state/fleet_controller.dart';

/// The words of the Fleet page and of the fleet's state in the header. Here, because the state and the models hold no
/// text, so they need no translations to be tested.
extension FleetText on Translations {
  /// The state's badge.
  String stateWord(FleetState state) => switch (state) {
    FleetState.checking => fleet.state.checking,
    FleetState.unreachable => fleet.state.unreachable,
    FleetState.stopped => fleet.state.stopped,
    FleetState.running => fleet.state.running,
    FleetState.paused => fleet.state.paused,
    FleetState.starting => fleet.state.starting,
    FleetState.stopping => fleet.state.stopping,
  };

  /// Why the daemon gave no answer, as part of a sentence.
  String failureReason(RpcFailure failure) => switch (failure) {
    DaemonNotRunning() => failures.notRunning,
    SocketPathTooLong(:final path) => failures.pathTooLong(path: path),
    DaemonTimedOut(:final deadline) => failures.timedOut(seconds: deadline.inSeconds),
    DaemonRefused(:final message) => failures.refused(message: message),
    UnreadableAnswer(:final detail) => failures.unreadable(detail: detail),
  };

  /// A runtime's name. A runtime that this version does not know keeps the daemon's name for it.
  String runtimeName(RuntimeId runtime) => switch (runtime) {
    RuntimeId.tart => runtimes.tart,
    RuntimeId.appleContainer => runtimes.appleContainer,
    RuntimeId.docker => runtimes.docker,
    RuntimeId.host => runtimes.host,
    _ => runtime.raw,
  };

  /// An instance's phase. One that this version does not know keeps the daemon's name for it.
  String phaseWord(VmPhase phase) => switch (phase) {
    VmPhase.cloning => phases.cloning,
    VmPhase.booting => phases.booting,
    VmPhase.registering => phases.registering,
    VmPhase.warm => phases.warm,
    VmPhase.ready => phases.ready,
    VmPhase.busy => phases.busy,
    VmPhase.deleting => phases.deleting,
    VmPhase.failed => phases.failed,
    _ => phase.raw,
  };

  /// A time in at most two units: 40s, 8m, 2h 5m, 3d 4h.
  String shortTime(Duration duration) => switch (duration) {
    Duration(inMinutes: 0) => time.seconds(n: duration.inSeconds),
    Duration(inHours: 0) => time.minutes(n: duration.inMinutes),
    Duration(inDays: 0) => time.hours(h: duration.inHours, m: duration.inMinutes % 60),
    _ => time.days(d: duration.inDays, h: duration.inHours % 24),
  };

  /// The counters: "Queue 4 · Desired 4 · Cap 6 · 8 job slots".
  String summaryTitle(FleetStatus status) => [
    fleet.summary.counters(queue: status.queueDepth, desired: status.desired, cap: status.capacityCap),
    if (status.jobCapacity > 0) fleet.summary.jobSlots(n: status.jobCapacity),
  ].join(' · ');

  /// The lines under the counters: how fresh they are, the machine's load, and the work by repository.
  List<String> summaryLines(FleetOverview overview) {
    final status = overview.status;
    final freshness = [
      if (overview.queueAge case final age?) fleet.summary.queueAge(age: shortTime(age)),
      if (status.currentPollInterval case final seconds?) fleet.summary.checkingEvery(seconds: seconds),
    ];
    return [
      if (freshness.isNotEmpty) freshness.join(' · '),
      if (status.host case final host?)
        [
          fleet.summary.host,
          if (host.cpuPercent case final cpu?) fleet.lane.cpu(percent: cpu.round()),
          fleet.lane.memoryOf(used: host.memoryUsedGb.toStringAsFixed(1), limit: _short(host.memoryTotalGb)),
        ].join(' · '),
      if (status.queueByRepo case final repos? when repos.isNotEmpty) fleet.summary.queued(repos: _byRepo(repos)),
      if (status.runningByRepo case final repos? when repos.isNotEmpty) fleet.summary.running(repos: _byRepo(repos)),
    ];
  }

  /// The line under a runtime's name: "3 instances · cap 2", or "idle".
  String laneSummary(RuntimeLane lane) => switch ((lane.instances.length, lane.cap)) {
    (0, _) => fleet.lane.idle,
    (final count, final cap?) => fleet.lane.instancesWithCap(n: count, cap: cap),
    (final count, null) => fleet.lane.instances(n: count),
  };

  /// What an instance is doing: its pool, repositories, jobs and load. Empty when there is nothing to say.
  String instanceDetail(InstanceView instance) => [
    if (instance.pool case final pool?) fleet.lane.pool(name: pool),
    if (instance.repos.isNotEmpty) instance.repos.join(', '),
    if (instance.jobs case [final job]) job,
    if (instance.jobs case [_, _, ...]) fleet.lane.jobs(n: instance.jobs.length, names: instance.jobs.join(', ')),
    if (instance.cpuPercent case final percent?) fleet.lane.cpu(percent: percent),
    if (instance.memoryUsedMb case final used?)
      switch (instance.memoryLimitMb) {
        final limit? when limit > 0 => fleet.lane.memoryOf(
          used: (used / 1024).toStringAsFixed(1),
          limit: _short(limit / 1024),
        ),
        _ => fleet.lane.memory(used: (used / 1024).toStringAsFixed(1)),
      },
  ].join(' · ');

  /// A running job: "build — acme/web".
  String currentJobTitle(CurrentJob job) => [job.name ?? fleet.jobs.unnamed, ?job.repo].join(' — ');

  /// Where a running job runs: "vm-a1 · macOS (Tart) · busy".
  String currentJobPlace(CurrentJob job) => [job.instance, runtimeName(job.runtime), phaseWord(job.phase)].join(' · ');

  /// The line under "Queued work".
  String queueSummary(FleetOverview overview) => switch ((overview.queueTotal, overview.pinnedTotal)) {
    (0, _) => fleet.queue.empty,
    (final total, 0) => fleet.queue.total(total: total),
    (final total, final pinned) => fleet.queue.totalPinned(pinned: pinned, total: total),
  };

  /// Where a waiting job belongs, and how long it has waited.
  List<String> queuedJobLines(QueuedJob job) => [
    if ([?job.repo, if (job.runtime case final runtime?) runtimeName(runtime)] case final place when place.isNotEmpty)
      place.join(' · '),
    if (job.waited case final waited?) fleet.queue.waiting(time: shortTime(waited)),
  ];
}

/// "acme/web ×2, acme/api ×1": the most first, then by name.
String _byRepo(Map<String, int> counts) {
  final entries = counts.entries.toList()
    ..sort((a, b) => a.value != b.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key} ×${entry.value}').join(', ');
}

/// At most one decimal, and none when it is zero: 8, 7.5.
String _short(double number) {
  final text = number.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
