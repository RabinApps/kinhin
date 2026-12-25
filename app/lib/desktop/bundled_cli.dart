/// The command `kinhin` that lies in the app's bundle. The app runs it for what a daemon cannot do: install, restart and
/// remove the daemon itself.
abstract interface class BundledCli {
  /// Where it is; null in a build that has none.
  String? get path;

  /// Whether the app runs from a place that goes away, such as a disk image. Then nothing may be pointed at the CLI.
  Future<bool> goesAway();

  /// Runs it with [arguments], for at most [timeLimit]. It has no input, so it can ask nothing. [onLine] hears each line
  /// of its standard output as soon as it is whole.
  CliRun run(List<String> arguments, {required Duration timeLimit, void Function(String line)? onLine});
}

/// The CLI while it runs.
final class CliRun {
  /// Creates the run that ends with [result].
  CliRun(this.result, {required this._stop});

  final void Function() _stop;

  /// What it printed. Throws a [CliFailure] when it did not get to its end.
  final Future<CliResult> result;

  /// Asks it to stop. It puts back what it held, so this can take a moment. A run that has ended stays as it was.
  void cancel() => _stop();
}

/// A run that came to its end.
final class CliResult {
  /// Creates the result.
  const CliResult({this.exitCode = 0, this.output = '', this.errors = ''});

  /// 0 when it did what it was asked to.
  final int exitCode;

  /// Its standard output.
  final String output;

  /// Its standard error, which also has the lines of its log.
  final String errors;
}

/// Why a run did not come to its end.
sealed class CliFailure implements Exception {
  const CliFailure();
}

/// The system did not start it.
final class CliNotStarted extends CliFailure {
  /// Creates the failure.
  const CliNotStarted(this.reason);

  /// Why, in the system's words.
  final String reason;
}

/// It took longer than it may, and was stopped.
final class CliTimedOut extends CliFailure {
  /// Creates the failure.
  const CliTimedOut();
}

/// The user stopped it.
final class CliCancelled extends CliFailure {
  /// Creates the failure.
  const CliCancelled();
}
