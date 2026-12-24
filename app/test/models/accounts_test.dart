import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/accounts.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/plain_edits.dart';

Config _config(List<Map<String, Object?>> accounts) => Config.fromJson({'accounts': accounts});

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

  test('a new account is added by its name', () {
    List<Object?> save(String server) => plainEdits(
      saveAccountEdits(
        _config([
          {'name': 'github', 'scope': 'acme'},
        ]),
        forge: ForgeId.gitea,
        name: 'gitea',
        scope: 'a/b',
        server: server,
      ),
    );
    expect(save(''), [
      [
        'add',
        'accounts',
        'gitea',
        {'forge': 'gitea', 'scope': 'a/b'},
      ],
    ]);
    expect(save('https://git.example.com'), [
      [
        'add',
        'accounts',
        'gitea',
        {'forge': 'gitea', 'scope': 'a/b', 'instance': 'https://git.example.com'},
      ],
    ]);
  });

  test('what was allowed for the old target does not follow to the new one', () {
    Object? save(String scope, String server, {String isolation = 'trusted'}) {
      final edits = plainEdits(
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
      if (edits.isEmpty) return null;
      final [action, list, name, values] = edits.single! as List<Object?>;
      expect((action, list, name), ('update', 'accounts', 'github'));
      return values;
    }

    expect(save('acme', 'http://git.example.com'), isNull);
    expect(save('other', 'http://git.example.com'), {'scope': 'other', 'isolation': null});
    expect(save('other', 'http://git.example.com', isolation: 'strict'), {'scope': 'other'});
    expect(save('acme', 'https://new.example.com', isolation: 'strict'), {
      'instance': 'https://new.example.com',
      'allow_insecure_http': null,
    });
    expect(save('acme', ''), {'instance': null, 'allow_insecure_http': null, 'isolation': null});
  });

  test('removes one account by its name', () {
    final config = _config([
      {'scope': 'acme'},
      {'name': 'work', 'scope': 'work'},
    ]);
    expect(plainEdits(removeAccountEdits(config, 'work')), [
      ['remove', 'accounts', 'work'],
    ]);
    expect(removeAccountEdits(config, 'nobody'), isEmpty);
  });
}
