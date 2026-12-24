import 'dart:io';

import 'package:path/path.dart' as p;

/// A program that a test wrote in Dart, for tests that start one on every system. Its path has a space, as the one of an
/// installed app can have.
final class TestProgram {
  TestProgram._(this._folder, this.path);

  /// Compiles [source]. This takes a few seconds, so do it once for all tests of a file.
  factory TestProgram.build(String source) {
    final folder = Directory.systemTemp.createTempSync('kinhin test program ');
    final code = File(p.join(folder.path, 'program.dart'))..writeAsStringSync(source);
    // Windows only starts what ends in .exe, and the other systems do not mind.
    final path = p.join(folder.path, 'program.exe');
    final built = Process.runSync(_dart, ['compile', 'exe', code.path, '-o', path]);
    if (built.exitCode != 0) throw StateError('dart compile failed: ${built.stdout}${built.stderr}');
    return TestProgram._(folder, path);
  }

  /// The Dart that belongs to this Flutter. Tests run in `flutter_tester`, somewhere below the same `cache` folder.
  static String get _dart {
    final name = Platform.isWindows ? 'dart.exe' : 'dart';
    for (var folder = p.dirname(Platform.resolvedExecutable); folder != p.dirname(folder); folder = p.dirname(folder)) {
      final dart = p.join(folder, 'dart-sdk', 'bin', name);
      if (File(dart).existsSync()) return dart;
    }
    throw StateError('no Dart SDK near ${Platform.resolvedExecutable}');
  }

  final Directory _folder;

  /// Where the program is.
  final String path;

  /// Deletes it.
  Future<void> delete() => deleteFolder(_folder);
}

/// Deletes [folder]. Windows keeps the files of a program for a moment after its end, so it is tried for a while.
Future<void> deleteFolder(Directory folder) async {
  for (var tries = 0; ; tries++) {
    try {
      return folder.deleteSync(recursive: true);
    } on FileSystemException {
      if (tries == 50) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
