import 'package:kinhin_schema/kinhin_schema.dart';

/// A workflow file, as the daemon read it.
final class WorkflowFile {
  /// Creates the answer.
  const WorkflowFile({required this.path, required this.name, required this.jobs});

  /// Where it is.
  final String path;

  /// The workflow's `name`.
  final String name;

  /// The names of its jobs by their ids, in the order of the file.
  final Map<String, String> jobs;
}

/// How a test of a workflow went, or goes.
final class WorkflowReport {
  /// Creates the report.
  const WorkflowReport({required this.state, required this.jobs, this.notices = const [], this.unsupported = 0});

  /// The whole run.
  final PipelineStepState state;

  /// Its jobs by their ids.
  final Map<String, WorkflowJobResult> jobs;

  /// What the run left out or did differently from a forge, in the daemon's words.
  final List<String> notices;

  /// The jobs and steps that were skipped because a test on this machine cannot run them.
  final int unsupported;
}

/// How one job of a test went, or goes.
final class WorkflowJobResult {
  /// Creates the result.
  const WorkflowJobResult(this.state, {this.duration});

  /// What it is doing.
  final PipelineStepState state;

  /// How long it took; null until it ended.
  final Duration? duration;
}
