import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_pipelines_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/queue_eta.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _RecordingChannel implements RpcChannel {
  Object? answer;

  /// Takes the place of [answer].
  Map<String, Object?> answers = {};
  final List<(String, Object?)> calls = [];

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add((method.raw, payload));
    return answers[method.raw] ?? answer;
  }
}

void main() {
  late _RecordingChannel channel;
  late RpcPipelinesClient client;
  setUp(() => client = RpcPipelinesClient(channel = _RecordingChannel()));

  test('asks for the pipeline of an instance', () async {
    expect(await client.pipeline('vm-a1'), isNull);
    final detail = (await FakeKinhinClient(DemoFleet.running).pipelines.pipeline('vm-a1'))!.detail;
    final onTheWire = jsonDecode(jsonEncode(detail)) as Object?;
    channel.answer = onTheWire;
    expect(jsonDecode(jsonEncode((await client.pipeline('vm-a1'))!.detail)), onTheWire);
    expect(channel.calls.last.$1, 'pipeline_detail');
    expect(channel.calls.last.$2, {'id': 'vm-a1'});
  });

  test('asks for the output of a job or of a step', () async {
    expect(await client.output('vm-a1', (job: '7', step: null)), isNull);
    channel.answer = {'text': 'hi', 'scope': 'step', 'truncated': false, 'fetchedAt': 0};
    expect((await client.output('vm-a1', (job: '7', step: 2)))!.text, 'hi');
    expect(
      [for (final (method, payload) in channel.calls) (method, (payload! as Map<String, Object?>)['stepIndex'])],
      [('pipeline_log', null), ('pipeline_log', 2)],
    );
    expect(channel.calls.last.$2, {'id': 'vm-a1', 'jobID': '7', 'stepIndex': 2});
  });

  test('an answer it cannot read is a failure like any other', () {
    channel.answer = 'no';
    expect(client.pipeline('vm-a1'), throwsA(isA<UnreadableAnswer>()));
  });

  test('starts or cancels the waiting jobs of a forge', () async {
    await client.requeue(ForgeId.github);
    await client.skip(ForgeId.gitlab);
    expect(channel.calls.map((call) => call.$1), ['requeue_queued_jobs', 'skip_queued_jobs']);
    expect(channel.calls.map((call) => call.$2), [
      {'forge': 'github'},
      {'forge': 'gitlab'},
    ]);
  });

  group('the ETA', () {
    Map<String, Object?> ping(List<String>? capabilities) => {'pong': true, 'capabilities': ?capabilities};

    test('is asked for only when the daemon has it, which it says once', () async {
      for (final capabilities in [
        null,
        ['status'],
      ]) {
        channel.answers = {'ping': ping(capabilities)};
        await expectLater(client.eta(), throwsA(isA<DaemonTooOld>()));
      }
      channel.answers = {
        'ping': ping(['eta_status']),
        'eta_status': {'enabled': false, 'storeBuilt': false},
      };
      expect((await client.eta()).state, EtaState.off);
      await client.eta();
      expect([for (final (method, _) in channel.calls) method], ['ping', 'ping', 'ping', 'eta_status', 'eta_status']);
    });

    test('is the queue, and what each job still needs', () async {
      channel.answers = {
        'ping': ping(['eta_status']),
        'eta_status': {
          'enabled': true, 'storeBuilt': true, 'samples': 24, 'minSamples': 20, 'lookbackDays': 30, //
          'queueClear': {
            'samples': 24, 'queueDepth': 3, 'effectiveJobCapacity': 2, 'estimatedClearSeconds': 90.5, //
            'typicalDurationSeconds': 60, 'medianDurationSeconds': 45, 'confidence': 'high',
            'jobEstimates': [
              {'id': 'a', 'estimatedFinishSeconds': 90.5, 'position': 1},
              {'id': 'b', 'position': 2},
              {'estimatedFinishSeconds': 5, 'position': 3},
            ],
          },
          'runningJobEstimates': [
            {'vm': 'vm-1', 'runner': 'vm-1-1', 'estimatedRemainingSeconds': 12},
            {'vm': 'vm-1', 'runner': 'vm-1-2'},
          ],
        },
      };
      final eta = await client.eta();
      expect((eta.state, eta.samples, eta.minSamples, eta.lookbackDays), (EtaState.ready, 24, 20, 30));
      expect((eta.queueDepth, eta.jobSlots, eta.confidence), (3, 2, EtaConfidence.high));
      expect((eta.mean.inSeconds, eta.median.inSeconds, eta.clear!.inMilliseconds), (60, 45, 90500));
      expect(eta.queued, {'a': const Duration(milliseconds: 90500)});
      expect(eta.running, {(instance: 'vm-1', runner: 'vm-1-1'): const Duration(seconds: 12)});
    });

    test('an answer it cannot read is a failure', () async {
      channel.answers = {
        'ping': ping(['eta_status']),
        'eta_status': {'enabled': 'yes'},
      };
      await expectLater(client.eta(), throwsA(isA<UnreadableAnswer>()));
    });
  });

  test('reads a workflow file', () async {
    channel.answers = {
      'workflow_read': {
        'path': '/web/ci.yml',
        'name': 'CI',
        'folder': '/web',
        'jobs': [
          {'id': 'ios', 'name': 'iOS', 'steps': 2, 'runsOn': 'macos-latest', 'unsupported': 'needs a Mac'},
        ],
      },
    };
    final file = await client.workflow('/web/ci.yml');
    expect((file.name, file.folder, file.jobs.single.unsupported), ('CI', '/web', 'needs a Mac'));
  });

  test('reads the videos of a repository, creates one and finds music for it', () async {
    const folder = {
      'repository': '/web',
      'videos': ['launch'],
      'outputPath': '/web/.kinhin/videos/out',
      'music': [
        {'video': 'launch', 'track': 'first-light'},
      ],
      'savedTracks': <Object>[],
    };
    channel.answers = {
      'video_projects': folder,
      'video_create': folder,
      'video_music_search': {
        'tracks': [
          {'id': 'a', 'title': 'A', 'source': 'freesound', 'license': 'CC0', 'builtIn': false, 'durationSeconds': 12.5},
        ],
        'warning': 'slow',
      },
      'video_music_add': {'lines': 'music: a'},
    };
    expect((await client.videos('/web')).music.single.track, 'first-light');
    expect((await client.createVideo('/web', 'launch')).videos, ['launch']);
    final found = await client.searchMusic('lofi');
    expect((found.warning, found.tracks.single.durationSeconds), ('slow', 12.5));
    expect((await client.addMusic('/web', 'launch', found.tracks.single)).lines, 'music: a');
    expect(channel.calls.map((call) => call.$2), [
      {'repository': '/web'},
      {'repository': '/web', 'video': 'launch'},
      {'query': 'lofi'},
      {'repository': '/web', 'video': 'launch', 'track': 'a'},
    ]);
  });
}
