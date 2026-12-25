import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/accounts.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import 'account_status.dart';
import 'accounts_controller.dart';
import 'config_controller.dart';
import 'edit_when_idle.dart';
import 'setup_edits.dart';

/// What the user does with their accounts: the forges they picked, what they typed for each, and the new account. The
/// Accounts page and the setup wizard each own one.
///
/// What is saved stays with the [ConfigController] and the [AccountsController]; this follows them.
final class AccountsForm extends ChangeNotifier {
  /// Creates the form on the app's settings and tokens. With [isSetup] it is the first step of the wizard: then it makes
  /// the first `config.yaml` when there is none, and keeps the fleet from starting before the user says so.
  AccountsForm(this._accounts, this._config, {this.isSetup = false}) {
    _accounts.addListener(_follow);
    _config.addListener(_follow);
    _follow();
  }

  final AccountsController _accounts;
  final ConfigController _config;

  /// Whether the setup wizard owns it.
  final bool isSetup;

  final Map<ForgeId, AccountForm> _cards = {};
  final Set<ForgeId> _picked = {};
  List<AccountForm> _others = const [];
  bool _disposed = false;

  ForgeId _newForge = ForgeId.github;
  String _newName = '';
  String _newScope = '';
  String _newServer = '';
  ListStatus? _listStatus;

  /// The accounts of the picked forges, in the order of the picker.
  List<AccountForm> get cards => [for (final forge in ForgeId.known) ?_cards[forge]];

  /// Every other account, in the order of `config.yaml`.
  List<AccountForm> get others => _others;

  /// Whether the card of [forge] is shown.
  bool isPicked(ForgeId forge) => _cards.containsKey(forge);

  /// Why `strict` would start no runner for each account, in the daemon's words, by name. Only for those it told about.
  Map<String, String> get strictRefusals => {
    for (final account in [...cards, ..._others]) account.name: ?account.strictRefusal,
  };

  /// Whether an account has a token and something to serve.
  bool get isConnected => cards.any((card) => card.isConnected) || others.any((account) => account.hasToken);

  /// The forge of the new account.
  ForgeId get newForge => _newForge;
  set newForge(ForgeId forge) => _set(() => _newForge = forge);

  /// The name of the new account.
  String get newName => _newName;
  set newName(String name) => _set(() => _newName = name);

  /// What the new account serves.
  String get newScope => _newScope;
  set newScope(String scope) => _set(() => _newScope = scope);

  /// The server of the new account.
  String get newServer => _newServer;
  set newServer(String server) => _set(() => _newServer = server);

  /// How the last change to the list ended.
  ListStatus? get listStatus => _listStatus;

  /// Whether there is enough to add an account.
  bool get canAdd => _newName.trim().isNotEmpty && _newScope.trim().isNotEmpty;

  /// Shows the card of [forge].
  void pick(ForgeId forge) {
    _picked.add(forge);
    _follow();
  }

  /// Adds the new account to `config.yaml`. It gets its token afterwards.
  Future<void> add() async {
    final name = _newName.trim().toLowerCase();
    final server = _newForge.hasServer ? _newServer.trim() : '';
    if (_newForge.needsServer && server.isEmpty) return _set(() => _listStatus = AddNeedsServer(_newForge));
    try {
      await _edit((config) {
        if (savedAccount(config, name) != null) throw _Taken();
        return saveAccountEdits(config, forge: _newForge, name: name, scope: _newScope.trim(), server: server);
      });
      _set(() {
        _newName = _newScope = _newServer = '';
        _listStatus = AccountAdded(name);
      });
    } on _Taken {
      _set(() => _listStatus = NameTaken(name));
    } on RpcFailure catch (failure) {
      _set(() => _listStatus = NotAdded(failure));
    }
  }

  /// Removes [account] and its token; one with nothing saved only leaves the page. When a part fails, the account stays
  /// so that the user can try again.
  Future<void> remove(AccountForm account) async {
    try {
      // The token goes last: an account that could not be removed must keep it.
      await _edit((config) => removeAccountEdits(config, account.name));
      if (account.credential != null) await _accounts.deleteToken(account.forge, account.name);
      account._token = '';
      if (account.isMain) {
        _picked.remove(account.forge);
      } else {
        _listStatus = AccountRemoved(account.name);
      }
      _follow();
    } on RpcFailure catch (failure) {
      if (account.isMain || _others.any((other) => other.name == account.name)) {
        account._say(NotRemoved(failure));
      } else {
        _set(() => _listStatus = TokenLeft(failure));
      }
    }
  }

  Config? get _settings => isSetup ? _config.value?.draft : _config.value?.config;

  /// Makes [edits]. True when there was something to change.
  Future<bool> _edit(List<ConfigEdit> Function(Config config) edits) =>
      isSetup ? editInSetup(_config, edits) : editWhenIdle(_config, edits);

  /// Makes [edits] to `config.yaml` as the page that owns the form does. Throws an [RpcFailure] when they are not saved.
  Future<void> edit(List<ConfigEdit> edits) => _edit((_) => edits);

  void _follow() {
    final config = _settings;
    final credentials = _accounts.value;
    if (config != null && credentials != null) {
      final saved = savedAccounts(config);
      for (final forge in ForgeId.known) {
        final known =
            _picked.contains(forge) ||
            credentials.any((it) => it.forge == forge && it.name == forge.raw && it.state == CredentialState.present) ||
            saved.any((account) => account.isMain && account.forge == forge);
        if (known) {
          _cards.putIfAbsent(forge, () => AccountForm._(this, forge, forge.raw));
        } else {
          _cards.remove(forge);
        }
      }
      _others = [
        for (final account in saved)
          if (!account.isMain)
            _others.where((it) => it.name == account.name && it.forge == account.forge).firstOrNull ??
                AccountForm._(this, account.forge, account.name),
      ];
      for (final account in [..._cards.values, ..._others]) {
        account._follow();
      }
    }
    _set(() {});
  }

  void _set(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final account in [..._cards.values, ..._others]) {
      account._token = '';
    }
    _accounts.removeListener(_follow);
    _config.removeListener(_follow);
    super.dispose();
  }
}

final class _Taken implements Exception {}

/// One account: what the user typed for it and what became of it.
final class AccountForm {
  AccountForm._(this._form, this.forge, this.name);

  final AccountsForm _form;

  /// Its forge.
  final ForgeId forge;

  /// Its name in `config.yaml`.
  final String name;

  String _token = '';
  String _server = '';
  String _scope = '';
  bool _checking = false;
  AccountStatus? _last;
  (String, String)? _seen;
  bool _listed = false;
  ({String server, String? why})? _strict;

  /// What its token sees, for the picker.
  List<String> repositories = const [];

  /// Why `strict` would start no runner for it, in the daemon's words. Null when it would, or when the daemon was not
  /// asked about the server that is typed now.
  String? get strictRefusal => switch (_strict) {
    (:final server, :final why) when server == _server.trim() => why,
    _ => null,
  };

  /// Whether it is its forge's own account, with a card.
  bool get isMain => name == forge.raw;

  /// The pasted token, until the daemon has stored it. It is only ever here, and never in a status or a log.
  String get token => _token;
  set token(String token) => _form._set(() => _token = token);

  /// The server's address, as typed.
  String get server => _server;
  set server(String server) => _form._set(() => _server = server);

  /// What it serves, as typed.
  String get scope => _scope;
  set scope(String scope) => _form._set(() => _scope = scope);

  /// Whether the forge is being asked about a token.
  bool get isChecking => _checking;

  /// The account as it is in `config.yaml`; null when it is not there.
  SavedAccount? get saved => savedAccount(_form._settings, name);

  /// What is known of its token; null when there is none.
  StoredCredential? get credential => switch (_form._accounts.credential(forge, name)) {
    StoredCredential(state: CredentialState.missing) => null,
    final credential => credential,
  };

  /// Whether it has a token.
  bool get hasToken => credential?.state == CredentialState.present;

  /// Whether it has a token and is complete in `config.yaml`.
  bool get isConnected => hasToken && (saved?.isComplete ?? false);

  /// Whether removing it takes something away.
  bool get hasSomethingSaved => saved != null || credential != null;

  /// What to say about it.
  AccountStatus get status =>
      _last ??
      switch (credential) {
        null => const NotConnected(),
        StoredCredential(state: CredentialState.locked, :final problem) => StoreLocked(problem ?? ''),
        _ => const TokenStored(),
      };

  /// What to ask the forge: whether [token], or the stored one, can serve what was typed.
  ForgeProbeRequest _question([String? token]) {
    final (scope, server) = _typed;
    return ForgeProbeRequest(
      forge: forge,
      name: name,
      scope: scope.isEmpty ? null : scope,
      instance: server.isEmpty ? null : server,
      // What the user allowed for this server in the file, which the form cannot change.
      allowInsecureHttp: switch (saved) {
        SavedAccount(allowsInsecureHttp: true, server: final allowed) when allowed == server => true,
        _ => null,
      },
      token: token,
    );
  }

  Future<ForgeProbeReply> _ask([String? token]) async {
    final (_, server) = _typed;
    final answer = await _form._accounts.probe(_question(token));
    _strict = (server: server, why: answer.strictRefusal);
    return answer;
  }

  (String scope, String server) get _typed => (_scope.trim(), _server.trim());

  /// Checks the pasted token with the forge, stores it when it works, and saves the scope and server that were typed
  /// before. The field is emptied as soon as the token is stored; one that was not stays, so that the user can correct it
  /// or try again. This never logs the token, and no status has it.
  Future<void> connect() async {
    if (_checking) return;
    if (forge.needsServer && _server.trim().isEmpty) return _say(const NeedsServer());
    final token = _token.trim();
    if (token.isEmpty) return _say(const NeedsToken());
    if (!forge.listsRepositories && _scope.trim().isEmpty) return _say(const NeedsScope());
    _checking = true;
    _say(const CheckingToken());
    try {
      final answer = await _ask(token);
      final check = answer.check;
      if (answer.problem case final problem?) return _say(TokenRefused(problem, code: answer.code));
      final works = answer.repositories != null;
      // A card keeps a token that cannot serve this scope but others, since the user can choose one of them. The other
      // accounts have a fixed scope.
      if ((!isMain || !works) && check != null && !check.ok) return _say(TokenChecked(check, code: answer.code));
      final problem = await _form._accounts.saveToken(forge, name, token);
      _token = '';
      repositories = answer.repositories ?? const [];
      _listed = true;
      _say(works ? Connected(answer.visible ?? repositories.length) : const TokenStored());
      final changed = await _save();
      if (changed == null) return;
      if (check != null) _say(TokenChecked(check, code: answer.code));
      // The wizard says what else is missing, and a change of the file says itself whether it is in use.
      if (problem != null && !changed && isConnected && !_form.isSetup) _say(TokenNotInUse(problem));
    } on RpcFailure catch (failure) {
      _say(TokenNotSaved(failure));
    } finally {
      _form._set(() => _checking = false);
    }
  }

  /// Saves the scope and the server in `config.yaml`, once there is a token.
  Future<void> commit() async {
    final (scope, server) = _typed;
    if (!hasToken || _checking || scope.isEmpty) return;
    if (saved case final saved? when saved.scope == scope && saved.server == server) return;
    if (await _save() == null || forge != ForgeId.github) return;
    try {
      // GitHub can say whether the stored token manages the runners of the new scope.
      final answer = await _ask();
      if (answer.check case final check?) _say(TokenChecked(check, code: answer.code));
    } on RpcFailure {
      // The scope is saved, and that is what the line says.
    }
  }

  /// Whether the file changed; null when it did not take the scope and the server.
  Future<bool?> _save() async {
    final (scope, server) = _typed;
    if (scope.isEmpty) return false;
    try {
      final changed = await _form._edit(
        (config) => saveAccountEdits(config, forge: forge, name: name, scope: scope, server: server),
      );
      if (changed) _say(NowServing(scope));
      return changed;
    } on RpcFailure catch (failure) {
      _say(NotSaved(failure));
      return null;
    }
  }

  void _say(AccountStatus status) => _form._set(() => _last = status);

  /// Takes over what changed in the file; what the user typed stays otherwise.
  void _follow() {
    if (saved case SavedAccount(:final scope, :final server) when _seen != (scope, server)) {
      _seen = (scope, server);
      _scope = scope;
      _server = server;
    }
    if (isMain &&
        hasToken &&
        !_checking &&
        !_listed &&
        forge.listsRepositories &&
        !(forge.needsServer && _server.trim().isEmpty)) {
      _listed = true;
      unawaited(_list());
    }
  }

  Future<void> _list() async {
    try {
      final seen = (await _ask()).repositories ?? const [];
      _form._set(() => repositories = seen);
    } on RpcFailure {
      // The picker stays empty; the user can type.
    }
  }
}
