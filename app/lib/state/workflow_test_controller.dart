import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/pipelines_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/workflow_test.dart';
import 'jobs_controller.dart';

/// The "Test a workflow" sheet: the chosen file, its jobs, and how a test of them goes.
final class WorkflowTestController extends ChangeNotifier {
  /// Creates the controller. When a test runs or ran before, it shows that one again.
  WorkflowTestController(this._client, this._jobs) {
    _jobs.addListener(_follow);
    if (_jobs[place]?.request.arguments['path'] case final String path) unawaited(_read(path));
  }

  /// Where [JobsController] keeps the test.
  static const place = JobKind.testWorkflow;

  final PipelinesClient _client;
  final JobsController _jobs;

  WorkflowFile? _file;
  WorkflowReport? _report;
  RpcFailure? _failure;
  String? _job;
  int _lastLook = 0;
  bool _disposed = false;

  /// The chosen file; null until one was chosen and could be read.
  WorkflowFile? get file => _file;

  /// How the test goes; null before the first one of this file.
  WorkflowReport? get report => _report;

  /// Why the file could not be read, or the test could not start.
  RpcFailure? get failure => _failure;

  /// Whether a test runs.
  bool get isRunning => _jobs[place]?.isRunning ?? false;

  /// The id of the one job to test; null for all.
  String? get job => _job;
  set job(String? job) {
    _job = job;
    notifyListeners();
  }

  /// Reads the workflow at [path] and forgets the test before it.
  Future<void> open(String path) {
    _jobs.dismiss(place);
    _report = null;
    return _read(path);
  }

  Future<void> _read(String path) async {
    WorkflowFile? file;
    RpcFailure? failure;
    try {
      file = await _client.workflow(path);
    } on RpcFailure catch (error) {
      failure = error;
    }
    if (_disposed) return;
    _file = file;
    _failure = failure;
    _job = null;
    notifyListeners();
    _follow();
  }

  /// Starts a test of the chosen file.
  Future<void> run() async {
    _report = null;
    _failure = null;
    try {
      await _jobs.start(place, JobRequest(place, arguments: {'path': _file!.path, 'job': ?_job}));
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    if (!_disposed) notifyListeners();
  }

  /// Asks for the report each time there is news of the test.
  void _follow() => unawaited(_lookAtReport());

  Future<void> _lookAtReport() async {
    final file = _file;
    if (file == null || _jobs[place] == null) return;
    final look = ++_lastLook;
    try {
      final report = await _client.workflowReport(file.path);
      if (_disposed || look != _lastLook) return;
      _report = report;
      notifyListeners();
    } on RpcFailure {
      // The panel of the test says that there is no news. What is known stays.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _jobs.removeListener(_follow);
    super.dispose();
  }
}
