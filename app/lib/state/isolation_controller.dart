import '../client/isolation_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/sandbox_status.dart';
import 'live_controller.dart';

/// Whether tasks can run in a sandbox, and as whom.
final class IsolationController extends LiveController<SandboxStatus> {
  /// Creates the controller. A look starts the programs it checks, so it looks less often than others do.
  IsolationController(this._client) : super(watchedInterval: const Duration(seconds: 15));

  final IsolationClient _client;

  @override
  Future<SandboxStatus> fetch() => _client.sandbox();

  /// Allows or refuses sandboxed tasks as the user themselves, after an administrator agreed. It is [pending] until they
  /// answer. Whoever says no knows it, so that is no failure.
  Future<void> allowOwnUser({required bool allowed}) async {
    try {
      await act(#allowOwnUser, () => _client.allowOwnUser(allowed: allowed));
    } on DaemonRefused catch (refusal) {
      // Its words in docs/rpc-protocol.md.
      if (!refusal.message.startsWith('cancelled: ')) rethrow;
    }
  }
}
