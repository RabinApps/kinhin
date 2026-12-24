import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/healing_overview.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

HealingEvent _event(
  String id,
  HealingEventOutcome outcome, {
  HealingEventSource source = HealingEventSource.playbook,
}) => HealingEvent(
  id: id,
  outcome: outcome,
  detail: id,
  signal: HealingSignal(kind: HealingSignalKind.diskPressure, detail: id),
  source: source,
  explanation: 'because',
  createdAt: const ReferenceDate(0),
  updatedAt: const ReferenceDate(0),
);

HealingOverview _overview(List<HealingEvent> events) =>
    HealingOverview(HealingSnapshot(enabled: true, automatic: true, events: events));

void main() {
  test('sorts the events by what the user has to do', () {
    final overview = _overview([
      _event('a', HealingEventOutcome.succeeded),
      _event('b', HealingEventOutcome.pending),
      _event('c', HealingEventOutcome.surfaced),
      _event('d', HealingEventOutcome.running),
      _event('e', HealingEventOutcome.dismissed),
      _event('f', const HealingEventOutcome('new')),
    ]);
    List<String> ids(List<HealingEvent> events) => [for (final event in events) event.id];
    expect(ids(overview.pending), ['b']);
    expect(ids(overview.surfaced), ['c']);
    expect(ids(overview.running), ['d']);
    expect(ids(overview.history), ['a', 'e', 'f']);
    expect(overview.isQuiet, isFalse);
    expect(_overview([]).isQuiet, isTrue);
  });

  test('the history is short', () {
    final overview = _overview([for (var i = 0; i < 30; i++) _event('$i', HealingEventOutcome.succeeded)]);
    expect(overview.history, hasLength(HealingOverview.historyLimit));
  });

  test('only the advisor has a reason worth showing', () {
    expect(_event('a', HealingEventOutcome.pending).reasoning, isNull);
    expect(_event('a', HealingEventOutcome.pending, source: HealingEventSource.advisor).reasoning, 'because');
  });
}
