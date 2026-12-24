import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:kinhin_schema/kinhin_schema.dart';

/// A job of a [DemoScript]. The times are seconds from the start of the script.
final class DemoJob {
  /// Creates the job.
  const DemoJob({
    required this.repo,
    required this.account,
    required this.runtime,
    required this.workflow,
    required this.arrive,
    required this.start,
    required this.run,
    this.fails = false,
  });

  factory DemoJob._fromJson(Object? json) => DemoJob(
    repo: _read(json, 'repo'),
    account: _read(json, 'account'),
    runtime: RuntimeId(_read(json, 'runtime')),
    workflow: _read(json, 'workflow'),
    arrive: _read<num>(json, 'arrive').toDouble(),
    start: _read<num>(json, 'start').toDouble(),
    run: _read<num>(json, 'run').toDouble(),
    fails: _read<bool?>(json, 'fails') ?? false,
  );

  /// Its repository.
  final String repo;

  /// The forge it is on.
  final String account;

  /// Where it runs.
  final RuntimeId runtime;

  /// Its name.
  final String workflow;

  /// When it shows up in the queue.
  final double arrive;

  /// When an instance is made for it.
  final double start;

  /// How long it runs once the instance is ready.
  final double run;

  /// Whether it fails in the end.
  final bool fails;

  /// How long its instance is cloned, boots and registers.
  (double, double, double) get _boot => switch (runtime) {
    RuntimeId.tart => (1, 3, 1.5),
    RuntimeId.appleContainer => (0.5, 1, 1),
    _ => (0.3, 0.7, 1),
  };

  /// What its instance does, and from when to when, counted from [start].
  List<(VmPhase, double, double)> get _phases {
    final (clone, boot, register) = _boot;
    var end = 0.0;
    return [
      for (final (phase, seconds) in [
        (VmPhase.cloning, clone),
        (VmPhase.booting, boot),
        (VmPhase.registering, register),
        (VmPhase.busy, run),
        if (fails) (VmPhase.failed, 3.0),
        (VmPhase.deleting, 2.0),
      ])
        (phase, end, end += seconds),
    ];
  }
}

/// A scripted fleet in a loop, for recordings of the screen: jobs arrive, instances are made, run them and go away, and one
/// job fails and works the second time. What it shows depends on the time alone, so two recordings look the same.
///
/// The same scripts work in the SwiftUI app, whose `DemoTimeline` this follows.
final class DemoScript {
  /// Creates a script of [jobs] that starts again after [period] seconds.
  const DemoScript({required this.period, required this.capacity, required this.jobs});

  /// Reads the script file at [path]. Throws a [FormatException] that says what is wrong with it.
  factory DemoScript.load(String path, {required String home}) {
    try {
      final file = File(path.startsWith('~/') ? '$home${path.substring(1)}' : path);
      final json = jsonDecode(file.readAsStringSync());
      return DemoScript(
        period: _read<num>(json, 'period').toDouble(),
        capacity: _read(json, 'capacity'),
        jobs: _read<List<Object?>>(json, 'jobs').map(DemoJob._fromJson).toList(),
      ).._check();
    } on FileSystemException catch (error) {
      throw FormatException('${error.message}: $path');
    }
  }

  /// The script of the launch video.
  static const launch = DemoScript(
    period: 48,
    capacity: 4,
    jobs: [
      DemoJob(
        repo: 'acme/api',
        account: 'github',
        runtime: RuntimeId.tart,
        workflow: 'CI',
        arrive: 1,
        start: 2,
        run: 14,
      ),
      DemoJob(
        repo: 'acme/web',
        account: 'github',
        runtime: RuntimeId.appleContainer,
        workflow: 'Lint & test',
        arrive: 2,
        start: 3,
        run: 8,
      ),
      DemoJob(
        repo: 'acme/ios',
        account: 'github',
        runtime: RuntimeId.tart,
        workflow: 'Build app',
        arrive: 3,
        start: 4,
        run: 16,
      ),
      DemoJob(
        repo: 'lab/infra',
        account: 'gitea',
        runtime: RuntimeId.docker,
        workflow: 'Validate',
        arrive: 5,
        start: 6,
        run: 7,
      ),
      DemoJob(
        repo: 'lab/site',
        account: 'forgejo',
        runtime: RuntimeId.appleContainer,
        workflow: 'Build docs',
        arrive: 7,
        start: 15.5,
        run: 6,
      ),
      DemoJob(
        repo: 'acme/api',
        account: 'gitlab',
        runtime: RuntimeId.docker,
        workflow: 'test',
        arrive: 9,
        start: 17,
        run: 5,
        fails: true,
      ),
      DemoJob(
        repo: 'acme/web',
        account: 'github',
        runtime: RuntimeId.appleContainer,
        workflow: 'Lint & test',
        arrive: 24,
        start: 24,
        run: 6,
      ),
      DemoJob(
        repo: 'lab/infra',
        account: 'gitea',
        runtime: RuntimeId.docker,
        workflow: 'Validate',
        arrive: 28,
        start: 28,
        run: 6,
      ),
      DemoJob(
        repo: 'acme/api',
        account: 'gitlab',
        runtime: RuntimeId.docker,
        workflow: 'test',
        arrive: 29,
        start: 29,
        run: 5,
      ),
    ],
  );

  /// Seconds before it starts over.
  final double period;

  /// How many instances there may be at once.
  final int capacity;

  /// What happens.
  final List<DemoJob> jobs;

  void _check() {
    if (period <= 0) throw const FormatException('period must be > 0');
    if (capacity <= 0) throw const FormatException('capacity must be > 0');
    if (jobs.isEmpty) throw const FormatException('a demo needs at least one job');
    for (final (index, job) in jobs.indexed) {
      final name = 'job $index (${job.repo})';
      if (job.arrive < 0 || job.start < job.arrive) throw FormatException('$name: start must be >= arrive >= 0');
      if (job.run <= 0) throw FormatException('$name: run must be > 0');
      if (!ForgeId.known.contains(ForgeId(job.account))) {
        final forges = ForgeId.known.map((forge) => forge.raw).join(', ');
        throw FormatException('job $index: account "${job.account}" is not a forge ($forges)');
      }
      final end = job.start + job._phases.last.$3;
      if (end > period) throw FormatException('$name ends at ${end}s, after the ${period}s loop');
    }
  }

  /// The jobs that have an instance [elapsed] seconds into the script.
  Iterable<_Instance> _instances(double elapsed) sync* {
    final time = elapsed.remainder(period);
    for (final (index, job) in jobs.indexed) {
      final age = time - job.start;
      for (final (phase, from, to) in job._phases) {
        if (age >= from && age < to) yield _Instance(index, job, phase, age: age, inPhase: age - from);
      }
    }
  }

  /// The fleet [elapsed] seconds into the script. [now] dates it.
  FleetStatus status(double elapsed, {required DateTime now, bool running = true, bool paused = false}) {
    final time = elapsed.remainder(period);
    final instances = running ? _instances(elapsed).toList() : const <_Instance>[];
    final busy = instances.where((it) => it.phase == VmPhase.busy);
    final queue = _count([
      if (running)
        for (final job in jobs)
          if (time >= job.arrive && time < job.start) job.repo,
    ]);
    final waiting = queue.values.fold(0, (sum, count) => sum + count);
    final active = instances.where((it) => it.phase != VmPhase.failed && it.phase != VmPhase.deleting).length;
    final alerts = [
      for (final it in instances)
        if (it.phase == VmPhase.failed)
          FleetStatusAlert(source: 'vm:${it.id}', message: '${it.job.repo}: job failed on ${it.id} (exit code 1)'),
    ];
    return FleetStatus(
      running: running,
      paused: paused,
      pollInterval: 5,
      currentPollInterval: 5,
      queuePolledAt: ReferenceDate.fromDateTime(now),
      capacityCap: capacity,
      jobCapacity: capacity,
      queueDepth: waiting,
      queueByRepo: queue.isEmpty ? null : queue,
      runningByRepo: busy.isEmpty ? null : _count(busy.map((it) => it.job.repo)),
      desired: min(capacity, active + waiting),
      records: [for (final it in instances) it.record(now)],
      alerts: alerts.isEmpty ? null : alerts,
      lastError: alerts.lastOrNull?.message,
      host: running
          ? HostUsage(cpuPercent: 8 + busy.length * 9, memoryUsedGb: 14 + busy.length * 2.5, memoryTotalGb: 64)
          : null,
      updatedAt: ReferenceDate.fromDateTime(now),
    );
  }

  static Map<String, int> _count(Iterable<String> repos) {
    final counts = <String, int>{};
    for (final repo in repos) {
      counts[repo] = (counts[repo] ?? 0) + 1;
    }
    return counts;
  }

  static const _steps = ['Set up job', 'Checkout', 'Install toolchain', 'Build', 'Test', 'Post checkout'];

  /// The pipeline that the instance [id] runs then; null when it runs none.
  PipelineDetail? pipeline(String id, double elapsed, {required DateTime now}) {
    final it = _instances(elapsed).where((it) => it.id == id && it.phase == VmPhase.busy).firstOrNull;
    if (it == null) return null;
    final done = it.inPhase / it.job.run * _steps.length ~/ 1;
    final today = ReferenceDate.fromDateTime(now);
    final started = ReferenceDate.fromDateTime(now.subtract(_seconds(it.inPhase)));
    return PipelineDetail(
      forge: ForgeId(it.job.account),
      title: it.job.workflow,
      repository: it.job.repo,
      ref: 'main',
      sha: '9f3c2ab',
      state: PipelineStepState.running,
      startedAt: started,
      granularity: PipelineGranularity.step,
      fetchedAt: today,
      jobs: [
        PipelineJob(
          id: 'job-${it.index}',
          name: it.job.workflow,
          state: PipelineStepState.running,
          startedAt: started,
          isCurrent: true,
          logRef: 'job-${it.index}',
          steps: [
            for (final (index, name) in _steps.indexed)
              PipelineStep(
                name: name,
                state: switch (index - done) {
                  < 0 => PipelineStepState.succeeded,
                  0 => PipelineStepState.running,
                  _ => PipelineStepState.pending,
                },
                startedAt: index <= done ? started : null,
                finishedAt: index < done ? today : null,
                logRef: 'step-$index',
              ),
          ],
        ),
      ],
    );
  }

  /// What the step at [index] printed; without one, the job.
  static String log(int? index) =>
      '''
##[group]Run ${index == null ? 'job' : _steps[index]}
▸ fresh instance, nothing left over from the last job
▸ resolving dependencies… done
▸ compiling 214 files… done in 3.2s
▸ all checks passed
##[endgroup]''';
}

T _read<T>(Object? json, String key) => switch (json) {
  final Map<String, Object?> object when object[key] is T => object[key] as T,
  _ => throw FormatException('$key is missing, or not what it should be'),
};

Duration _seconds(double seconds) => Duration(milliseconds: (seconds * 1000).round());

/// The instance of a job at a moment.
final class _Instance {
  _Instance(this.index, this.job, this.phase, {required this.age, required this.inPhase});

  /// The job's place in the script.
  final int index;
  final DemoJob job;
  final VmPhase phase;
  final double age;

  /// How long it has been in the [phase].
  final double inPhase;

  String get id => 'kinhin-17600000${'$index'.padLeft(2, '0')}-a1b2c3d${index % 10}';

  VmRecord record(DateTime now) {
    final hasJob = phase == VmPhase.busy || phase == VmPhase.failed;
    final load = index % 3 * 12.0;
    return VmRecord(
      id: id,
      phase: phase,
      createdAt: ReferenceDate.fromDateTime(now.subtract(_seconds(age))),
      updatedAt: ReferenceDate.fromDateTime(now),
      runnerName: id,
      platform: job.account,
      runtime: job.runtime.raw,
      ip: '192.168.64.${10 + index}',
      job: hasJob ? job.workflow : null,
      repos: hasJob ? [job.repo] : null,
      usage: phase == VmPhase.busy
          ? ResourceUsage(
              cpuPercent: job.runtime == RuntimeId.tart ? 55 + load : 180 + load * 4,
              memoryUsedMb: 2200 + index * 310,
              memoryLimitMb: 8192,
            )
          : null,
      error: phase == VmPhase.failed ? 'job failed: step "Test" exited with code 1' : null,
    );
  }
}
