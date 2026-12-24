import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';

/// What the app has to know of a forge to fill in an account.
extension ForgeFacts on ForgeId {
  /// The forges that kinhin was run against for real (`MaturityTable` in KinhinKit). Any other one is experimental.
  static const tested = [
    ForgeId.github, ForgeId.gitlab, ForgeId.gitea, ForgeId.forgejo, //
    ForgeId.buildkite, ForgeId.azuredevops, ForgeId.bitbucket,
  ];

  /// Whether it may not work yet.
  bool get isExperimental => !tested.contains(this);

  /// Whether an account can have a server address. The others exist only as the maker's own service.
  bool get hasServer => this != ForgeId.buildkite && this != ForgeId.bitbucket;

  /// Whether an account must have a server address: a forge to host oneself, or an organisation that is part of it.
  bool get needsServer => this == ForgeId.gitea || this == ForgeId.forgejo || this == ForgeId.azuredevops;
}

/// An account in `config.yaml`.
final class SavedAccount {
  const SavedAccount._(this.index, this.name, this.forge, this.scope, this.server, this._isStrict);

  /// Its place in the list.
  final int index;

  /// Its name.
  final String name;

  /// Its forge.
  final ForgeId forge;

  /// What it serves.
  final String scope;

  /// Its server's address; empty for the forge's own service.
  final String server;

  final bool _isStrict;

  /// Whether the forge's card shows it: each forge has one account that is called like it. The rest are "More accounts".
  bool get isMain => name == forge.raw;

  /// Whether it is complete enough to be served. Gitea and Forgejo have no service of their own to fall back to.
  bool get isComplete =>
      scope.isNotEmpty && (server.isNotEmpty || (forge != ForgeId.gitea && forge != ForgeId.forgejo));
}

/// The accounts of [config], in its order. `forge:` is GitHub when it is not given, and `name:` is the forge.
List<SavedAccount> savedAccounts(Config config) => [
  for (final (index, account) in (config.accounts ?? const <ConfigAccount>[]).indexed)
    SavedAccount._(
      index,
      '${account.name?.value ?? account.forge?.raw ?? ForgeId.github.raw}',
      ForgeId(account.forge?.raw ?? ForgeId.github.raw),
      '${account.scope?.value ?? ''}',
      '${account.instance?.value ?? ''}',
      account.isolation == 'strict',
    ),
];

/// The account [name] of [config]; null when it has none.
SavedAccount? savedAccount(Config? config, String name) =>
    config == null ? null : savedAccounts(config).where((account) => account.name == name).firstOrNull;

/// The edits that make the account [name] on [forge] serve [scope] on [server] (empty for the forge's own service), new
/// or as it is. None when it does so already.
///
/// What the user allowed for the old target does not follow to the new one: `allow_insecure_http` goes with the old
/// server, and an `isolation` looser than strict with the old scope or server.
List<ConfigEdit> saveAccountEdits(
  Config config, {
  required ForgeId forge,
  required String name,
  required String scope,
  required String server,
}) {
  final old = savedAccount(config, name);
  if (old == null) {
    return [
      SetValue(
        ['accounts', config.accounts?.length ?? 0],
        {'name': name, 'forge': forge.raw, 'scope': scope, if (server.isNotEmpty) 'instance': server},
      ),
    ];
  }
  List<Object> path(String key) => ['accounts', old.index, key];
  final moved = server != old.server;
  return [
    if (scope != old.scope) SetValue(path('scope'), scope),
    if (moved && server.isNotEmpty) SetValue(path('instance'), server),
    if (moved && server.isEmpty) RemoveValue(path('instance')),
    if (moved) RemoveValue(path('allow_insecure_http')),
    if ((moved || scope != old.scope) && !old._isStrict) RemoveValue(path('isolation')),
  ];
}

/// The edits that take the account [name] out of [config]. None when it is not there.
List<ConfigEdit> removeAccountEdits(Config config, String name) => switch (savedAccount(config, name)) {
  null => const [],
  // An empty list is not left behind.
  _ when config.accounts!.length == 1 => const [
    RemoveValue(['accounts']),
  ],
  SavedAccount(:final index) => [
    RemoveValue(['accounts', index]),
  ],
};
