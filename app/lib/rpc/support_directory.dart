import 'dart:io';

import 'package:path/path.dart' as p;

/// The systems the app runs on, each with its own place for an application's files.
enum HostOs {
  /// `~/Library/Application Support`.
  macos,

  /// `$XDG_DATA_HOME`, or `~/.local/share`.
  linux,

  /// `%LOCALAPPDATA%`.
  windows;

  /// The system this process runs on, from [Platform.operatingSystem].
  static HostOs named(String operatingSystem) => switch (operatingSystem) {
    'macos' => macos,
    'windows' => windows,
    _ => linux,
  };
}

/// Where the daemon's socket is. The rules are those of `Paths` in `crates/kinhin-core/src/paths.rs`: the app and the
/// daemon must agree, or they never meet.
String daemonSocketPath({
  required HostOs os,
  required Map<String, String> environment,
  required String workingDirectory,
}) {
  final path = p.Context(style: os == HostOs.windows ? p.Style.windows : p.Style.posix, current: workingDirectory);
  String? variable(String name) => switch (environment[name]) {
    null || '' => null,
    final value => value,
  };
  final home = variable(os == HostOs.windows ? 'USERPROFILE' : 'HOME') ?? '';
  String linuxData() {
    final chosen = variable('XDG_DATA_HOME');
    return chosen != null && path.isAbsolute(chosen) ? chosen : path.join(home, '.local', 'share');
  }

  final chosen = variable('KINHIN_SUPPORT_DIR');
  final support = chosen != null
      ? path.absolute(chosen)
      : path.join(switch (os) {
          HostOs.macos => path.join(home, 'Library', 'Application Support'),
          HostOs.linux => linuxData(),
          HostOs.windows => variable('LOCALAPPDATA') ?? path.join(home, 'AppData', 'Local'),
        }, 'Kinhin');
  return path.join(support, 'daemon.sock');
}
