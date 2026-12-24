import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/accounts_client.dart';
import 'live_controller.dart';

/// What the machine has to run jobs on, and the end of the setup.
final class SetupController extends LiveController<SetupStatusReply> {
  /// Creates the controller on [_client].
  SetupController(this._client);

  final AccountsClient _client;

  @override
  Future<SetupStatusReply> fetch() => _client.setupStatus();

  /// Marks the setup as done and starts the fleet.
  Future<void> finish() => act(#finish, _client.finishSetup);
}
