import 'dart:async';

import '../client/update_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/app_update.dart';
import 'app_log.dart';
import 'app_preferences.dart';
import 'update_controller.dart';

/// The updates on Linux and Windows, where no updater of the system does the work: this checks once a day, like Sparkle
/// on macOS, and installs a release when the user says so.
final class CommandUpdates extends UpdateController {
  /// Creates the controller of the app of [_version] and starts its daily checks. Without the CLI, and without a version
  /// that could be compared, there is nothing to check.
  CommandUpdates(this._client, this._preferences, {required this._version, this._log, DateTime Function()? now})
    : _now = now ?? DateTime.now {
    if (!_client.isThere || _version.isEmpty) return;
    _state = UpdateIdle(lastChecked: _preferences.lastUpdateCheck);
    // Often, so that a machine that slept or was offline does not wait for another day.
    _timer = Timer.periodic(const Duration(hours: 1), (_) => _checkWhenDue());
    _checkWhenDue();
  }

  static const _interval = Duration(days: 1);

  final UpdateClient _client;
  final AppPreferences _preferences;
  final String _version;
  final AppLog? _log;
  final DateTime Function() _now;
  UpdateState _state = const NoUpdater();
  String? _pendingVersion;
  String? _news;
  Timer? _timer;
  bool _isAsking = false;
  bool _disposed = false;

  @override
  UpdateState get state => _state;

  @override
  String? get pendingVersion => _pendingVersion;

  @override
  bool get hasOwnWindows => false;

  /// Whether it checks once a day by itself.
  bool get isAutomatic => _preferences.checksForUpdates;
  set isAutomatic(bool on) {
    _preferences.checksForUpdates = on;
    _checkWhenDue();
    _notify();
  }

  /// A release that a check by itself found and that nobody was told of. It is told once, also over several runs.
  String? takeNews() {
    final news = _news;
    _news = null;
    if (news != null) _preferences.announcedUpdate = news;
    return news;
  }

  void _checkWhenDue() {
    // What is installed already only needs a restart.
    if (!isAutomatic || _isAsking || _state is UpdateInstalling || _state is UpdateInstalled || !canUpdate) return;
    final last = _preferences.lastUpdateCheck;
    final age = last == null ? _interval : _now().difference(last);
    // The clock may have been set back.
    if (age >= _interval || age.isNegative) unawaited(_check(byItself: true));
  }

  @override
  Future<void> check() async {
    if (!canUpdate || _state is UpdateInstalling || _state is UpdateChecking) return;
    _show(const UpdateChecking());
    // One that began by itself ends for both.
    if (!_isAsking) await _check(byItself: false);
  }

  Future<void> _check({required bool byItself}) async {
    _isAsking = true;
    try {
      _found(await _client.check(), byItself: byItself);
    } on RpcFailure catch (failure) {
      _log?.error('app', 'update check failed: $failure');
      // What is known stays, unless the user asked again.
      if (_state is UpdateChecking || _pendingVersion == null) _show(UpdateFailed(failure));
    } finally {
      _isAsking = false;
    }
  }

  void _found(UpdateCheck found, {required bool byItself}) {
    // The user began to install what the last check found.
    if (_state is UpdateInstalling) return;
    if (!found.isKnown) {
      _timer?.cancel();
      return _show(const NoUpdater());
    }
    final now = _now();
    _preferences.lastUpdateCheck = now;
    _pendingVersion = found.newer;
    if (found.newer case final newer?) {
      if (!byItself) {
        _preferences.announcedUpdate = newer;
      } else if (_preferences.announcedUpdate != newer) {
        _news = newer;
      }
      return _show(
        UpdateAvailable(
          newer,
          canInstall: found.canInstall,
          command: found.command,
          needsDownload: found.needsDownload,
        ),
      );
    }
    // A package manager replaced the files while the app ran.
    _show(found.current == _version ? UpToDate(lastChecked: now) : UpdateInstalled(found.current));
  }

  /// Installs the release that waits. The app itself is only replaced once the user restarts it.
  Future<void> install() async {
    final waiting = _state;
    if (waiting is! UpdateAvailable || !waiting.canInstall) return;
    final version = waiting.version;
    _show(UpdateInstalling(version));
    _log?.info('app', 'installing kinhin $version');
    try {
      final outcome = await _client.install(onProgress: (progress) => _progressed(version, progress));
      _pendingVersion = null;
      _show(switch (outcome.installed) {
        final installed? => UpdateInstalled(installed, daemonProblem: outcome.daemonProblem),
        // The release was taken back meanwhile.
        null => UpToDate(lastChecked: _now()),
      });
    } on RpcFailure catch (failure) {
      _log?.error('app', 'the update was not installed: $failure');
      _show(UpdateAvailable(version, problem: failure));
    }
  }

  void _progressed(String version, UpdateProgress progress) {
    final isStopping = switch (_state) {
      // Too late: it replaces the files.
      UpdateInstalling(:final isStopping) => isStopping && progress.step.index < UpdateStep.install.index,
      _ => false,
    };
    _show(UpdateInstalling(version, step: progress.step, fraction: progress.fraction, isStopping: isStopping));
  }

  /// Stops the installation while it changed nothing yet.
  void cancel() {
    if (_state case UpdateInstalling(canStop: true, :final version, :final step, :final fraction)) {
      _show(UpdateInstalling(version, step: step, fraction: fraction, isStopping: true));
      _client.cancel();
    }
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
    _timer?.cancel();
    super.dispose();
  }
}
