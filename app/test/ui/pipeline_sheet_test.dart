import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/accounts_client.dart';
import 'package:kinhin_app/client/config_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/host_client.dart';
import 'package:kinhin_app/client/isolation_client.dart';
import 'package:kinhin_app/client/jobs_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/pipelines_client.dart';
import 'package:kinhin_app/client/settings_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/pipeline.dart';
import 'package:kinhin_app/schema/queue_eta.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/sheets/pipeline_sheet.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/words/pipeline_words.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

/// What the open sheet has with the text [text].
Finder _inSheet(Pattern text) =>
    find.descendant(of: find.byType(AppSheet), matching: text is String ? find.text(text) : find.textContaining(text));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens the sheet with the button [label] of the row called [row].
Future<void> _openSheet(WidgetTester tester, {String row = 'vm-a1', String label = 'Pipeline'}) => _tap(
  tester,
  find.descendant(
    of: find.ancestor(of: find.text(row), matching: find.byType(AppRow)),
    matching: find.widgetWithText(AppButton, label),
  ),
);

final _now = DateTime.utc(2026, 12, 24, 12);

ReferenceDate _ago(int seconds) => ReferenceDate.fromDateTime(_now.subtract(Duration(seconds: seconds)));

PipelineJob _job(PipelineStepState state, {int? started, int? finished, List<PipelineStep> steps = const []}) =>
    PipelineJob(
      id: 'j',
      name: 'job',
      isCurrent: false,
      state: state,
      startedAt: started == null ? null : _ago(started),
      finishedAt: finished == null ? null : _ago(finished),
      steps: steps,
    );

/// A daemon with one pipeline, which says what the test wants.
final class _OnePipeline implements PipelinesClient {
  _OnePipeline(PipelineJob job, {this.log, String? url, ForgeId forge = ForgeId.github})
    : _pipeline = Pipeline(
        PipelineDetail(
          fetchedAt: _ago(0),
          forge: forge,
          granularity: PipelineGranularity.step,
          title: 'CI',
          sha: 'abc',
          url: url,
          state: job.state,
          jobs: [job],
        ),
      );

  final Pipeline _pipeline;
  final PipelineLog? log;

  @override
  Future<Pipeline?> pipeline(String instance) async => _pipeline;

  @override
  Future<PipelineLog?> output(String instance, PipelineStage stage) async => log;

  @override
  Future<QueueEta> eta() async => const QueueEta(enabled: false);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The demo fleet, with other pipelines.
final class _Client implements KinhinClient {
  _Client(this.pipelines);

  final _fleet = FakeKinhinClient(DemoFleet.idle);

  @override
  final PipelinesClient pipelines;

  @override
  HostClient get host => _fleet.host;

  @override
  IsolationClient get isolation => _fleet.isolation;

  @override
  AccountsClient get accounts => _fleet.accounts;

  @override
  ConfigClient get config => _fleet.config;

  @override
  JobsClient get jobs => _fleet.jobs;

  @override
  Future<FleetStatus> status({required bool includeUsage}) => _fleet.status(includeUsage: includeUsage);

  @override
  final SettingsClient settings = FakeKinhinClient(DemoFleet.idle).settings;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens the sheet on [client], at the time of the test.
Future<void> _showOn(WidgetTester tester, PipelinesClient client) async {
  await openApp(tester, _Client(client));
  showPipeline(tester.element(find.byType(AppShell)), 'vm-a1', runtime: RuntimeId.tart, now: () => _now).ignore();
  await tester.pumpAndSettle();
}

PipelineLog _log(String text, {bool truncated = false}) =>
    PipelineLog(text: text, scope: PipelineLogScope.job, truncated: truncated, fetchedAt: _ago(0));

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  testWidgets('goes from the jobs to the steps to their output, and back', (tester) async {
    await openApp(tester, client, desktop: desktop);
    await _openSheet(tester);
    expect(_inSheet('GitHub · CI'), findsOneWidget);
    expect(_inSheet('acme/web · main · abcdef1'), findsOneWidget);
    expect(_inSheet('Running · this VM'), findsOneWidget);
    expect(_inSheet(RegExp(r'^2m \d+s · ≈ \d+s left$')), findsOneWidget);
    expect(_inSheet('✗ 30s'), findsOneWidget);
    await _tap(tester, _inSheet('Open in browser'));
    expect(desktop.opened, ['https://github.com/acme/web/actions/runs/1']);

    await _tap(tester, _inSheet('build'));
    expect(_inSheet('build — steps'), findsOneWidget);
    expect(_inSheet('✓ 4s'), findsOneWidget);
    expect(_inSheet('pending · ≈ 36s left'), findsOneWidget);
    await _tap(tester, _inSheet('Whole job output'));
    expect(_inSheet('GitHub · build — acme/web'), findsOneWidget);
    expect(_inSheet('Runner vm-a1 · macOS (Tart) · acme/web'), findsOneWidget);
    expect(_inSheet('live'), findsOneWidget);
    expect(find.textContaining('vite v5 building'), findsOneWidget);
    await _tap(tester, _inSheet('Open in browser'));
    expect(desktop.opened.last, 'https://github.com/acme/web/actions/runs/1/job/1');
    await _tap(tester, _inSheet('Steps'));
    await _tap(tester, _inSheet('Set up job'));
    expect(_inSheet('GitHub · Set up job'), findsOneWidget);
    expect(_inSheet(RegExp(r'^Succeeded · 4s · finished 2m ago$')), findsOneWidget);
    expect(_inSheet('live'), findsNothing);
    await _tap(tester, _inSheet('Steps'));
    await _tap(tester, _inSheet('All jobs'));
    expect(_inSheet('GitHub · CI'), findsOneWidget);
    await _tap(tester, _inSheet('lint'));
    expect(_inSheet('GitHub exposes no steps for this job.'), findsOneWidget);
    await _tap(tester, _inSheet('Close'));
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('opens from a current job, and closes with Escape from any level', (tester) async {
    await openApp(tester, client);
    await _openSheet(tester, row: 'test — acme/api', label: 'View job');
    expect(_inSheet('GitLab · Pipeline #1482'), findsOneWidget);
    expect(_inSheet('GitLab reports jobs, not individual steps.'), findsOneWidget);
    expect(_inSheet('Open in browser'), findsNothing);
    await _tap(tester, _inSheet('test'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('the arrow of a narrow window goes up one level at a time', (tester) async {
    await openApp(tester, client, size: const Size(350, 600));
    await _openSheet(tester);
    await _tap(tester, _inSheet('build'));
    await _tap(tester, _inSheet('Checkout'));
    Future<void> back() => _tap(tester, find.descendant(of: find.byType(AppSheet), matching: find.byTooltip('Back')));
    await back();
    expect(_inSheet('build — steps'), findsOneWidget);
    await back();
    expect(_inSheet('GitHub · CI'), findsOneWidget);
    await back();
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('keeps the last picture of a job that has ended', (tester) async {
    await openApp(tester, client);
    await _openSheet(tester);
    client.pipelines.ended.add('vm-a1');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(_inSheet('This job has finished; showing its last known state.'), findsOneWidget);
    expect(_inSheet('build'), findsOneWidget);
  });

  testWidgets('says that no job runs, or why it cannot look', (tester) async {
    await openApp(tester, client);
    client.pipelines.ended.add('vm-a1');
    await _openSheet(tester);
    expect(_inSheet('No job is running on this VM.'), findsOneWidget);
    client.failure = const DaemonRefused('HTTP 500');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(_inSheet('HTTP 500'), findsOneWidget);
    client.failure = null;
    client.pipelines.ended.clear();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await _tap(tester, _inSheet('build'));
    client.failure = const DaemonRefused('HTTP 502');
    await _tap(tester, _inSheet('Whole job output'));
    expect(_inSheet('HTTP 502'), findsOneWidget);
    expect(_inSheet('Loading output…'), findsOneWidget);
  });

  testWidgets('says when the browser does not open', (tester) async {
    await openApp(tester, client, desktop: desktop..canOpen = false);
    await _openSheet(tester);
    await _tap(tester, _inSheet('Open in browser'));
    expect(find.text("Couldn't open the browser"), findsOneWidget);
  });

  testWidgets('opens only addresses of the web', (tester) async {
    for (final url in const ['file:///etc/passwd', 'javascript:alert(1)', 'https:', '::']) {
      await _showOn(tester, _OnePipeline(_job(PipelineStepState.running), url: url));
      expect(_inSheet('Open in browser'), findsNothing, reason: url);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('says what is known of a job in any state, and of its output', (tester) async {
    for (final (job, log, words) in [
      (_job(PipelineStepState.pending), null, ['Queued', 'Not started yet.']),
      (_job(PipelineStepState.running, started: 5), _log(''), ['Running for 5s', 'No output yet.']),
      (
        _job(PipelineStepState.succeeded, started: 5, finished: 1),
        _log('done', truncated: true),
        ['Succeeded · 4s · finished just now', 'Showing only the most recent output.'],
      ),
      (
        _job(PipelineStepState.cancelled, started: 7300, finished: 60),
        null,
        ['Cancelled · 2h 00m · finished 1m ago', 'GitHub has no output for this job (yet).'],
      ),
    ]) {
      await _showOn(tester, _OnePipeline(job, log: log));
      await _tap(tester, _inSheet('job'));
      await _tap(tester, _inSheet('Whole job output'));
      expect(_inSheet('GitHub · job'), findsOneWidget);
      for (final text in words) {
        expect(_inSheet(text), findsOneWidget, reason: text);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('says that a step has no output', (tester) async {
    const step = PipelineStep(name: 'Deploy', state: PipelineStepState.skipped);
    await _showOn(tester, _OnePipeline(_job(PipelineStepState.succeeded, steps: const [step])));
    await _tap(tester, _inSheet('job'));
    expect(_inSheet('–'), findsOneWidget);
    await _tap(tester, _inSheet('Deploy'));
    expect(_inSheet('GitHub has no output for this step (yet).'), findsOneWidget);
  });

  test('every state and forge has a word, and a newer one keeps its name', () {
    final t = AppLocale.en.buildSync();
    expect({for (final state in PipelineStepState.known) t.stageState(state)}, hasLength(6));
    expect([for (final state in PipelineStepState.known) stageMark(state)].join(), hasLength(4));
    expect(t.stageState(const PipelineStepState('blocked')), 'blocked');
    expect({for (final forge in ForgeId.known) t.forgeName(forge)}, hasLength(ForgeId.known.length));
    expect(t.forgeName(const ForgeId('gerrit')), 'gerrit');
  });

  testLayout('The jobs of a pipeline', () => FakeKinhinClient(DemoFleet.running), open: _openFirst);

  testLayout(
    'The steps of a job',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) async {
      await _openFirst(tester);
      await _tap(tester, _inSheet('build'));
    },
  );

  testLayout(
    'The output of a job',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) async {
      await _openFirst(tester);
      await _tap(tester, _inSheet('build'));
      await _tap(tester, find.descendant(of: find.byType(AppSheet), matching: find.byType(AppRow)).first);
    },
  );
}

/// Opens the first pipeline in any language: its button is the first one in the row.
Future<void> _openFirst(WidgetTester tester) => _tap(
  tester,
  find
      .descendant(
        of: find.ancestor(of: find.text('vm-a1'), matching: find.byType(AppRow)),
        matching: find.byType(AppButton),
      )
      .first,
);
