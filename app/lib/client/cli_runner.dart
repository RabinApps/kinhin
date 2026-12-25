import '../desktop/bundled_cli.dart';
import '../rpc/rpc_failure.dart';

/// Runs the CLI in the app, one command at a time, and turns every way it can fail into an [RpcFailure].
final class CliRunner {
  /// Creates the runner of [cli].
  CliRunner(this.cli);

  /// The exit code of a wrong command line, which is also what a CLI answers to a command that it does not have.
  static const _usage = 2;

  /// The exit code of a command that was asked to stop: 128 and the number of SIGINT.
  static const cancelled = 130;

  /// The CLI.
  final BundledCli cli;

  CliRun? _running;

  /// Runs it with [arguments], and gives what it printed. Any other exit code than 0 is a failure, unless [allows] it.
  /// [onLine] hears each line as it is printed.
  Future<CliResult> run(
    List<String> arguments, {
    required Duration timeLimit,
    bool Function(CliResult result)? allows,
    void Function(String line)? onLine,
  }) async {
    if (cli.path == null) throw const CliMissing();
    final run = _running = cli.run(arguments, timeLimit: timeLimit, onLine: onLine);
    final CliResult result;
    try {
      result = await run.result;
    } on CliFailure catch (failure) {
      throw switch (failure) {
        CliNotStarted(:final reason) => DaemonRefused(reason),
        CliTimedOut() => DaemonTimedOut(timeLimit),
        CliCancelled() => const CliStopped(),
      };
    } finally {
      if (_running == run) _running = null;
    }
    if (result.exitCode == 0 || (allows?.call(result) ?? false)) return result;
    final reason = _reasonIn(result.errors);
    throw switch (result.exitCode) {
      cancelled => const CliStopped(),
      // Every other refusal with this code is about the program or the machine, and has a reason to show.
      _usage when RegExp('unrecognized subcommand|unknown (?:sub)?command').hasMatch(reason) => const CliTooOld(),
      _ => DaemonRefused(reason.isEmpty ? '`kinhin ${arguments.join(' ')}` failed' : reason),
    };
  }

  /// Asks the command that runs to stop.
  void cancel() => _running?.cancel();
}

/// Why a command failed: what follows the last `kinhin: ` at the start of a line, because the lines of its log come
/// before it. Otherwise its last line.
String _reasonIn(String errors) {
  const mark = 'kinhin: ';
  final lines = errors.trim().split('\n');
  final start = lines.lastIndexWhere((line) => line.startsWith(mark));
  return start < 0 ? lines.last.trim() : lines.sublist(start).join('\n').substring(mark.length).trim();
}
