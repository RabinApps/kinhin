import 'dart:io';

import 'package:path/path.dart' as p;

import '../rpc/rpc_failure.dart';
import '../schema/settings.dart';

/// The command `kinhin` in a terminal: a link to the CLI in the app, for installs that did not make one. Only a link into
/// another copy of the app is ever replaced; any other `kinhin` is left alone. `CommandLineTool.swift`.
final class CommandLineLink {
  /// Creates the link of the user whose home folder is [home] to the CLI at [_cli], which is null in a build without one.
  /// The app itself is the program at [_app]. [_goesAway] is whether it runs from a disk image.
  CommandLineLink({
    required this._cli,
    required this._app,
    required String home,
    required this._goesAway,
    required this._canWrite,
    List<String>? folders,
  }) : folders = folders ?? ['/opt/homebrew/bin', '/usr/local/bin', p.join(home, '.local', 'bin')];

  final String? _cli;
  final String _app;
  final Future<bool> Function() _goesAway;
  final bool Function(String folder) _canWrite;

  /// Searched in this order; the first `kinhin` found is the one that counts. The last one is made when it is missing, and
  /// a shell may not search it.
  final List<String> folders;

  String _linkIn(String folder) => p.join(folder, 'kinhin');

  /// What the command is now.
  Future<CommandLineTool> look() async {
    final cli = _cli;
    if (cli == null) return const CommandLineTool(CommandLineState.notBundled);
    if (await _goesAway()) return const CommandLineTool(CommandLineState.needsMove);
    final ours = await _resolved(cli);
    // The package of a Linux system puts its link here, where a user cannot.
    for (final folder in [...folders, '/usr/bin']) {
      final path = _linkIn(folder);
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (type != FileSystemEntityType.link) {
        return CommandLineTool(CommandLineState.foreign, path: path, source: _installerOf(path));
      }
      final resolved = await _resolved(path);
      if (resolved == ours) {
        return CommandLineTool(CommandLineState.installed, path: path, needsPath: folder == folders.last);
      }
      if (_isInAnApp(await Link(path).target()) || _isInAnApp(resolved)) {
        return CommandLineTool(CommandLineState.otherCopy, path: path);
      }
      return CommandLineTool(CommandLineState.foreign, path: path, source: _installerOf(resolved));
    }
    for (final folder in folders) {
      if (await Directory(folder).exists() ? _canWrite(folder) : folder == folders.last) {
        return CommandLineTool(CommandLineState.notInstalled, path: folder);
      }
    }
    return const CommandLineTool(CommandLineState.noWritableFolder);
  }

  /// Makes the link, or points one that leads into another copy of the app at this one. It looks again first, so that a
  /// `kinhin` that appeared in the meantime stays. Throws a [DaemonRefused] when the system does not let it.
  Future<void> install() async {
    final tool = await look();
    try {
      switch (tool.state) {
        case CommandLineState.notInstalled:
          await Directory(tool.path).create(recursive: true);
          // Fails when something is there.
          await Link(_linkIn(tool.path)).create(_cli!);
        case CommandLineState.otherCopy:
          await Link(tool.path).update(_cli!);
        // What is on disk changed since it was shown, and the card shows it next.
        case _:
      }
    } on FileSystemException catch (error) {
      throw DaemonRefused(error.osError?.message ?? error.message);
    }
  }

  static Future<String> _resolved(String path) async {
    try {
      return await File(path).resolveSymbolicLinks();
    } on FileSystemException {
      // It leads nowhere.
      return p.normalize(path);
    }
  }

  /// On macOS the path tells. Elsewhere the app and its CLI are beside each other, under any name of folder.
  bool _isInAnApp(String path) =>
      path.contains('/kinhin.app/Contents/') ||
      (p.isAbsolute(path) &&
          p.basename(_app) != 'kinhin' &&
          File(p.join(p.dirname(path), p.basename(_app))).existsSync());

  /// Who installed the program at [path], when that is known. `InstallSource.classify`.
  static String? _installerOf(String path) {
    if (path.contains('/Cellar/kinhin-cli/')) return 'brew formula';
    final [prefix, ...packages] = path.split('/lib/node_modules/');
    // Inside a project, or in the store of pnpm, it is not npm's to look after.
    final isGlobal = packages.length == 1 && !prefix.contains('/node_modules') && !path.contains('/.pnpm/');
    if (isGlobal && packages.single.startsWith(RegExp('@kinhin/cli|kinhin-cli'))) return 'npm';
    return RegExp(r'/kinhin/versions/[^/]+/kinhin$').hasMatch(path) ? 'managed CLI' : null;
  }
}
