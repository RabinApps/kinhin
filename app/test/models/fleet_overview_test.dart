import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/fleet_overview.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final _now = DateTime.utc(2026, 12, 24, 12);
ReferenceDate _ago(Duration age) => ReferenceDate.fromDateTime(_now.subtract(age));

VmRecord _record(
  String id, {
  String? runtime,
  VmPhase phase = VmPhase.warm,
  String? error,
  String? job,
  List<String>? repos,
  String? pool,
  List<RunningJobStamp>? jobs,
}) => VmRecord(
  id: id,
  runtime: runtime,
  phase: phase,
  error: error,
  job: job,
  repos: repos,
  pool: pool,
  runningJobs: jobs,
  createdAt: _ago(Duration.zero),
  updatedAt: _ago(Duration.zero),
);

FleetOverview _overview({
  List<VmRecord> records = const [],
  Map<String, String>? caps,
  String? runtime,
  List<FleetJobsReportEntry>? queued,
  Map<String, int>? queueByForge,
  ReferenceDate? polledAt,
}) => FleetOverview(
  FleetStatus(
    capacityCap: 4,
    desired: 1,
    jobCapacity: 4,
    paused: false,
    queueDepth: 0,
    records: records,
    running: true,
    updatedAt: _ago(Duration.zero),
    capacityByRuntime: caps,
    runtime: runtime,
    queuedJobs: queued,
    queueByForge: queueByForge,
    queuePolledAt: polledAt,
  ),
  now: _now,
);

void main() {
  test('only an account with waiting jobs has something to requeue or skip', () {
    List<String> names(int queued, Map<String, int>? counts) => [
      for (final account in FleetOverview(
        FleetStatus(
          capacityCap: 1,
          desired: 0,
          jobCapacity: 1,
          paused: false,
          queueDepth: queued,
          records: const [],
          running: true,
          updatedAt: _ago(Duration.zero),
          forges: const [
            AttachedForge(account: 'github', attributesByRepo: false, forge: ForgeId.github),
            AttachedForge(account: 'work', attributesByRepo: false, forge: ForgeId.gitlab),
          ],
          queueByForge: counts,
          queuedJobs: [for (var i = 0; i < queued; i++) const FleetJobsReportEntry(forge: 'github', name: 'a')],
        ),
        now: _now,
      ).accountsWithQueue)
        account.account,
    ];
    expect(names(1, {'github': 0, 'work': 1}), ['work']);
    expect(names(1, {'work': 1}), ['github', 'work'], reason: 'one that was not counted may have some');
    expect(names(0, {'github': 0, 'work': 0}), isEmpty);
    expect(names(1, null), ['github', 'work'], reason: 'an older daemon does not count by account');
    expect(names(0, null), isEmpty);
    expect(_overview().accountsWithQueue, isEmpty);
  });

  group('lanes', () {
    test('a fleet with several pools has a lane for each, in a fixed order, with its cap', () {
      final lanes = _overview(
        caps: {'docker': '2', 'tart': 'many', 'appleContainer': '4'},
        records: [
          _record('b', runtime: 'docker'),
          _record('a', runtime: 'docker'),
        ],
      ).lanes;
      expect([for (final lane in lanes) lane.runtime.raw], ['tart', 'appleContainer', 'docker']);
      expect([for (final lane in lanes) lane.cap], [null, 4, 2]);
      expect([for (final instance in lanes.last.instances) instance.id], ['b', 'a']);
    });

    test('a fleet with one pool has the lane of its runtime, Tart when it names none', () {
      expect(_overview(runtime: 'docker').lanes.single.runtime, RuntimeId.docker);
      expect(_overview().lanes.single.runtime, RuntimeId.tart);
    });

    test('an instance on a runtime that is not configured, or not known, still shows', () {
      final lanes = _overview(
        caps: {'docker': '2'},
        records: [
          _record('old'),
          _record('new', runtime: 'qemu'),
        ],
      ).lanes;
      expect([for (final lane in lanes) lane.runtime.raw], ['tart', 'docker', 'qemu']);
    });

    test('the dot of a lane shows the worst news first, and nothing while idle', () {
      InstanceHealth? health(List<VmPhase> phases) =>
          _overview(records: [for (final phase in phases) _record(phase.raw, phase: phase)]).lanes.single.health;
      expect(health([]), isNull);
      expect(health([VmPhase.busy, VmPhase.failed]), InstanceHealth.failed);
      expect(health([VmPhase.booting, VmPhase.busy]), InstanceHealth.working);
      expect(health([VmPhase.warm]), InstanceHealth.waiting);
    });
  });

  test('the health of an instance follows its phase, and an error outweighs it', () {
    InstanceHealth health(VmPhase phase, {String? error}) => _overview(
      records: [_record('a', phase: phase, error: error)],
    ).lanes.single.instances.single.health;
    expect(health(VmPhase.busy), InstanceHealth.working);
    expect(health(VmPhase.ready), InstanceHealth.working);
    expect(health(VmPhase.warm), InstanceHealth.waiting);
    for (final phase in [VmPhase.cloning, VmPhase.booting, VmPhase.registering]) {
      expect(health(phase), InstanceHealth.starting);
    }
    expect(health(VmPhase.failed), InstanceHealth.failed);
    expect(health(VmPhase.deleting), InstanceHealth.other);
    expect(health(const VmPhase('hibernating')), InstanceHealth.other);
    expect(health(VmPhase.busy, error: 'boom'), InstanceHealth.failed);
  });

  group('current jobs', () {
    test('an instance with several runners has a row for each busy one', () {
      final jobs = _overview(
        records: [
          _record(
            'a',
            phase: VmPhase.busy,
            jobs: const [
              RunningJobStamp(runner: 'a-1', job: 'test', repo: 'acme/api'),
              RunningJobStamp(runner: 'a-2', job: 'lint'),
            ],
          ),
          _record('b'),
        ],
      ).currentJobs;
      expect(
        [for (final job in jobs) (job.instance, job.name, job.repo)],
        [('a', 'test', 'acme/api'), ('a', 'lint', null)],
      );
    });

    test('an older daemon names one job, in the record itself', () {
      CurrentJob only(List<String>? repos) => _overview(
        records: [_record('a', phase: VmPhase.busy, job: 'build', repos: repos, jobs: [])],
      ).currentJobs.single;
      expect(only(['acme/api', 'acme/web']).repo, 'acme/api, acme/web');
      expect(only([]).repo, isNull);
      expect(only(null).name, 'build');
    });

    test('a busy instance shows even when the forge has not named its job', () {
      final job = _overview(records: [_record('a', phase: VmPhase.busy)]).currentJobs.single;
      expect((job.name, job.phase, job.runtime), (null, VmPhase.busy, RuntimeId.tart));
    });
  });

  group('queue', () {
    FleetJobsReportEntry job(String name, {bool? pinned, Duration? age, String? pool}) => FleetJobsReportEntry(
      forge: 'github',
      name: name,
      pinned: pinned,
      pool: pool,
      enqueuedAt: age == null ? null : _ago(age),
    );

    test('has the wait, the runtime and the pin of each job', () {
      final overview = _overview(
        polledAt: _ago(const Duration(seconds: 42)),
        queued: [
          job('a', pinned: true, age: const Duration(minutes: 8), pool: 'docker'),
          job('b', age: const Duration(minutes: -1)),
          job('c'),
        ],
      );
      expect(
        [for (final job in overview.queue) (job.name, job.pinned, job.waited, job.runtime)],
        [
          ('a', true, const Duration(minutes: 8), RuntimeId.docker),
          ('b', false, Duration.zero, null),
          ('c', false, null, null),
        ],
      );
      expect((overview.queueTotal, overview.pinnedTotal, overview.queueOverflow), (3, 1, 0));
      expect(overview.queueAge, const Duration(seconds: 42));
    });

    test('numbers the jobs that are not pinned, also where the daemon does not', () {
      FleetJobsReportEntry at(String name, int? position, {bool? pinned}) =>
          FleetJobsReportEntry(forge: 'gitlab', name: name, position: position, pinned: pinned);
      List<(String, int, int?)> places(List<FleetJobsReportEntry> queued) => [
        for (final job in _overview(queued: queued).queue) (job.name, job.position, job.pinPlace),
      ];
      expect(places([at('c', 3, pinned: true), at('a', 1), at('b', 2), at('d', 4)]).skip(1), [
        ('a', 1, null),
        ('b', 2, null),
        ('d', 3, null),
      ]);
      expect(places([at('a', null), at('b', null)]), [('a', 1, null), ('b', 2, null)]);
      expect(_overview(queued: [at('a', 1)]).queue.single.forge, ForgeId.gitlab);
    });

    test('lists eight and counts the rest, from the totals of the forges', () {
      final queued = [for (var i = 0; i < 20; i++) job('$i')];
      expect(_overview(queued: queued).queueOverflow, 12);
      final many = _overview(queued: queued, queueByForge: {'github': 90, 'gitea': 10});
      expect((many.queue.length, many.queueTotal, many.queueOverflow), (8, 100, 92));
    });

    test('a daemon that lists no jobs has an empty queue', () {
      expect((_overview().queueTotal, _overview().queueAge), (0, null));
    });
  });
}
