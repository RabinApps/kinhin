import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';

void main() {
  late FakeConfigClient client;
  setUp(() => client = FakeConfigClient(FakeConnection()));

  Future<ConfigFile> edit(List<ConfigEdit> edits) async => client.edit((await client.read()).revision, edits);

  test('edits reach maps and lists, and make what is missing', () async {
    const more = 8;
    final last = [
      for (final name in const ['toolchains', 'brew']) name,
    ];
    final file = await edit([
      const SetValue(['max_runners'], more),
      const SetValue(['accounts', 0, 'scope'], 'acme/web'),
      const SetValue(['accounts', 4], {'name': 'new', 'forge': 'gitea'}),
      const SetValue(['healing', 'enabled'], true),
      const SetValue(['reserve', 'cpu'], 3),
      const SetValue(['images', 0, 'labels', 1], 'ios'),
      const RemoveValue(['runtimes', 'routes', 0]),
      const RemoveValue(['runtimes', 'routes', 9]),
      const RemoveValue(['docker', 'cpus']),
      RemoveValue([...last, 0]),
    ]);
    final config = file.config!;
    expect(config.maxRunners, 8);
    expect(config.accounts!.first.scope.toString(), contains('acme/web'));
    expect(config.accounts, hasLength(5));
    expect(config.healing!.enabled, isNotNull);
    expect(config.images!.first.labels, hasLength(2));
    expect(config.runtimes!.routes, hasLength(2));
    expect(config.docker!.cpus, isNull);
    expect(config.toolchains, isNull);
    expect(file.text, contains('"max_runners": 8'));
    expect(
      (await edit([
        SetValue([...last, 0], 'jq'),
      ])).config!.toolchains!.brew,
      hasLength(1),
    );
  });

  test('refuses an edit for an older file, and one that would not load', () async {
    final old = await client.read();
    client.settings = {'max_runners': 2};
    expect(client.edit(old.revision, const []), throwsA(isA<ConfigChanged>()));
    expect(
      edit(const [
        SetValue(['max_runners'], 'many'),
      ]),
      throwsA(isA<DaemonRefused>()),
    );
    expect(
      edit(const [
        SetValue(['max_runners', 'a'], 1),
      ]),
      throwsA(anything),
    );
    expect(
      edit(const [
        SetValue(['max_runners', 'a', 'b'], 1),
      ]),
      throwsA(isA<DaemonRefused>()),
    );
    expect(
      edit(const [
        RemoveValue(['max_runners', 'a']),
      ]),
      throwsA(isA<DaemonRefused>()),
    );
    expect((await client.read()).config!.maxRunners, 2);
  });

  test('a text is checked, then replaces the file and repairs it', () async {
    client
      ..problem = 'config.yaml: line 3'
      ..check = (settings) => settings['max_runners'] == 0 ? 'max_runners must be at least 1' : null;
    final broken = await client.read();
    expect((broken.config, broken.problem), (null, 'config.yaml: line 3'));
    expect((await client.validate('{')).error, startsWith('config.yaml: '));
    expect((await client.validate('{"max_runners": 0}')).error, 'max_runners must be at least 1');
    expect(client.replace(broken.revision, '{'), throwsA(isA<DaemonRefused>()));
    expect((await client.validate('{"max_runners": 3}')).valid, isTrue);
    expect((await client.replace(broken.revision, '{"max_runners": 3}')).config!.maxRunners, 3);
  });
}
