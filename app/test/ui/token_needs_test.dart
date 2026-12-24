import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/ui/pages/accounts/token_needs.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  TokenNeeds needs(ForgeId forge, [String scope = '', String server = '']) =>
      AppLocale.en.buildSync().tokenNeeds(forge, scope: scope, server: server);
  List<String?> pages(TokenNeeds needs) => [for (final option in needs.options) option.page?.toString()];

  test('GitHub: a repository, an organization, or both when it is open', () {
    final repository = needs(ForgeId.github, 'acme/web');
    expect(repository.options.map((it) => it.kind), ['Fine-grained token', 'Classic token']);
    expect(repository.options.first.permissions.first, "Repository access: only 'acme/web'");
    expect(repository.options.last.permissions, ['Scope: repo']);
    expect(repository.note, isEmpty);
    expect(repository.summary, startsWith("Fine-grained token: Repository access: only 'acme/web'; Repository"));

    final organization = needs(ForgeId.github, 'acme');
    expect(organization.options.first.permissions.first, "Resource owner: the organization 'acme'");
    expect(organization.note, contains('reads each repository'));

    expect(needs(ForgeId.github).options.map((it) => it.kind), [
      'Fine-grained token, one repository',
      'Classic token, one repository',
      'Fine-grained token, whole organization',
      'Classic token, whole organization',
    ]);
  });

  test('GitHub: the token is created on the server that will use it', () {
    expect(pages(needs(ForgeId.github, 'acme')), [
      'https://github.com/settings/personal-access-tokens/new',
      'https://github.com/settings/tokens/new',
    ]);
    expect(
      pages(needs(ForgeId.github, 'acme', 'https://acme.ghe.com/')).last,
      'https://acme.ghe.com/settings/tokens/new',
    );
    expect(
      pages(needs(ForgeId.github, 'acme', 'http://git.example.com:8080')).last,
      'http://git.example.com:8080/settings/tokens/new',
    );
  });

  test('Gitea and Forgejo: the page is known once the server is', () {
    expect(pages(needs(ForgeId.gitea)), [null]);
    expect(pages(needs(ForgeId.gitea, '', 'git.example.com')), [null], reason: 'a browser cannot open that');
    expect(pages(needs(ForgeId.gitea, '', 'ftp://git.example.com')), [null]);
    expect(pages(needs(ForgeId.forgejo, '', 'https://git.example.com')), [
      'https://git.example.com/user/settings/applications',
    ]);
    expect(needs(ForgeId.gitea).options.single.permissions, hasLength(3));
    expect(needs(ForgeId.gitea).options.single.permissions.last, startsWith('Organization scope only — Scope: read'));
    expect(needs(ForgeId.gitea, 'a/b').options.single.permissions.single, contains('write:repository'));
    expect(needs(ForgeId.gitea, 'a').options.single.permissions.first, contains('write:organization'));
    expect(needs(ForgeId.gitea, 'a').note, contains('own the organization'));
  });

  test('the other forges', () {
    expect(pages(needs(ForgeId.gitlab)), ['https://gitlab.com/-/user_settings/personal_access_tokens', null]);
    expect(
      pages(needs(ForgeId.gitlab, 'acme/web', 'https://gl.example.com')).last,
      'https://gl.example.com/acme/web/-/settings/access_tokens',
    );
    expect(needs(ForgeId.buildkite).options.single.permissions.first, contains('the organization to serve'));
    expect(needs(ForgeId.buildkite, 'acme/linux').options.single.permissions.first, 'Organization access: acme');
    expect(pages(needs(ForgeId.azuredevops)), [null]);
    expect(pages(needs(ForgeId.azuredevops, 'pool', 'https://dev.azure.com/acme')), [
      'https://dev.azure.com/acme/_usersSettings/tokens',
    ]);
    expect(pages(needs(ForgeId.bitbucket)), [null]);
    expect(pages(needs(ForgeId.bitbucket, 'acme')), ['https://bitbucket.org/acme/settings/access-tokens']);
    expect(pages(needs(ForgeId.bitbucket, 'acme/web')), ['https://bitbucket.org/acme/web/settings/access_tokens']);
    expect(needs(const ForgeId('sourcehut')).summary, isEmpty);
  });
}
