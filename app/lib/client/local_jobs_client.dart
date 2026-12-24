import 'dart:async';

import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/settings.dart';
import 'cli_runner.dart';
import 'jobs_client.dart';

/// The long work of the daemon on this machine. It cannot finish a reset that removes itself, so the CLI in the app does
/// that one, which then ends when the app does.
final class LocalJobsClient implements JobsClient {
  /// Creates the client. The [_daemon] does all the rest, and [_uninstallDaemon] stands in for a CLI without a reset.
  LocalJobsClient(this._daemon, this._cli, {required this._uninstallDaemon});

  /// The start of an id that is not the daemon's.
  static const _prefix = 'app-';

  final JobsClient _daemon;
  final CliRunner _cli;
  final Future<void> Function() _uninstallDaemon;
  final List<JobStatus> _resets = [];

  @override
  Future<String> start(JobRequest request) async {
    final scope = request.arguments['scope'];
    final isOurs = request.kind == JobKind.reset && (scope == ResetScope.daemon.name || scope == ResetScope.all.name);
    if (!isOurs) return _daemon.start(request);
    if (_cli.cli.path == null) throw const CliMissing();
    _resets.add(const JobStatus(state: JobState.running));
    unawaited(_reset(_resets.length - 1, '$scope'));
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
        CliTooOld() => 'the command line tool in this app cannot do that yet',
        _ => 'it took too long',
      };
      _resets[index] = JobStatus(state: JobState.failed, error: reason);
    }
  }

  Future<List<String>> _erase(String scope) async {
    // What was left behind is told, and the rest is gone all the same.
    const leftBehind = 'were left behind';
    try {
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
    } on CliTooOld {
      if (scope != ResetScope.daemon.name) rethrow;
      await _uninstallDaemon();
      return const ['daemon uninstalled'];
    }
  }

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
