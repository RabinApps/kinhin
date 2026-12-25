import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/jobs_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';

/// Follows the long work the user started here. A job belongs to a place, such as a runtime's card: the place finds its
/// job again after the user was on another page.
final class JobsController extends ChangeNotifier {
  /// Creates the controller. It looks at a running job every [interval].
  JobsController(this._client, {this.interval = const Duration(seconds: 1)});

  /// The most lines of output kept. The daemon has the rest.
  static const keptLines = 500;

  final JobsClient _client;

  /// The wait between looks.
  final Duration interval;

  final Map<Object, FollowedJob> _jobs = {};
  bool _disposed = false;

  /// Whether any job runs.
  bool get isAtWork => _jobs.values.any((job) => job.isRunning);

  /// The last job of [place]; null when it had none, or it was dismissed.
  FollowedJob? operator [](Object place) => _jobs[place];

  /// Whether a job of [kind] can be started here at all. Where it cannot, the app says what to do in a terminal.
  bool canStart(JobKind kind) => _client.canStart(kind);

  /// Starts [request] for [place] and follows it. Throws an [RpcFailure] when it does not start. Does nothing while a
  /// job of that place runs. The future ends when the job has started.
  Future<void> start(Object place, JobRequest request) async {
    if (_jobs[place]?.isRunning ?? false) return;
    final job = FollowedJob._(request, null);
    _jobs[place] = job;
    _notify();
    try {
      job._id = await _client.start(request);
    } on RpcFailure {
      _jobs.remove(place);
      _notify();
      rethrow;
    }
    unawaited(_follow(job));
  }

  /// Finds the work that goes on in the daemon and that nobody here follows, such as that of the app before it was
  /// opened again, and follows it for the place that [placeOf] gives. Returns the place of what goes on, also when it is
  /// followed already; null when there is none. It also finds out what the daemon can start.
  Future<Object?> look(Object Function(JobRequest request) placeOf) async {
    final CurrentJob? current;
    try {
      current = await _client.current();
    } on RpcFailure {
      // Without it the pages offer what is left.
      _notify();
      return null;
    }
    if (_disposed || current == null) return null;
    for (final MapEntry(key: place, value: job) in _jobs.entries) {
      if (job._id == current.id) return job.isRunning ? place : null;
    }
    if (isAtWork) return null;
    final place = placeOf(current.request);
    final job = _jobs[place] = FollowedJob._(current.request, current.id);
    unawaited(_follow(job));
    _notify();
    return place;
  }

  /// Stops the job of [place]. Throws an [RpcFailure] when the daemon does not.
  Future<void> cancel(Object place) async {
    if (_jobs[place] case FollowedJob(isRunning: true, _id: final id?)) await _client.cancel(id);
  }

  /// Forgets the job of [place] when it has ended.
  void dismiss(Object place) {
    if (_jobs[place]?.isRunning ?? true) return;
    _jobs.remove(place);
    _notify();
  }

  Future<void> _follow(FollowedJob job) async {
    while (!_disposed && job.isRunning) {
      try {
        job._take(await _client.status(job._id!, fromLine: job._nextLine));
      } on DaemonRefused catch (failure) {
        // The daemon was started again, and does not know it any more.
        job._status = JobStatus(state: JobState.failed, error: failure.message);
      } on RpcFailure catch (failure) {
        // The job goes on in the daemon. Keep asking: the answer may come back.
        job._failure = failure;
      }
      _notify();
      if (job.isRunning) await Future<void>.delayed(interval);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A job as the app last saw it.
final class FollowedJob {
  FollowedJob._(this.request, this._id);

  /// What was asked for.
  final JobRequest request;

  String? _id;
  int _nextLine = 0;
  RpcFailure? _failure;
  JobStatus _status = const JobStatus(state: JobState.running);
  final List<String> _lines = [];

  /// What it is doing.
  JobState get state => _status.state;

  /// Whether it still works.
  bool get isRunning => state == JobState.running;

  /// From 0 to 1; null when it cannot be told.
  double? get progress => _status.progress;

  /// Why it failed, in the daemon's words.
  String? get error => _status.error;

  /// What the user can run in a terminal after it failed; null when nothing is known to help.
  String? get command => _status.command;

  /// How the jobs of a workflow test do; null for other work, and before the first answer.
  WorkflowTestStatus? get workflow => _status.workflow;

  /// Why the last look at it brought no answer; null when it did.
  RpcFailure? get failure => _failure;

  /// The newest output, at most [JobsController.keptLines] lines.
  List<String> get lines => List.unmodifiable(_lines);

  void _take(JobStatus status) {
    _status = status;
    _failure = null;
    _nextLine = status.nextLine;
    _lines.addAll(status.lines);
    if (_lines.length > JobsController.keptLines) _lines.removeRange(0, _lines.length - JobsController.keptLines);
  }
}
