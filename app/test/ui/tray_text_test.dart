import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/ui/tray/tray_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  final t = AppLocale.en.buildSync();
  final now = DateTime(2026, 5, 4, 12);
  ReferenceDate at(Duration fromNow) => ReferenceDate.fromDateTime(now.add(fromNow));

  FleetStatus status({
    bool running = true,
    bool paused = false,
    bool? autoResume,
    int queue = 0,
    int jobSlots = 0,
    int polledAgo = 4,
    int? interval = 5,
    String? slowdown,
    ReferenceDate? reset,
    HostUsage? host,
    Map<String, int>? queued,
    Map<String, int>? busy,
    List<VmPhase> phases = const [],
  }) => FleetStatus(
    running: running,
    paused: paused,
    autoResume: autoResume,
    queueDepth: queue,
    desired: 4,
    capacityCap: 6,
    jobCapacity: jobSlots,
    queuePolledAt: at(Duration(seconds: -polledAgo)),
    currentPollInterval: interval,
    pollInterval: 30,
    pollSlowdown: slowdown,
    rateLimitResetAt: reset,
    host: host,
    queueByRepo: queued,
    runningByRepo: busy,
    records: [
      for (final phase in phases)
        VmRecord(id: 'vm', phase: phase, createdAt: at(Duration.zero), updatedAt: at(Duration.zero)),
    ],
    updatedAt: at(Duration.zero),
  );

  List<String> lines(
    FleetStatus? status, {
    FleetState state = FleetState.running,
    RpcFailure? failure,
    bool needsSetup = false,
    List<String> problems = const [],
  }) => t.trayStatus(
    state: state,
    status: status,
    failure: failure,
    needsSetup: needsSetup,
    problems: problems,
    now: now,
  );

  test('a paused fleet does not say how often it checks', () {
    String age({required bool paused}) =>
        lines(status(slowdown: 'idle', paused: paused)).firstWhere((line) => line.startsWith('⏱'));
    expect(age(paused: true), '⏱ queue age: 4s old');
    expect(age(paused: false), '⏱ queue age: 4s old · checking every 5s (idle)');
  });

  test('says all that the Swift app says of a busy fleet', () {
    expect(
      lines(
        status(
          queue: 7,
          jobSlots: 8,
          interval: 30,
          slowdown: 'API budget low',
          reset: at(const Duration(minutes: 14)),
          host: const HostUsage(cpuPercent: 33.6, memoryUsedGb: 21, memoryTotalGb: 63.9),
          queued: {'acme/web': 1, 'acme/api': 3, 'acme/app': 3},
          busy: {'acme/web': 1},
          phases: [VmPhase.busy, VmPhase.failed, VmPhase.deleting, VmPhase.warm],
        ),
        problems: ['Something is wrong.'],
      ),
      [
        'Running — queue 7 · desired 4 · cap 6 · 8 job slots',
        '⏱ queue age: 4s old · checking every 30s (API budget low)',
        '🖥 Host CPU 34% · RAM 21.0/64 GB',
        '⚠ forge API budget is running low; polling is slowed until it resets at 12:14',
        '↳ acme/api ×3, acme/app ×3',
        '▶ acme/web ×1',
        'background daemon',
        '⚠ Something is wrong.',
      ],
    );
  });

  test('leaves out what there is nothing to say about', () {
    expect(
      lines(
        status(
          polledAgo: -2, // The daemon's clock is a little ahead.
          interval: null,
          slowdown: 'idle',
          reset: at(const Duration(minutes: 14)),
          host: const HostUsage(memoryUsedGb: 7.96, memoryTotalGb: 16),
          queued: {'acme/web': 1},
          busy: {'acme/web': 1},
          phases: [VmPhase.failed],
        ),
      ),
      ['Running — queue 0 · desired 4 · cap 6', '⏱ queue age: 0s old', '🖥 Host RAM 8.0/16 GB', 'background daemon'],
    );
  });

  test('a pause that ends by itself says so, and an old queue is stale', () {
    expect(lines(status(paused: true, autoResume: true, polledAgo: 95), state: FleetState.paused), [
      'Paused — queue 0 · desired 4 · cap 6',
      '⏳ auto-resume: releases when the queue is empty',
      '⏱ queue age: 95s old (stale — a forge poll failed or the engine is stopped)',
      'background daemon',
    ]);
    expect(lines(status(paused: true), state: FleetState.paused), hasLength(3));
  });

  test('an API budget that is back by now is no warning', () {
    final back = status(slowdown: 'API budget low', reset: at(const Duration(minutes: -1)));
    expect(lines(back), isNot(contains(startsWith('⚠'))));
  });

  test('says why there are no counters', () {
    expect(lines(null, state: FleetState.checking), ['Checking the fleet…', 'background daemon']);
    expect(lines(null, state: FleetState.unreachable, failure: const DaemonNotRunning()), [
      "Fleet not responding — the daemon isn't running",
      'background daemon',
    ]);
    expect(lines(null, state: FleetState.unreachable, needsSetup: true), ['Needs setup — open the Setup tab']);
    expect(lines(status(), state: FleetState.starting, problems: ['x']), ['Starting…']);
  });
}
