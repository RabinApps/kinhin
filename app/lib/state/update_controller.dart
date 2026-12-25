import 'package:flutter/foundation.dart';

import '../rpc/rpc_failure.dart';
import '../schema/app_update.dart';

/// Where the updates of the app stand.
sealed class UpdateState {
  const UpdateState();
}

/// This copy does not update itself.
final class NoUpdater extends UpdateState {
  /// Creates the state.
  const NoUpdater();
}

/// No check in this run yet.
final class UpdateIdle extends UpdateState {
  /// Creates the state.
  const UpdateIdle({this.lastChecked});

  /// When an earlier run checked last; null when none did.
  final DateTime? lastChecked;
}

/// The user asked for a check, and it has not ended.
final class UpdateChecking extends UpdateState {
  /// Creates the state.
  const UpdateChecking();
}

/// There is nothing newer.
final class UpToDate extends UpdateState {
  /// Creates the state.
  const UpToDate({this.lastChecked});

  /// When that was found out.
  final DateTime? lastChecked;
}

/// A newer release waits to be installed.
final class UpdateAvailable extends UpdateState {
  /// Creates the state.
  const UpdateAvailable(this.version, {this.canInstall = true, this.command, this.needsDownload = false, this.problem});

  /// Its version.
  final String version;

  /// Whether the app can have it installed.
  final bool canInstall;

  /// What the user types to install it where the app cannot; null when nobody knows.
  final String? command;

  /// Whether the user has to download the file that the [command] names first.
  final bool needsDownload;

  /// Why the last try to install it did not work; [CliStopped] when the user stopped it.
  final RpcFailure? problem;
}

/// A newer release is being installed.
final class UpdateInstalling extends UpdateState {
  /// Creates the state.
  const UpdateInstalling(this.version, {this.step = UpdateStep.download, this.fraction, this.isStopping = false});

  /// Its version.
  final String version;

  /// What is being done.
  final UpdateStep step;

  /// How much of the [step] is done, from 0 to 1; null when that is not known.
  final double? fraction;

  /// Whether the user asked to stop, and it has not ended yet.
  final bool isStopping;

  /// Whether it can still be stopped, and leave everything as it was.
  bool get canStop => !isStopping && (step == UpdateStep.download || step == UpdateStep.verify);
}

/// Another version is installed than the one that runs. It is used once the app is started again.
final class UpdateInstalled extends UpdateState {
  /// Creates the state.
  const UpdateInstalled(this.version, {this.daemonProblem});

  /// The version that is installed.
  final String version;

  /// Why the daemon still is the old version; null when it is not, or when nobody had to restart it.
  final String? daemonProblem;
}

/// The last check did not work.
final class UpdateFailed extends UpdateState {
  /// Creates the state.
  const UpdateFailed(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// Follows the updates of the app, for Settings, the navigation, the tray and the notifications. How a release gets here
/// depends on the system: see the classes that extend this.
abstract class UpdateController extends ChangeNotifier {
  /// Where things stand.
  UpdateState get state;

  /// The release that was found and is not installed yet. A check that fails does not forget it.
  String? get pendingVersion;

  /// Whether the updater has windows of its own, which say what it found and install it. Without them Settings does.
  bool get hasOwnWindows;

  /// Whether this copy can look for updates.
  bool get canUpdate => state is! NoUpdater;

  /// Whether a newer version is being put in place of the one that runs, or is there and waits for a restart. The daemon
  /// can be the newer one by then, which is no fault to repair.
  bool get isReplacing => state is UpdateInstalling || state is UpdateInstalled;

  /// Checks now, because the user asked for it.
  Future<void> check();
}
