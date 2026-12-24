import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _RecordingChannel implements RpcChannel {
  Object? answer;
  final List<(RpcMethod, Object?)> calls = [];

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add((method, payload));
    return answer;
  }
}

void main() {
  final channel = _RecordingChannel();
  final client = RpcKinhinClient(channel);
  setUp(channel.calls.clear);

  test('asks for the status and reads it', () async {
    final status = await FakeKinhinClient(DemoFleet.running).status(includeUsage: true);
    final onTheWire = jsonDecode(jsonEncode(status)) as Object?;
    channel.answer = onTheWire;
    expect(jsonDecode(jsonEncode(await client.status(includeUsage: true))), onTheWire);
    expect(channel.calls.single.$1, RpcMethod.status);
    expect(channel.calls.single.$2, {'includeUsage': true});
  });

  test('a status it cannot read is a failure like any other', () {
    channel.answer = {'running': 'yes'};
    expect(client.status(includeUsage: false), throwsA(isA<UnreadableAnswer>()));
  });

  test('each action calls its method', () async {
    await client.start();
    await client.stop();
    await client.pause();
    await client.resume();
    await client.deleteVm('vm-a1');
    await client.pinQueuedJob('job-1');
    await client.unpinQueuedJob('job-1');
    await client.pinQueuedJob('job-2', index: 0);
    expect(
      [for (final (method, _) in channel.calls) method.raw],
      ['start', 'stop', 'pause', 'resume', 'delete_vm', 'pin_queued_job', 'unpin_queued_job', 'pin_queued_job'],
    );
    expect([for (final (_, payload) in channel.calls) payload].skip(4), [
      {'id': 'vm-a1'},
      {'id': 'job-1'},
      {'id': 'job-1'},
      {'id': 'job-2', 'index': 0},
    ]);
  });
}
