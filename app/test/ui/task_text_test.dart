import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/ui/pages/tasks/task_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

void main() {
  late Translations t;
  setUp(() => t = AppLocale.en.buildSync());
  final start = DateTime(2026, 12, 9, 2);
  TaskRun run(TaskRunState state, {int? exitCode, TaskRunReason? reason}) => TaskRun(
    id: '1',
    task: 'a',
    trigger: TaskTrigger.manual,
    startedAt: start,
    state: state,
    exitCode: exitCode,
    reason: reason,
  );

  test('every place, mode, state and trigger has its word', () {
    expect(TaskPlace.values.map(t.placeWord), [
      'VM', 'Docker', 'Sandbox user', 'Sandbox (you)', 'Unisolated', "Can't run", //
    ]);
    expect(TaskMode.values.map(t.modeWord), ['VM', 'Docker', 'Sandboxed', 'None']);
    expect([null, ...TaskRunState.values].map(t.runStateWord), [
      'never run', 'running', 'succeeded', 'failed', 'timed out', 'cancelled', 'skipped', 'missed', //
    ]);
    expect(TaskTrigger.values.map(t.triggerWord), ['schedule', 'manual', 'missed → run once', 'check']);
    expect(
      [ConfigTaskConcurrency.forbid, ConfigTaskConcurrency.queue, ConfigTaskConcurrency.allow].map(t.overlapText),
      ['Skip the new run', 'Queue the new run', 'Run both'],
    );
    expect([ConfigTaskMissed.skip, ConfigTaskMissed.runOnce].map(t.missedText), ['Skip it', 'Run once on wake']);
    expect(t.overlapText(const ConfigTaskConcurrency('newer')), 'newer');
    expect(t.missedText(const ConfigTaskMissed('newer')), 'newer');
  });

  test('says why a run did not succeed', () {
    final reasons = [
      const RunExited(2),
      const RunTimedOut(Duration(minutes: 30)),
      for (final reason in [RunInterrupted.new, RunOverlapped.new, RunQueueFull.new]) reason(),
      RunsMissed(1, since: start),
      RunsMissed(3, since: start),
      ...['no image'].map(RunFailed.new),
    ];
    expect(reasons.map(t.runReason), [
      'exited with code 2',
      'exceeded the 30 min timeout and was stopped',
      'interrupted: the process running it ended',
      'skipped: an earlier run is still going (concurrency: forbid)',
      'skipped: the queue of waiting runs is full',
      'missed 1 scheduled run since 2026-12-09 02:00 while kinhin was not running',
      'missed 3 scheduled runs since 2026-12-09 02:00 while kinhin was not running',
      'no image',
    ]);
    expect(t.runMessage(run(TaskRunState.cancelled)), 'cancelled');
    expect(
      [run(TaskRunState.timedOut), run(TaskRunState.failed, exitCode: 7), run(TaskRunState.running)].map(t.exitText),
      ['timeout', '7', '—'],
    );
  });

  test('says when a task runs', () {
    expect(t.scheduleText(null), 'Run by hand');
    expect(t.scheduleText(const IntervalSchedule('6h')), 'Every 6h');
    expect(t.scheduleText(const CronSchedule('0 2 * * *', timeZone: 'UTC')), 'Every day at 02:00 · UTC');
    expect(const ['0 * * * *', '0 9 * * 1-5', '5 2 1 * *', '0 9 * * 0', '0 9 * * 6', '*/5 * * * *'].map(t.cronText), [
      'Every hour', 'Weekdays at 09:00', 'First of the month at 02:05', 'Sundays at 09:00', 'Saturdays at 09:00', //
      '*/5 * * * *',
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
    String sum(TaskRunState state, List<CheckedTool> tools, {int? exitCode}) =>
        t.checkSummary(TaskCheckReport(checkedAt: start, tools: tools, runState: state, exitCode: exitCode));
    const node = CheckedTool('node', ToolState.found, version: 'v20');
    const pnpm = CheckedTool('pnpm', ToolState.missing);
    const jq = CheckedTool('jq', ToolState.unknown);
    expect(sum(TaskRunState.succeeded, const []), 'no tools named · the run succeeded');
    expect(sum(TaskRunState.timedOut, const [node]), '1 tool found · the run timed out');
    expect(sum(TaskRunState.cancelled, const [node, node]), 'all 2 tools found · the run was cancelled');
    expect(
      sum(TaskRunState.failed, const [node, pnpm, jq]),
      'missing pnpm, 1 tool not probed · the run failed (exit ?)',
    );
    expect(sum(TaskRunState.failed, const [pnpm], exitCode: 127), 'missing pnpm · the run failed (exit 127)');
    expect(sum(TaskRunState.skipped, const [node]), endsWith('the run was skipped'));
    expect(sum(TaskRunState.running, const [node]), endsWith('the run is still going'));
    expect(sum(TaskRunState.missed, const [node]), endsWith('the run was missed'));
    expect([node, const CheckedTool('jq', ToolState.found), pnpm, jq].map(t.toolText), [
      'found · v20', 'found', 'missing', 'unknown', //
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
            for (final place in TaskPlace.values) PlaceBadge(place),
            for (final state in [null, ...TaskRunState.values]) RunStateBadge(state),
          ],
        ),
      ),
    );
    for (final text in const ['Today 02:00', 'Yesterday 02:00', 'Wed, Dec 9 02:00', "Can't run", 'missed']) {
      expect(find.text(text), findsOneWidget);
    }
  });
}
