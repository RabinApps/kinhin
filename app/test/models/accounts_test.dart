import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/accounts.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

Config _config(List<Map<String, Object?>> accounts) => Config.fromJson({'accounts': accounts});

List<List<Object?>> _shown(List<ConfigEdit> edits) => [
  for (final edit in edits) [edit.path.join('.'), edit is SetValue ? edit.value : null],
];

void main() {
  test('every known forge was tried, and a new one is experimental', () {
    expect(ForgeId.known.where((forge) => forge.isExperimental), isEmpty);
    expect(const ForgeId('sourcehut').isExperimental, isTrue);
    expect(ForgeId.known.where((forge) => !forge.hasServer), [ForgeId.buildkite, ForgeId.bitbucket]);
    expect(
      ForgeId.known.where((forge) => forge.needsServer),
      unorderedEquals([ForgeId.gitea, ForgeId.forgejo, ForgeId.azuredevops]),
    );
  });

  test('reads the accounts with their defaults', () {
    final accounts = savedAccounts(
      _config([
        {'scope': 'acme'},
        {'forge': 'gitea', 'scope': 'acme/api'},
        {'name': 'work', 'forge': 'gitlab', 'scope': ''},
        {'name': 'hosted', 'forge': 'gitea', 'scope': 'a/b', 'instance': 'https://git.example.com'},
      ]),
    );
    expect(accounts.map((it) => it.name), ['github', 'gitea', 'work', 'hosted']);
    expect(accounts.map((it) => it.isMain), [true, true, false, false]);
    expect(accounts.map((it) => it.isComplete), [true, false, false, true], reason: 'Gitea needs a server');
    expect(savedAccounts(Config.fromJson(const <String, Object?>{})), isEmpty);
    expect(savedAccount(null, 'github'), isNull);
  });

  test('a new account goes to the end of the list', () {
    List<List<Object?>> save(Config config, String server) =>
        _shown(saveAccountEdits(config, forge: ForgeId.gitea, name: 'gitea', scope: 'a/b', server: server));
    expect(save(Config.fromJson(const <String, Object?>{}), ''), [
      [
        'accounts.0',
        {'name': 'gitea', 'forge': 'gitea', 'scope': 'a/b'},
      ],
    ]);
    expect(
      save(
        _config([
          {'scope': 'acme'},
        ]),
        'https://git.example.com',
      ),
      [
        [
          'accounts.1',
          {'name': 'gitea', 'forge': 'gitea', 'scope': 'a/b', 'instance': 'https://git.example.com'},
        ],
      ],
    );
  });

  test('what was allowed for the old target does not follow to the new one', () {
    List<List<Object?>> save(String scope, String server, {String isolation = 'trusted'}) => _shown(
      saveAccountEdits(
        _config([
          {
            'name': 'github',
            'scope': 'acme',
            'instance': 'http://git.example.com',
            'allow_insecure_http': true,
            'isolation': isolation,
          },
        ]),
        forge: ForgeId.github,
        name: 'github',
        scope: scope,
        server: server,
      ),
    );
    expect(save('acme', 'http://git.example.com'), isEmpty);
    expect(save('other', 'http://git.example.com'), [
      ['accounts.0.scope', 'other'],
      ['accounts.0.isolation', null],
    ]);
    expect(save('other', 'http://git.example.com', isolation: 'strict'), [
      ['accounts.0.scope', 'other'],
    ]);
    expect(save('acme', 'https://new.example.com', isolation: 'strict'), [
      ['accounts.0.instance', 'https://new.example.com'],
      ['accounts.0.allow_insecure_http', null],
    ]);
    expect(save('acme', '').first, ['accounts.0.instance', null]);
  });

  test('removes one account, and the list with the last one', () {
    final two = _config([
      {'scope': 'acme'},
      {'name': 'work', 'scope': 'work'},
    ]);
    expect(_shown(removeAccountEdits(two, 'work')), [
      ['accounts.1', null],
    ]);
    expect(removeAccountEdits(two, 'nobody'), isEmpty);
    final one = _config([
      {'scope': 'acme'},
    ]);
    expect(_shown(removeAccountEdits(one, 'github')), [
      ['accounts', null],
    ]);
  });
}
