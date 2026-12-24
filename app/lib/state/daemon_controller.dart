import 'dart:async';

import 'package:flutter/foundation.dart';

import '../rpc/rpc_failure.dart';
import '../schema/settings.dart';
import 'app_log.dart';
import 'daemon_problem.dart';
import 'fleet_controller.dart';
import 'settings_controller.dart';

/// What the app does so that a daemon answers.
enum DaemonStep {
  /// Nothing.
  none,

  /// It looks for one, or waits for one that is starting.
  waiting,

  /// It installs one.
  installing,
}

/// Brings up the daemon on this machine: at launch by itself, and later when the user asks for it.
/// `FleetController+Launch.swift` and `launchFleet` in `AppDelegate.swift`.
///
/// It never undoes what the user did in this run: a daemon that was removed comes back with the next launch, as in the
/// Swift app, or when the user starts it.
final class DaemonController extends ChangeNotifier {
  /// Creates the controller. It does nothing until [launch] or [start]. Before the first install on a machine it calls
  /// [prepare], which gives what keeps that from happening.
  DaemonController(this._fleet, this._settings, {this._prepare, this._log}) {
    _fleet.addListener(_noteAnswer);
  }

  /// How often a daemon that is starting is asked before the app gives up, one second apart: it verifies every forge
  /// before it answers.
  static const startingTries = 60;

  final FleetController _fleet;
  final SettingsController _settings;
  final Future<DaemonProblem?> Function({required bool hasDaemon})? _prepare;
  final AppLog? _log;

  DaemonStep _step = DaemonStep.none;
  DaemonProblem? _problem;
  bool _isCancelled = false;
  bool _disposed = false;

  /// What it is doing.
  DaemonStep get step => _step;

  /// Whether a daemon that does not answer is no surprise now, because the app is at work on it.
  bool get isBusy => _step != DaemonStep.none || _settings.isChangingDaemon;

  /// Why there is no daemon. It ends as soon as one answers.
  DaemonProblem? get problem => _problem;

  /// Whether the app can start a daemon where none runs.
  bool get canStart => !isBusy && _settings.value?.cli == AppCli.ready;

  /// Finds the daemon, waits for one that is starting, and installs one otherwise. One of another version that runs this
  /// app's CLI is restarted, because the app was updated.
  ///
  /// With [installs] false it only looks and waits. A debug build does that: starting it must not touch the daemon of an
  /// installed kinhin.
  Future<void> launch({required bool installs}) => _work(() async {
    final answers = await _answers();
    await _settings.refresh();
    if (answers) {
      if (!installs) return;
      await _prepare?.call(hasDaemon: true);
      return _restartOld();
    }
    if (await _settings.isDaemonStarting()) {
      if (await _waitForAnswer()) return;
      _log?.warn('app', "the daemon is still starting and isn't answering");
      _problem = const DaemonStillStarting();
      return;
    }
    if (installs && _settings.value?.cli == AppCli.ready) await _install();
  });

  /// Installs and starts the daemon because the user asked for it. What goes wrong is the [problem].
  Future<void> start() => _work(_install);

  /// Starts the daemon if none runs, and then its fleet. Throws an [RpcFailure] when the fleet does not start.
  Future<void> startFleet() async {
    if (_fleet.failure is DaemonNotRunning && canStart) {
      await start();
      // What went wrong is the problem, and a new daemon may have started its fleet by itself.
      if (_fleet.failure != null || (_fleet.value?.running ?? true)) return;
    }
    await _fleet.start();
  }

  /// Stops what is being done to the daemon.
  void cancel() {
    _isCancelled = true;
    _settings.cancelDaemonWork();
  }

  Future<void> _work(Future<void> Function() work) async {
    if (_step != DaemonStep.none) return;
    _problem = null;
    _isCancelled = false;
    _to(DaemonStep.waiting);
    try {
      await work();
    } finally {
      _to(DaemonStep.none);
    }
  }

  Future<void> _install() async {
    final hasDaemon = _settings.value?.daemonInstalled ?? false;
    _problem = await _prepare?.call(hasDaemon: hasDaemon);
    if (_problem != null) return;
    _to(DaemonStep.installing);
    try {
      await _settings.installDaemon();
    } on RpcFailure catch (failure) {
      _problem = DaemonNotStarted(failure: failure);
      return;
    }
    _to(DaemonStep.waiting);
    if (await _waitForAnswer() || _isCancelled) return;
    _problem = DaemonNotStarted(lastError: await _settings.lastDaemonError());
  }

  /// The new files are there since the update, and the old daemon still runs. The fleet can be used until it is replaced.
  Future<void> _restartOld() async {
    final mismatch = _settings.value?.mismatch;
    if (mismatch?.fix != MismatchFix.restart) return;
    _log?.info('app', 'daemon runs ${mismatch!.daemonVersion}, kinhin is ${mismatch.appVersion}; restarting it');
    try {
      await _settings.restartDaemon();
    } on RpcFailure {
      // The log has it, and the banner about the versions stays, with its button.
    }
  }

  Future<bool> _waitForAnswer() async {
    for (var tries = 0; tries < startingTries && !_isCancelled && !_disposed; tries++) {
      if (await _answers()) return true;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return false;
  }

  Future<bool> _answers() async {
    try {
      await _fleet.look();
      return true;
    } on RpcFailure {
      return false;
    }
  }

  void _noteAnswer() {
    if (_problem == null || _fleet.failure != null) return;
    _problem = null;
    notifyListeners();
  }

  void _to(DaemonStep step) {
    _step = step;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _fleet.removeListener(_noteAnswer);
    super.dispose();
  }
}
