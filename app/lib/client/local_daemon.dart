import 'dart:io';

import 'package:path/path.dart' as p;

import '../desktop/bundled_cli.dart';
import '../desktop/daemon_service.dart';
import '../desktop/posix.dart' as posix;
import '../desktop/process_cli.dart';
import '../rpc/rpc_channel.dart';
import '../schema/doctor_report.dart';
import 'cli_doctor.dart';
import 'cli_runner.dart';
import 'command_line_link.dart';
import 'jobs_client.dart';
import 'kinhin_client.dart';
import 'local_jobs_client.dart';
import 'local_settings_client.dart';
import 'settings_client.dart';
import 'update_client.dart';

/// The daemon on this machine, which the app also installs, restarts and removes. Demos and tests have none, so they
/// never run the CLI.
final class LocalDaemon {
  /// Creates it from its parts.
  const LocalDaemon({
    required this.settings,
    required this.jobs,
    required this.doctor,
    required this.installs,
    required this.config,
    this.updates,
  });

  /// Creates it for this user. The rest is asked from [daemon], which answers on [channel]. The app is the program at
  /// [executable], a debug build or not ([isDebug]), of [version].
  factory LocalDaemon.onThisMachine(
    KinhinClient daemon,
    RpcChannel channel, {
    required String system,
    required Map<String, String> environment,
    required String executable,
    required bool isDebug,
    required String supportDirectory,
    required String version,
    RunCommand run = Process.run,
  }) {
    final cli = ProcessCli(
      bundledCliPath(system: system, executable: executable, environment: environment, allowOverride: isDebug),
      mounts: system != 'macos' ? null : () async => '${(await run('/sbin/mount', const [])).stdout}',
    );
    final runner = CliRunner(cli);
    final settings = LocalSettingsClient(
      daemon.settings,
      channel,
      cli: runner,
      service: daemonService(
        system: system,
        environment: environment,
        userId: posix.userId,
        supportDirectory: supportDirectory,
        run: run,
      ),
      link: system == 'windows' ? null : _linkOf(cli, executable, environment['HOME'] ?? ''),
      supportDirectory: supportDirectory,
      version: version,
    );
    return LocalDaemon(
      settings: settings,
      jobs: LocalJobsClient(daemon.jobs, runner),
      // With a runner of its own, so that cancelling what is done to the daemon does not stop this instead.
      doctor: () => runDoctor(CliRunner(cli)),
      installs: !isDebug,
      // Also with a runner of its own. On macOS Sparkle updates the app.
      updates: system == 'macos' ? null : CliUpdateClient(CliRunner(cli)),
      config: File(p.join(supportDirectory, 'config.yaml')),
    );
  }

  static CommandLineLink _linkOf(BundledCli cli, String app, String home) =>
      CommandLineLink(cli: cli.path, app: app, home: home, goesAway: cli.goesAway, canWrite: posix.canWrite);

  /// The Settings page.
  final SettingsClient settings;

  /// The long work, of which the app does some itself.
  final JobsClient jobs;

  /// Checks the machine without the daemon.
  final Future<DoctorReport> Function() doctor;

  /// Whether the app may install and restart the daemon by itself. A debug build may not: starting it must not replace the
  /// daemon of an installed kinhin.
  final bool installs;

  /// The daemon's settings file.
  final File config;

  /// Updates kinhin; null where the system has an updater for that.
  final UpdateClient? updates;
}
