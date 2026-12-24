import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/accounts_client.dart';
import '../schema/accounts.dart';
import 'app_log.dart';
import 'live_controller.dart';

/// Which accounts have a token, and what the forges say to a token. It never keeps one.
final class AccountsController extends LiveController<List<Credential>> {
  /// Creates the controller on [_client]. It looks seldom: the credential store may ask the user for permission.
  /// The [_log] never shows a token that went through here.
  AccountsController(this._client, {this._log}) : super(watchedInterval: const Duration(seconds: 30));

  final AccountsClient _client;
  final AppLog? _log;

  @override
  Future<List<Credential>> fetch() => _client.credentialStatus();

  /// What is known of the token of the account [name] on [forge]; null when there is no answer yet, or no token.
  Credential? credential(ForgeId forge, String name) =>
      value?.where((credential) => credential.forge == forge && credential.name == name).firstOrNull;

  /// Stores [token] for the account [name] on [forge].
  Future<void> saveToken(ForgeId forge, String name, String token) async {
    _log?.hide(token);
    await _client.setCredential(forge, name, token);
    await refresh();
  }

  /// Forgets the token of the account [name] on [forge].
  Future<void> deleteToken(ForgeId forge, String name) async {
    await _client.deleteCredential(forge, name);
    await refresh();
  }

  /// Asks the forge what [token], or without one the stored token, can do for [target].
  Future<ForgeProbe> probe(AccountTarget target, {String? token}) {
    if (token != null) _log?.hide(token);
    return _client.probeForge(target, token: token);
  }
}
