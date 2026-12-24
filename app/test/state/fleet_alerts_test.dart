import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/fleet_alerts.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A status with the repairs [events], the newest first.
FleetStatus _status({String? error, List<(String, HealingEventOutcome)>? events}) {
  const never = ReferenceDate(0);
  return FleetStatus(
    running: true,
    paused: false,
    autoResume: true,
    queueDepth: 0,
    desired: 0,
    capacityCap: 1,
    jobCapacity: 1,
    records: const [],
    updatedAt: never,
    lastError: error,
    healing: events == null
        ? null
        : HealingSnapshot(
            enabled: true,
            automatic: true,
            events: [
              for (final (id, outcome) in events)
                HealingEvent(
                  id: id,
                  outcome: outcome,
                  detail: 'fixed $id',
                  signal: const HealingSignal(kind: HealingSignalKind.diskPressure, detail: 'disk full'),
                  source: HealingEventSource.playbook,
                  createdAt: never,
                  updatedAt: never,
                ),
            ],
          ),
  );
}

void main() {
  const running = HealingEventOutcome.running;
  const succeeded = HealingEventOutcome.succeeded;
  late FleetAlerts alerts;
  setUp(() => alerts = FleetAlerts());

  /// What is new, in a form that is easy to compare.
  List<String> observe({FleetStatus? status, RpcFailure? failure}) => [
    for (final alert in alerts.observe(status: status, failure: failure))
      switch (alert) {
        FleetNeedsAttention(:final error, :final isRejectedToken) => '${isRejectedToken ? 'token' : 'error'}: $error',
        FleetNotResponding(:final failure) => '$failure',
        FleetFixedProblem(:final detail) => detail,
      },
  ];

  test('tells a new error once, and again after it was gone', () {
    expect(observe(status: _status(error: 'HTTP 401')), ['token: HTTP 401']);
    expect(observe(status: _status(error: 'HTTP 401')), isEmpty);
    expect(observe(status: _status(error: 'disk full')), ['error: disk full']);
    expect(observe(status: _status()), isEmpty);
    expect(observe(status: _status(error: 'disk full')), ['error: disk full']);
  });

  test('an error that outlasts an outage is not new', () {
    observe(status: _status(error: 'disk full'));
    observe(failure: const DaemonNotRunning());
    expect(observe(status: _status(error: 'disk full')), isEmpty);
  });

  test('tells that the fleet stopped answering once for each outage', () {
    expect(observe(), isEmpty);
    expect(observe(failure: const DaemonNotRunning()), isEmpty, reason: 'it was never seen to answer');
    observe(status: _status());
    expect(observe(failure: const DaemonTimedOut(Duration(seconds: 5))), ['DaemonTimedOut after 5s']);
    expect(observe(failure: const DaemonNotRunning()), isEmpty);
    observe(status: _status());
    expect(observe(failure: const DaemonNotRunning()), ['DaemonNotRunning']);
  });

  test('a failure counts, whatever the last status was', () {
    observe(status: _status());
    expect(
      observe(
        status: _status(error: 'old'),
        failure: const DaemonNotRunning(),
      ),
      ['DaemonNotRunning'],
    );
  });

  test('tells a repair when it has succeeded', () {
    expect(observe(status: _status(events: [('1', running)])), isEmpty);
    expect(observe(status: _status(events: [('1', succeeded)])), ['fixed 1']);
    expect(observe(status: _status(events: [('1', succeeded)])), isEmpty);
  });

  test('repairs from before are history, also when an older daemon answered first', () {
    observe(status: _status());
    expect(observe(status: _status(events: [('2', succeeded), ('1', succeeded)])), isEmpty);
    expect(observe(status: _status(events: [('4', succeeded), ('3', succeeded), ('2', succeeded)])), [
      'fixed 3',
      'fixed 4',
    ], reason: 'the oldest first');
  });

  test('an outage does not repeat the repairs', () {
    observe(status: _status(events: const []));
    observe(status: _status(events: [('1', succeeded)]));
    observe(failure: const DaemonNotRunning());
    expect(observe(status: _status(events: [('1', succeeded)])), isEmpty);
  });

  test('a repair that did not work is not told', () {
    observe(status: _status(events: const []));
    expect(
      observe(status: _status(events: [('2', HealingEventOutcome.failed), ('1', HealingEventOutcome.dismissed)])),
      isEmpty,
    );
  });

  test('an error comes before the repairs of the same answer', () {
    observe(status: _status(events: const []));
    expect(
      observe(
        status: _status(error: 'disk full', events: [('1', succeeded)]),
      ),
      ['error: disk full', 'fixed 1'],
    );
  });
}
