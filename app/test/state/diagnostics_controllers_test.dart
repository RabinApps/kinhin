import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/diagnostics_client.dart';
import 'package:kinhin_app/client/fake/fake_diagnostics_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/container_action.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/state/benchmarks_controller.dart';
import 'package:kinhin_app/state/containers_controller.dart';
import 'package:kinhin_app/state/health_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A daemon that runs benchmarks but has no list of reports, like the real one today.
final class _NoHistory implements DiagnosticsClient {
  RpcFailure failure = const DaemonTooOld();

  @override
  Future<BenchmarkRunStatus?> benchmark() async => null;

  @override
  Future<List<BenchReportEntry>> benchmarkHistory() async => throw failure;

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

  group('without a daemon that can check', () {
    Future<HealthController> check(RpcFailure failure, Future<DoctorReport> Function()? cli) async {
      client.connection.failure = failure;
      final health = HealthController(client, withoutDaemon: cli);
      addTearDown(health.dispose);
      await health.check();
      return health;
    }

    test('the CLI does it', () async {
      for (final failure in const [DaemonNotRunning(), DaemonTimedOut(Duration(seconds: 5)), DaemonTooOld()]) {
        final health = await check(failure, () async => client.report);
        expect((health.value, health.failure), (client.report, null), reason: '$failure');
      }
    });

    test('a daemon that answers is not asked behind its back', () async {
      final health = await check(const DaemonRefused('busy'), () async => fail('it answered'));
      expect(health.failure, isA<DaemonRefused>());
    });

    test('when the CLI cannot either, the daemon is what is wrong', () async {
      for (final cli in <Future<DoctorReport> Function()?>[
        null,
        () async => throw const CliMissing(),
        () async => throw const UnreadableAnswer('doctor'),
      ]) {
        expect((await check(const DaemonNotRunning(), cli)).failure, isA<DaemonNotRunning>());
      }
      final refused = await check(const DaemonNotRunning(), () async => throw const DaemonRefused('no disk'));
      expect((refused.failure! as DaemonRefused).message, 'no disk');
    });
  });

  test('one repair of the Keychain at a time, and a failure ends it', () async {
    final health = HealthController(client);
    addTearDown(health.dispose);
    final repairing = health.repairCredentials();
    expect(health.isRepairing, isTrue);
    client.repair = const CredentialRepairReply(
      environmentMode: false,
      total: 0,
      restored: 0,
      blocked: [],
      gone: [],
      verified: false,
    );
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
      expect(benchmarks.history.first.runId, 'bench-2');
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

  test('a tool that is gone does not take the place of the one just chosen', () async {
    final containers = ContainersController(client);
    addTearDown(containers.dispose);
    await containers.select(RuntimeId.docker);
    client.containerTools.remove(RuntimeId.docker);
    final looking = containers.refresh();
    final selecting = containers.select(RuntimeId.appleContainer);
    await (looking, selecting).wait;
    expect(containers.tool, RuntimeId.appleContainer);
    await containers.select(RuntimeId.docker);
    expect(containers.tool, RuntimeId.appleContainer, reason: 'the only one that is installed');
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
    expect(containers.listing!.containers.single.state, 'running');
  });
}
