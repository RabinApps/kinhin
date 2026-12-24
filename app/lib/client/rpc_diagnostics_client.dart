import 'dart:io';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../rpc/socket_channel.dart';
import '../schema/container_listing.dart';
import '../schema/doctor_report.dart';
import '../schema/video_project.dart';
import '../schema/workflow_file.dart';
import 'diagnostics_client.dart';

/// Healing, logs and benchmarks from a daemon. The daemon has no methods yet for the rest, which fails with
/// [DaemonTooOld].
final class RpcDiagnosticsClient implements DiagnosticsClient {
  /// Creates a client that calls over [_channel].
  const RpcDiagnosticsClient(this._channel);

  final RpcChannel _channel;

  /// Calls [method] and reads the answer with [read].
  Future<T> _ask<T>(RpcMethod method, T Function(Object? json) read, {Object? payload}) async {
    try {
      return read(await _channel.call(method, payload: payload));
    } on DaemonRefused catch (refusal) {
      // A daemon that does not know a method cannot read the request.
      if (refusal.message == 'undecodable request') throw const DaemonTooOld();
      rethrow;
    } on FormatException catch (error) {
      throw UnreadableAnswer('${method.raw}: ${error.message}');
    }
  }

  Future<void> _tell(RpcMethod method, Object payload) => _ask(method, (_) {}, payload: payload);

  @override
  Future<DoctorReport> doctor() async => throw const DaemonTooOld();

  @override
  Future<CredentialRepair> repairCredentials() async => throw const DaemonTooOld();

  @override
  Future<HealingSnapshot> healing() => _ask(RpcMethod.healingStatus, HealingSnapshot.fromJson);

  @override
  Future<void> approveHealing(String id) => _tell(RpcMethod.healingApprove, HealingEventRequest(id: id).toJson());

  @override
  Future<void> dismissHealing(String id) => _tell(RpcMethod.healingDismiss, HealingEventRequest(id: id).toJson());

  @override
  Future<List<LogEntry>> logs() => _ask(RpcMethod.logs, listOf(LogEntry.fromJson));

  /// Beside the socket, as in `Paths` of the daemon.
  @override
  Future<String> logsFolder() async => switch (_channel) {
    SocketChannel(:final path) => '${File(path).parent.path}${Platform.pathSeparator}logs',
    _ => throw const DaemonTooOld(),
  };

  @override
  Future<void> startBenchmark(BenchmarkOptions options) => _tell(RpcMethod.benchStart, options.toJson());

  @override
  Future<BenchmarkRunStatus?> benchmark() async {
    try {
      return await _ask(
        RpcMethod.benchStatus,
        BenchmarkRunStatus.fromJson,
        payload: const BenchStatusRequest().toJson(),
      );
    } on DaemonRefused catch (refusal) {
      if (_meansNoRun(refusal)) return null;
      rethrow;
    }
  }

  @override
  Future<void> cancelBenchmark(String runId) async {
    try {
      await _tell(RpcMethod.benchCancel, BenchStatusRequest(runId: runId).toJson());
    } on DaemonRefused catch (refusal) {
      // It ended in the meantime.
      if (!_meansNoRun(refusal)) rethrow;
    }
  }

  static bool _meansNoRun(DaemonRefused refusal) => refusal.message.startsWith('no benchmark run');

  @override
  Future<Map<String, DateTime>> benchmarkHistory() async => throw const DaemonTooOld();

  @override
  Future<BenchmarkReport> benchmarkReport(String runId) async => throw const DaemonTooOld();

  @override
  Future<ContainerListing> containers(RuntimeId? tool) async => throw const DaemonTooOld();

  @override
  Future<void> changeContainer(RuntimeId tool, String id, ContainerAction action) async => throw const DaemonTooOld();

  @override
  Future<void> deleteVolume(RuntimeId tool, String name) async => throw const DaemonTooOld();

  @override
  Future<WorkflowFile> readWorkflow(String path) async => throw const DaemonTooOld();

  @override
  Future<VideoProjects> videos(String repository) async => throw const DaemonTooOld();

  @override
  Future<void> createVideo(String repository, String name) async => throw const DaemonTooOld();

  @override
  Future<MusicResults> searchMusic(String query) async => throw const DaemonTooOld();

  @override
  Future<AddedMusic> addMusic(String repository, String video, String trackId) async => throw const DaemonTooOld();
}
