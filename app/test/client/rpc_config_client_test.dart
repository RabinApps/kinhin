import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_config_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';

import '../support/recorded_daemon.dart';

/// The daemon of the recording [name], which answers a change with [outcome] of `edits.json`.
RecordedDaemon _daemon(String name, [String? outcome]) {
  final daemon = RecordedDaemon(name);
  if (outcome != null) daemon.answers['config_edit'] = RecordedDaemon('edits').answers[outcome];
  return daemon;
}

const _anEdit = [
  SetValues({'max_runners': 4}),
];

void main() {
  test('a text is checked without saving it', () async {
    final daemon = _daemon('no_accounts');
    final found = await RpcConfigClient(daemon).validate('accounts: []');
    expect(found.valid, isFalse);
    expect(found.error, contains('has no accounts yet'));
    expect(daemon.calls.single.$1, 'config_validate');
    expect(daemon.calls.single.$2, {'text': 'accounts: []'});
  });

  group('reading', () {
    test('the settings come with the text', () async {
      final daemon = _daemon('ready');
      final file = await RpcConfigClient(daemon).read();
      expect(file.config!.docker!.maxSlots, 2);
      expect(file.config!.maxRunners, isNull, reason: 'what is not in the file is not in the answer');
      expect((file.editable, file.lacksSettings), (true, false));
      expect(daemon.calls.map((call) => call.$1), ['config_get'], reason: 'the settings say enough');
    });

    test('a file that does not load can be edited when the daemon has the method for it', () async {
      final file = await RpcConfigClient(_daemon('broken_config')).read();
      expect((file.config, file.editable, file.lacksSettings), (null, true, false));

      final older = _daemon('broken_config');
      (older.payload('ping')['capabilities']! as List<Object?>).remove('config_edit');
      expect((await RpcConfigClient(older).read()).editable, isFalse);

      final oldest = _daemon('broken_config')..payload('ping').remove('capabilities');
      expect((await RpcConfigClient(oldest).read()).editable, isFalse);
    });

    test('a daemon that gives no settings cannot be asked to change them', () async {
      final daemon = _daemon('ready')..payload('config_get').remove('config');
      final file = await RpcConfigClient(daemon).read();
      expect((file.editable, file.lacksSettings), (false, true));
    });

    test('an answer that cannot be read says so', () {
      final daemon = _daemon('ready')..payload('config_get').remove('revision');
      expect(RpcConfigClient(daemon).read(), throwsA(isA<UnreadableAnswer>()));
    });
  });

  test('has the fleet use the file as it is, or says why it does not', () async {
    final daemon = _daemon('ready')..answers['reload_config'] = <String, Object?>{};
    await RpcConfigClient(daemon).reload();
    expect(daemon.calls, [('reload_config', null)]);
    daemon.answers['reload_config'] = {'error': 'reload failed: no token'};
    await expectLater(
      RpcConfigClient(daemon).reload(),
      throwsA(isA<DaemonRefused>().having((it) => it.message, 'message', 'reload failed: no token')),
    );
  });

  group('editing', () {
    test('sends each edit in the words of the daemon', () async {
      final daemon = _daemon('ready', 'saved');
      final saved = await RpcConfigClient(daemon).edit('r1', const [
        SetValues({
          'autostart': true,
          'max_runners': 4,
          'image': 'runner',
          'labels': ['big', 'linux'],
          'runtimes.budget': {'docker': 0.5, 'host': 0.5},
          'warm_pool': null,
        }),
        AddEntry(ConfigList.routes, 'acme/*', {'runtime': 'docker'}),
        UpdateEntry(ConfigList.accounts, 'gitea', {'isolation': null}, newName: 'forge'),
        UpdateEntry(ConfigList.images, 'xcode', {'min_idle': 1}),
        RemoveEntry(ConfigList.containerPools, 'small'),
      ]);
      expect((saved.isChanged, saved.reloadProblem), (true, null));
      expect(saved.file.config!.maxRunners, 4);
      expect(daemon.calls.single.$1, 'config_edit');
      expect(daemon.calls.single.$2, {
        'revision': 'r1',
        'edits': [
          {
            'action': 'set',
            'values': [
              {'key': 'autostart', 'flag': true},
              {'key': 'max_runners', 'number': 4},
              {'key': 'image', 'text': 'runner'},
              {
                'key': 'labels',
                'list': ['big', 'linux'],
              },
              {
                'key': 'runtimes.budget',
                'shares': {'docker': 0.5, 'host': 0.5},
              },
              {'key': 'warm_pool'},
            ],
          },
          {
            'action': 'add',
            'list': 'routes',
            'name': 'acme/*',
            'values': [
              {'key': 'runtime', 'text': 'docker'},
            ],
          },
          {
            'action': 'update',
            'list': 'accounts',
            'name': 'gitea',
            'newName': 'forge',
            'values': [
              {'key': 'isolation'},
            ],
          },
          {
            'action': 'update',
            'list': 'images',
            'name': 'xcode',
            'values': [
              {'key': 'min_idle', 'number': 1},
            ],
          },
          {'action': 'remove', 'list': 'containerPools', 'name': 'small'},
        ],
      });
    });

    test('a value of another type is a mistake of the app, and is not sent', () async {
      final daemon = _daemon('ready', 'saved');
      await expectLater(
        () => RpcConfigClient(daemon).edit('r1', const [
          SetValues({'max_runners': 1.5}),
        ]),
        throwsArgumentError,
      );
      expect(daemon.calls, isEmpty);
    });

    test('says when nothing changed, and when the fleet does not take the file', () async {
      final same = await RpcConfigClient(_daemon('ready', 'unchanged')).edit('r1', _anEdit);
      expect((same.isChanged, same.reloadProblem), (false, null));
      final saved = await RpcConfigClient(_daemon('ready', 'not_reloaded')).edit('r1', _anEdit);
      expect(saved.isChanged, isTrue);
      expect(saved.reloadProblem, startsWith('reload failed: the Rust engine only runs jobs in Docker'));
      expect(saved.file.config!.warmPool, 1);
    });

    test('a refusal has the words of the daemon', () async {
      for (final (outcome, words) in [
        ('refused', '[REDACTED] stands for a secret that was cut out'),
        ('text_refused', 'config validation failed — nothing was saved:'),
      ]) {
        await expectLater(
          RpcConfigClient(_daemon('ready', outcome)).edit('r1', _anEdit),
          throwsA(isA<DaemonRefused>().having((refusal) => refusal.message, 'message', startsWith(words))),
        );
      }
    });

    test('a file that changed meanwhile is read again, and nothing is written over it', () async {
      final daemon = _daemon('ready', 'conflict');
      final config = ConfigController(RpcConfigClient(daemon));
      addTearDown(config.dispose);
      await config.refresh();
      daemon.answers['config_get'] = {'payload': daemon.payload('config_edit')['config']};
      await expectLater(config.edit(_anEdit), throwsA(isA<ConfigChanged>()));
      expect(config.value!.config!.maxRunners, 4);
      expect(daemon.calls.map((call) => call.$1), ['config_get', 'config_edit', 'config_get']);
    });
  });

  test('a whole text is sent as it is, with its masks', () async {
    final daemon = _daemon('webhook', 'saved');
    final client = RpcConfigClient(daemon);
    final file = await client.read();
    expect((file.masked, file.editable), (true, true));
    await client.replace(file.revision, file.text);
    expect(file.text, contains(ConfigFile.mask));
    expect(daemon.calls.last.$2, {'revision': file.revision, 'text': file.text});
  });

  test('a daemon without config_edit is too old for it', () async {
    final daemon = _daemon('ready');
    final file = await RpcConfigClient(daemon).read();
    await expectLater(RpcConfigClient(daemon).edit(file.revision, _anEdit), throwsA(isA<DaemonTooOld>()));
    await expectLater(RpcConfigClient(daemon).replace(file.revision, file.text), throwsA(isA<DaemonTooOld>()));
  });
}
