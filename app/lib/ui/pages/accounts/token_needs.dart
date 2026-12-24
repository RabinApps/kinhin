import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';

/// One way to create a token.
final class TokenOption {
  /// Creates the option.
  const TokenOption({required this.kind, required this.permissions, this.page});

  /// What the forge calls such a token.
  final String kind;

  /// What the token must be allowed to do, one line each.
  final List<String> permissions;

  /// Where to create it. Null while the address still misses something, such as the server.
  final Uri? page;
}

/// What a token needs to serve a scope (`TokenRequirements` in KinhinKit).
final class TokenNeeds {
  const TokenNeeds._(this.options, this.note);

  /// The ways to create one, the best one first.
  final List<TokenOption> options;

  /// What the permissions do not say, such as who must own the token.
  final String note;

  /// The first option in one line, for an error.
  String get summary => options.isEmpty ? '' : '${options.first.kind}: ${options.first.permissions.join('; ')}';
}

/// The words for a token's needs.
extension TokenNeedsWords on Translations {
  /// What a token on [forge] needs to serve [scope] on [server]. Without a scope it lists what each kind of scope
  /// needs. Names of permissions stay as the forge writes them.
  TokenNeeds tokenNeeds(ForgeId forge, {String scope = '', String server = ''}) {
    final target = scope.trim();
    final base = _base(server);
    return switch (forge) {
      ForgeId.github => _gitHub(target, base ?? 'https://github.com'),
      ForgeId.gitea || ForgeId.forgejo => _gitea(target, base),
      ForgeId.gitlab => _gitLab(target, base ?? 'https://gitlab.com'),
      ForgeId.buildkite => _buildkite(target.split('/').first),
      ForgeId.azuredevops => TokenNeeds._([
        TokenOption(
          kind: accounts.needs.kinds.personal,
          page: _page(base, '_usersSettings/tokens'),
          permissions: [accounts.needs.azuredevops.scope, accounts.needs.azuredevops.role],
        ),
      ], accounts.needs.azuredevops.note),
      ForgeId.bitbucket => _bitbucket(target),
      _ => const TokenNeeds._([], ''),
    };
  }

  TokenNeeds _gitHub(String scope, String base) {
    final t = accounts.needs.github;
    final kinds = accounts.needs.kinds;
    final fine = _page(base, 'settings/personal-access-tokens/new');
    final classic = _page(base, 'settings/tokens/new');
    List<TokenOption> repository(String Function(String kind) name) => [
      TokenOption(
        kind: name(kinds.fineGrained),
        page: fine,
        permissions: [
          t.onlyRepository(scope: scope.isEmpty ? 'owner/name' : scope),
          t.administration,
          t.actions,
          t.metadata,
        ],
      ),
      TokenOption(kind: name(kinds.classic), page: classic, permissions: [t.classicRepository]),
    ];
    List<TokenOption> organization(String Function(String kind) name) => [
      TokenOption(
        kind: name(kinds.fineGrained),
        page: fine,
        permissions: [
          t.owner(scope: scope.isEmpty ? 'your-org' : scope),
          t.allRepositories,
          t.runners,
          t.orgActions,
          t.metadata,
        ],
      ),
      TokenOption(kind: name(kinds.classic), page: classic, permissions: [t.classicOrganization]),
    ];
    if (scope.isEmpty) {
      return TokenNeeds._([
        ...repository((kind) => kinds.oneRepository(kind: kind)),
        ...organization((kind) => kinds.organization(kind: kind)),
      ], t.note);
    }
    return scope.contains('/')
        ? TokenNeeds._(repository((kind) => kind), '')
        : TokenNeeds._(organization((kind) => kind), t.note);
  }

  TokenNeeds _gitea(String scope, String? base) {
    final t = accounts.needs.gitea;
    final organization = [t.organization, t.read];
    return TokenNeeds._([
      TokenOption(
        kind: accounts.needs.kinds.access,
        page: _page(base, 'user/settings/applications'),
        permissions: [
          if (scope.isEmpty) ...[
            t.repository,
            for (final line in organization) t.onlyOrganization(scope: line),
          ] else if (scope.contains('/'))
            t.repository
          else
            ...organization,
        ],
      ),
    ], scope.isEmpty || scope.contains('/') ? t.repositoryNote : t.organizationNote);
  }

  TokenNeeds _gitLab(String scope, String base) {
    final t = accounts.needs.gitlab;
    return TokenNeeds._([
      TokenOption(
        kind: accounts.needs.kinds.personal,
        page: _page(base, '-/user_settings/personal_access_tokens'),
        permissions: [t.scopes],
      ),
      TokenOption(
        kind: accounts.needs.kinds.projectOrGroup,
        page: scope.isEmpty ? null : _page(base, '$scope/-/settings/access_tokens'),
        permissions: [t.scopes, t.role],
      ),
    ], t.note);
  }

  TokenNeeds _buildkite(String organization) {
    final t = accounts.needs.buildkite;
    return TokenNeeds._([
      TokenOption(
        kind: accounts.needs.kinds.api,
        page: Uri.parse('https://buildkite.com/user/api-access-tokens'),
        permissions: [
          organization.isEmpty ? t.anyOrganization : t.organization(name: organization),
          t.scopes(scopes: 'read_agents, write_agents, read_builds, read_clusters, write_clusters'),
        ],
      ),
    ], t.note);
  }

  TokenNeeds _bitbucket(String scope) {
    final t = accounts.needs.bitbucket;
    final isRepository = scope.contains('/');
    return TokenNeeds._([
      TokenOption(
        kind: isRepository ? accounts.needs.kinds.repository : accounts.needs.kinds.workspace,
        page: scope.isEmpty
            ? null
            : _page('https://bitbucket.org', '$scope/settings/${isRepository ? 'access_tokens' : 'access-tokens'}'),
        permissions: [isRepository ? t.repository : t.workspace],
      ),
    ], t.note);
  }

  /// The address of a server without its last slashes; null when it is none that a browser can open.
  static String? _base(String server) {
    final address = Uri.tryParse(server.trim());
    if (address == null || address.host.isEmpty || !address.isScheme('https') && !address.isScheme('http')) return null;
    return server.trim().replaceFirst(RegExp(r'/+$'), '');
  }

  static Uri? _page(String? base, String path) => base == null ? null : Uri.tryParse('$base/$path');
}
