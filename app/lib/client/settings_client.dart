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

  /// kinhin on this machine. Like the calls below, this is done by the CLI in the app and needs no daemon.
  Future<Installation> installation();

  /// Links the command `kinhin` to the CLI in the app.
  Future<void> installCommandLineTool();

  /// Installs the daemon from this app, or points the installed one at it, and starts it.
  Future<void> installDaemon();

  /// Stops the fleet, so that no machine is left without an owner, and removes the daemon.
  Future<void> uninstallDaemon();

  /// Restarts the daemon, also one that does not answer.
  Future<void> restartDaemon();
}
