import 'package:kinhin_schema/kinhin_schema.dart';

/// A step of a job, by its place among the steps. Without a step it is the whole job.
typedef PipelineStage = ({String job, int? step});

/// The answer to `pipeline_detail`, with the typical durations that a newer daemon adds to it.
final class Pipeline {
  /// Creates the answer.
  const Pipeline(this.detail, {this.typical = const {}});

  /// Reads the JSON form. Throws a [FormatException].
  factory Pipeline.fromJson(Object? json) {
    final detail = PipelineDetail.fromJson(json);
    final typical = <PipelineStage, Duration>{};
    void take(Object? stage, PipelineStage key) {
      // Not in the generated types yet (pull request 284).
      if (stage case {'estimatedDurationSeconds': final num seconds}) {
        typical[key] = Duration(milliseconds: (seconds * 1000).round());
      }
    }

    if (json case {'jobs': final List<Object?> jobs}) {
      for (final (index, job) in jobs.indexed) {
        final id = detail.jobs[index].id;
        take(job, (job: id, step: null));
        if (job case {'steps': final List<Object?> steps}) {
          for (final (place, step) in steps.indexed) {
            take(step, (job: id, step: place));
          }
        }
      }
    }
    return Pipeline(detail, typical: typical);
  }

  /// The jobs and their steps.
  final PipelineDetail detail;

  /// How long a job or step usually takes, where that is known.
  final Map<PipelineStage, Duration> typical;
}
