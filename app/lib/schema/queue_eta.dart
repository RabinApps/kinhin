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

/// How far to trust an estimate.
enum EtaConfidence {
  /// The times differ a lot, or are old.
  low,

  /// In between.
  medium,

  /// The times are alike and recent.
  high,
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

  /// How far to trust it; null when the daemon gives a word that this version does not know.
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
