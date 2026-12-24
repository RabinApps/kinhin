import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/settings.dart';

/// The Settings page: telemetry, alerts and reset, and kinhin on this machine.
///
/// The settings themselves are in `config.yaml` (`ConfigClient`), and a reset runs as a job (`JobsClient`).
abstract interface class SettingsClient {
  /// What the daemon exports, and where to. Holds no credentials.
  Future<TelemetryStatus> telemetry();

  /// Sends a test message through the saved webhook [name], also while alerts are off. Throws `DaemonRefused` with the
  /// reason when it does not arrive.
  Future<void> testAlert(String name);

  /// Stores [token] in the system's credential store under [account], which is what a webhook's `headers_keychain`
  /// names. No call gives a token back.
  Future<void> storeAlertToken(String account, String token);

  /// What a reset of [scope] would remove. Changes nothing.
  Future<ResetPlan> resetPlan(ResetScope scope);

  /// Whether the scope [ResetScope.sandbox] can be reset at all.
  Future<bool> canResetSandboxUsers();

  /// kinhin on this machine. Like the calls below, this needs no daemon: the app looks itself, and has the CLI in its
  /// bundle do the work.
  Future<Installation> installation();

  /// Links the command `kinhin` to the CLI in the app.
  Future<void> installCommandLineTool();

  /// Installs the daemon from this app, or points the installed one at it, and starts it.
  Future<void> installDaemon();

  /// Stops the fleet, so that no machine is left without an owner, and removes the daemon.
  Future<void> uninstallDaemon();

  /// Restarts the daemon, also one that does not answer. New work waits, and a pause or stop survives.
  Future<void> restartDaemon();

  /// Stops one of the three calls above, which then throws `CliStopped`. Does nothing while none runs.
  void cancelDaemonWork();

  /// Whether the system runs the daemon, so that one which does not answer is still starting.
  Future<bool> isDaemonStarting();

  /// The last error in the daemon's log, to say why one that did not come up ended. It may hold a credential.
  Future<String?> lastDaemonError();
}
