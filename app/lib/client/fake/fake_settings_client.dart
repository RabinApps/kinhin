import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/background_job.dart';
import '../../schema/host_info.dart';
import '../../schema/settings.dart';
import '../settings_client.dart';
import 'fake_config_client.dart';
import 'fake_connection.dart';
import 'fake_host_client.dart';
import 'fake_jobs_client.dart';

/// The Settings page, in memory. A reset empties the settings of this fake and touches nothing else.
final class FakeSettingsClient implements SettingsClient {
  /// Creates it on [connection], beside the other areas that a reset changes.
  FakeSettingsClient(this.connection, {required this._config, required this._host, required FakeJobsClient jobs}) {
    jobs.onSucceeded.add((request) {
      if (request.kind == JobKind.reset) _reset(ResetScope.values.byName(request.arguments['scope']! as String));
    });
  }

  /// Tells it to fail. The calls that the CLI answers do not depend on it.
  final FakeConnection connection;

  final FakeConfigClient _config;
  final FakeHostClient _host;

  /// While set, the CLI fails for this reason.
  String? cliProblem;

  /// How long the CLI takes to install, restart or remove something.
  Duration cliTime = Duration.zero;

  /// Whether the exporters work; false is a daemon with `OTEL_SDK_DISABLED`.
  bool canExport = true;

  /// The last export problem, with its time and the number of problems so far.
  (String, DateTime, int)? exportProblem;

  /// The webhooks whose test does not arrive, and why.
  final Map<String, String> unreachableWebhooks = {};

  /// The webhooks that got a test message.
  final List<String> tested = [];

  /// While set, no token can be stored, for this reason.
  String? tokenProblem;

  /// The accounts that have a token. The tokens themselves are not kept.
  final Set<String> tokenAccounts = {};

  /// Whether the CLI can remove the sandbox users.
  bool knowsSandboxUsers = true;

  /// What a reset's plan could not look at.
  List<String> planProblems = const [];

  /// What the app can do about the daemon.
  AppCli cli = AppCli.ready;

  /// Whether the system runs a daemon that does not answer yet.
  bool daemonStarting = false;

  /// Whether a daemon that is installed ends again at once.
  bool endsAtOnce = false;

  /// The last error in the daemon's log.
  String? daemonError;

  Completer<void>? _cancelled;

  /// Whether the daemon is installed.
  bool daemonInstalled = true;

  /// Whether the daemon's program is gone.
  bool daemonBinaryMissing = false;

  /// The version difference between the daemon and the app.
  DaemonMismatch? mismatch;

  /// The command `kinhin`; null on a system where the app cannot link it.
  CommandLineTool? commandLine = const CommandLineTool(CommandLineState.installed, path: '/opt/homebrew/bin/kinhin');

  /// The sandbox users of a Mac; null when nobody can look at them.
  SandboxUsers? sandboxUsers = const SandboxUsers(SandboxUsersState.ready, installed: true);

  bool get _onMac => _host.system == HostSystem.macos;

  @override
  Future<TelemetryStatus> telemetry() async {
    final telemetry = (await _config.read()).config?.telemetry;
    final enabled = canExport && telemetry?.enabled == const Toggle.ofBool(true);
    final problem = exportProblem;
    return TelemetryStatus(
      enabled: enabled,
      signals: enabled ? const ['metrics', 'traces'] : const [],
      endpoints: enabled
          ? const {
              'metrics': 'https://collector.example.com/v1/metrics',
              'traces': 'https://collector.example.com/v1/traces',
            }
          : const {},
      prometheus: enabled ? telemetry?.prometheusListen?.value as String? : null,
      jobAttributes: const [],
      exportFailures: problem?.$3 ?? 0,
      lastFailure: problem?.$1,
      lastFailureAt: problem == null ? null : ReferenceDate.fromDateTime(problem.$2),
    );
  }

  @override
  Future<void> testAlert(String name) async {
    connection.check();
    if (unreachableWebhooks[name] case final reason?) throw DaemonRefused(reason);
    tested.add(name);
  }

  @override
  Future<void> storeAlertToken(String account, String token) async {
    connection.check();
    if (tokenProblem case final problem?) throw DaemonRefused(problem);
    tokenAccounts.add(account);
  }

  @override
  Future<ResetPlan> resetPlan(ResetScope scope) async {
    connection.check();
    const daemon = ['stop the fleet (the running daemon)', 'remove the daemon'];
    const sandbox = 'remove the kinhin sandbox users (_kinhinsb*) and their home directories';
    const tokens = 'delete 2 stored token(s): github, gitlab';
    return ResetPlan(
      removes: switch (scope) {
        ResetScope.config => const [
          'delete /Users/me/.kinhin/config.yaml',
          'delete the logs and the local state',
          tokens,
        ],
        ResetScope.daemon => daemon,
        ResetScope.sandbox => const [sandbox],
        ResetScope.all => [
          ...daemon,
          if (_onMac) sandbox,
          'delete 3 VMs, 2 images and the toolchain cache',
          "empty kinhin's support directory",
          tokens,
        ],
      },
      notes: [if (scope == ResetScope.config) 'the daemon, VMs, images and the toolchain cache are kept'],
      problems: planProblems,
    );
  }

  @override
  Future<bool> canResetSandboxUsers() async => _onMac && knowsSandboxUsers;

  @override
  Future<Installation> installation() async {
    _checkCli();
    return Installation(
      cli: cli,
      daemonInstalled: daemonInstalled,
      daemonBinaryMissing: daemonBinaryMissing,
      mismatch: mismatch,
      logsFolder: '/Users/me/Library/Application Support/Kinhin/logs',
      commandLine: commandLine,
      sandboxUsers: _onMac ? sandboxUsers : null,
    );
  }

  @override
  Future<void> installCommandLineTool() async {
    await _work();
    commandLine = const CommandLineTool(CommandLineState.installed, path: '/opt/homebrew/bin/kinhin');
  }

  @override
  Future<void> installDaemon() => restartDaemon();

  @override
  Future<void> restartDaemon() async {
    await _work();
    daemonInstalled = true;
    daemonBinaryMissing = false;
    mismatch = null;
    _config.onFleetStarted();
    if (!endsAtOnce) connection.failure = null;
  }

  @override
  Future<void> uninstallDaemon() async {
    await _work();
    _removeDaemon();
  }

  @override
  void cancelDaemonWork() => _cancelled?.complete();

  @override
  Future<bool> isDaemonStarting() async => daemonStarting;

  @override
  Future<String?> lastDaemonError() async => daemonError;

  Future<void> _work() async {
    final cancelled = _cancelled = Completer();
    if (cliTime > Duration.zero) await Future.any([Future<void>.delayed(cliTime), cancelled.future]);
    _cancelled = null;
    if (cancelled.isCompleted) throw const CliStopped();
    if (cli == AppCli.missing) throw const CliMissing();
    _checkCli();
  }

  void _checkCli() {
    if (cliProblem case final problem?) throw DaemonRefused(problem);
  }

  void _removeDaemon() {
    daemonInstalled = false;
    connection.failure = const DaemonNotRunning();
  }

  void _reset(ResetScope scope) {
    if (scope.includesConfig) {
      _config.settings = {'version': 1};
      _host.setupComplete = false;
      tokenAccounts.clear();
    }
    if (scope == ResetScope.sandbox || scope == ResetScope.all) {
      sandboxUsers = const SandboxUsers(
        SandboxUsersState.notInstalled,
        installed: false,
        fix: 'sudo kinhin sandbox setup',
      );
    }
    if (scope == ResetScope.daemon || scope == ResetScope.all) _removeDaemon();
  }
}
