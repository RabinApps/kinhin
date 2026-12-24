import 'dart:convert';
import 'dart:io';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:path/path.dart' as p;

import '../desktop/bundled_cli.dart';
import '../desktop/daemon_service.dart';
import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';
import '../schema/settings.dart';
import 'cli_reset.dart';
import 'cli_runner.dart';
import 'command_line_link.dart';
import 'settings_client.dart';

/// The Settings page of the daemon on this machine: what needs no daemon is done here, with the CLI in the app's bundle,
/// and the rest by the daemon.
final class LocalSettingsClient implements SettingsClient {
  /// Creates the client. It asks [_daemon] for the rest, and the daemon behind [_channel] for its version and its work.
  LocalSettingsClient(
    this._daemon,
    this._channel, {
    required this._cli,
    required this._service,
    required this._link,
    required this._supportDirectory,
    required this._version,
    this._pause = const Duration(seconds: 2),
  });

  /// How long an install may take, as in the Swift app at launch. An uninstall gets as long.
  static const _installLimit = Duration(seconds: 90);

  /// The CLI waits up to 10 minutes for work that a restart would lose, and then up to 90 seconds for the new daemon.
  static const _restartLimit = Duration(minutes: 13);

  /// How often a reinstall looks whether the work that it would lose is done: for two minutes, as in the Swift app.
  static const _drainLooks = 60;

  /// How often a new daemon is asked before it answers, which takes up to a minute: it asks every forge first.
  static const _answerTries = 30;

  /// How much of the end of the daemon's log is searched, in bytes.
  static const _logTail = 64 * 1024;

  final SettingsClient _daemon;
  final RpcChannel _channel;
  final CliRunner _cli;
  final DaemonService? _service;
  final CommandLineLink? _link;
  final String _supportDirectory;
  final String _version;

  /// The wait between two looks at the daemon.
  final Duration _pause;

  bool _isCancelled = false;
  late final Future<String> _cliVersion = _askVersion();

  String get _logs => p.join(_supportDirectory, 'logs');

  @override
  Future<TelemetryStatus> telemetry() => _daemon.telemetry();

  @override
  Future<void> testAlert(String name) => _daemon.testAlert(name);

  @override
  Future<void> storeAlertToken(String account, String token) => _daemon.storeAlertToken(account, token);

  @override
  Future<ResetPlan> resetPlan(ResetScope scope) => planReset(_cli, scope);

  /// Asks the CLI for the plan, which changes nothing. The Rust one refuses, because it does not know these users.
  @override
  Future<bool> canResetSandboxUsers() async {
    try {
      await planReset(_cli, ResetScope.sandbox);
      return true;
    } on RpcFailure {
      return false;
    }
  }

  @override
  Future<Installation> installation() async {
    final service = await _service?.installed();
    final cli = await _state();
    return Installation(
      cli: cli,
      daemonInstalled: service != null,
      daemonBinaryMissing: service?.isProgramMissing ?? false,
      mismatch: await _mismatch(service, cli),
      logsFolder: _logs,
      commandLine: await _link?.look(),
    );
  }

  Future<AppCli> _state() async => switch (_cli.cli) {
    BundledCli(path: null) => AppCli.missing,
    final cli => await cli.goesAway() ? AppCli.needsMove : AppCli.ready,
  };

  /// Compares the daemon that runs with this app. The service may run this app's CLI, which a restart brings up to date,
  /// or another copy.
  Future<DaemonMismatch?> _mismatch(InstalledService? service, AppCli cli) async {
    final version = await _cliVersion;
    if (version.isEmpty) return null;
    final PingReply reply;
    try {
      reply = await _ping();
    } on RpcFailure {
      // That says nothing about its version.
      return null;
    }
    if (reply.version == version) return null;
    final program = service?.program ?? '';
    final canFix = cli == AppCli.ready && program.isNotEmpty;
    return DaemonMismatch(
      daemonVersion: reply.version,
      appVersion: version,
      fix: !canFix
          ? null
          : await _resolved(program) == await _resolved(_cli.cli.path!)
          ? MismatchFix.restart
          : MismatchFix.reinstall,
    );
  }

  Future<PingReply> _ping() async {
    final answer = await _channel.call(RpcMethod.ping, deadline: const Duration(seconds: 5));
    try {
      return PingReply.fromJson(answer);
    } on FormatException catch (error) {
      throw UnreadableAnswer('ping: ${error.message}');
    }
  }

  /// The version that a daemon of this app has. The CLI says it, because it is the daemon's program; a build without one
  /// has only the version that it was built with.
  Future<String> _askVersion() async {
    try {
      final result = await _cli.run(const ['--version'], timeLimit: const Duration(seconds: 10));
      return result.output.trim().split('\n').first.split(' ').last;
    } on RpcFailure {
      return _version;
    }
  }

  static Future<String> _resolved(String path) async {
    try {
      return await File(path).resolveSymbolicLinks();
    } on FileSystemException {
      return p.normalize(path);
    }
  }

  @override
  Future<bool> isDaemonStarting() async => await _service?.isRunning() ?? false;

  @override
  Future<String?> lastDaemonError() async {
    final String log;
    try {
      final file = File(p.join(_logs, 'kinhin.log'));
      final length = await file.length();
      final tail = file.openRead(length > _logTail ? length - _logTail : 0);
      log = await tail.transform(const Utf8Decoder(allowMalformed: true)).join();
    } on FileSystemException {
      return null;
    }
    // The part of the daemon that wrote the line stays in it, as in Swift.
    const mark = ' [error] ';
    final line = log.split('\n').where((line) => line.contains(mark)).lastOrNull;
    return line?.substring(line.indexOf(mark) + mark.length);
  }

  @override
  Future<void> installCommandLineTool() async => _link?.install();

  /// A daemon that runs is replaced. The CLI does not wait for its work there, unlike with a restart, so this does.
  @override
  Future<void> installDaemon() async {
    _isCancelled = false;
    if (_cli.cli.path == null) throw const CliMissing();
    final before = await _hold();
    try {
      await _cli.run(const ['daemon', 'install'], timeLimit: _installLimit);
    } on RpcFailure {
      // The old daemon may go on.
      await _tryCall(RpcMethod.undrain);
      rethrow;
    }
    final chosen = before == null ? null : _chosenIn(before);
    if (chosen != null && await _answers()) await _tryCall(chosen);
  }

  /// What the user did to the fleet, which a new daemon does not know: it starts its fleet by itself.
  static RpcMethod? _chosenIn(FleetStatus status) {
    if (status.running) return status.paused ? RpcMethod.pause : null;
    // Nobody stopped a fleet that could not start.
    final couldNotStart = status.alerts?.any((alert) => alert.source == 'startup') ?? false;
    return couldNotStart ? null : RpcMethod.stop;
  }

  /// Keeps the daemon from new work, and waits for what a new one could not go on with. Gives its status from before; null
  /// when none answers.
  Future<FleetStatus?> _hold() async {
    final before = await _status();
    if (before == null) return null;
    for (var look = 1; ; look++) {
      // Again each time, because the daemon forgets it when nobody does.
      await _tryCall(RpcMethod.drain);
      final status = await _status() ?? before;
      final tasks = status.runningTasks ?? 0;
      if (tasks == 0 && !status.records.any((it) => _starting.contains(it.phase))) return before;
      if (!_isCancelled && look < _drainLooks) {
        await Future<void>.delayed(_pause);
        continue;
      }
      // Instances that are half-made can be made again. Tasks cannot.
      if (!_isCancelled && tasks == 0) return before;
      await _tryCall(RpcMethod.undrain);
      throw _isCancelled
          ? const CliStopped()
          : DaemonRefused(
              '$tasks task run(s) are still going, so the daemon was not replaced — try again when they end',
            );
    }
  }

  static const _starting = {VmPhase.cloning, VmPhase.booting, VmPhase.registering};

  Future<FleetStatus?> _status() async {
    try {
      return FleetStatus.fromJson(await _channel.call(RpcMethod.status, deadline: const Duration(seconds: 10)));
    } on RpcFailure {
      return null;
    } on FormatException {
      // One that this app cannot read. It is replaced without waiting.
      return null;
    }
  }

  Future<void> _tryCall(RpcMethod method) async {
    try {
      await _channel.call(method);
    } on RpcFailure {
      // An older daemon does not have it, or none answers.
    }
  }

  Future<bool> _answers() async {
    for (var tries = 0; tries < _answerTries && !_isCancelled; tries++) {
      try {
        await _ping();
        return true;
      } on RpcFailure {
        await Future<void>.delayed(_pause);
      }
    }
    return false;
  }

  @override
  Future<void> uninstallDaemon() async {
    if (_cli.cli.path == null) throw const CliMissing();
    await _tryCall(RpcMethod.stop);
    await _cli.run(const ['daemon', 'uninstall'], timeLimit: _installLimit);
  }

  @override
  Future<void> restartDaemon() async => _cli.run(const ['daemon', 'restart'], timeLimit: _restartLimit);

  @override
  void cancelDaemonWork() {
    _isCancelled = true;
    _cli.cancel();
  }
}
