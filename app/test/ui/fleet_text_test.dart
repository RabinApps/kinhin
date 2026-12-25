import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/fleet_overview.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_text.dart';
import 'package:kinhin_app/ui/words/common_words.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

const _date = ReferenceDate(0);

FleetOverview _overview({
  List<VmRecord> records = const [],
  HostUsage? host,
  Map<String, int>? queueByRepo,
  int jobCapacity = 0,
  int queueDepth = 1,
  Map<String, int> runningByRepo = const {},
  String? slowdown,
  int? every,
  ReferenceDate? polledAt,
  ReferenceDate? budgetBackAt,
  List<FleetJobsReportEntry>? queued,
  bool paused = false,
}) => FleetOverview(
  FleetStatus(
    capacityCap: 2,
    desired: 1,
    jobCapacity: jobCapacity,
    paused: paused,
    queueDepth: queueDepth,
    records: records,
    running: true,
    updatedAt: _date,
    host: host,
    queueByRepo: queueByRepo,
    runningByRepo: runningByRepo,
    pollSlowdown: slowdown,
    currentPollInterval: every,
    queuePolledAt: polledAt,
    rateLimitResetAt: budgetBackAt,
    queuedJobs: queued,
  ),
  now: _date.toDateTime(),
);

InstanceView _instance({ResourceUsage? usage}) => _overview(
  records: [VmRecord(id: 'a', phase: VmPhase.warm, createdAt: _date, updatedAt: _date, usage: usage)],
).lanes.single.instances.single;

List<String> _lines(FleetOverview overview) => AppLocale.en.buildSync().summaryLines(overview, clock: (_) => '9:10');

void main() {
  final t = AppLocale.en.buildSync();

  test('every state, phase and runtime has a word', () {
    expect({for (final state in FleetState.values) t.stateWord(state)}, hasLength(FleetState.values.length));
    expect([for (final phase in VmPhase.known) t.phaseWord(phase)], [for (final phase in VmPhase.known) phase.raw]);
    expect({for (final runtime in RuntimeId.known) t.runtimeName(runtime)}, hasLength(RuntimeId.known.length));
  });

  test('a phase or runtime from a newer daemon keeps the name it sent', () {
    expect(t.phaseWord(const VmPhase('hibernating')), 'hibernating');
    expect(t.runtimeName(const RuntimeId('qemu')), 'qemu');
  });

  test('every failure has a reason', () {
    expect(t.failureReason(const DaemonNotRunning()), "the daemon isn't running");
    expect(t.failureReason(const SocketPathTooLong('/x')), contains('/x'));
    expect(t.failureReason(const DaemonTimedOut(Duration(seconds: 60))), 'no answer within 60s');
    expect(t.failureReason(const DaemonRefused('busy')), 'busy');
    expect(t.failureReason(const UnreadableAnswer('odd')), contains('odd'));
    expect(t.failureReason(const DaemonTooOld()), contains('update it'));
    expect(t.failureReason(const ConfigChanged()), contains('config.yaml changed'));
  });

  test('times have at most two units', () {
    expect(t.shortTime(const Duration(seconds: 40)), '40s');
    expect(t.shortTime(const Duration(minutes: 8, seconds: 59)), '8m');
    expect(t.shortTime(const Duration(hours: 2, minutes: 5)), '2h 5m');
    expect(t.shortTime(const Duration(days: 3, hours: 4)), '3d 4h');
  });

  test('the summary leaves out what the daemon does not say', () {
    expect(t.summaryTitle(_overview().status), 'Queue 1 · Desired 1 · Cap 2');
    expect(_lines(_overview()), isEmpty);
    expect(
      _lines(
        _overview(
          host: const HostUsage(cpuPercent: 33.6, memoryUsedGb: 21, memoryTotalGb: 64),
          queueByRepo: {'b': 1, 'a': 1, 'c': 2},
        ),
      ),
      ['Host · CPU 34% · RAM 21.0/64 GB', 'queued: c ×2, a ×1'],
    );
    // Numbers by repository that contradict the counters are out of date.
    expect(_lines(_overview(queueDepth: 0, queueByRepo: {'a': 1})), isEmpty);
  });

  test('the summary says why the daemon looks less often, and has at most four lines', () {
    ReferenceDate after(int seconds) => ReferenceDate(_date.seconds + seconds);
    expect(_lines(_overview(slowdown: 'idle', every: 60, polledAt: after(-42))), [
      'Queue age 42s · checking every 60s (idle)',
    ]);
    expect(_lines(_overview(slowdown: 'maintenance', every: 60)), ['checking every 60s (maintenance)']);
    // An older daemon also sends the time while it is idle, and a time that has passed says nothing.
    expect(_lines(_overview(slowdown: 'idle', every: 60, budgetBackAt: after(600))), hasLength(1));
    expect(_lines(_overview(slowdown: 'API budget low', every: 60, budgetBackAt: after(-1))), hasLength(1));
    final lines = _lines(
      _overview(
        slowdown: 'API budget low',
        every: 60,
        budgetBackAt: after(600),
        host: const HostUsage(memoryUsedGb: 21, memoryTotalGb: 64),
        queueByRepo: {'a': 1},
        runningByRepo: {'b': 1},
        records: [const VmRecord(id: 'a', phase: VmPhase.busy, createdAt: _date, updatedAt: _date)],
      ),
    );
    expect(lines, [
      'checking every 60s (API budget low)',
      'Host · RAM 21.0/64 GB',
      "The forge's API budget is running low; polling is slowed until it resets at 9:10.",
      'queued: a ×1',
    ]);
  });

  test('a paused fleet does not say that it checks', () {
    final polled = ReferenceDate(_date.seconds - 42);
    expect(_lines(_overview(every: 20, polledAt: polled, paused: true)), ['Queue age 42s']);
    expect(_lines(_overview(every: 20, slowdown: 'idle', paused: true)), isEmpty);
    expect(_lines(_overview(every: 20)), ['checking every 20s']);
  });

  test('what is around a job depends on the runtime', () {
    expect([for (final runtime in RuntimeId.known) t.isolationWord(runtime)], ['VM', 'VM', 'Container', 'Unisolated']);
    expect(t.isolationWord(const RuntimeId('qemu')), isNull);
  });

  test('counts instances with and without a cap', () {
    expect(t.laneSummary(_overview().lanes.single), 'idle');
    const record = VmRecord(id: 'a', phase: VmPhase.warm, createdAt: _date, updatedAt: _date);
    expect(t.laneSummary(_overview(records: [record]).lanes.single), '1 instance');
  });

  test('memory without a limit has only the use', () {
    expect(t.instanceDetail(_instance()), isEmpty);
    expect(t.instanceDetail(_instance(usage: const ResourceUsage(memoryUsedMb: 512))), 'RAM 0.5 GB');
    expect(
      t.instanceDetail(_instance(usage: const ResourceUsage(memoryUsedMb: 512, memoryLimitMb: 7680))),
      'RAM 0.5/7.5 GB',
    );
  });

  test('a job without a name, a repository or a runtime still reads well', () {
    const busy = VmRecord(id: 'a', phase: VmPhase.busy, createdAt: _date, updatedAt: _date);
    expect(t.currentJobTitle(_overview(records: [busy]).currentJobs.single), 'Running a job');
    final overview = _overview(
      queued: const [FleetJobsReportEntry(forge: 'github', name: 'build')],
    );
    expect(t.queuedJobLines(overview.queue.single), ['GitHub']);
    expect(t.queueSummary(overview), 'Oldest first · 1 queued');
    expect(t.queueSummary(_overview()), 'Oldest first');
  });

  test('a job that no runner can take says why', () {
    final overview = _overview(
      queued: const [FleetJobsReportEntry(forge: 'github', name: 'build', unservable: 'no runner has the label gpu')],
    );
    expect(t.queuedJobLines(overview.queue.single), ['GitHub', 'no runner has the label gpu']);
  });

  test('every language compiles, and Flutter has its own words in it too', () async {
    for (final locale in AppLocale.values) {
      final words = await locale.build();
      expect(words.sections.fleet, isNotEmpty);
      expect(words.fleet.lane.instances(n: 3), contains('3'));
      expect(
        GlobalMaterialLocalizations.delegate.isSupported(locale.flutterLocale),
        isTrue,
        reason: locale.languageCode,
      );
    }
  });
}
