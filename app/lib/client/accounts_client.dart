import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/accounts.dart';

/// Keeps the tokens of the forges, asks the forges with them, and finishes the setup.
///
/// A token goes in and never comes back.
abstract interface class AccountsClient {
  /// Whether there is a token for each account in `config.yaml`, and for each forge's own account (the one that is
  /// called like the forge) even when it is not in the file.
  Future<List<Credential>> credentialStatus();

  /// Stores [token] for the account [name] on [forge], in place of the old one. A running fleet uses it at once.
  Future<void> setCredential(ForgeId forge, String name, String token);

  /// Forgets the token of the account [name] on [forge]. No error when there is none.
  Future<void> deleteCredential(ForgeId forge, String name);

  /// Asks the forge what [token] can do for [target]; without one, what the stored token can. A token that does not work
  /// is an answer, not a failure.
  Future<ForgeProbe> probeForge(AccountTarget target, {String? token});

  /// What the machine has to run jobs on.
  Future<SetupStatus> setupStatus();

  /// Marks the setup as done and starts the fleet.
  Future<void> finishSetup();
}
