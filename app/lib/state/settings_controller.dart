import 'dart:async';

import '../client/settings_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/settings.dart';
import 'app_log.dart';
import 'app_preferences.dart';
import 'config_controller.dart';
import 'jobs_controller.dart';
import 'live_controller.dart';
import 'setup_controller.dart';

/// What the user can have done to kinhin on this machine.
enum InstallationAction {
  /// The daemon is installed.
  installDaemon,

  /// The daemon is removed.
  uninstallDaemon,

  /// The daemon is restarted.
  restartDaemon,

  /// The command `kinhin` is linked.
  installCommandLineTool,
}

/// kinhin on this machine: the daemon, the command line tool, the sandbox users, and the reset of it all.
final class SettingsController extends LiveController<Installation> {
  /// Creates the controller of the machine behind [_client]. A change of the daemon also changes what the [_others]
  /// know, and a reset of the settings begins the [_setup] again. The [_log] never shows a token that went through here.
  SettingsController(this._client, this._jobs, this._preferences, this._others, {this._setup, this._log})
    : super(watchedInterval: const Duration(seconds: 15));

  final SettingsClient _client;
  final JobsController _jobs;
  final AppPreferences _preferences;
  final SetupController? _setup;
  final AppLog? _log;
  final List<LiveController<Object>> _others;

  @override
  Future<Installation> fetch() => _client.installation();

  /// Links the command `kinhin` to this app.
  Future<void> installCommandLineTool() =>
      act(InstallationAction.installCommandLineTool, _client.installCommandLineTool);

  /// Installs the daemon from this app, or points it at this app, and starts it.
  Future<void> installDaemon() => _changeDaemon(InstallationAction.installDaemon, _client.installDaemon);

  /// Stops the fleet and removes the daemon.
  Future<void> uninstallDaemon() => _changeDaemon(InstallationAction.uninstallDaemon, _client.uninstallDaemon);

  /// Restarts the daemon.
  Future<void> restartDaemon() => _changeDaemon(InstallationAction.restartDaemon, _client.restartDaemon);

  Future<void> _changeDaemon(InstallationAction action, Future<void> Function() change) async {
    try {
      await act(action, change);
      _fleetBeganAgain();
    } on CliStopped {
      // The user did that, and sees what is there now.
    } on RpcFailure catch (failure) {
      _log?.error('app', '${action.name} failed: $failure');
      rethrow;
    } finally {
      await _refreshOthers();
    }
  }

  /// Whether the daemon is being installed, restarted or removed, so that one which does not answer is no surprise.
  bool get isChangingDaemon => switch (pending) {
    InstallationAction.installDaemon || InstallationAction.uninstallDaemon || InstallationAction.restartDaemon => true,
    _ => false,
  };

  /// Stops what is being done to the daemon.
  void cancelDaemonWork() => _client.cancelDaemonWork();

  /// Whether the system runs the daemon, so that one which does not answer is still starting.
  Future<bool> isDaemonStarting() => _client.isDaemonStarting();

  /// The last error in the daemon's log, without credentials.
  Future<String?> lastDaemonError() async => switch (await _client.lastDaemonError()) {
    final line? => (_log ?? AppLog()).clean(line),
    null => null,
  };

  /// Sends a test message through the webhook [name].
  Future<void> testAlert(String name) => _client.testAlert(name);

  /// Stores the token of a webhook under [account].
  Future<void> storeAlertToken(String account, String token) {
    _log?.hide(token);
    return _client.storeAlertToken(account, token);
  }

  /// What a reset of [scope] would remove.
  Future<ResetPlan> resetPlan(ResetScope scope) => _client.resetPlan(scope);

  /// Whether the scope [ResetScope.sandbox] can be reset at all.
  Future<bool> canResetSandboxUsers() => _client.canResetSandboxUsers();

  /// Whether a reset is under way.
  bool get resetting => ResetScope.values.any((scope) => _jobs[scope]?.isRunning ?? false);

  /// Resets [scope], as a job whose place is the scope. Only call this after the user confirmed it. Does nothing while
  /// another reset runs.
  Future<void> reset(ResetScope scope) async {
    if (resetting) return;
    await _jobs.start(scope, JobRequest(JobKind.reset, arguments: {'scope': scope.name}));
    void look() {
      final job = _jobs[scope];
      if (job != null && job.isRunning) return;
      _jobs.removeListener(look);
      if (scope.includesConfig && job?.state == JobState.succeeded) {
        _preferences.reset();
        _fleetBeganAgain();
        unawaited(_setup?.startOver());
      }
      // Also after a failure, which may have removed a part.
      unawaited(refresh());
      unawaited(_refreshOthers());
    }

    _jobs.addListener(look);
    // It may have ended already.
    look();
  }

  void _fleetBeganAgain() {
    for (final other in _others) {
      if (other is ConfigController) other.fleetBeganAgain();
    }
  }

  Future<void> _refreshOthers() => Future.wait([for (final other in _others) other.refresh()]);
}
