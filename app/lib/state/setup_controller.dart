import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/accounts_client.dart';
import '../rpc/rpc_failure.dart';
import 'app_preferences.dart';
import 'fleet_controller.dart';
import 'host_controller.dart';
import 'live_controller.dart';

/// Whether the setup still has to be finished, and what the machine has to run jobs on.
///
/// The app decides once, with the first answer of a daemon, and then the setup lasts until the user finishes it. The
/// daemon's own word changes too early for that: it is complete as soon as there is a fleet to start. An unfinished setup
/// is remembered, so it goes on after a restart of the app.
final class SetupController extends LiveController<SetupStatusReply> {
  /// Creates the controller on [_client].
  SetupController(this._client, this._host, this._fleet, this._preferences) {
    _host.addListener(_onHost);
    _fleet.addListener(_onFleet);
    _onHost();
  }

  final AccountsClient _client;
  final HostController _host;
  final FleetController _fleet;
  final AppPreferences _preferences;

  bool? _isNeeded;
  Future<void>? _deciding;
  String? _daemonVersion;
  bool _daemonAnswers = false;
  bool _isDisposed = false;

  /// Whether the setup has to be finished before there is a fleet; null while no daemon has said it. False for a daemon
  /// that is too old for the wizard, which would lock the user in.
  bool? get isNeeded => _isNeeded;

  @override
  Future<SetupStatusReply> fetch() => _client.setupStatus();

  /// [isNeeded], after asking the daemon when nobody knows it yet. False when it does not answer.
  Future<bool> lookNow() async {
    if (_isNeeded == null && _host.value == null) await _host.refresh();
    await _deciding;
    return _isNeeded ?? false;
  }

  /// The user finished the setup.
  void finished() => _set(isNeeded: false);

  /// The settings were erased, so the setup begins again. The fleet of the old ones may still run.
  Future<void> startOver() => _begin();

  void _onHost() {
    final version = _host.value?.daemonVersion;
    // Another daemon may have the wizard that the last one lacked.
    if (version == null || (_isNeeded != null && version == _daemonVersion) || _deciding != null) return;
    _daemonVersion = version;
    _deciding = _decide().whenComplete(() => _deciding = null);
  }

  /// Asks about the machine as soon as the fleet says that there is a daemon again. The machine's own poll is slow, and
  /// until then the pages would show a fleet that cannot start in place of the setup.
  void _onFleet() {
    final answers = _fleet.failure == null && _fleet.value != null;
    if (answers && !_daemonAnswers) unawaited(_host.refresh());
    _daemonAnswers = answers;
  }

  Future<void> _decide() async {
    if (_host.value!.setupComplete) {
      if (!_preferences.isSettingUp) return _set(isNeeded: false);
      try {
        // The fleet runs, so the setup was finished some other way, such as in a terminal.
        if ((await _fleet.look()).running) return _set(isNeeded: false);
      } on RpcFailure {
        // The next answer of the daemon decides.
        return;
      }
    }
    await _begin();
  }

  Future<void> _begin() async {
    await refresh();
    _set(isNeeded: failure is! DaemonTooOld);
  }

  void _set({required bool isNeeded}) {
    if (_isDisposed) return;
    _isNeeded = isNeeded;
    if (_preferences.isSettingUp != isNeeded) _preferences.isSettingUp = isNeeded;
    notify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _host.removeListener(_onHost);
    _fleet.removeListener(_onFleet);
    super.dispose();
  }
}
