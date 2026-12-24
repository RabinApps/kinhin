import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_pipelines_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/video.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _RecordingChannel implements RpcChannel {
  Object? answer;
  final List<(String, Object?)> calls = [];

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add((method.raw, payload));
    return answer;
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

  test('the rest needs a newer daemon', () {
    const track = MusicTrack(id: 'a', title: 'A', source: 'b', license: 'CC0');
    for (final call in [
      client.eta(), client.workflow('ci.yml'), client.workflowReport('ci.yml'), client.videos('/web'), //
      client.createVideo('/web', 'launch'), client.searchMusic('lofi'), client.addMusic('/web', 'launch', track),
    ]) {
      expect(call, throwsA(isA<DaemonTooOld>()));
    }
    expect(channel.calls, isEmpty);
  });
}
