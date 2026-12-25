import 'dart:convert';

import '../desktop/bundled_cli.dart';
import '../rpc/rpc_failure.dart';
import '../schema/app_update.dart';
import 'cli_runner.dart';

/// Looks for a newer release of kinhin, and installs it. Everything that goes wrong is an [RpcFailure].
abstract interface class UpdateClient {
  /// Whether this copy of the app has what it takes to look.
  bool get isThere;

  /// Looks for a newer release. It changes nothing.
  Future<UpdateCheck> check();

  /// Installs the newest release and restarts the daemon, which first waits for what would be lost. [onProgress] hears of
  /// each step. Throws a [CliStopped] when [cancel] was in time; then nothing was changed.
  Future<UpdateOutcome> install({required void Function(UpdateProgress progress) onProgress});

  /// Asks the check or the installation that is under way to stop.
  void cancel();
}

/// Updates kinhin with the CLI in the app, never with one from the PATH: that is another copy.
final class CliUpdateClient implements UpdateClient {
  /// Creates the client of the CLI that [_runner] runs. It needs a runner of its own, so that [cancel] stops nothing else.
  CliUpdateClient(this._runner);

  static const _checkLimit = Duration(minutes: 2);

  /// The restart waits up to 15 minutes and Windows Installer up to 30, and a download can be slow.
  static const _installLimit = Duration(hours: 2);

  final CliRunner _runner;

  @override
  bool get isThere => _runner.cli.path != null;

  @override
  Future<UpdateCheck> check() async {
    final answer = await _run(['update', '--check', '--json'], _checkLimit);
    if (answer case {
      'current': final String current,
      'available': final bool available,
      'source': final String source,
    }) {
      return UpdateCheck(
        current: current,
        newer: available ? answer['latest'] as String? : null,
        canInstall: answer['canApply'] == true,
        command: answer['command'] as String?,
        needsDownload: source == 'deb' || source == 'rpm',
        isKnown: source != 'unmanaged',
      );
    }
    throw const UnreadableAnswer('kinhin update --check');
  }

  @override
  Future<UpdateOutcome> install({required void Function(UpdateProgress progress) onProgress}) async {
    final answer = await _run(['update', '--yes', '--json', '--restart-daemon'], _installLimit, (line) {
      // A step that this version does not know changes nothing on the screen.
      if (_object(line) case {'step': final String name}) {
        final step = UpdateStep.values.asNameMap()[name];
        final fraction = _object(line)!['fraction'];
        if (step != null) onProgress(UpdateProgress(step, fraction is num ? fraction.toDouble() : null));
      }
    });
    if (!answer.containsKey('installed')) throw const UnreadableAnswer('kinhin update');
    return UpdateOutcome(installed: answer['installed'] as String?, daemonProblem: answer['daemonError'] as String?);
  }

  @override
  void cancel() => _runner.cancel();

  /// The last object that it prints. It says there what went wrong too, and an exit code that is not 0 can also mean that
  /// there is something newer.
  Future<Map<String, Object?>> _run(
    List<String> arguments,
    Duration timeLimit, [
    void Function(String line)? onLine,
  ]) async {
    final result = await _runner.run(
      arguments,
      timeLimit: timeLimit,
      onLine: onLine,
      allows: (result) => _last(result) != null,
    );
    final answer = _last(result) ?? (throw UnreadableAnswer('kinhin ${arguments.join(' ')}'));
    if (answer case {'error': final String reason}) {
      throw result.exitCode == CliRunner.cancelled ? const CliStopped() : DaemonRefused(reason);
    }
    return answer;
  }

  /// It takes several lines, unless the CLI prints one for each step.
  static Map<String, Object?>? _last(CliResult result) =>
      _object(result.output.substring('\n${result.output}'.lastIndexOf('\n{').clamp(0, result.output.length)));

  static Map<String, Object?>? _object(String line) {
    try {
      final value = jsonDecode(line);
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }
}
