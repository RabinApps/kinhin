import 'package:kinhin_schema/kinhin_schema.dart';

/// Keeps the tokens of the forges, asks the forges with them, and says what the machine has to run jobs on.
///
/// A token goes in and never comes back.
abstract interface class AccountsClient {
  /// Whether there is a token for each account in `config.yaml`, and for each forge's own account (the one that is
  /// called like the forge) even when it is not in the file.
  Future<List<StoredCredential>> credentialStatus();

  /// Stores [token] for the account [name] on [forge], in place of the old one. A running fleet uses it at once. Gives
  /// the reason, in the daemon's words, when the token is stored and not in use.
  Future<String?> setCredential(ForgeId forge, String name, String token);

  /// Forgets the token of the account [name] on [forge]. No error when there is none.
  Future<void> deleteCredential(ForgeId forge, String name);

  /// Asks the forge what the token in [request] can do for its scope; without one, what the stored token of the account
  /// can. A token that does not work is an answer, not a failure.
  Future<ForgeProbeReply> probeForge(ForgeProbeRequest request);

  /// What the machine has to run jobs on.
  Future<SetupStatusReply> setupStatus();
}
