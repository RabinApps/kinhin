import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/diagnostics_client.dart';
import 'package:kinhin_app/client/fake/fake_diagnostics_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/container_listing.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/state/benchmarks_controller.dart';
import 'package:kinhin_app/state/containers_controller.dart';
import 'package:kinhin_app/state/health_controller.dart';
import 'package:kinhin_app/state/videos_controller.dart';
import 'package:kinhin_app/state/workflow_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A daemon that runs benchmarks but has no list of reports, like the real one today.
final class _NoHistory implements DiagnosticsClient {
  RpcFailure failure = const DaemonTooOld();

  @override
  Future<BenchmarkRunStatus?> benchmark() async => null;

  @override
  Future<Map<String, DateTime>> benchmarkHistory() async => throw failure;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeDiagnosticsClient client;
  setUp(() => client = FakeKinhinClient(DemoFleet.running).diagnostics);

  test('the checks run once at a time, and tell when they ran', () async {
    final now = DateTime(2026, 12, 24, 12, 8);
    final health = HealthController(client, now: () => now);
    addTearDown(health.dispose);
    final checking = health.check();
    expect(health.isChecking, isTrue);
    // The second one ends at once, so the first one still runs.
    final second = health.check();
    expect(health.value, isNull);
    await Future.wait([checking, second]);
    expect((health.isChecking, health.checkedAt, health.value), (false, now, client.report));
  });

  test('one repair of the Keychain at a time, and a failure ends it', () async {
    final health = HealthController(client);
    addTearDown(health.dispose);
    final repairing = health.repairCredentials();
    expect(health.isRepairing, isTrue);
    client.repair = const CredentialRepair();
    await health.repairCredentials();
    await repairing;
    expect(health.isRepairing, isFalse);
    client.connection.failOnce = const DaemonRefused('no');
    await expectLater(health.repairCredentials(), throwsA(isA<DaemonRefused>()));
    expect((health.isRepairing, health.repair), (false, null));
  });

  group('benchmarks', () {
    test('asks for the suites in the order of the page', () async {
      final benchmarks = BenchmarksController(client);
      addTearDown(benchmarks.dispose);
      expect(benchmarks.canRun, isFalse);
      await benchmarks.refresh();
      expect(benchmarks.canRun, isTrue);
      benchmarks
        ..select(BenchmarkOptionsSuite.boot, selected: false)
        ..select(BenchmarkOptionsSuite.toolchains, selected: true)
        ..select(BenchmarkOptionsSuite.boot, selected: true)
        ..select(BenchmarkOptionsSuite.large, selected: false);
      expect(benchmarks.isLong, isFalse);
      benchmarks.intensity = BenchmarkOptionsIntensity.thorough;
      expect(benchmarks.isLong, isTrue);
      await benchmarks.start();
      final options = client.benchmarksStarted.single;
      expect(options.suites, [
        BenchmarkOptionsSuite.boot,
        BenchmarkOptionsSuite.casual,
        BenchmarkOptionsSuite.xcode,
        BenchmarkOptionsSuite.toolchains,
      ]);
      expect((options.allToolchains, options.confirmed, options.force), (true, true, false));
      expect((benchmarks.isRunning, benchmarks.canRun), (true, false));
    });

    test('nothing to measure, nothing to run', () async {
      final benchmarks = BenchmarksController(client);
      addTearDown(benchmarks.dispose);
      await benchmarks.refresh();
      for (final suite in benchmarks.suites.toList()) {
        benchmarks.select(suite, selected: false);
      }
      expect(benchmarks.canRun, isFalse);
    });

    test('shows the newest report, one that was chosen, and then the next run', () async {
      final benchmarks = BenchmarksController(client);
      addTearDown(benchmarks.dispose);
      await benchmarks.refresh();
      expect(benchmarks.report?.runId, 'bench-1');
      await benchmarks.show('bench-0');
      expect(benchmarks.results, hasLength(3));
      await benchmarks.start();
      expect(benchmarks.report, isNull);
      expect(benchmarks.results, isEmpty);
      while (benchmarks.isRunning) {
        await benchmarks.refresh();
      }
      expect(benchmarks.ended?.state, BenchmarkRunStatusState.finished);
      expect(benchmarks.report?.runId, 'bench-2');
      expect(benchmarks.history.keys.first, 'bench-2');
    });

    test('works without a list of reports, and asks again after a failure', () async {
      final old = _NoHistory();
      final benchmarks = BenchmarksController(old);
      addTearDown(benchmarks.dispose);
      old.failure = const DaemonRefused('busy');
      await benchmarks.refresh();
      expect(benchmarks.failure, isNull);
      expect(benchmarks.history, isEmpty);
      old.failure = const DaemonTooOld();
      await benchmarks.refresh();
      expect((benchmarks.failure, benchmarks.canRun), (null, true));
    });
  });

  test('the containers of another tool are not on screen while it loads', () async {
    final containers = ContainersController(client);
    addTearDown(containers.dispose);
    expect(containers.tool, isNull);
    await containers.refresh();
    expect(containers.tool, RuntimeId.appleContainer);
    final selecting = containers.select(RuntimeId.docker);
    expect((containers.tool, containers.listing), (RuntimeId.docker, null));
    await selecting;
    expect(containers.listing!.containers.single.name, 'redis-test');
    await containers.change(containers.listing!.containers.single, ContainerAction.start);
    expect(containers.listing!.containers.single.isRunning, isTrue);
  });

  test('a workflow that cannot be read says why, and another one takes its place', () async {
    final workflow = WorkflowController(client);
    addTearDown(workflow.dispose);
    await workflow.open('/web/broken.yml');
    expect(workflow.file, isNull);
    expect(workflow.failure, isA<DaemonRefused>());
    await workflow.open('/web/build.yml');
    expect((workflow.file!.name, workflow.failure), ('Build', null));
    expect(workflow.request.arguments, {'path': '/web/build.yml'});
    workflow.job = 'test';
    expect(workflow.request.arguments, {'path': '/web/build.yml', 'job': 'test'});
  });

  test('videos: one call at a time, and a video of its own name', () async {
    final videos = VideosController(client);
    addTearDown(videos.dispose);
    final opening = videos.open('/web');
    expect(videos.isBusy, isTrue);
    await videos.open('/other');
    await opening;
    expect((videos.projects!.repository, videos.video), ('/web', null));
    await videos.create(' ');
    await videos.create('teaser');
    expect(videos.projects!.videos, ['launch', 'teaser']);
    expect(videos.video, 'teaser');
    videos.fast = false;
    expect(videos.request.arguments, {'repository': '/web', 'video': 'teaser', 'fast': false});
    await videos.searchMusic(' ');
    expect(videos.music, isNull);
    await videos.searchMusic('calm');
    await videos.addMusic(videos.music!.tracks.first);
    expect(videos.added!.title, 'Quiet steps');
    videos.video = 'launch';
    expect(videos.added, isNull);
  });
}
