import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';
import '../../models/fleet_overview.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/fleet_controller.dart';
import '../pages/fleet/fleet_text.dart';
import '../pages/tasks/task_text.dart';
import '../words/common_words.dart';

/// The lines of the tray that say how the fleet is, with the words of `FleetStatusFormatter.summary` in the Swift app.
extension TrayText on Translations {
  /// One row for each line. [problems] are the app's own warnings, which come last.
  List<String> trayStatus({
    required FleetState state,
    required FleetStatus? status,
    required RpcFailure? failure,
    required bool needsSetup,
    required List<String> problems,
    required DateTime now,
  }) => switch (state) {
    _ when needsSetup => [tray.needsSetup],
    // The last answer is out of date until these end.
    FleetState.starting || FleetState.stopping => [stateWord(state)],
    _ => [
      if (failure != null)
        shell.notResponding(reason: failureReason(failure))
      else if (status == null)
        fleet.notes.checking
      else
        ..._summary(state, status, now),
      fleet.daemonBadge,
      for (final problem in problems) '⚠ $problem',
    ],
  };

  List<String> _summary(FleetState state, FleetStatus status, DateTime now) {
    final t = tray.status;
    final polled = status.queuePolledAt?.toDateTime();
    final reset = status.rateLimitResetAt?.toDateTime();
    final queued = status.queueByRepo ?? const {};
    final running = status.runningByRepo ?? const {};
    return [
      [
        t.counters(state: stateWord(state), queue: status.queueDepth, desired: status.desired, cap: status.capacityCap),
        if (status.jobCapacity > 0) fleet.summary.jobSlots(n: status.jobCapacity),
      ].join(' · '),
      if (startRetry(status) case final time?) '⏳ ${t.retry(time: clock(time.hour, time.minute))}',
      if (status.paused && (status.autoResume ?? false)) '⏳ ${t.autoResume}',
      if (polled != null) '⏱ ${_queueAge(status, now.difference(polled).inSeconds)}',
      if (status.host case final host?) '🖥 ${_host(host)}',
      // Older daemons give a reset time for other slowdowns too, so the reason counts as well.
      if (reset != null && status.pollSlowdown == 'API budget low' && reset.isAfter(now))
        '⚠ ${t.apiBudget(time: clock(reset.toLocal().hour, reset.toLocal().minute))}',
      if (status.queueDepth > 0 && queued.isNotEmpty) '↳ ${byRepo(queued, limit: 2)}',
      if (activeCount(status) > 0 && running.isNotEmpty) '▶ ${byRepo(running, limit: 2)}',
    ];
  }

  String _queueAge(FleetStatus status, int age) {
    final t = tray.status;
    // The two clocks may differ a little.
    final seconds = age < 0 ? 0 : age;
    final every = status.currentPollInterval;
    final isStale = seconds > (every ?? status.pollInterval ?? 0);
    return [
      isStale ? t.queueAgeStale(n: seconds) : t.queueAge(n: seconds),
      if ((status.pollSlowdown, every) case (final reason?, final every?) when !status.paused)
        t.slowed(seconds: every, reason: reason),
    ].join(' · ');
  }

  String _host(HostUsage host) =>
      '${fleet.summary.host} ${[if (host.cpuPercent case final cpu?) fleet.lane.cpu(percent: cpu.round()), fleet.lane.memoryOf(used: host.memoryUsedGb.toStringAsFixed(1), limit: '${host.memoryTotalGb.round()}')].join(' · ')}';
}

/// How many instances are there for work: every one that is not failed or going away.
int activeCount(FleetStatus status) => status.records.where((record) => _active.contains(record.phase)).length;

const _active = {VmPhase.cloning, VmPhase.booting, VmPhase.registering, VmPhase.warm, VmPhase.ready, VmPhase.busy};

/// "acme/web ×2, acme/api ×1": the [limit] with the most, then by name.
String byRepo(Map<String, int> counts, {required int limit}) {
  final entries = counts.entries.toList()
    ..sort((a, b) => a.value != b.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
  return entries.take(limit).map((entry) => '${entry.key} ×${entry.value}').join(', ');
}
