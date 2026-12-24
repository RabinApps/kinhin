import '../schema/sandbox_status.dart';

/// Says whether the sandbox is ready, and changes who may run in it.
abstract interface class IsolationClient {
  /// The sandbox as it is now.
  Future<SandboxStatus> sandbox();

  /// Allows or refuses sandboxed tasks as the user themselves. The daemon's system asks for an administrator first; throws
  /// `DaemonRefused` when they say no.
  Future<void> allowOwnUser({required bool allowed});
}
