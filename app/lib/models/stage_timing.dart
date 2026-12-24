import 'package:kinhin_schema/kinhin_schema.dart';

/// The times of a job or step at one moment. What is not known is null.
final class StageTiming {
  /// Works out the times at [now]. [typical] is how long it usually takes.
  factory StageTiming({
    required PipelineStepState state,
    required DateTime now,
    ReferenceDate? startedAt,
    ReferenceDate? finishedAt,
    Duration? typical,
  }) {
    final started = startedAt?.toDateTime();
    final finished = finishedAt?.toDateTime();
    return switch (state) {
      PipelineStepState.pending => StageTiming._(left: _some(typical)),
      PipelineStepState.running when started != null => StageTiming._(
        elapsed: _between(started, now),
        left: typical == null ? null : _some(typical - _between(started, now)),
      ),
      PipelineStepState.running => StageTiming._(left: _some(typical)),
      // Without its end the duration is unknown. Up to now would keep counting.
      _ when started != null && finished != null => StageTiming._(
        elapsed: _between(started, finished),
        sinceFinish: _between(finished, now),
      ),
      _ => const StageTiming._(),
    };
  }

  const StageTiming._({this.elapsed, this.sinceFinish, this.left});

  /// How long it has run, or ran.
  final Duration? elapsed;

  /// How long ago it finished.
  final Duration? sinceFinish;

  /// How long it will still take, from its typical time. Null once it runs past that.
  final Duration? left;
}

/// The two clocks may differ a little, so it is never negative.
Duration _between(DateTime from, DateTime to) {
  final time = to.difference(from);
  return time.isNegative ? Duration.zero : time;
}

/// Less than a second is not worth saying.
Duration? _some(Duration? left) => left == null || left.inSeconds < 1 ? null : left;
