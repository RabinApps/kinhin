import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import 'jobs_client.dart';
import 'rpc_ask.dart';

/// The long work of a daemon: installs, the service of Apple container, images, one command in the sandbox,
/// the test of a workflow, and a video.
final class RpcJobsClient implements JobsClient {
  /// Creates a client that calls over [_channel].
  RpcJobsClient(this._channel);

  static const _kinds = {
    JobKind.installTool: MachineJobKind.install,
    JobKind.startContainerService: MachineJobKind.startContainerService,
    JobKind.buildImage: MachineJobKind.prepareImage,
    JobKind.installSandbox: MachineJobKind.installSandbox,
    JobKind.runCommand: MachineJobKind.runCommand,
    JobKind.testWorkflow: MachineJobKind.testWorkflow,
    JobKind.makeVideo: MachineJobKind.makeVideo,
  };

  final RpcChannel _channel;

  /// Whether the last answer was that of a daemon without these methods. An update of the daemon ends that.
  bool _isTooOld = false;

  @override
  bool canStart(JobKind kind) => !_isTooOld && _kinds.containsKey(kind);

  @override
  Future<String> start(JobRequest request) async {
    final kind = _kinds[request.kind];
    if (kind == null) throw const DaemonTooOld();
    final arguments = request.arguments;
    final asked = JobStartRequest(
      kind: kind,
      // The service has only one owner, which the daemon knows.
      runtime: switch (arguments['runtime']) {
        final String runtime when kind != MachineJobKind.startContainerService => RuntimeId(runtime),
        _ => null,
      },
      method: arguments['method'] as String?,
      image: arguments['image'] as String?,
      arguments: arguments['arguments'] as List<String>?,
      timeoutSeconds: arguments['timeoutSeconds'] as int?,
      path: arguments['path'] as String?,
      job: arguments['job'] as String?,
      repository: arguments['repository'] as String?,
      video: arguments['video'] as String?,
      fast: arguments['fast'] as bool?,
    );
    return (await _ask(RpcMethod.jobStart, JobStartReply.fromJson, asked.toJson())).id;
  }

  @override
  Future<CurrentJob?> current() async {
    final reply = await _ask(
      RpcMethod.jobStatus,
      (json) => json == null ? null : JobStatusReply.fromJson(json),
      const JobStatusRequest().toJson(),
    );
    if (reply == null || reply.state != MachineJobState.running) return null;
    final kind = _kinds.entries.where((entry) => entry.value == reply.kind).firstOrNull?.key;
    if (kind == null) return null;
    final arguments = {'runtime': ?reply.runtime?.raw, 'image': ?reply.image, 'path': ?reply.workflow?.path};
    return CurrentJob(reply.id, JobRequest(kind, arguments: arguments));
  }

  @override
  Future<JobStatus> status(String id, {required int fromLine}) async {
    final reply = await _ask(
      RpcMethod.jobStatus,
      JobStatusReply.fromJson,
      JobStatusRequest(id: id, afterLine: fromLine).toJson(),
    );
    return JobStatus(
      state: switch (reply.state) {
        MachineJobState.running => JobState.running,
        MachineJobState.succeeded => JobState.succeeded,
        MachineJobState.cancelled => JobState.cancelled,
        // It did all that it can here. The sheet of the test says what was left out.
        MachineJobState.failed when reply.workflow?.outcome == WorkflowTestOutcome.partial => JobState.succeeded,
        // A newer daemon can end one in ways that this version does not know.
        _ => JobState.failed,
      },
      lines: reply.lines,
      nextLine: reply.nextLine,
      error: reply.problem,
      command: reply.command,
      workflow: reply.workflow,
    );
  }

  @override
  Future<void> cancel(String id) => _channel.call(RpcMethod.jobCancel, payload: JobCancelRequest(id: id).toJson());

  Future<T> _ask<T>(RpcMethod method, T Function(Object? json) read, Object payload) async {
    try {
      final answer = await _channel.ask(method, read, payload: payload);
      _isTooOld = false;
      return answer;
    } on DaemonTooOld {
      _isTooOld = true;
      rethrow;
    }
  }
}
