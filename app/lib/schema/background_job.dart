import 'package:kinhin_schema/kinhin_schema.dart';

/// The kinds of long work the daemon does on request.
enum JobKind {
  /// Installs a tool, such as Tart.
  installTool,

  /// Starts the service of Apple container.
  startContainerService,

  /// Builds or rebuilds a base image.
  buildImage,

  /// Installs or repairs a part of the sandbox.
  installSandbox,

  /// Runs one command in a fresh sandbox.
  runCommand,

  /// Runs a workflow file against a runtime.
  testWorkflow,

  /// Builds a video.
  makeVideo,

  /// Takes kinhin's things off the machine.
  reset,
}

/// What a job is doing.
enum JobState {
  /// It works.
  running,

  /// It is done.
  succeeded,

  /// It gave up; [JobStatus.error] says why.
  failed,

  /// The user stopped it.
  cancelled,
}

/// A request for long work. It goes on when the app closes.
final class JobRequest {
  /// Creates a request.
  const JobRequest(this.kind, {this.arguments = const {}});

  /// What to do.
  final JobKind kind;

  /// The details, such as `{'image': 'kinhin-linux:latest'}`.
  final Map<String, Object> arguments;
}

/// How far a job is, with the output after the line that was asked for.
final class JobStatus {
  /// Creates a status.
  const JobStatus({
    required this.state,
    this.lines = const [],
    this.nextLine = 0,
    this.progress,
    this.error,
    this.command,
    this.workflow,
  });

  /// What it is doing.
  final JobState state;

  /// The new output.
  final List<String> lines;

  /// Ask from here next time.
  final int nextLine;

  /// From 0 to 1; null when it cannot be told.
  final double? progress;

  /// Why it failed, in the daemon's words.
  final String? error;

  /// What the user can run in a terminal after it failed; null when nothing is known to help.
  final String? command;

  /// How the jobs of a [JobKind.testWorkflow] do; null for other work.
  final WorkflowTestStatus? workflow;
}

/// Work that goes on in the daemon.
final class CurrentJob {
  /// Creates it.
  const CurrentJob(this.id, this.request);

  /// The job's id.
  final String id;

  /// What it does.
  final JobRequest request;
}
