import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/pipeline.dart';
import '../schema/queue_eta.dart';
import '../schema/video.dart';
import 'pipelines_client.dart';
import 'rpc_ask.dart';

/// The pipelines of a daemon. The methods that no daemon has yet throw [DaemonTooOld].
final class RpcPipelinesClient implements PipelinesClient {
  /// Creates a client that calls over [_channel].
  RpcPipelinesClient(this._channel);

  final RpcChannel _channel;
  bool _hasEta = false;

  @override
  Future<Pipeline?> pipeline(String instance) =>
      _read(RpcMethod.pipelineDetail, VmDeleteRequest(id: instance).toJson(), Pipeline.fromJson);

  @override
  Future<PipelineLog?> output(String instance, PipelineStage stage) => _read(
    RpcMethod.pipelineLog,
    PipelineLogRequest(id: instance, jobId: stage.job, stepIndex: stage.step).toJson(),
    PipelineLog.fromJson,
  );

  /// No payload means that there is nothing to show, which is not an error.
  Future<T?> _read<T extends Object>(RpcMethod method, Object payload, T Function(Object? json) reader) async {
    final answer = await _channel.call(method, payload: payload);
    if (answer == null) return null;
    try {
      return reader(answer);
    } on FormatException catch (error) {
      throw UnreadableAnswer('${method.raw}: ${error.message}');
    }
  }

  @override
  Future<void> requeue(ForgeId forge) =>
      _channel.call(RpcMethod.requeueQueuedJobs, payload: ForgeJobsRequest(forge: forge).toJson());

  @override
  Future<void> skip(ForgeId forge) =>
      _channel.call(RpcMethod.skipQueuedJobs, payload: ForgeJobsRequest(forge: forge).toJson());

  /// The daemon says what it can do. It is asked until it has the estimates: a newer one may take its place.
  @override
  Future<QueueEta> eta() async {
    if (!_hasEta) {
      final reply = await _channel.ask(RpcMethod.ping, PingReply.fromJson);
      if (!(reply.capabilities?.contains(RpcMethod.etaStatus.raw) ?? false)) throw const DaemonTooOld();
      _hasEta = true;
    }
    return QueueEta.of(await _channel.ask(RpcMethod.etaStatus, EtaStatus.fromJson));
  }

  @override
  Future<WorkflowReadReply> workflow(String path) => _channel.ask(
    RpcMethod.workflowRead,
    WorkflowReadReply.fromJson,
    payload: WorkflowReadRequest(path: path).toJson(),
  );

  @override
  Future<VideoFolder> videos(String repository) => _missing();

  @override
  Future<VideoFolder> createVideo(String repository, String name) => _missing();

  @override
  Future<MusicSearch> searchMusic(String query) => _missing();

  @override
  Future<String?> addMusic(String repository, String video, MusicTrack track) => _missing();

  Future<Never> _missing() async => throw const DaemonTooOld();
}
