import 'dart:io';

import 'package:path/path.dart' as p;

import 'login_item.dart';

/// The login items of a Linux desktop: a file per program in `~/.config/autostart`, by the Desktop Application Autostart
/// Specification. nativeapi writes such a file too, but does not see that a desktop's settings turned it off, and says
/// nothing about a failure.
final class XdgLoginItem implements LoginItem {
  /// Creates the list in the [folder], for the program at the path [program].
  XdgLoginItem({required this.folder, required this.program, required this.isSupported});

  /// Creates the list of the user with this [environment], for the running program [executable].
  factory XdgLoginItem.of(Map<String, String> environment, {required String executable, required bool isSupported}) {
    final chosen = environment['XDG_CONFIG_HOME'] ?? '';
    // The specification has a relative path ignored.
    final config = p.posix.isAbsolute(chosen) ? chosen : p.posix.join(environment['HOME'] ?? '/', '.config');
    // An AppImage runs from a folder that is gone when it ends. A program that it starts inherits its variables.
    final (image, content) = (environment['APPIMAGE'], environment['APPDIR']);
    final isImage = image != null && content != null && p.posix.isWithin(content, executable);
    return XdgLoginItem(
      folder: p.posix.join(config, 'autostart'),
      program: isImage ? image : executable,
      isSupported: isSupported,
    );
  }

  /// The file's name: the app's id, as in `linux/CMakeLists.txt`.
  static const fileName = 'com.RabinApps.kinhin_app.desktop';

  /// Where the desktop looks for the files.
  final String folder;

  /// What opens at login.
  final String program;

  @override
  final bool isSupported;

  late final _file = File(p.posix.join(folder, fileName));

  @override
  Future<LoginItemState> state() async => LoginItemState.from(_isOn);

  bool get _isOn {
    final lines = _read();
    // Desktops keep the file of a program that the user turned off in their settings, and mark it.
    return lines.isNotEmpty && !lines.contains('Hidden=true') && !lines.contains('X-GNOME-Autostart-enabled=false');
  }

  @override
  Future<void> turn({required bool on}) async {
    try {
      if (on) {
        _write();
      } else if (_file.existsSync()) {
        _file.deleteSync();
      }
    } on FileSystemException catch (error) {
      throw LoginItemRefused(error.osError?.message ?? error.message);
    }
  }

  /// Points the file at this program, if it names one that is gone: the app was moved, or updated under another name.
  Future<void> follow() async {
    final named = _read().where((line) => line.startsWith(_tryExec)).firstOrNull?.substring(_tryExec.length);
    if (named == null || !_isOn || File(named.replaceAll(r'\\', r'\')).existsSync()) return;
    await turn(on: true);
  }

  static const _tryExec = 'TryExec=';

  List<String> _read() {
    try {
      return _file.readAsLinesSync();
    } on FileSystemException {
      return const [];
    }
  }

  void _write() {
    _file.parent.createSync(recursive: true);
    String value(String text) => text.replaceAll(r'\', r'\\');
    // Quoted as an argument, with the percent sign of a field code doubled, and then escaped as any value.
    final argument = program.replaceAllMapped(RegExp(r'["`$\\]'), (match) => '\\${match[0]}').replaceAll('%', '%%');
    _file.writeAsStringSync('''
[Desktop Entry]
Type=Application
Name=kinhin
Exec=${value('"$argument"')}
$_tryExec${value(program)}
''', flush: true);
  }
}
