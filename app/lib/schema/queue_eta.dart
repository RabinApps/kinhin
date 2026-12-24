import 'package:kinhin_schema/kinhin_schema.dart';

/// How far the queue's estimate is, which decides what its card says.
enum EtaState {
  /// `eta.enabled` is off in `config.yaml`: nothing is recorded.
  off,

  /// No finished job is recorded yet.
  empty,

  /// Too few finished jobs are recorded for an estimate.
  building,

  /// There is an estimate.
  ready,
}

/// The answer to `eta_status`: when the queue will be clear, from how long finished jobs took. The numbers are those of
/// `estimate` in `crates/kinhin-plan/src/eta/queue.rs`.
final class QueueEta {
  /// Creates the answer.
  const QueueEta({
    required this.enabled,
    this.samples = 0,
    this.minSamples = 0,
    this.lookbackDays = 0,
    this.queueDepth = 0,
    this.jobSlots = 0,
    this.mean = Duration.zero,
    this.median = Duration.zero,
    this.clear,
    this.confidence,
    this.queued = const {},
    this.running = const {},
  });

  /// Arranges the daemon's [status].
  factory QueueEta.of(EtaStatus status) {
    final queue = status.queueClear;
    return QueueEta(
      enabled: status.enabled,
      samples: status.samples ?? 0,
      minSamples: status.minSamples ?? 0,
      lookbackDays: status.lookbackDays ?? 0,
      queueDepth: queue?.queueDepth ?? 0,
      jobSlots: queue?.effectiveJobCapacity ?? 0,
      mean: _seconds(queue?.typicalDurationSeconds ?? 0),
      median: _seconds(queue?.medianDurationSeconds ?? 0),
      clear: switch (queue?.estimatedClearSeconds) {
        final seconds? => _seconds(seconds),
        null => null,
      },
      confidence: queue?.confidence,
      queued: {
        for (final job in queue?.jobEstimates ?? const <QueueJobEta>[])
          if (job case QueueJobEta(:final id?, :final estimatedFinishSeconds?)) id: _seconds(estimatedFinishSeconds),
      },
      running: {
        for (final job in status.runningJobEstimates ?? const <RunningJobEta>[])
          if (job.estimatedRemainingSeconds case final seconds?)
            (instance: job.vm, runner: job.runner): _seconds(seconds),
      },
    );
  }

  static Duration _seconds(double seconds) => Duration(milliseconds: (seconds * 1000).round());

  /// `eta.enabled`.
  final bool enabled;

  /// The finished jobs that count.
  final int samples;

  /// The finished jobs an estimate needs.
  final int minSamples;

  /// How many days back a job counts.
  final int lookbackDays;

  /// The jobs that wait.
  final int queueDepth;

  /// The jobs the fleet can run at once.
  final int jobSlots;

  /// The mean time of a job.
  final Duration mean;

  /// The median time of a job.
  final Duration median;

  /// Until the last waiting job ends; null when none waits, or one has nowhere to run.
  final Duration? clear;

  /// How far to trust it; null when there is no estimate.
  final EtaConfidence? confidence;

  /// Until each waiting job ends, by the job's id. A job with nowhere to run is missing.
  final Map<String, Duration> queued;

  /// Until each running job ends. Zero for one that already took longer than usual.
  final Map<RunnerKey, Duration> running;

  /// What there is to say.
  EtaState get state => switch (samples) {
    _ when !enabled => EtaState.off,
    0 => EtaState.empty,
    _ when samples < minSamples => EtaState.building,
    _ => EtaState.ready,
  };
}

/// Names a runner of the fleet: its instance, and its name there.
typedef RunnerKey = ({String instance, String runner});
