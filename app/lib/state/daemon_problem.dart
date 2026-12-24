import '../rpc/rpc_failure.dart';

/// Why the app could not bring a daemon up.
sealed class DaemonProblem {
  const DaemonProblem();
}

/// The system runs it, and it did not answer in time.
final class DaemonStillStarting extends DaemonProblem {
  /// Creates the problem.
  const DaemonStillStarting();
}

/// It could not be installed, or did not answer afterwards.
final class DaemonNotStarted extends DaemonProblem {
  /// Creates the problem.
  const DaemonNotStarted({this.failure, this.lastError});

  /// Why it could not be installed; null when it was.
  final RpcFailure? failure;

  /// What an installed one wrote before it ended; null when that is unknown.
  final String? lastError;
}

/// The fleet must not start by itself, and that could not be written to `config.yaml`. So nothing was installed.
final class AutostartNotWritten extends DaemonProblem {
  /// Creates the problem.
  const AutostartNotWritten(this.reason);

  /// Why, in the system's words.
  final String reason;
}
