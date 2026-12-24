import '../client/accounts_client.dart';
import '../schema/accounts.dart';
import 'live_controller.dart';

/// What the machine has to run jobs on, and the end of the setup.
final class SetupController extends LiveController<SetupStatus> {
  /// Creates the controller on [_client].
  SetupController(this._client);

  final AccountsClient _client;

  @override
  Future<SetupStatus> fetch() => _client.setupStatus();

  /// Marks the setup as done and starts the fleet.
  Future<void> finish() => act(#finish, _client.finishSetup);
}
