import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../desktop/updater.dart';
import '../../state/app_log.dart';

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
  const UpdateAvailable(this.version);

  /// Its version.
  final String version;
}

/// The last check did not work.
final class UpdateFailed extends UpdateState {
  /// Creates the state.
  const UpdateFailed(this.reason);

  /// Why, in the system's words.
  final String reason;
}

/// Follows the updater, for Settings, the navigation and the tray. The updater does the work and has its own windows.
final class UpdateController extends ChangeNotifier {
  /// Creates the controller and starts the checks of [_updater]. Without one the app cannot update itself.
  UpdateController(this._updater, {this._log}) {
    final updater = _updater;
    if (updater == null) return;
    updater.listen(onFound: _found, onNone: () => _found(null), onFinished: _finished);
    unawaited(_start(updater));
  }

  final Updater? _updater;
  final AppLog? _log;
  UpdateState _state = const NoUpdater();
  String? _pendingVersion;
  bool _isAsking = false;
  bool _disposed = false;

  /// Where things stand.
  UpdateState get state => _state;

  /// Whether this copy can update itself.
  bool get canUpdate => _state is! NoUpdater;

  /// The release that was found and is not installed yet. A check that fails does not forget it.
  String? get pendingVersion => _pendingVersion;

  Future<void> _start(Updater updater) async {
    final start = await updater.start();
    // Its first check may have ended before this answer came.
    if (start.canUpdate && !canUpdate) _show(UpdateIdle(lastChecked: start.lastChecked));
  }

  /// Checks now. The updater's own window offers to install what it finds, also when it is known already.
  Future<void> check() async {
    if (!canUpdate || _isAsking) return;
    final before = _state;
    var hasStarted = false;
    _isAsking = true;
    // Before the answer, because the check may end before it comes.
    _show(const UpdateChecking());
    try {
      hasStarted = await _updater!.check();
    } finally {
      _isAsking = false;
      // Nothing will be told about a check that did not start.
      if (!hasStarted && _state is UpdateChecking) _show(before);
    }
  }

  void _found(String? version) {
    _pendingVersion = version;
    _notify();
  }

  void _finished({String? failure, DateTime? lastChecked}) {
    if (failure != null) _log?.error('app', 'update check failed: $failure');
    _show(switch ((failure, _pendingVersion)) {
      (final reason?, _) => UpdateFailed(reason),
      (_, final version?) => UpdateAvailable(version),
      _ => UpToDate(lastChecked: lastChecked),
    });
  }

  void _show(UpdateState state) {
    _state = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
