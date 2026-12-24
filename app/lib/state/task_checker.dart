import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/tasks_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/tasks.dart';

/// Runs a check and waits for what it finds. A check is a real run, so it is never started twice.
final class TaskChecker extends ChangeNotifier {
  /// Creates the checker. It asks for the report every [interval].
  TaskChecker(this._client, {this.interval = const Duration(seconds: 1)});

  final TasksClient _client;

  /// The wait between looks.
  final Duration interval;

  bool _running = false;
  bool _disposed = false;
  TaskCheckReport? _report;
  RpcFailure? _failure;

  /// Whether a check is going.
  bool get isRunning => _running;

  /// What the last check found.
  TaskCheckReport? get report => _report;

  /// Why there is no report.
  RpcFailure? get failure => _failure;

  /// Checks [task] and ends with its report or failure in place. When the daemon has taken the check, and with it the
  /// [secretValues], it calls [onAccepted]. Does nothing while a check is going.
  Future<void> start(
    ConfiguredTask task, {
    List<TaskSecretValue> secretValues = const [],
    VoidCallback? onAccepted,
  }) async {
    if (_running) return;
    _running = true;
    _report = null;
    _failure = null;
    notifyListeners();
    try {
      final id = await _client.check(task, secretValues: secretValues);
      if (!_disposed) onAccepted?.call();
      await _wait(id);
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    _running = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _wait(String id) async {
    while (!_disposed && _report == null) {
      try {
        _report = await _client.checkReport(id);
      } on DaemonRefused {
        // It does not know the check: there is nothing to wait for.
        rethrow;
      } on RpcFailure {
        // The check goes on in the daemon. The answer may come back.
      }
      if (_report == null) await Future<void>.delayed(interval);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
