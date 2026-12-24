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
  List<FleetJobsReportEntry>? queued,
}) => FleetOverview(
  FleetStatus(
    capacityCap: 2,
    desired: 1,
    jobCapacity: jobCapacity,
    paused: false,
    queueDepth: 0,
    records: records,
    running: true,
    updatedAt: _date,
    host: host,
    queueByRepo: queueByRepo,
    runningByRepo: const {},
    queuedJobs: queued,
  ),
  now: _date.toDateTime(),
);

InstanceView _instance({ResourceUsage? usage}) => _overview(
  records: [VmRecord(id: 'a', phase: VmPhase.warm, createdAt: _date, updatedAt: _date, usage: usage)],
).lanes.single.instances.single;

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
    expect(t.summaryTitle(_overview().status), 'Queue 0 · Desired 1 · Cap 2');
    expect(t.summaryLines(_overview()), isEmpty);
    expect(
      t.summaryLines(
        _overview(
          host: const HostUsage(cpuPercent: 33.6, memoryUsedGb: 21, memoryTotalGb: 64),
          queueByRepo: {'b': 1, 'a': 1, 'c': 2},
        ),
      ),
      ['Host · CPU 34% · RAM 21.0/64 GB', 'queued: c ×2, a ×1, b ×1'],
    );
  });

  test('counts instances with and without a cap', () {
    expect(t.laneSummary(_overview().lanes.single), 'idle');
    final record = const VmRecord(id: 'a', phase: VmPhase.warm, createdAt: _date, updatedAt: _date);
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
    final busy = const VmRecord(id: 'a', phase: VmPhase.busy, createdAt: _date, updatedAt: _date);
    expect(t.currentJobTitle(_overview(records: [busy]).currentJobs.single), 'Running a job');
    final overview = _overview(
      queued: const [FleetJobsReportEntry(forge: 'github', name: 'build')],
    );
    expect(t.queuedJobLines(overview.queue.single), isEmpty);
    expect(t.queueSummary(overview), 'Oldest first · 1 queued');
    expect(t.queueSummary(_overview()), 'Oldest first');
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
