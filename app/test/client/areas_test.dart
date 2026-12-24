import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _NoChannel implements RpcChannel {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('no call expected');
}

void main() {
  test('an area whose methods the daemon lacks says so', () {
    final client = RpcKinhinClient(_NoChannel());
    final areas = [
      client.jobs, client.tasks, client.accounts, client.toolchains, //
      client.runtimes, client.isolation, client.diagnostics, client.settings, client.pipelines,
    ];
    expect(areas, hasLength(9));
    expect(client.isolation.sandbox(), throwsA(isA<DaemonTooOld>()));
    expect(client.tasks.analyze('/src'), throwsA(isA<DaemonTooOld>()));
    expect(client.jobs.canStart(JobKind.installTool), isFalse);
    expect('${const DaemonTooOld()} ${const ConfigChanged()}', 'DaemonTooOld ConfigChanged');
  });

  test('all areas of the fake lose the connection together, or for one call', () async {
    final client = FakeKinhinClient(DemoFleet.unreachable);
    expect(client.failure, isA<DaemonNotRunning>());
    expect(client.host.info(), throwsA(isA<DaemonNotRunning>()));
    final connections = {
      client.tasks.connection, client.accounts.connection, client.toolchains.connection, //
      client.runtimes.connection, client.isolation.connection, client.diagnostics.connection,
      client.settings.connection, client.pipelines.connection,
    };
    expect(connections.single, client.connection);
    client.failure = null;
    client.connection.failOnce = const DaemonRefused('busy');
    expect(client.config.read(), throwsA(isA<DaemonRefused>()));
    expect((await client.config.read()).config, isNotNull);
  });

  test('only a Mac has the runtimes of a Mac', () async {
    final client = FakeKinhinClient(DemoFleet.setup);
    final mac = await client.host.info();
    expect((mac.setupComplete, mac.runtimes.length), (false, 4));
    client.host.system = HostSystem.windows;
    expect((await client.host.info()).runtimes, [RuntimeId.docker, RuntimeId.host]);
  });

  test('a job prints line by line and tells who waits for it', () async {
    final jobs = FakeKinhinClient(DemoFleet.idle).jobs;
    final done = <JobKind>[];
    jobs.onSucceeded.add((request) => done.add(request.kind));
    final id = await jobs.start(JobRequest(done.isEmpty ? JobKind.buildImage : JobKind.reset));
    final first = await jobs.status(id, fromLine: 0);
    expect((first.state, first.lines.single, first.nextLine, first.progress), (JobState.running, 'Starting…', 1, 0.5));
    final last = await jobs.status(id, fromLine: 1);
    expect((last.state, last.lines.single, last.error), (JobState.succeeded, 'Done.', null));
    await jobs.cancel(id);
    expect((await jobs.status(id, fromLine: 2)).state, JobState.succeeded);
    expect(done, [JobKind.buildImage]);
    expect(jobs.status('job-9', fromLine: 0), throwsA(isA<DaemonRefused>()));
  });
}
