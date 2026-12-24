import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';

/// The words of jobs and their times, on the Fleet page and in the sheets.
extension PipelineWords on Translations {
  /// How long something takes, to the second up to an hour: 45s, 1m 06s, 1h 02m.
  String exactTime(Duration duration) {
    String two(int number) => '$number'.padLeft(2, '0');
    return switch (duration) {
      Duration(inMinutes: 0) => time.seconds(n: duration.inSeconds),
      Duration(inHours: 0) => pipeline.minutes(m: duration.inMinutes, s: two(duration.inSeconds % 60)),
      _ => time.hours(h: duration.inHours, m: two(duration.inMinutes % 60)),
    };
  }

  /// "≈ 48s left".
  String timeLeft(Duration left) => pipeline.timeLeft(time: exactTime(left));

  /// A forge's own name. One that this version does not know keeps the daemon's name for it.
  String forgeName(ForgeId forge) => switch (forge) {
    ForgeId.github => 'GitHub',
    ForgeId.gitlab => 'GitLab',
    ForgeId.gitea => 'Gitea',
    ForgeId.forgejo => 'Forgejo',
    ForgeId.buildkite => 'Buildkite',
    ForgeId.azuredevops => 'Azure DevOps',
    ForgeId.bitbucket => 'Bitbucket',
    _ => forge.raw,
  };

  /// What a job or step is doing. A state that this version does not know keeps the daemon's name for it.
  String stageState(PipelineStepState state) => switch (state) {
    PipelineStepState.pending => pipeline.states.pending,
    PipelineStepState.running => pipeline.states.running,
    PipelineStepState.succeeded => pipeline.states.succeeded,
    PipelineStepState.failed => pipeline.states.failed,
    PipelineStepState.skipped => pipeline.states.skipped,
    PipelineStepState.cancelled => pipeline.states.cancelled,
    _ => state.raw,
  };
}

/// The mark before the time of a job or step that has ended, or an empty text.
String stageMark(PipelineStepState state) => switch (state) {
  PipelineStepState.succeeded => '✓',
  PipelineStepState.failed => '✗',
  PipelineStepState.skipped => '–',
  PipelineStepState.cancelled => '⊘',
  _ => '',
};
