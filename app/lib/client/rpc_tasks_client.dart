import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../schema/tasks.dart';
import 'rpc_ask.dart';
import 'tasks_client.dart';

/// The tasks of a daemon. What an older one cannot do is not in its [abilities].
final class RpcTasksClient implements TasksClient {
  /// Creates a client that calls over [_channel].
  const RpcTasksClient(this._channel);

  final RpcChannel _channel;

  /// The method that a daemon needs for each kind of work.
  static const _methods = {
    TaskWork.save: RpcMethod.taskSave,
    TaskWork.analyze: RpcMethod.taskAnalyze,
    TaskWork.check: RpcMethod.taskCheck,
  };

  /// Goes by the methods that the daemon names. It is never tried, because that would change something.
  @override
  Future<Set<TaskWork>> abilities() async {
    final reply = await _channel.ask(RpcMethod.ping, PingReply.fromJson);
    final known = reply.capabilities ?? const [];
    return {
      for (final MapEntry(key: work, value: method) in _methods.entries)
        if (known.contains(method.raw)) work,
    };
  }

  @override
  Future<TaskListReply> list() => _channel.ask(RpcMethod.taskList, TaskListReply.fromJson);

  @override
  Future<TaskDetailReply> detail(String name) =>
      _channel.ask(RpcMethod.taskDetail, TaskDetailReply.fromJson, payload: TaskNameRequest(name: name).toJson());

  @override
  Future<TaskLogReply> log(String id) =>
      _channel.ask(RpcMethod.taskLog, TaskLogReply.fromJson, payload: TaskRunIdRequest(id: id).toJson());

  @override
  Future<void> run(String name) => _channel.call(RpcMethod.taskRun, payload: TaskNameRequest(name: name).toJson());

  @override
  Future<void> cancel(String id) => _channel.call(RpcMethod.taskCancel, payload: TaskRunIdRequest(id: id).toJson());

  @override
  Future<void> setEnabled(String name, {required bool enabled}) => _channel.call(
    RpcMethod.taskSetEnabled,
    payload: TaskEnabledRequest(name: name, enabled: enabled).toJson(),
  );

  @override
  Future<ConfigEditReplyOutcome> save(TaskSaveRequest request) => _channel.ask(
    RpcMethod.taskSave,
    // A daemon from before the revisions answers without a payload when it has saved.
    (json) => json == null ? ConfigEditReplyOutcome.saved : TaskSaveReply.fromJson(json).outcome,
    payload: request.toJson(),
  );

  @override
  Future<TaskPreviewReply> preview(TaskPreviewRequest request) =>
      _channel.ask(RpcMethod.taskPreview, TaskPreviewReply.fromJson, payload: request.toJson());

  @override
  Future<TaskAnalyzeReply> analyze(String path) =>
      _channel.ask(RpcMethod.taskAnalyze, TaskAnalyzeReply.fromJson, payload: TaskAnalyzeRequest(path: path).toJson());

  @override
  Future<String> check(TaskCheckRequest request) async =>
      (await _channel.ask(RpcMethod.taskCheck, TaskCheckReply.fromJson, payload: request.toJson())).id;

  @override
  Future<TaskCheckResult?> checkReport(String id) async => (await _channel.ask(
    RpcMethod.taskCheckReport,
    TaskCheckReportReply.fromJson,
    payload: TaskRunIdRequest(id: id).toJson(),
  )).report;
}
