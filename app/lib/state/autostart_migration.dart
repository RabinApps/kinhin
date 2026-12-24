import 'dart:io';

import 'app_log.dart';
import 'app_preferences.dart';
import 'daemon_problem.dart';

/// Carries what the SwiftUI app stored about starting the fleet into [config], once: on a machine without a daemon where
/// the switch was not on, `autostart: false`, so that installing the daemon starts no VMs that nobody asked for.
/// `migrateAutoStart` in `FleetController+Launch.swift`. Gives why that could not be written; then no daemon may be
/// installed.
Future<DaemonProblem?> moveAutostart(
  AppPreferences preferences,
  Future<({bool isOn, bool isMoved})> Function() readOld, {
  required bool hasDaemon,
  required File config,
  AppLog? log,
}) async {
  if (preferences.autostartMoved) return null;
  if (!hasDaemon && !await _isDone(readOld, log)) {
    final String text;
    try {
      text = await config.exists() ? await config.readAsString() : '';
    } on FileSystemException catch (error) {
      // The daemon cannot read it either and says so. The next start tries again.
      log?.warn('app', 'could not read config.yaml: ${error.message}');
      return null;
    }
    // Without settings the wizard comes first, and the user starts the fleet there.
    if (text.isNotEmpty && !_says.hasMatch(text)) {
      final problem = await _add(config, text);
      if (problem != null) {
        log?.warn('app', 'could not write autostart to config.yaml: $problem');
        return AutostartNotWritten(problem);
      }
    }
  }
  preferences.autostartMoved = true;
  return null;
}

/// Whether the SwiftUI app moved the setting itself, or its switch was on. When it cannot be read it counts as off:
/// a fleet that waits for its user does no harm.
Future<bool> _isDone(Future<({bool isOn, bool isMoved})> Function() readOld, AppLog? log) async {
  try {
    final old = await readOld().timeout(const Duration(seconds: 2));
    return old.isOn || old.isMoved;
  } on Exception catch (error) {
    log?.warn('app', 'could not read the old autostart setting: $error');
    return false;
  }
}

final _says = RegExp(r'''^(["']?)autostart\1\s*:''', multiLine: true);

/// Adds the setting to the end of [config], which holds [text]. Gives why that did not work.
Future<String?> _add(File config, String text) async {
  final lines = [
    for (final line in text.split(RegExp(r'\r?\n')))
      if (line.trim().isNotEmpty && !line.trimLeft().startsWith('#')) line,
  ];
  if (lines.firstOrNull?.trimRight() == '---') lines.removeAt(0);
  // A line can only be added to a plain list of settings, and only to the one document that counts.
  final isPlain = lines.isEmpty || lines.first.startsWith(RegExp(r'''[\w"']'''));
  if (!isPlain || lines.any(RegExp(r'^(---|\.\.\.)(\s|$)').hasMatch)) {
    return 'config.yaml has an unusual form. Add `autostart: false` to it.';
  }
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  try {
    // Adding to the file keeps who may read it, and a link stays a link.
    await config.writeAsString(
      '${text.endsWith('\n') ? '' : newline}autostart: false$newline',
      mode: FileMode.append,
      flush: true,
    );
    return null;
  } on FileSystemException catch (error) {
    return error.osError?.message ?? error.message;
  }
}
