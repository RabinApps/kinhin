import '../schema/background_job.dart';

/// Starts and follows work that takes longer than one call may.
abstract interface class JobsClient {
  /// Whether it can start a job of [kind]. Where it cannot, the user has to do the work in a terminal.
  bool canStart(JobKind kind);

  /// Starts [request] and returns the job's id.
  Future<String> start(JobRequest request);

  /// The work that goes on in the daemon now, whoever started it; null when there is none. Asking also shows what
  /// [canStart] is worth with the daemon that answers.
  Future<CurrentJob?> current();

  /// How far the job [id] is, with its output from [fromLine] on.
  Future<JobStatus> status(String id, {required int fromLine});

  /// Stops the job [id].
  Future<void> cancel(String id);
}
