import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import 'accounts_client.dart';
import 'config_client.dart';
import 'diagnostics_client.dart';
import 'host_client.dart';
import 'isolation_client.dart';
import 'jobs_client.dart';
import 'kinhin_client.dart';
import 'pipelines_client.dart';
import 'rpc_accounts_client.dart';
import 'rpc_ask.dart';
import 'rpc_config_client.dart';
import 'rpc_diagnostics_client.dart';
import 'rpc_host_client.dart';
import 'rpc_isolation_client.dart';
import 'rpc_jobs_client.dart';
import 'rpc_pipelines_client.dart';
import 'rpc_runtimes_client.dart';
import 'rpc_settings_client.dart';
import 'rpc_tasks_client.dart';
import 'rpc_toolchains_client.dart';
import 'runtimes_client.dart';
import 'settings_client.dart';
import 'tasks_client.dart';
import 'toolchains_client.dart';

/// The client that talks to a daemon.
final class RpcKinhinClient implements KinhinClient {
  /// Creates a client that calls over [_channel].
  RpcKinhinClient(this._channel);

  final RpcChannel _channel;

  @override
  HostClient get host => RpcHostClient(_channel);

  @override
  ConfigClient get config => RpcConfigClient(_channel);

  @override
  late final JobsClient jobs = RpcJobsClient(_channel);

  @override
  TasksClient get tasks => RpcTasksClient(_channel);

  @override
  AccountsClient get accounts => RpcAccountsClient(_channel);

  @override
  ToolchainsClient get toolchains => RpcToolchainsClient(_channel);

  @override
  RuntimesClient get runtimes => RpcRuntimesClient(_channel);

  @override
  IsolationClient get isolation => RpcIsolationClient(_channel);

  @override
  DiagnosticsClient get diagnostics => RpcDiagnosticsClient(_channel);

  @override
  SettingsClient get settings => RpcSettingsClient(_channel);

  @override
  PipelinesClient get pipelines => RpcPipelinesClient(_channel);

  @override
  Future<FleetStatus> status({required bool includeUsage}) =>
      _channel.ask(RpcMethod.status, FleetStatus.fromJson, payload: StatusRequest(includeUsage: includeUsage).toJson());

  @override
  Future<void> start() => _channel.call(RpcMethod.start);

  @override
  Future<void> stop() => _channel.call(RpcMethod.stop);

  @override
  Future<void> pause() => _channel.call(RpcMethod.pause);

  @override
  Future<void> resume() => _channel.call(RpcMethod.resume);

  @override
  Future<void> deleteVm(String id) => _channel.call(RpcMethod.deleteVm, payload: VmDeleteRequest(id: id).toJson());

  @override
  Future<void> pinQueuedJob(String id, {int? index}) => _channel.call(
    RpcMethod.pinQueuedJob,
    payload: QueuedJobRequest(id: id, index: index).toJson(),
  );

  @override
  Future<void> unpinQueuedJob(String id) =>
      _channel.call(RpcMethod.unpinQueuedJob, payload: QueuedJobRequest(id: id).toJson());
}
