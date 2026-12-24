/// Why a call to the daemon gave no answer. Typed, so the interface can translate it and offer the right button.
sealed class RpcFailure implements Exception {
  const RpcFailure();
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

/// The daemon is older than the app and does not know the method.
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
