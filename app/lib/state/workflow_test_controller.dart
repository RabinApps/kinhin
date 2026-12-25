import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/pipelines_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import 'job_places.dart';
import 'jobs_controller.dart';

/// The "Test a workflow" sheet: the chosen file, its jobs, and how a test of them goes.
final class WorkflowTestController extends ChangeNotifier {
  /// Creates the controller.
  WorkflowTestController(this._client, this._jobs) {
    _jobs.addListener(notifyListeners);
  }

  final PipelinesClient _client;
  final JobsController _jobs;

  WorkflowReadReply? _file;
  RpcFailure? _failure;
  String? _job;
  bool _disposed = false;

  /// The chosen file; null until one was chosen and could be read.
  WorkflowReadReply? get file => _file;

  /// How the test goes; null before the first one of this file.
  WorkflowTestStatus? get report => _jobs[JobPlaces.workflow]?.workflow;

  /// Why the file could not be read, or the test could not start.
  RpcFailure? get failure => _failure;

  /// Whether a test runs.
  bool get isRunning => _jobs[JobPlaces.workflow]?.isRunning ?? false;

  /// The id of the one job to test; null for all.
  String? get job => _job;
  set job(String? job) {
    _job = job;
    notifyListeners();
  }

  /// Shows the test that runs or ran before, also one from before the app was opened again. Returns whether there is one.
  Future<bool> resume() async {
    await _jobs.look(JobPlaces.of);
    final path = _jobs[JobPlaces.workflow]?.request.arguments['path'];
    if (_disposed || path is! String) return false;
    await _read(path);
    return true;
  }

  /// Reads the workflow at [path] and forgets the test before it.
  Future<void> open(String path) {
    _jobs.dismiss(JobPlaces.workflow);
    return _read(path);
  }

  Future<void> _read(String path) async {
    WorkflowReadReply? file;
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
  }

  /// Starts a test of the chosen file.
  Future<void> run() async {
    _failure = null;
    final request = JobRequest(JobKind.testWorkflow, arguments: {'path': _file!.path, 'job': ?_job});
    try {
      await _jobs.start(JobPlaces.workflow, request);
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _jobs.removeListener(notifyListeners);
    super.dispose();
  }
}
