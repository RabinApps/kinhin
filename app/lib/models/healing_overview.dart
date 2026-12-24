import 'package:kinhin_schema/kinhin_schema.dart';

/// The healing events by what the user has to do with them. The newest is first in each list.
final class HealingOverview {
  /// Sorts the events of [snapshot].
  HealingOverview(this.snapshot)
    : pending = _with(snapshot, HealingEventOutcome.pending),
      surfaced = _with(snapshot, HealingEventOutcome.surfaced),
      running = _with(snapshot, HealingEventOutcome.running),
      history = [
        for (final event in snapshot.events)
          if (!_open.contains(event.outcome)) event,
      ].take(historyLimit).toList();

  /// How many closed events [history] has.
  static const historyLimit = 10;

  static const _open = {HealingEventOutcome.pending, HealingEventOutcome.surfaced, HealingEventOutcome.running};

  static List<HealingEvent> _with(HealingSnapshot snapshot, HealingEventOutcome outcome) => [
    for (final event in snapshot.events)
      if (event.outcome == outcome) event,
  ];

  /// What the daemon said.
  final HealingSnapshot snapshot;

  /// Fixes that wait for approval.
  final List<HealingEvent> pending;

  /// Problems that only the user can fix.
  final List<HealingEvent> surfaced;

  /// Fixes under way.
  final List<HealingEvent> running;

  /// The last closed events.
  final List<HealingEvent> history;

  /// Whether nothing ever happened.
  bool get isQuiet => snapshot.events.isEmpty;
}

/// Why the advisor chose the fix. An explanation of a rule is not worth showing.
extension AdvisorReasoning on HealingEvent {
  /// The advisor's sentence; null for a rule.
  String? get reasoning => source == HealingEventSource.advisor ? explanation : null;
}
