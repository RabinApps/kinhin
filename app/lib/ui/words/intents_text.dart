import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../schema/doctor_report.dart';
import '../../state/fleet_intents.dart';
import 'common_words.dart';

/// What the Shortcuts and Siri actions say. It follows `FleetSummary` of the SwiftUI app: whole sentences, so that a
/// translation can order its words freely, and never a secret.
extension IntentsText on Translations {
  /// How the fleet is.
  String fleetSummary(FleetStatus status) {
    final t = intents.status;
    if (!status.running) return t.stopped;
    final active = status.records.where((record) => _isActive(record.phase)).length;
    return [
      if (status.paused) t.paused else t.running,
      if (status case FleetStatus(paused: true, autoResume: true, :final pollInterval))
        pollInterval == null ? t.autoResume : t.autoResumeCadence(seconds: pollInterval),
      t.active(active: active, capacity: status.capacityCap),
      t.queued(n: status.queueDepth),
      if (status.lastError case final error? when error.isNotEmpty) t.lastError(error: error),
    ].join(' ');
  }

  /// What came of a request to pause, or with [paused] false to resume.
  String pauseResult(PauseOutcome outcome, {required bool paused}) => switch (outcome) {
    PauseOutcome.notRunning => paused ? intents.pause.notRunning : intents.resume.notRunning,
    PauseOutcome.alreadyThere => paused ? intents.pause.already : intents.resume.already,
    PauseOutcome.done => paused ? intents.pause.done : intents.resume.done,
  };

  /// What came of a request to start, or with [running] false to stop.
  String startStopResult(StartStopOutcome outcome, {required bool running}) => switch (outcome) {
    StartStopOutcome.alreadyThere => running ? intents.start.already : intents.stop.already,
    StartStopOutcome.done => running ? intents.start.done : intents.stop.done,
    StartStopOutcome.uncertain => running ? intents.start.uncertain : intents.stop.uncertain,
  };

  /// What came of a request to delete the instance [id]. A pause that stays says how it ends.
  String deleteResult(String id, DeleteOutcome outcome) => switch (outcome) {
    DeleteNotFound() => intents.vm.unknown(id: id),
    DeleteUncertain(pausedFirst: false) => intents.vm.deleting(id: id),
    DeleteUncertain() => '${intents.vm.deleting(id: id)} ${intents.vm.stillPaused}',
    Deleted(pausedFirst: false) => intents.vm.deleted(id: id),
    Deleted(autoResume: true) => intents.vm.deletedAutoResume(id: id),
    Deleted() => intents.vm.deletedPaused(id: id),
  };

  /// How the instance [id] is: its phase, its job and its last error. [record] is null when the fleet has no such one.
  String diagnosis(String id, VmRecord? record) {
    if (record == null) return intents.vm.unknown(id: id);
    final t = intents.diagnosis;
    return [
      switch (record.phase) {
        VmPhase.cloning => t.cloning(id: id),
        VmPhase.booting => t.booting(id: id),
        VmPhase.registering => t.registering(id: id),
        VmPhase.warm => t.warm(id: id),
        VmPhase.ready => t.ready(id: id),
        VmPhase.busy => t.busy(id: id),
        VmPhase.deleting => t.deleting(id: id),
        VmPhase.failed => t.failed(id: id),
        final other => t.unknownPhase(id: id, phase: other.raw),
      },
      if (record.job case final job? when job.isNotEmpty)
        record.phase == VmPhase.busy ? t.job(job: job) : t.lastJob(job: job),
      if (record.error case final error? when error.isNotEmpty) t.lastError(error: error),
    ].join(' ');
  }

  /// What came of turning auto-resume [on] or off. [changed] is false when it was so already.
  String autoResumeResult({required bool on, required bool changed}) => switch ((changed, on)) {
    (false, true) => intents.autoResume.alreadyOn,
    (false, false) => intents.autoResume.alreadyOff,
    (true, true) => intents.autoResume.on,
    (true, false) => intents.autoResume.off,
  };

  /// The first thing that is missing, and how many more there are.
  String doctorSummary(DoctorReport report) {
    final t = intents.doctor;
    final DoctorReply(:ready, :checks, :notChecked) = report.reply;
    if (ready) return notChecked.isEmpty ? t.ready : t.readyInPart;
    return switch ([
      for (final item in checks)
        if (!item.ok) item,
    ]) {
      [] => t.notReady,
      [final only] => t.problem(title: only.title, detail: only.detail),
      [final first, ...final more] => t.problems(title: first.title, detail: first.detail, more: more.length),
    };
  }

  /// Why the app did not do it.
  String intentRefused(IntentRefusal refusal) => switch (refusal) {
    IntentRefusal.notSetUp => intents.failed.notSetUp,
    IntentRefusal.busy => intents.failed.busy,
  };

  /// Why the daemon did not do it, as a sentence of its own.
  String intentFailure(RpcFailure failure) => switch (failure) {
    DaemonTooOld() => intents.failed.tooOld,
    DaemonRefused() || ConfigChanged() => failureReason(failure),
    _ => shell.notResponding(reason: failureReason(failure)),
  };

  /// Whether an instance in this phase takes up room, as the daemon counts it.
  static bool _isActive(VmPhase phase) => phase != VmPhase.deleting && phase != VmPhase.failed;
}
