import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// Notes the calls, and gives the next answer or throws it.
final class _Channel implements RpcChannel {
  final List<List<Object?>> calls = [];
  Object? answer;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add([method.raw, payload]);
    if (answer case final RpcFailure failure) throw failure;
    return answer;
  }
}

void main() {
  late _Channel channel;
  late RpcKinhinClient client;
  setUp(() => client = RpcKinhinClient(channel = _Channel()));

  test('says which tokens there are, and why one cannot be looked at', () async {
    channel.answer = {
      'place': 'the credential store',
      'credentials': [
        {'forge': 'gitea', 'name': 'gitea', 'state': 'present'},
        {'forge': 'github', 'name': 'work', 'state': 'locked', 'problem': 'no secret service'},
        {'webhook': 'slack', 'state': 'missing'},
      ],
    };
    final [gitea, work, slack] = await client.accounts.credentialStatus();
    expect((gitea.forge, gitea.name, gitea.state), (ForgeId.gitea, 'gitea', CredentialState.present));
    expect((work.state, work.problem), (CredentialState.locked, 'no secret service'));
    expect((slack.forge, slack.webhook), (null, 'slack'));
    expect(channel.calls, [
      ['credential_status', null],
    ]);
  });

  test('stores a token, and says why it is not in use', () async {
    channel.answer = {'problem': 'the forge refused it'};
    expect(await client.accounts.setCredential(ForgeId.gitea, 'home', 'secret'), 'the forge refused it');
    channel.answer = const <String, Object?>{};
    expect(await client.accounts.setCredential(ForgeId.gitea, 'home', 'secret'), isNull);
    expect(channel.calls.last, [
      'credential_set',
      {'forge': 'gitea', 'name': 'home', 'token': 'secret'},
    ]);
    channel.answer = null;
    await client.accounts.deleteCredential(ForgeId.gitea, 'home');
    expect(channel.calls.last, [
      'credential_delete',
      {'forge': 'gitea', 'name': 'home'},
    ]);
  });

  test('asks a forge', () async {
    channel.answer = {
      'repositories': ['acme/web'],
      'visible': 1,
      'check': {'ok': false, 'message': 'no runners for you'},
    };
    const question = ForgeProbeRequest(forge: ForgeId.gitea, name: 'gitea', scope: 'acme/web', token: 'secret');
    final answer = await client.accounts.probeForge(question);
    expect(
      [answer.repositories, answer.visible, answer.check!.ok],
      [
        ['acme/web'],
        1,
        false,
      ],
    );
    expect(channel.calls.single, [
      'forge_probe',
      {'forge': 'gitea', 'name': 'gitea', 'scope': 'acme/web', 'token': 'secret'},
    ]);
  });

  test('no failure has the token', () async {
    for (final answer in [const DaemonRefused('the store is read-only'), 'nonsense']) {
      channel.answer = answer;
      for (final call in [
        () => client.accounts.setCredential(ForgeId.gitea, 'gitea', 'secret'),
        () => client.accounts.probeForge(const ForgeProbeRequest(forge: ForgeId.gitea, name: 'gitea', token: 'secret')),
      ]) {
        await expectLater(
          call(),
          throwsA(isA<RpcFailure>().having((failure) => '$failure', 'text', isNot(contains('secret')))),
        );
      }
    }
  });

  test('says what the machine has to run jobs on', () async {
    const image = {'name': 'kinhin-ci-linux', 'state': 'missing'};
    const option = {
      'id': 'docker-engine',
      'method': 'engine',
      'title': 'Docker Engine',
      'detail': 'By hand.',
      'manualURL': 'https://docs.docker.com/engine/install/',
      'needsHomebrew': false,
      'needsTerminal': true,
    };
    channel.answer = {
      'homebrew': false,
      'tools': [
        {
          'runtime': 'docker',
          'state': 'stopped',
          'problem': 'it does not answer',
          'image': image,
          'options': [option],
        },
      ],
    };
    final tool = (await client.accounts.setupStatus()).tools.single;
    expect(
      (tool.runtime, tool.state, tool.image.state),
      (RuntimeId.docker, SetupToolState.stopped, RunnerImageState.missing),
    );
    channel.answer = {
      'homebrew': false,
      'tools': [
        {
          'runtime': 'docker',
          'health': 'broken',
          'path': '/usr/bin/docker',
          'problem': 'it does not answer',
          'labels': ['linux'],
          'image': image,
          'installOptions': [option],
        },
      ],
    };
    final status = await client.runtimes.runtimesStatus();
    final docker = status.tools[RuntimeId.docker]!;
    expect((status.homebrew, docker.installed, docker.status.health), (false, true, RuntimeToolHealth.broken));
    expect((docker.serviceRunning, docker.missingPath, docker.status.builtImages), (null, null, null));
    expect(channel.calls, [
      ['setup_status', null],
      ['runtimes_status', null],
    ]);
  });

  test('pins an image to the version that its registry has now', () async {
    channel.answer = {'reference': 'ghcr.io/a/b@sha256:1', 'message': 'Pinned to sha256:1'};
    final pinned = await client.runtimes.pinImage('ghcr.io/a/b');
    expect((pinned.reference, pinned.message), ('ghcr.io/a/b@sha256:1', 'Pinned to sha256:1'));
    expect(channel.calls, [
      [
        'pin_image',
        {'reference': 'ghcr.io/a/b'},
      ],
    ]);
  });
}
