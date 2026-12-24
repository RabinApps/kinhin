import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/runtimes/capacity_draft.dart';
import '../rpc/rpc_failure.dart';
import '../schema/config_file.dart';
import '../schema/doctor_report.dart';
import 'config_controller.dart';
import 'edit_when_idle.dart';
import 'fleet_controller.dart';
import 'health_controller.dart';
import 'host_controller.dart';

/// Why a request from outside the window was not carried out, when the daemon has no part in it.
enum IntentRefusal implements Exception {
  /// Setup is not finished, so there is no fleet.
  notSetUp,

  /// The fleet is starting or stopping.
  busy,
}

/// What came of a request to pause or resume.
enum PauseOutcome {
  /// The fleet does not run.
  notRunning,

  /// It was in that state already.
  alreadyThere,

  /// The daemon did it.
  done,
}

/// What came of a request to start or stop.
enum StartStopOutcome {
  /// The fleet was in that state already.
  alreadyThere,

  /// The daemon did it, and its status says so.
  done,

  /// The daemon took the request, and its status does not show it yet.
  uncertain,
}

/// What came of a request to delete an instance.
sealed class DeleteOutcome {
  const DeleteOutcome();
}

/// There is no such instance, so nothing was done.
final class DeleteNotFound extends DeleteOutcome {
  /// Creates the outcome.
  const DeleteNotFound();
}

/// It is gone.
final class Deleted extends DeleteOutcome {
  /// Creates the outcome.
  const Deleted({this.pausedFirst = false, this.autoResume = false});

  /// Whether the fleet was paused for it, and still is.
  final bool pausedFirst;

  /// Whether that pause ends by itself.
  final bool autoResume;
}

/// The daemon took the request, and still lists the instance.
final class DeleteUncertain extends DeleteOutcome {
  /// Creates the outcome.
  const DeleteUncertain({this.pausedFirst = false});

  /// Whether the fleet was paused for it, and still is.
  final bool pausedFirst;
}

/// The instance could not be deleted, and the pause that was made for it stays.
final class DeleteFailedPaused implements Exception {
  /// Creates the failure.
  const DeleteFailedPaused(this.reason);

  /// Why it was not deleted.
  final RpcFailure reason;
}

/// What the Shortcuts and Siri actions of macOS do. It goes through the app's own controllers, so the window, the menus
/// and the tray follow. Every request may come before anything was asked of the daemon, so each one asks first.
///
/// Every method throws an [IntentRefusal] or an [RpcFailure], and [delete] also a [DeleteFailedPaused].
final class FleetIntents {
  /// Creates the actions on the app's controllers.
  const FleetIntents({required this._fleet, required this._host, required this._config, required this._health});

  final FleetController _fleet;
  final HostController _host;
  final ConfigController _config;
  final HealthController _health;

  /// The fleet right now.
  Future<FleetStatus> status() async {
    await _requireSetup();
    return _fleet.look();
  }

  /// Starts or stops the fleet, unless it is there already.
  Future<StartStopOutcome> setRunning({required bool running}) async {
    await _whenIdle();
    if ((await status()).running == running) return StartStopOutcome.alreadyThere;
    await _act(running ? _fleet.start : _fleet.stop);
    return (await status()).running == running ? StartStopOutcome.done : StartStopOutcome.uncertain;
  }

  /// Pauses the fleet or ends its pause, unless there is nothing to do.
  Future<PauseOutcome> setPaused({required bool paused}) async {
    await _whenIdle();
    final before = await status();
    if (!before.running) return PauseOutcome.notRunning;
    if (before.paused == paused) return PauseOutcome.alreadyThere;
    await _act(paused ? _fleet.pause : _fleet.resume);
    return PauseOutcome.done;
  }

  /// Deletes the instance [id]. With [pauseFirst] a fleet that takes jobs is paused before, or it would make a new one
  /// at once; when that fails, nothing is deleted.
  Future<DeleteOutcome> delete(String id, {required bool pauseFirst}) async {
    await _whenIdle();
    final before = await status();
    // An unknown one must not pause the fleet.
    if (!_lists(before, id)) return const DeleteNotFound();
    final pauses = pauseFirst && before.running && !before.paused;
    if (pauses) await _act(_fleet.pause);
    try {
      await _act(() => _fleet.deleteInstance(id));
    } on RpcFailure catch (failure) {
      if (pauses) throw DeleteFailedPaused(failure);
      rethrow;
    }
    final after = await status();
    if (_lists(after, id)) return DeleteUncertain(pausedFirst: pauses);
    return Deleted(pausedFirst: pauses, autoResume: after.autoResume ?? false);
  }

  /// Turns auto-resume on or off in `config.yaml`. False when it was so already.
  Future<bool> setAutoResume({required bool on}) async {
    await _requireSetup();
    // An answer that a newer question overtook is not in the controller.
    do {
      await _config.look();
    } while (_config.value == null);
    bool? before;
    await editWhenIdle(_config, (config) {
      before = CapacityValues(config).flag(CapacitySwitch.autoResume);
      return [
        if (before != on) SetValues({CapacitySwitch.autoResume.key: on}),
      ];
    });
    if (before == null) {
      // The file does not load, or the daemon cannot say what is in it.
      final problem = _config.value!.problem;
      throw problem == null ? const DaemonTooOld() : DaemonRefused(problem);
    }
    return before != on;
  }

  /// Checks the machine. This works before setup is finished, too.
  Future<DoctorReport> doctor() => _health.look();

  static bool _lists(FleetStatus status, String id) => status.records.any((record) => record.id == id);

  /// Setup may have ended since the last look. A daemon that cannot say it is taken to be set up.
  Future<void> _requireSetup() async {
    if (_host.value?.setupComplete ?? false) return;
    await _host.refresh();
    if (_host.value?.setupComplete == false) throw IntentRefusal.notSetUp;
  }

  /// Runs [action] once no other is under way, because the controller ignores a second one and it would look done.
  Future<void> _act(Future<void> Function() action) async {
    // Looked at again after the wait: another one may have been quicker.
    while (_fleet.pending != null) {
      await _whenIdle();
    }
    await action();
  }

  /// What the fleet is like while an action changes it says nothing about how it will be. A start or stop takes long, so
  /// that one is not waited for.
  Future<void> _whenIdle() async {
    while (_fleet.pending != null) {
      if (_fleet.pending case FleetAction.start || FleetAction.stop) throw IntentRefusal.busy;
      await _fleet.nextChange();
    }
  }
}
