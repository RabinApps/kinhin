import 'dart:async';

import '../../desktop/updater.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/app_log.dart';
import '../../state/update_controller.dart';

/// Follows the updater that the system has: Sparkle on macOS. It does the work and has its own windows.
final class NativeUpdates extends UpdateController {
  /// Creates the controller and starts the checks of [_updater]. Without one the app cannot update itself.
  NativeUpdates(this._updater, {this._log}) {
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

  @override
  UpdateState get state => _state;

  @override
  String? get pendingVersion => _pendingVersion;

  @override
  bool get hasOwnWindows => true;

  Future<void> _start(Updater updater) async {
    final start = await updater.start();
    // Its first check may have ended before this answer came.
    if (start.canUpdate && !canUpdate) _show(UpdateIdle(lastChecked: start.lastChecked));
  }

  /// The updater's own window offers to install what it finds, also when it is known already.
  @override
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
      (final reason?, _) => UpdateFailed(DaemonRefused(reason)),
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
