import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_script.dart';
import 'package:kinhin_app/client/fake/scripted_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/app_driver.dart';

void main() {
  const script = DemoScript.launch;
  final now = DateTime.fromMillisecondsSinceEpoch(1800000000000);
  FleetStatus at(double elapsed) => script.status(elapsed, now: now);
  Iterable<double> times() => Iterable.generate((script.period * 10).round(), (tenth) => tenth / 10);

  group('the launch script', () {
    test('is the one of the SwiftUI app', () {
      final source = File('../Sources/kinhin-app/Demo/DemoTimeline.swift').readAsStringSync();
      final jobs = source.substring(source.indexOf('static let launch'), source.indexOf('/// Why a script cannot'));
      final values = RegExp(r'\w+: ("[^"]*"|\.?[\w.]+)');
      expect(
        [
          for (final job in script.jobs) ...[
            '"${job.repo}"',
            '"${job.account}"',
            '.${job.runtime.raw}',
            '"${job.workflow}"',
            for (final time in [job.arrive, job.start, job.run]) '$time'.replaceFirst(RegExp(r'\.0$'), ''),
            if (job.fails) 'true',
          ],
        ],
        [for (final job in jobs.split('Job(').skip(1)) ...values.allMatches(job).map((it) => it[1]!)],
      );
    });

    test('always shows the same at the same time, and starts over', () {
      String shown(double elapsed) => jsonEncode(at(elapsed).toJson());
      expect(shown(12.5), shown(12.5));
      expect(shown(12.5), shown(12.5 + script.period));
    });

    test('begins and ends with an idle fleet', () {
      for (final time in [0.5, script.period - 0.5]) {
        expect((at(time).records.length, at(time).queueDepth), (0, 0));
      }
    });

    test('shows a queue, work and a failure, and never more than there is room for', () {
      final phases = <VmPhase>{};
      var longestQueue = 0;
      for (final status in times().map(at)) {
        phases.addAll(status.records.map((record) => record.phase));
        if (status.queueDepth > longestQueue) longestQueue = status.queueDepth;
        final active = status.records.where((it) => !{VmPhase.failed, VmPhase.deleting}.contains(it.phase));
        expect(active.length, lessThanOrEqualTo(script.capacity));
        final failed = status.records.where((it) => it.phase == VmPhase.failed);
        expect(status.lastError, failed.isEmpty ? isNull : contains('job failed on ${failed.single.id}'));
      }
      expect(longestQueue, greaterThan(1));
      expect(phases, {
        VmPhase.cloning,
        VmPhase.booting,
        VmPhase.registering,
        VmPhase.busy,
        VmPhase.failed,
        VmPhase.deleting,
      });
    });

    test('has a pipeline for a busy instance only', () {
      final busy = at(14).records.firstWhere((record) => record.phase == VmPhase.busy);
      final job = script.pipeline(busy.id, 14, now: now)!.jobs.single;
      expect(job.isCurrent, isTrue);
      expect(job.steps.map((step) => step.state).toSet(), {
        PipelineStepState.succeeded,
        PipelineStepState.running,
        PipelineStepState.pending,
      });
      expect(script.pipeline('kinhin-unknown', 8, now: now), isNull);
    });
  });

  group('a script file', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('kinhin-demo'));
    tearDown(() => folder.deleteSync(recursive: true));

    DemoScript load(Object? content) {
      File('${folder.path}/demo.json').writeAsStringSync(jsonEncode(content));
      return DemoScript.load('~/demo.json', home: folder.path);
    }

    Map<String, Object?> job({num arrive = 1, num start = 2, num run = 5, String account = 'github'}) => {
      'repo': 'a/b',
      'account': account,
      'runtime': 'docker',
      'workflow': 'CI',
      'arrive': arrive,
      'start': start,
      'run': run,
    };

    test('does not need to say that a job works', () {
      final script = load({
        'period': 30,
        'capacity': 2,
        'jobs': [job()],
      });
      expect((script.period, script.jobs.single.fails), (30, false));
    });

    test('that would play wrongly says why', () {
      Matcher fails(String reason) =>
          throwsA(isA<FormatException>().having((it) => it.message, 'message', contains(reason)));
      Map<String, Object?> file({num period = 30, int capacity = 2, List<Object?>? jobs}) => {
        'period': period,
        'capacity': capacity,
        'jobs': jobs ?? [job()],
      };
      for (final (content, reason) in [
        (file(period: 0), 'period must be > 0'),
        (file(capacity: 0), 'capacity must be > 0'),
        (file(jobs: []), 'a demo needs at least one job'),
        (file(jobs: [job(arrive: 5)]), 'job 0 (a/b): start must be >= arrive >= 0'),
        (file(jobs: [job(run: 0)]), 'run must be > 0'),
        (file(jobs: [job(account: 'notaforge')]), 'account "notaforge" is not a forge (github, '),
        (file(period: 8), 'job 0 (a/b) ends at 11.0s, after the 8.0s loop'),
        ({'period': 8}, 'capacity is missing'),
        (file(jobs: ['CI']), 'repo is missing'),
      ]) {
        expect(() => load(content), fails(reason), reason: reason);
      }
      expect(() => DemoScript.load('${folder.path}/none.json', home: ''), fails('none.json'));
    });

    test('that the docs show plays, with a failure', () {
      final example = DemoScript.load('../video/adapters/kinhin/demos/example.json', home: '');
      expect(example.jobs.where((job) => job.fails), hasLength(1));
    });
  });

  group('the fleet', () {
    late DateTime time;
    late ScriptedClient client;
    setUp(() {
      time = now;
      client = ScriptedClient(script, now: () => time);
    });
    Future<FleetStatus> status() => client.status(includeUsage: true);

    test('follows its clock, and stops and starts', () async {
      expect((await status()).running, isTrue);
      time = now.add(const Duration(seconds: 8));
      expect((await status()).records, hasLength(4));
      await client.pause();
      expect((await status()).paused, isTrue);
      await client.resume();
      expect((await status()).paused, isFalse);
      await client.stop();
      expect(((await status()).running, (await status()).records.length), (false, 0));
      await client.start();
      expect(((await status()).running, (await status()).records.length), (true, 0));
    });

    test('waits for the moment it is given', () async {
      client = ScriptedClient(script, origin: now.add(const Duration(seconds: 10)), now: () => time);
      expect((await status()).records, isEmpty);
      time = now.add(const Duration(seconds: 18));
      expect((await status()).records, isNotEmpty);
    });

    test('plays on, whatever the user does to it', () async {
      time = now.add(const Duration(seconds: 8));
      final before = jsonEncode((await status()).toJson());
      final id = (await status()).records.first.id;
      await client.deleteVm(id);
      await client.pinQueuedJob('1');
      await client.unpinQueuedJob('1');
      await client.pipelines.requeue(ForgeId.github);
      await client.pipelines.skip(ForgeId.github);
      expect(jsonEncode((await status()).toJson()), before);
    });

    test('has pipelines with output, and no estimate', () async {
      time = now.add(const Duration(seconds: 8));
      final id = (await status()).records.firstWhere((it) => it.phase == VmPhase.busy).id;
      expect((await client.pipelines.pipeline(id))!.detail.ref, 'main');
      expect(await client.pipelines.pipeline('none'), isNull);
      final step = await client.pipelines.output(id, (job: 'job-0', step: 3));
      expect((step!.scope, step.text.split('\n').first), (PipelineLogScope.step, '##[group]Run Build'));
      final job = await client.pipelines.output(id, (job: 'job-0', step: null));
      expect((job!.scope, job.text.split('\n').first), (PipelineLogScope.job, '##[group]Run job'));
      expect(client.pipelines.eta(), throwsA(isA<DaemonTooOld>()));
    });

    test('has the tools of the fleet in memory', () async {
      final tools = client.pipelines;
      await tools.workflow('ci.yml');
      await tools.workflowReport('ci.yml');
      await tools.videos('acme/web');
      await tools.createVideo('acme/web', 'intro');
      final music = await tools.searchMusic('calm');
      await tools.addMusic('acme/web', 'intro', music.tracks.first);
    });

    testWidgets('fills every page of the app', (tester) async {
      time = now.add(const Duration(seconds: 8));
      await openApp(tester, client);
      for (final section in Section.values) {
        await goTo(tester, section);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
