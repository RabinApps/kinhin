import 'dart:async';

import '../client/settings_client.dart';
import '../schema/background_job.dart';
import '../schema/settings.dart';
import 'app_preferences.dart';
import 'jobs_controller.dart';
import 'live_controller.dart';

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
  /// know.
  SettingsController(this._client, this._jobs, this._preferences, this._others)
    : super(watchedInterval: const Duration(seconds: 15));

  final SettingsClient _client;
  final JobsController _jobs;
  final AppPreferences _preferences;
  final List<LiveController<Object>> _others;

  /// Called after a reset that erased the settings, to undo what the app itself set up in the system.
  void Function()? onSettingsErased;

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
    } finally {
      await _refreshOthers();
    }
  }

  /// Sends a test message through the webhook [name].
  Future<void> testAlert(String name) => _client.testAlert(name);

  /// Stores the token of a webhook under [account].
  Future<void> storeAlertToken(String account, String token) => _client.storeAlertToken(account, token);

  /// What a reset of [scope] would remove.
  Future<ResetPlan> resetPlan(ResetScope scope) => _client.resetPlan(scope);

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
        onSettingsErased?.call();
      }
      // Also after a failure, which may have removed a part.
      unawaited(refresh());
      unawaited(_refreshOthers());
    }

    _jobs.addListener(look);
    // It may have ended already.
    look();
  }

  Future<void> _refreshOthers() => Future.wait([for (final other in _others) other.refresh()]);
}
