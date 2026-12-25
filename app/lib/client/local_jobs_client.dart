import 'dart:async';

import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import 'cli_runner.dart';
import 'jobs_client.dart';

/// The long work of the daemon on this machine. The CLI in the app does the resets, because the daemon could not finish one
/// that removes itself. They end when the app does.
final class LocalJobsClient implements JobsClient {
  /// Creates the client. The [_daemon] does all the rest.
  LocalJobsClient(this._daemon, this._cli);

  /// The start of an id that is not the daemon's.
  static const _prefix = 'app-';

  final JobsClient _daemon;
  final CliRunner _cli;
  final List<JobStatus> _resets = [];

  @override
  bool canStart(JobKind kind) => kind == JobKind.reset || _daemon.canStart(kind);

  @override
  Future<String> start(JobRequest request) async {
    if (request.kind != JobKind.reset) return _daemon.start(request);
    if (_cli.cli.path == null) throw const CliMissing();
    _resets.add(const JobStatus(state: JobState.running));
    unawaited(_reset(_resets.length - 1, '${request.arguments['scope']}'));
    return '$_prefix${_resets.length - 1}';
  }

  Future<void> _reset(int index, String scope) async {
    try {
      final lines = await _erase(scope);
      _resets[index] = JobStatus(state: JobState.succeeded, lines: lines, nextLine: lines.length);
    } on CliStopped {
      _resets[index] = const JobStatus(state: JobState.cancelled);
    } on RpcFailure catch (failure) {
      final reason = switch (failure) {
        DaemonRefused(:final message) => message,
        _ => 'it took too long',
      };
      _resets[index] = JobStatus(state: JobState.failed, error: reason);
    }
  }

  Future<List<String>> _erase(String scope) async {
    // What was left behind is told, and the rest is gone all the same.
    const leftBehind = 'were left behind';
    final result = await _cli.run(
      ['reset', '--scope', scope, '--yes'],
      // It deletes machines and images.
      timeLimit: const Duration(hours: 1),
      allows: (result) => result.exitCode == 1 && result.errors.contains(leftBehind),
    );
    return [
      ...result.output.trim().split('\n'),
      if (result.exitCode != 0)
        for (final line in result.errors.split('\n'))
          if (line.startsWith('warning: ') || line.contains(leftBehind)) line,
    ];
  }

  @override
  Future<CurrentJob?> current() => _daemon.current();

  @override
  Future<JobStatus> status(String id, {required int fromLine}) async {
    if (!id.startsWith(_prefix)) return _daemon.status(id, fromLine: fromLine);
    final reset = _resets[int.parse(id.substring(_prefix.length))];
    return JobStatus(
      state: reset.state,
      lines: reset.lines.skip(fromLine).toList(),
      nextLine: reset.nextLine,
      error: reset.error,
    );
  }

  @override
  Future<void> cancel(String id) async => id.startsWith(_prefix) ? _cli.cancel() : _daemon.cancel(id);
}
