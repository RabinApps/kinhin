import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/config_keys.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// The keys and kinds of the constant [name] in the daemon's `keys.rs`.
Map<String, String> _keysOf(String source, String name) {
  final table = RegExp('const $name: [^=]+= &?\\[(.*?)\\n\\];', dotAll: true).firstMatch(source)![1]!;
  return {
    for (final row in RegExp(r'\(\s*"([^"]+)",\s*Kind::(\w+),?\s*\)').allMatches(table)) row[1]!: row[2]!.toLowerCase(),
  };
}

void main() {
  late FakeConfigClient client;
  setUp(() => client = FakeConfigClient(FakeConnection()));

  Future<Config> edit(List<ConfigEdit> edits) async =>
      (await client.edit((await client.read()).revision, edits)).file.config!;
  Future<String> refusal(ConfigEdit edit) async {
    try {
      await client.edit((await client.read()).revision, [edit]);
    } on DaemonRefused catch (refusal) {
      return refusal.message;
    }
    fail('it was accepted');
  }

  test('the keys and their kinds are those of the daemon', () {
    final source = File('../crates/kinhin-config/src/edit/keys.rs').readAsStringSync();
    final toolchains = _keysOf(source, 'TOOLCHAINS');
    expect(toolchains, hasLength(3));
    const names = {
      null: 'SETTINGS',
      ConfigList.accounts: 'ACCOUNT',
      ConfigList.images: 'IMAGE',
      ConfigList.containerPools: 'POOL',
      ConfigList.routes: 'ROUTE',
      ConfigList.webhooks: 'WEBHOOK',
    };
    const withToolchains = {null, ConfigList.images, ConfigList.containerPools};
    expect(editableKeys.keys, unorderedEquals(names.keys));
    for (final MapEntry(key: list, value: name) in names.entries) {
      expect(
        {for (final MapEntry(:key, :value) in editableKeys[list]!.entries) key: value.name},
        {..._keysOf(source, name), if (withToolchains.contains(list)) ...toolchains},
        reason: name,
      );
    }
  });

  test('settings are set and removed, with the sections they need', () async {
    final config = await edit(const [
      SetValues({
        'max_runners': 8,
        'reserve.cpu': 3,
        'docker.cpus': null,
        'isolation': 'strict',
        'telemetry.prometheus_listen': '9464',
        'labels': ['self-hosted'],
        'toolchains.brew': ['jq'],
        'container.toolchains.specs': null,
      }),
    ]);
    expect((config.maxRunners, config.reserve!.cpu, config.docker!.cpus), (8, 3, null));
    expect((config.toolchains!.brew!.length, config.labels!.length, config.isolation), (1, 1, 'strict'));
    expect(client.edits.single, isA<SetValues>());
    expect((await client.read()).text, contains('"max_runners": 8'));
  });

  test('a runtime that is switched on for the first time gets the usual values', () async {
    client.settings = {'version': 1};
    var config = await edit(const [
      SetValues({'container.enabled': false, 'docker.enabled': false}),
    ]);
    expect((config.container, config.docker), (null, null), reason: 'they are off already');
    expect(await refusal(const SetValues({'container.cpus': 1})), "Apple container isn't enabled in config.yaml");
    expect(await refusal(const SetValues({'docker.cpus': 1})), "Docker isn't enabled in config.yaml");
    expect(
      await refusal(const AddEntry(ConfigList.containerPools, 'a')),
      "Apple container isn't enabled in config.yaml",
    );
    config = await edit(const [
      SetValues({'container.enabled': true, 'docker.enabled': true}),
    ]);
    expect((config.container!.cpus, config.container!.memoryGb), (4, 8));
    expect((config.docker!.cpus, config.docker!.memoryGb, config.docker!.maxSlots), (2, 4, 8));
  });

  test('an entry is added, changed, renamed and removed by its name', () async {
    var config = await edit(const [
      AddEntry(ConfigList.accounts, 'new', {'forge': 'gitea'}),
      UpdateEntry(ConfigList.accounts, 'github', {'scope': 'acme/web'}, newName: 'main'),
      RemoveEntry(ConfigList.accounts, 'gitlab'),
      RemoveEntry(ConfigList.routes, 'acme/legacy'),
      RemoveEntry(ConfigList.images, 'xcode'),
    ]);
    expect([for (final account in config.accounts!) '${account.name!.value}'], ['main', 'gitea', 'client-b', 'new']);
    expect('${config.accounts!.first.scope!.value}', 'acme/web');
    expect((config.runtimes!.routes!.length, config.images), (2, null), reason: 'no empty list stays');
    client.settings = {'version': 1};
    config = await edit(const [
      AddEntry(ConfigList.webhooks, 'ops', {'url': 'https://a.example.com'}),
      AddEntry(ConfigList.routes, 'a/b', {'runtime': 'tart'}),
    ]);
    expect((config.alerts!.webhooks!.length, config.runtimes!.routes!.single.pattern), (1, 'a/b'));
  });

  test('a pool keeps its place, its options and one default mark, and leaves its image behind', () async {
    client.settings = {
      'container': {
        'pools': {
          'a': {
            'docker': {'cache': true},
            'default': true,
            'image': 'own',
            'platform': 'linux/amd64',
          },
          'b': <String, Object?>{},
        },
      },
    };
    var config = await edit(const [
      UpdateEntry(ConfigList.containerPools, 'a', {'docker': true}, newName: 'c'),
      UpdateEntry(ConfigList.containerPools, 'b', {'default': true}),
      AddEntry(ConfigList.containerPools, 'd', {'cpus': 2}),
    ]);
    final pools = config.container!.pools!;
    expect(pools.keys, ['c', 'b', 'd']);
    expect(pools['c']!.docker, isA<ConfigContainerDockerValueSection>());
    expect((pools['c']!.default_, pools['b']!.default_?.value), (null, true));
    config = await edit(const [
      RemoveEntry(ConfigList.containerPools, 'b'),
      RemoveEntry(ConfigList.containerPools, 'd'),
      RemoveEntry(ConfigList.containerPools, 'c'),
    ]);
    expect((config.container!.pools, '${config.container!.image!.value}'), (null, 'own'));
    expect((config.container!.baseImage, config.container!.platform), (null, 'linux/amd64'));
  });

  test('refuses what the daemon refuses, in its words, and then changes nothing', () async {
    final before = (await client.read()).text;
    const account = ConfigList.accounts;
    final refused = {
      const SetValues({'healing.enabled': true}): "'healing.enabled' is no setting that can be edited here",
      const UpdateEntry(account, 'github', {'name': 'x'}): "'name' is no setting that can be edited here",
      const UpdateEntry(account, 'who', {}): "no account named 'who' in config.yaml",
      const RemoveEntry(ConfigList.containerPools, 'who'): "no container pool named 'who' in config.yaml",
      const AddEntry(account, 'github'): "an account named 'github' already exists",
      const UpdateEntry(ConfigList.containerPools, 'big', {}, newName: 'small'):
          "a container pool named 'small' already exists",
      const SetValues({'max_runners': '4'}): 'max_runners must be a whole number',
      const SetValues({'auto_resume': 1}): 'auto_resume must be true or false',
      const SetValues({'image': 4}): 'image must be text',
      const SetValues({'labels': 'a'}): 'labels must be a list',
      const SetValues({'labels': <String>[]}): 'labels must not be empty',
      const SetValues({'docker': true}): 'docker must be removed or changed key by key',
      const SetValues({
        'runtimes.budget': {'tart': 1},
      }): 'runtimes.budget must be shares',
      const SetValues({'telemetry.prometheus_listen': ' '}):
          'telemetry.prometheus_listen must be a port or host:port, or removed',
    };
    for (final MapEntry(key: edit, value: reason) in refused.entries) {
      expect(await refusal(edit), reason);
    }
    for (final edit in const [
      SetValues({'image': 'a[REDACTED]'}),
      AddEntry(account, '[REDACTED]'),
      UpdateEntry(ConfigList.webhooks, 'slack-ops', {'url': 'https://hooks.slack.com/[REDACTED]'}),
    ]) {
      expect(await refusal(edit), startsWith('[REDACTED] stands for a secret that was cut out'));
    }
    final revision = (await client.read()).revision;
    await expectLater(
      client.edit(revision, const [
        SetValues({'max_runners': 9}),
        RemoveEntry(account, 'who'),
      ]),
      throwsA(isA<DaemonRefused>()),
    );
    expect((await client.read()).text, before, reason: 'all or nothing');
  });

  test('refuses an edit for an older file, and one that would not load', () async {
    final old = await client.read();
    client.settings = {'max_runners': 2};
    await expectLater(client.edit(old.revision, const []), throwsA(isA<ConfigChanged>()));
    await expectLater(client.replace(old.revision, '{}'), throwsA(isA<ConfigChanged>()));
    client.check = (settings) => settings['max_runners'] == 0 ? 'max_runners must be at least 1' : null;
    expect(await refusal(const SetValues({'max_runners': 0})), 'max_runners must be at least 1');
    expect((await client.read()).config!.maxRunners, 2);
  });

  test('says whether something was written, and whether the fleet took it', () async {
    client.reloadProblem = 'no token';
    final revision = (await client.read()).revision;
    final same = await client.edit(revision, const [
      SetValues({'max_runners': 6}),
    ]);
    expect((same.isChanged, same.reloadProblem, same.file.revision), (false, null, revision));
    final other = await client.edit(revision, const [
      SetValues({'max_runners': 7}),
    ]);
    expect((other.isChanged, other.reloadProblem), (true, 'no token'));
    client.textOnly = true;
    await expectLater(client.edit(other.file.revision, const []), throwsA(isA<DaemonTooOld>()));
  });

  test('a text is checked, then replaces the file and repairs it', () async {
    client
      ..problem = 'config.yaml: line 3'
      ..check = (settings) => settings['max_runners'] == 0 ? 'max_runners must be at least 1' : null;
    final broken = await client.read();
    expect((broken.config, broken.problem), (null, 'config.yaml: line 3'));
    expect((await client.validate('{')).error, startsWith('config.yaml: '));
    expect((await client.validate('{"max_runners": 0}')).error, 'max_runners must be at least 1');
    await expectLater(client.replace(broken.revision, '{'), throwsA(isA<DaemonRefused>()));
    expect((await client.validate('{"max_runners": 3}')).valid, isTrue);
    expect((await client.replace(broken.revision, '{"max_runners": 3}')).file.config!.maxRunners, 3);
  });
}
