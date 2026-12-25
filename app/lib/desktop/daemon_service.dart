import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The daemon as the system keeps it: a LaunchAgent on macOS, a user unit of systemd on Linux, a task of the Task
/// Scheduler on Windows. This only looks. What changes it is the CLI, which writes the same files whether it is in Swift or in Rust.
abstract interface class DaemonService {
  /// What is installed; null when nothing is.
  Future<InstalledService?> installed();

  /// Whether the system runs it, also when it does not answer yet. False when the system does not say.
  Future<bool> isRunning();
}

/// An installed daemon.
final class InstalledService {
  /// Creates the answer.
  const InstalledService({this.program, this.isProgramMissing = false});

  /// The program that it runs; null when the file does not tell.
  final String? program;

  /// Whether that program is gone, such as after the app was deleted.
  final bool isProgramMissing;
}

/// Runs a command of the system, like [Process.run].
typedef RunCommand = Future<ProcessResult> Function(String program, List<String> arguments);

/// The service of this user on [system], the name from [Platform.operatingSystem]. Its file is where
/// `crates/kinhin-daemon/src/installed` and `Daemon+LaunchAgent.swift` put it: on Windows in [supportDirectory].
DaemonService daemonService({
  required String system,
  required Map<String, String> environment,
  required int Function() userId,
  required String supportDirectory,
  RunCommand run = Process.run,
}) {
  final home = environment['HOME'] ?? '';
  switch (system) {
    case 'macos':
      final moved = environment['KINHIN_LAUNCH_AGENTS_DIR'] ?? '';
      final folder = moved.isEmpty ? p.join(home, 'Library', 'LaunchAgents') : moved;
      return _FileService(
        File(p.join(folder, 'com.kinhin.daemon.plist')),
        programIn: launchAgentProgram,
        isRunning: () async {
          final printed = await run('/bin/launchctl', ['print', 'gui/${userId()}/com.kinhin.daemon']);
          return printed.exitCode == 0 && isRunningJob('${printed.stdout}');
        },
      );
    case 'windows':
      final tools = p.windows.join(environment['SystemRoot'] ?? r'C:\Windows', 'System32');
      return _FileService(
        File(p.join(supportDirectory, 'daemon-service.json')),
        programIn: taskProgram,
        isRunning: () async {
          final user = await run(p.windows.join(tools, 'whoami.exe'), ['/user', '/fo', 'csv', '/nh']);
          final sid = RegExp(r'"(S-1-[\d-]+)"').firstMatch('${user.stdout}')?[1];
          if (sid == null) return false;
          final row = await run(p.windows.join(tools, 'schtasks.exe'), [
            ...['/Query', '/TN', 'kinhin-daemon-$sid', '/V', '/FO', 'CSV', '/NH'],
          ]);
          return row.exitCode == 0 && isRunningTask('${row.stdout}');
        },
      );
    default:
      final chosen = environment['XDG_CONFIG_HOME'] ?? '';
      final config = p.isAbsolute(chosen) ? chosen : p.join(home, '.config');
      return _FileService(
        File(p.join(config, 'systemd', 'user', 'kinhin.service')),
        programIn: systemdProgram,
        isRunning: () async {
          const usual = '/usr/bin/systemctl';
          // Some systems have it elsewhere, such as NixOS.
          final program = File(usual).existsSync() ? usual : 'systemctl';
          final active = await run(program, ['--user', 'is-active', '--quiet', 'kinhin.service']);
          return active.exitCode == 0;
        },
      );
  }
}

/// The program in the text of a LaunchAgent. `Daemon.agentPlist` in Swift and `plist` in Rust write the same.
String? launchAgentProgram(String plist) {
  final program = RegExp(r'<key>ProgramArguments</key>\s*<array>\s*<string>([^<]*)</string>').firstMatch(plist)?[1];
  return program
      ?.replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// The program in the text of a unit.
String? systemdProgram(String unit) =>
    RegExp(r'^ExecStart="(.*)" daemon$', multiLine: true).firstMatch(unit)?[1]?.replaceAll('%%', '%');

/// The program in the settings of the task on Windows (`TaskSettings` in Rust).
String? taskProgram(String settings) {
  try {
    return switch (jsonDecode(settings)) {
      {'program': final String program} => program,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}

/// Whether the row that `schtasks` shows is of a task that runs. Its words are in the language of the user, so this reads
/// the number of its last result, which is `SCHED_S_TASK_RUNNING` meanwhile.
bool isRunningTask(String rows) {
  final row = LineSplitter.split(rows).where((line) => line.startsWith('"')).firstOrNull;
  return row?.split('","').elementAtOrNull(6) == '${0x41301}';
}

/// Whether the output of `launchctl print` is of a job that has a process. Its own state comes first; later ones belong
/// to the sections inside.
bool isRunningJob(String printed) =>
    RegExp(r'^\s*state = (.*)$', multiLine: true).firstMatch(printed)?[1]?.trim() == 'running';

final class _FileService implements DaemonService {
  const _FileService(this._file, {required this._programIn, required this._isRunning});

  final File _file;
  final String? Function(String text) _programIn;
  final Future<bool> Function() _isRunning;

  @override
  Future<InstalledService?> installed() async {
    if (!await _file.exists()) return null;
    String? program;
    try {
      program = _programIn(await _file.readAsString());
    } on FileSystemException {
      // It is there, and does not say more.
    }
    return InstalledService(program: program, isProgramMissing: program != null && !await File(program).exists());
  }

  @override
  Future<bool> isRunning() async {
    if (!await _file.exists()) return false;
    try {
      return await _isRunning();
    } on ProcessException {
      return false;
    }
  }
}
