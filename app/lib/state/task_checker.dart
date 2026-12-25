import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/tasks_client.dart';
import '../rpc/rpc_failure.dart';

/// Runs a check, waits for what it finds, and can stop it. A check is a real run, so it is never started twice.
final class TaskChecker extends ChangeNotifier {
  /// Creates the checker. It asks for the report every [interval].
  TaskChecker(this._client, {this.interval = const Duration(seconds: 1)});

  final TasksClient _client;

  /// The wait between looks.
  final Duration interval;

  bool _running = false;
  bool _stopping = false;
  bool _disposed = false;
  String? _id;
  Timer? _next;
  Completer<void>? _pause;
  TaskCheckResult? _report;
  RpcFailure? _failure;
  RpcFailure? _silence;

  /// Whether a check is going.
  bool get isRunning => _running;

  /// Whether the check that is going was asked to stop.
  bool get isStopping => _stopping;

  /// What the last check found.
  TaskCheckResult? get report => _report;

  /// Why there is no report.
  RpcFailure? get failure => _failure;

  /// Why the daemon does not say how the check goes, while nobody knows whether it is still going.
  RpcFailure? get silence => _silence;

  /// Checks the task of [request] and ends with its report or failure in place. It keeps nothing of the request, which may
  /// have the values of secrets. Does nothing while a check is going.
  Future<void> start(TaskCheckRequest request) async {
    if (_running) return;
    _running = true;
    _id = null;
    _report = null;
    _failure = null;
    notifyListeners();
    try {
      final id = _id = await _client.check(request);
      // Someone may have wanted to stop it before it had a name.
      if (_stopping) await _cancel(id);
      await _wait(id);
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    _running = false;
    _stopping = false;
    _silence = null;
    _notify();
  }

  /// Asks the daemon to stop the check, also when nobody looks at it any more. How it ended is in the [report].
  Future<void> stop() async {
    if (!_running || _stopping) return;
    _stopping = true;
    notifyListeners();
    if (_id case final id?) await _cancel(id);
  }

  Future<void> _cancel(String id) async {
    try {
      await _client.cancel(id);
    } on DaemonRefused {
      // It has just ended, so there is a report.
    } on DaemonNotRunning catch (failure) {
      // The check was the daemon's, and no other one knows it. There is nothing to stop or to wait for.
      _failure = failure;
    } on RpcFailure catch (failure) {
      _silence = failure;
      _stopping = false;
      _notify();
    }
  }

  Future<void> _wait(String id) async {
    while (!_disposed && _report == null && _failure == null) {
      try {
        _report = await _client.checkReport(id);
        _hear(null);
      } on DaemonRefused {
        // It does not know the check: there is nothing to wait for.
        rethrow;
      } on RpcFailure catch (failure) {
        // The check may go on in the daemon, and the answer may come back.
        _hear(failure);
      }
      if (_disposed || _report != null) return;
      final pause = _pause = Completer();
      _next = Timer(interval, pause.complete);
      await pause.future;
    }
  }

  void _hear(RpcFailure? silence) {
    if ((_silence == null) == (silence == null)) return;
    _silence = silence;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Nobody waits for the next look.
    if (_next?.isActive ?? false) {
      _next!.cancel();
      _pause!.complete();
    }
    super.dispose();
  }
}
