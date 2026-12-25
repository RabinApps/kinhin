import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/background_job.dart';
import '../jobs_client.dart';
import 'fake_connection.dart';

/// Jobs in memory. Each look at a job brings its next line of output, and the last line ends it.
final class FakeJobsClient implements JobsClient {
  /// Creates it on [connection].
  FakeJobsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// Every request so far, for tests.
  final List<JobRequest> requests = [];

  /// The kinds that the daemon does not have.
  final Set<JobKind> unavailable = {};

  /// The output of a job of each kind. Others print two lines.
  final Map<JobKind, List<String>> output = {};

  /// The kinds that fail at the end, and why.
  final Map<JobKind, String> errors = {};

  /// The command that such a failure comes with.
  final Map<JobKind, String> commands = {};

  /// Called when a job has succeeded, so that other areas can show its effect.
  final List<void Function(JobRequest)> onSucceeded = [];

  /// How the jobs of a workflow test do after so many looks at it.
  WorkflowTestStatus Function(JobRequest request, int looks)? workflowOf;

  final List<_FakeJob> _jobs = [];

  _FakeJob _job(String id) =>
      _jobs.where((job) => job.id == id).firstOrNull ?? (throw DaemonRefused("no job matches '$id'"));

  @override
  bool canStart(JobKind kind) => !unavailable.contains(kind);

  @override
  Future<String> start(JobRequest request) async {
    connection.check();
    requests.add(request);
    final job = _FakeJob('job-${_jobs.length + 1}', request, output[request.kind] ?? const ['Starting…', 'Done.']);
    _jobs.add(job);
    return job.id;
  }

  @override
  Future<CurrentJob?> current() async {
    connection.check();
    final job = _jobs.where((job) => job.state == JobState.running).firstOrNull;
    return job == null ? null : CurrentJob(job.id, job.request);
  }

  @override
  Future<JobStatus> status(String id, {required int fromLine}) async {
    connection.check();
    final job = _job(id);
    if (job.state == JobState.running && ++job.printed >= job.output.length) {
      final error = errors[job.request.kind];
      job.state = error == null ? JobState.succeeded : JobState.failed;
      if (error == null) {
        for (final notify in onSucceeded) {
          notify(job.request);
        }
      }
    }
    final printed = job.output.take(job.printed).toList();
    return JobStatus(
      state: job.state,
      lines: printed.skip(fromLine).toList(),
      nextLine: printed.length,
      progress: job.printed / job.output.length,
      error: job.state == JobState.failed ? errors[job.request.kind] : null,
      command: job.state == JobState.failed ? commands[job.request.kind] : null,
      workflow: job.request.kind == JobKind.testWorkflow ? workflowOf?.call(job.request, job.printed) : null,
    );
  }

  @override
  Future<void> cancel(String id) async {
    connection.check();
    final job = _job(id);
    if (job.state == JobState.running) job.state = JobState.cancelled;
  }
}

final class _FakeJob {
  _FakeJob(this.id, this.request, this.output);

  final String id;
  final JobRequest request;
  final List<String> output;
  int printed = 0;
  JobState state = JobState.running;
}
