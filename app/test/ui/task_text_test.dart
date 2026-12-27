import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/ui/pages/tasks/task_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/task_examples.dart';

TaskRunRecordReason _reason(
  TaskRunRecordReasonKind kind, {
  int? code,
  int? limitSeconds,
  int? count,
  Iso8601Date? since,
  String message = '',
}) => TaskRunRecordReason(
  kind: kind,
  code: code,
  limitSeconds: limitSeconds,
  count: count,
  since: since,
  message: message,
);

void main() {
  late Translations t;
  setUp(() => t = AppLocale.en.buildSync());
  final start = DateTime(2026, 12, 9, 2);
  TaskRunRecord run(TaskRunRecordStatus state, {int? exitCode, TaskRunRecordReason? reason}) => fakeRun(
    id: '1',
    task: 'a',
    trigger: TaskRunRecordTrigger.manual,
    startedAt: start,
    status: state,
    exitCode: exitCode,
    reason: reason,
  );

  test('every place, mode, state and trigger has its word', () {
    expect(TaskListReplyTaskPlace.known.map(t.placeWord), [
      'VM', 'Docker', 'Sandbox user', 'Sandbox (you)', 'Unisolated', "Can't run", //
    ]);
    expect(TaskMode.values.map(t.modeWord), ['VM', 'Docker', 'Sandboxed', 'None']);
    expect([null, ...TaskRunRecordStatus.known].map(t.runStateWord), [
      'never run', 'running', 'succeeded', 'failed', 'timed out', 'cancelled', 'skipped', 'missed', //
    ]);
    expect(TaskRunRecordTrigger.known.map(t.triggerWord), ['schedule', 'manual', 'missed → run once', 'check']);
    expect(
      [ConfigTaskConcurrency.forbid, ConfigTaskConcurrency.queue, ConfigTaskConcurrency.allow].map(t.overlapText),
      ['Skip the new run', 'Queue the new run', 'Run both'],
    );
    expect([ConfigTaskMissed.skip, ConfigTaskMissed.runOnce].map(t.missedText), ['Skip it', 'Run once on wake']);
    expect(t.overlapText(const ConfigTaskConcurrency('newer')), 'newer');
    expect(t.missedText(const ConfigTaskMissed('newer')), 'newer');
    expect(t.placeWord(const TaskListReplyTaskPlace('newer')), 'newer');
    expect(t.runStateWord(const TaskRunRecordStatus('newer')), 'newer');
    expect(t.triggerWord(const TaskRunRecordTrigger('newer')), 'newer');
  });

  test('says why a run did not succeed', () {
    final reasons = [
      _reason(TaskRunRecordReasonKind.exited, code: 2),
      _reason(TaskRunRecordReasonKind.timedOut, limitSeconds: 1800),
      for (final kind in const [
        TaskRunRecordReasonKind.cancelled,
        TaskRunRecordReasonKind.interrupted,
        TaskRunRecordReasonKind.overlapped,
        TaskRunRecordReasonKind.queueFull,
      ])
        _reason(kind),
      _reason(TaskRunRecordReasonKind.missed, count: 1, since: reportDate(start)),
      _reason(TaskRunRecordReasonKind.missed, count: 3, since: reportDate(start)),
      _reason(TaskRunRecordReasonKind.failed, message: 'no image'),
      // One of a newer daemon, and one that lacks its number: the daemon's own words.
      _reason(const TaskRunRecordReasonKind('newer'), message: 'the moon was full'),
      _reason(TaskRunRecordReasonKind.exited, message: 'it ended'),
    ];
    expect(reasons.map(t.runReason), [
      'exited with code 2',
      'exceeded the 30 min timeout and was stopped',
      'cancelled',
      'interrupted: the process running it ended',
      'skipped: an earlier run is still going (concurrency: forbid)',
      'skipped: the queue of waiting runs is full',
      'missed 1 scheduled run since 2026-12-09 02:00 while kinhin was not running',
      'missed 3 scheduled runs since 2026-12-09 02:00 while kinhin was not running',
      'no image',
      'the moon was full',
      'it ended',
    ]);
    expect(t.runMessage(run(TaskRunRecordStatus.cancelled)), 'cancelled');
    expect(
      [
        run(TaskRunRecordStatus.timedOut),
        run(TaskRunRecordStatus.failed, exitCode: 7),
        run(TaskRunRecordStatus.running),
      ].map(t.exitText),
      ['timeout', '7', '—'],
    );
  });

  test('says in every language what a proposal warns of', () async {
    TaskAnalyzeReplyWarning warning(TaskAnalyzeReplyWarningKind kind) => TaskAnalyzeReplyWarning(
      kind: kind,
      names: const [r'$A', r'$B'],
      language: 'Python',
      image: 'xcode:26',
      xcodeVersion: '26.1',
      message: "the daemon's words",
    );
    for (final locale in AppLocale.values) {
      final words = await locale.build();
      for (final system in [HostSystem.macos, HostSystem.linux]) {
        final texts = [
          for (final kind in TaskAnalyzeReplyWarningKind.known) words.analysisWarning(warning(kind), system),
        ];
        expect(texts.toSet(), hasLength(TaskAnalyzeReplyWarningKind.known.length), reason: '$locale');
        expect(texts, isNot(contains("the daemon's words")), reason: '$locale');
        expect(texts.where((text) => text.contains(r'$A, $B')), hasLength(2), reason: '$locale');
        expect(texts.where((text) => text.contains(r'$KINHIN_SECRETS_DIR/NAME')), hasLength(1), reason: '$locale');
        expect(texts.where((text) => text.contains('Python')), hasLength(1), reason: '$locale');
        expect(texts.where((text) => text.contains('xcode:26')), hasLength(2), reason: '$locale');
        expect(texts.where((text) => text.contains('26.1')), hasLength(1), reason: '$locale');
      }
    }
    String english(TaskAnalyzeReplyWarningKind kind, HostSystem system) => t.analysisWarning(warning(kind), system);
    for (final kind in [TaskAnalyzeReplyWarningKind.noRemote, TaskAnalyzeReplyWarningKind.environmentVariables]) {
      expect(english(kind, HostSystem.macos), contains('runner VM'));
      expect(english(kind, HostSystem.windows), allOf(contains('Docker container'), isNot(contains('Mac'))));
    }
  });

  test("keeps the daemon's words for a warning that it cannot say", () {
    const unpinned = TaskAnalyzeReplyWarning(
      kind: TaskAnalyzeReplyWarningKind.xcodeBaseImage,
      image: 'xcode:26',
      message: '',
    );
    expect(t.analysisWarning(unpinned, HostSystem.macos), startsWith('Full Xcode is needed and cannot'));
    // One of a newer daemon, and those that lack their value.
    for (final kind in const [
      TaskAnalyzeReplyWarningKind('newer'),
      TaskAnalyzeReplyWarningKind.unknownTools,
      TaskAnalyzeReplyWarningKind.environmentVariables,
      TaskAnalyzeReplyWarningKind.notAShellScript,
      TaskAnalyzeReplyWarningKind.xcodeImage,
      TaskAnalyzeReplyWarningKind.xcodeBaseImage,
    ]) {
      final bare = TaskAnalyzeReplyWarning(kind: kind, message: 'as it is');
      expect(t.analysisWarning(bare, HostSystem.macos), 'as it is', reason: kind.raw);
    }
    // A daemon from before the kinds.
    final older = TaskAnalyzeReply(
      task: taskWith(name: 'x', run: 'make'),
      languages: const [],
      tools: const [],
      warnings: const ['only words'],
    );
    expect(t.analysisWarnings(older, HostSystem.linux), ['only words']);
  });

  test('says when a task runs', () {
    expect(t.scheduleText(null, localZone: null), 'Run by hand');
    expect(t.scheduleText(const ConfiguredTaskSchedule(everySeconds: 21600), localZone: 'UTC'), 'Every 6h');
    const cron = ConfiguredTaskSchedule(cron: '0 2 * * *');
    expect(t.scheduleText(cron, localZone: 'Asia/Tokyo'), 'Every day at 02:00 · Asia/Tokyo');
    expect(t.scheduleText(cron, localZone: null), 'Every day at 02:00', reason: 'an older daemon does not say');
    expect(
      t.scheduleText(
        const ConfiguredTaskSchedule(cron: '0 2 * * *', timeZone: 'UTC'),
        localZone: 'Asia/Tokyo',
      ),
      'Every day at 02:00 · UTC',
    );
    expect(const ['0 * * * *', '0 9 * * 1-5', '5 2 1 * *', '0 9 * * 0', '0 9 * * 6', '*/5 * * * *'].map(t.cronText), [
      'Every hour', 'Weekdays at 09:00', 'First of the month at 02:05', 'Sundays at 09:00', 'Saturdays at 09:00', //
      'Every 5 min',
    ]);
  });

  test('times and sizes use their largest unit', () {
    String until(Duration time) => t.untilText(start.add(time), now: start);
    expect(
      const [
        Duration(minutes: -5), Duration(seconds: 40), Duration(minutes: 12, seconds: 9), Duration(hours: 3), //
        Duration(days: 1, hours: 5), Duration(days: 4),
      ].map(until),
      ['now', 'now', 'in 12 min', 'in 3 h', 'in 1 day', 'in 4 days'],
    );
    expect(
      const [
        Duration(seconds: 9), Duration(minutes: 30), Duration(minutes: 3, seconds: 12), Duration(hours: 2), //
        Duration(hours: 1, minutes: 30),
      ].map(t.runTime),
      ['9 s', '30 min', '3 min 12 s', '2 h', '1 h 30 min'],
    );
    expect(
      const [999, 12000, 1500, 34500000, 1800000000].map(t.fileSize),
      ['999 B', '12 KB', '1.5 KB', '35 MB', '1.8 GB'], //
    );
  });

  test('sums up a check', () {
    String sum(TaskRunRecordStatus state, List<TaskCheckResultTool> tools, {int? exitCode}) =>
        t.checkSummary(checkResult(state, tools: tools, exitCode: exitCode));
    const node = TaskCheckResultTool(command: 'node', state: TaskCheckResultToolState.found, version: 'v20');
    const pnpm = TaskCheckResultTool(command: 'pnpm', state: TaskCheckResultToolState.missing);
    const jq = TaskCheckResultTool(command: 'jq', state: TaskCheckResultToolState.unchecked);
    expect(sum(TaskRunRecordStatus.succeeded, const []), 'no tools named · the run succeeded');
    expect(sum(TaskRunRecordStatus.timedOut, const [node]), '1 tool found · the run timed out');
    expect(sum(TaskRunRecordStatus.cancelled, const [node, node]), 'all 2 tools found · the run was cancelled');
    expect(
      sum(TaskRunRecordStatus.failed, const [node, pnpm, jq]),
      'missing pnpm, 1 tool not probed · the run failed (exit ?)',
    );
    expect(sum(TaskRunRecordStatus.failed, const [pnpm], exitCode: 127), 'missing pnpm · the run failed (exit 127)');
    expect(sum(TaskRunRecordStatus.skipped, const [node]), endsWith('the run was skipped'));
    expect(sum(TaskRunRecordStatus.running, const [node]), endsWith('the run is still going'));
    expect(sum(TaskRunRecordStatus.missed, const [node]), endsWith('the run was missed'));
    expect(sum(const TaskRunRecordStatus('newer'), const [node]), endsWith('newer'));
    expect(
      [
        node,
        const TaskCheckResultTool(command: 'jq', state: TaskCheckResultToolState.found),
        pnpm,
        jq,
        const TaskCheckResultTool(command: 'x', state: TaskCheckResultToolState('newer')),
      ].map(t.toolText),
      [
        'found · v20', 'found', 'missing', 'unknown', 'newer', //
      ],
    );
  });

  test('gives the reason of a check where its summary does not', () {
    String? reason(TaskRunRecordReasonKind? kind) => t.checkReason(
      checkResult(
        TaskRunRecordStatus.failed,
        reason: kind == null ? null : TaskRunRecordReason(kind: kind, message: 'secrets not stored: T (t)'),
      ),
    );
    expect(reason(null), isNull);
    expect(reason(TaskRunRecordReasonKind.exited), isNull);
    expect(reason(TaskRunRecordReasonKind.timedOut), isNull);
    expect(reason(TaskRunRecordReasonKind.cancelled), isNull);
    expect(reason(TaskRunRecordReasonKind.failed), 'secrets not stored: T (t)');
  });

  test('names what a proposal replaced', () {
    expect(ProposedField.values.map(t.proposedField), [
      'Command', 'Isolation', 'Image', 'Profile', 'Network', 'Timeout', //
    ]);
  });

  testWidgets('days have a word near today, and badges a colour', (tester) async {
    await showWidget(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            for (final now in [start, DateTime(2026, 12, 10), DateTime(2026, 12, 12)])
              Text(context.dayAndTime(start, now: now)),
            for (final place in TaskListReplyTaskPlace.known) PlaceBadge(place),
            for (final state in [null, ...TaskRunRecordStatus.known])
              RunStateBadge(state == null ? null : fakeRun(id: 'r', task: 't', startedAt: start, status: state)),
            RunStateBadge(
              fakeRun(
                id: 'r',
                task: 't',
                startedAt: start,
                status: TaskRunRecordStatus.running,
                waitingFor: '2 instances are running',
              ),
            ),
          ],
        ),
      ),
    );
    for (final text in const ['Today 02:00', 'Yesterday 02:00', 'Wed, Dec 9 02:00', "Can't run", 'missed', 'waiting']) {
      expect(find.text(text), findsOneWidget);
    }
  });
}
