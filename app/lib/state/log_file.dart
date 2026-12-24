import 'dart:io';

/// A log file that only its owner can read. When a line would push it past [maxBytes] it becomes `<name>.1`, the one
/// before that `.2`, and so on, as `RotatingLogFile` does in the Swift app.
final class LogFile {
  /// Creates the log called [name] in [folder]. Both are made with the first line.
  LogFile(this.folder, String name, {this.maxBytes = 5 * 1024 * 1024, this.keep = 3, StringSink? problems})
    : path = '${folder.path}${Platform.pathSeparator}$name',
      _problems = problems ?? stderr;

  /// Where it is.
  final Directory folder;

  /// The file that is written now.
  final String path;

  /// How large it gets.
  final int maxBytes;

  /// How many older files stay.
  final int keep;

  final StringSink _problems;
  bool _isRestricted = false;
  bool _hasFailed = false;

  /// Adds [line]. The app goes on without a log when that fails, and says so once.
  ///
  /// The file is open only while it is written: on Windows an open file has a fixed name and cannot be deleted.
  void write(String line) {
    try {
      _prepare();
      final file = File(path);
      if (file.existsSync() && file.lengthSync() > 0 && file.lengthSync() + line.length > maxBytes) _rotate();
      file.writeAsStringSync('$line\n', mode: FileMode.append);
      if (!_isRestricted) _restrict(path, '600');
      _isRestricted = true;
    } on IOException catch (error) {
      if (!_hasFailed) _problems.writeln('kinhin: could not write the log: $error; continuing without file logging');
      _hasFailed = true;
    }
  }

  void _prepare() {
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
      _restrict(folder.path, '700');
    }
    // Someone could have put a link there, to have the app write into another file.
    if (FileSystemEntity.typeSync(path, followLinks: false) case final type
        when type != FileSystemEntityType.file && type != FileSystemEntityType.notFound) {
      throw FileSystemException('not a file', path);
    }
  }

  void _rotate() {
    try {
      // First, so that the older files stay as they are when it fails.
      File(path).renameSync('$path.0');
      _isRestricted = false;
      for (var number = keep - 1; number > 0; number--) {
        final older = File('$path.$number');
        if (older.existsSync()) older.renameSync('$path.${number + 1}');
      }
      File('$path.0').renameSync('$path.1');
    } on FileSystemException {
      // On Windows a viewer that has the file open is in the way of the new name, so there is a while to close it.
      final file = File(path);
      if (file.existsSync() && file.lengthSync() < 2 * maxBytes) return;
      // An empty file still keeps the log small.
      file.writeAsStringSync('');
    }
  }

  static void _restrict(String path, String mode) {
    if (!Platform.isWindows) Process.runSync('chmod', [mode, path]);
  }
}
