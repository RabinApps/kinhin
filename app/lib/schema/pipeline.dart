import 'package:kinhin_schema/kinhin_schema.dart';

/// A step of a job, by its place among the steps. Without a step it is the whole job.
typedef PipelineStage = ({String job, int? step});

/// The answer to `pipeline_detail`, with the typical durations by stage.
final class Pipeline {
  /// Creates the answer.
  const Pipeline(this.detail, {this.typical = const {}});

  /// Reads the JSON form. Throws a [FormatException].
  factory Pipeline.fromJson(Object? json) {
    final detail = PipelineDetail.fromJson(json);
    return Pipeline(
      detail,
      typical: {
        for (final job in detail.jobs) ...{
          (job: job.id, step: null): ?_seconds(job.estimatedDurationSeconds),
          for (final (place, step) in job.steps.indexed)
            (job: job.id, step: place): ?_seconds(step.estimatedDurationSeconds),
        },
      },
    );
  }

  static Duration? _seconds(double? seconds) =>
      seconds == null ? null : Duration(milliseconds: (seconds * 1000).round());

  /// The jobs and their steps.
  final PipelineDetail detail;

  /// How long a job or step usually takes, where that is known.
  final Map<PipelineStage, Duration> typical;
}
