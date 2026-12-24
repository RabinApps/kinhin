import 'package:flutter/foundation.dart';

import '../client/diagnostics_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/workflow_file.dart';

/// The workflow file to test, and which of its jobs. It stays chosen when the sheet closes.
final class WorkflowController extends ChangeNotifier {
  /// Creates the controller.
  WorkflowController(this._client);

  final DiagnosticsClient _client;
  WorkflowFile? _file;
  RpcFailure? _failure;
  String? _job;
  bool _disposed = false;

  /// The file; null until one is chosen that can be read.
  WorkflowFile? get file => _file;

  /// Why the chosen file could not be read.
  RpcFailure? get failure => _failure;

  /// The id of the job to run; null for all.
  String? get job => _job;
  set job(String? job) {
    _job = job;
    notifyListeners();
  }

  /// Reads the file at [path].
  Future<void> open(String path) async {
    _job = null;
    _file = null;
    _failure = null;
    try {
      _file = await _client.readWorkflow(path);
    } on RpcFailure catch (failure) {
      _failure = failure;
    }
    if (!_disposed) notifyListeners();
  }

  /// The work for `JobsController`.
  JobRequest get request => JobRequest(JobKind.testWorkflow, arguments: {'path': _file!.path, 'job': ?_job});

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
