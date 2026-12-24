import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/tasks.dart';
import 'rpc_ask.dart';
import 'tasks_client.dart';

/// The tasks of a daemon. It lists, runs, stops and switches them. What it cannot do yet is not in its [abilities], and
/// fails with [DaemonTooOld].
final class RpcTasksClient implements TasksClient {
  /// Creates a client that calls over [_channel].
  const RpcTasksClient(this._channel);

  final RpcChannel _channel;

  /// The method that a daemon needs for each kind of work. None has them yet, so they are not in [RpcMethod].
  static const _methods = {TaskWork.save: 'task_save', TaskWork.check: 'task_check'};

  /// Goes by the methods that the daemon names. It is never tried, because that would change something.
  @override
  Future<Set<TaskWork>> abilities() async {
    final reply = await _channel.ask(RpcMethod.ping, PingReply.fromJson);
    final known = reply.capabilities ?? const [];
    return {
      for (final MapEntry(key: work, value: method) in _methods.entries)
        if (known.contains(method)) work,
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

  /// Every other method: they all return futures.
  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}
