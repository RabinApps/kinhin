import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/accounts_client.dart';
import 'app_log.dart';
import 'live_controller.dart';

/// Which accounts have a token, and what the forges say to a token. It never keeps one.
final class AccountsController extends LiveController<List<StoredCredential>> {
  /// Creates the controller on [_client]. It looks seldom: the credential store may ask the user for permission.
  /// The [_log] never shows a token that went through here.
  AccountsController(this._client, {this._log}) : super(watchedInterval: const Duration(seconds: 30));

  final AccountsClient _client;
  final AppLog? _log;

  @override
  Future<List<StoredCredential>> fetch() => _client.credentialStatus();

  /// What is known of the token of the account [name] on [forge]; null when there is no answer yet, or no token.
  StoredCredential? credential(ForgeId forge, String name) =>
      value?.where((credential) => credential.forge == forge && credential.name == name).firstOrNull;

  /// Stores [token] for the account [name] on [forge]. Gives the reason when it is stored and not in use.
  Future<String?> saveToken(ForgeId forge, String name, String token) async {
    _log?.hide(token);
    final problem = await _client.setCredential(forge, name, token);
    await refresh();
    return problem;
  }

  /// Forgets the token of the account [name] on [forge].
  Future<void> deleteToken(ForgeId forge, String name) async {
    await _client.deleteCredential(forge, name);
    await refresh();
  }

  /// Asks the forge what the token in [request], or without one the stored token, can do.
  Future<ForgeProbeReply> probe(ForgeProbeRequest request) {
    if (request.token case final token?) _log?.hide(token);
    return _client.probeForge(request);
  }
}
