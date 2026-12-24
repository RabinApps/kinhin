import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/doctor_report.dart';
import 'package:kinhin_app/state/fleet_intents.dart';
import 'package:kinhin_app/ui/words/intents_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final _now = ReferenceDate.fromDateTime(DateTime(2026));

VmRecord _vm(VmPhase phase, {String? job, String? error}) =>
    VmRecord(id: 'vm-1', phase: phase, job: job, error: error, createdAt: _now, updatedAt: _now);

FleetStatus _status({
  bool running = true,
  bool paused = false,
  bool? autoResume,
  int? pollInterval,
  int queue = 0,
  int cap = 2,
  List<VmRecord> records = const [],
  String? error,
}) => FleetStatus(
  running: running,
  paused: paused,
  autoResume: autoResume,
  pollInterval: pollInterval,
  queueDepth: queue,
  capacityCap: cap,
  jobCapacity: cap,
  desired: 0,
  records: records,
  lastError: error,
  updatedAt: _now,
);

void main() {
  final t = AppLocale.en.buildSync();

  test('the status names the state, the VMs, the queue and the last error', () {
    expect(t.fleetSummary(_status(running: false, queue: 3)), 'The fleet is stopped.');
    expect(t.fleetSummary(_status(queue: 3)), 'The fleet is running. 0 of 2 VMs active. 3 jobs queued.');
    expect(t.fleetSummary(_status(queue: 1, cap: 0)), 'The fleet is running. 0 of 0 VMs active. 1 job queued.');
    expect(t.fleetSummary(_status(error: '')), endsWith('0 jobs queued.'));
    expect(
      t.fleetSummary(_status(paused: true, error: 'boom')),
      'The fleet is paused. 0 of 2 VMs active. 0 jobs queued. Last error: boom',
    );
    final records = [for (final phase in VmPhase.known) _vm(phase)];
    expect(t.fleetSummary(_status(records: records, cap: 8)), contains('6 of 8 VMs active.'));
  });

  test('a pause says how it ends by itself', () {
    expect(
      t.fleetSummary(_status(paused: true, autoResume: true)),
      contains('Auto-resume is on — it will release the fleet when the queue is empty.'),
    );
    expect(
      t.fleetSummary(_status(paused: true, autoResume: true, pollInterval: 20)),
      contains("Auto-resume is on — it re-checks the queue every 20s and resumes once it's empty."),
    );
    expect(t.fleetSummary(_status(autoResume: true)), isNot(contains('Auto-resume')));
  });

  test('pause and resume', () {
    expect(
      {
        for (final outcome in PauseOutcome.values)
          outcome: (t.pauseResult(outcome, paused: true), t.pauseResult(outcome, paused: false)),
      },
      {
        PauseOutcome.notRunning: (
          "The fleet isn't running, so there is nothing to pause.",
          "The fleet isn't running, so there is nothing to resume.",
        ),
        PauseOutcome.alreadyThere: ('The fleet is already paused.', "The fleet isn't paused."),
        PauseOutcome.done: ('Paused. Running jobs finish, but no new VMs will start.', 'Resumed.'),
      },
    );
  });

  test('start and stop', () {
    expect(
      {
        for (final outcome in StartStopOutcome.values)
          outcome: (t.startStopResult(outcome, running: true), t.startStopResult(outcome, running: false)),
      },
      {
        StartStopOutcome.alreadyThere: ('The fleet is already running.', 'The fleet is already stopped.'),
        StartStopOutcome.done: ('Started. Queued jobs can begin.', 'Stopped. No new VMs will start.'),
        StartStopOutcome.uncertain: (
          'The start is in progress — check the fleet status in a moment.',
          'The stop is in progress — check the fleet status in a moment.',
        ),
      },
    );
  });

  test('a deleted VM says how the pause ends', () {
    String result(DeleteOutcome outcome) => t.deleteResult('vm-1', outcome);
    expect(result(const DeleteNotFound()), 'No VM named vm-1 is in the fleet.');
    expect(result(const DeleteUncertain()), 'Deleting vm-1 is in progress — check the fleet status in a moment.');
    expect(result(const DeleteUncertain(pausedFirst: true)), endsWith('in a moment. ${t.intents.vm.stillPaused}'));
    expect(result(const Deleted(autoResume: true)), 'Deleted VM vm-1.');
    expect(
      result(const Deleted(pausedFirst: true, autoResume: true)),
      'Deleted VM vm-1. The fleet is paused; auto-resume will release it when the queue is empty.',
    );
    expect(
      result(const Deleted(pausedFirst: true)),
      "Deleted VM vm-1. The fleet is paused, so it won't be recreated until you resume.",
    );
  });

  test('a diagnosis names the phase, the job and the error', () {
    expect(t.diagnosis('vm-1', null), 'No VM named vm-1 is in the fleet.');
    expect(
      t.diagnosis('vm-1', _vm(VmPhase.failed, job: 'build', error: 'tart run timed out')),
      'VM vm-1 failed. Its last job was build. Last error: tart run timed out.',
    );
    expect(
      t.diagnosis('vm-1', _vm(VmPhase.busy, job: 'deploy')),
      'VM vm-1 is running a job. It is working on job deploy.',
    );
    expect(
      [
        for (final phase in [...VmPhase.known, const VmPhase('dozing')])
          t.diagnosis('vm-1', _vm(phase, job: '', error: '')),
      ],
      [
        'VM vm-1 is still cloning.',
        'VM vm-1 is booting.',
        'VM vm-1 is registering.',
        'VM vm-1 is warm and waiting to be claimed for a job.',
        'VM vm-1 is ready and waiting for a job.',
        'VM vm-1 is running a job.',
        'VM vm-1 is being deleted.',
        'VM vm-1 failed.',
        'VM vm-1: dozing.',
      ],
    );
  });

  test('auto-resume', () {
    expect(t.autoResumeResult(on: true, changed: false), 'Auto-resume is already on.');
    expect(t.autoResumeResult(on: false, changed: false), 'Auto-resume is already off.');
    expect(
      t.autoResumeResult(on: true, changed: true),
      'Auto-resume is on. A paused fleet releases itself once the queue is empty.',
    );
    expect(
      t.autoResumeResult(on: false, changed: true),
      'Auto-resume is off. A pause holds until you resume the fleet.',
    );
  });

  test('the checks name the first thing that is missing', () {
    const good = DoctorReplyCheck(id: 'x', title: 'Arch', ok: true, detail: 'arm64');
    const bad = DoctorReplyCheck(id: 'x', title: 'Tart', ok: false, detail: 'not found');
    String summary(List<DoctorReplyCheck> checks, {bool ready = false, List<String> notChecked = const []}) =>
        t.doctorSummary(
          DoctorReport(
            DoctorReply.fromJson({
              ...jsonDecode(jsonEncode(demoReply)) as Map<String, Object?>,
              'ready': ready,
              'checks': [for (final check in checks) check.toJson()],
              'notChecked': notChecked,
            }),
          ),
        );
    expect(summary([good], ready: true), 'Everything looks good.');
    expect(
      summary([good], ready: true, notChecked: ['security']),
      'Everything that was checked looks good. Open Diagnostics to see what this daemon does not check.',
    );
    expect(summary([bad], notChecked: ['security']), 'Tart: not found');
    expect(summary([good]), "kinhin isn't fully ready. Open Diagnostics for details.");
    expect(summary([good, bad]), 'Tart: not found');
    expect(summary([bad, bad]), 'Tart: not found (and 1 more)');
  });

  test('every failure is a sentence', () {
    expect(t.intentRefused(IntentRefusal.notSetUp), "kinhin isn't set up yet. Open kinhin to finish setup.");
    expect(t.intentRefused(IntentRefusal.busy), 'The fleet is already starting or stopping. Try again in a moment.');
    expect(t.intentFailure(const DaemonNotRunning()), "Fleet not responding — the daemon isn't running");
    expect(t.intentFailure(const DaemonTimedOut(Duration(seconds: 60))), 'Fleet not responding — no answer within 60s');
    expect(t.intentFailure(const DaemonRefused('no such VM')), 'no such VM');
    expect(t.intentFailure(const DaemonTooOld()), 'This action needs a newer daemon. Update the daemon to use it.');
    expect(t.intentFailure(const ConfigChanged()), startsWith('config.yaml changed in the meantime.'));
  });
}
