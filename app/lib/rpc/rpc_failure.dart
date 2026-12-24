/// Why a call to the daemon gave no answer. Typed, so the interface can translate it and offer the right button.
sealed class RpcFailure implements Exception {
  const RpcFailure();

  /// The failure behind a refusal with [reason], in the daemon's words.
  factory RpcFailure.refused(String reason) {
    // A daemon that does not know a method cannot read the request either (docs/rpc-protocol.md, section 6). The Rust
    // daemon knows the methods that it lacks, and says so (`not_ported` in crates/kinhin-daemon/src/service.rs).
    final isMissing = reason == 'undecodable request' || reason.startsWith("kinhin's Rust daemon does not have ");
    return isMissing ? const DaemonTooOld() : DaemonRefused(reason);
  }
}

/// Nothing listens on the socket.
final class DaemonNotRunning extends RpcFailure {
  /// Creates the failure.
  const DaemonNotRunning();

  @override
  String toString() => 'DaemonNotRunning';
}

/// The socket's path is longer than a Unix socket allows, so no daemon can listen there either.
final class SocketPathTooLong extends RpcFailure {
  /// Creates the failure for [path].
  const SocketPathTooLong(this.path);

  /// The path that is too long.
  final String path;

  @override
  String toString() => 'SocketPathTooLong: $path';
}

/// The daemon did not answer in time. An action may still complete there, so it is never repeated by itself.
final class DaemonTimedOut extends RpcFailure {
  /// Creates the failure after waiting [deadline].
  const DaemonTimedOut(this.deadline);

  /// How long the call waited.
  final Duration deadline;

  @override
  String toString() => 'DaemonTimedOut after ${deadline.inSeconds}s';
}

/// The daemon answered that it could not do it.
final class DaemonRefused extends RpcFailure {
  /// Creates the failure with the daemon's own words.
  const DaemonRefused(this.message);

  /// The reason, in English.
  final String message;

  @override
  String toString() => 'DaemonRefused: $message';
}

/// The connection broke, or the answer is not one this version can read.
final class UnreadableAnswer extends RpcFailure {
  /// Creates the failure. [detail] never holds the answer itself, which may be private.
  const UnreadableAnswer(this.detail);

  /// What was wrong, in English.
  final String detail;

  @override
  String toString() => 'UnreadableAnswer: $detail';
}

/// The daemon is older than the app: it does not know the method, or cannot do it yet.
final class DaemonTooOld extends RpcFailure {
  /// Creates the failure.
  const DaemonTooOld();

  @override
  String toString() => 'DaemonTooOld';
}

/// Someone else changed `config.yaml` since the app read it, so an edit was not made.
final class ConfigChanged extends RpcFailure {
  /// Creates the failure.
  const ConfigChanged();

  @override
  String toString() => 'ConfigChanged';
}

/// This build of the app has no CLI, so it can do nothing about the daemon itself.
final class CliMissing extends RpcFailure {
  /// Creates the failure.
  const CliMissing();

  @override
  String toString() => 'CliMissing';
}

/// The CLI in the app does not have the command yet.
final class CliTooOld extends RpcFailure {
  /// Creates the failure.
  const CliTooOld();

  @override
  String toString() => 'CliTooOld';
}

/// The user stopped what the CLI in the app was doing.
final class CliStopped extends RpcFailure {
  /// Creates the failure.
  const CliStopped();

  @override
  String toString() => 'CliStopped';
}
