import 'dart:io';

import 'app_log.dart';

/// Remembers over the end of the app what failed in it, so that the next start can tell the user. An app that the user
/// quits has nothing to tell.
final class FailureRecord {
  /// Reads what the last run left in [directory]. Without one the record ends with the program.
  FailureRecord(this._log, [Directory? directory])
    : _file = directory == null ? null : File.fromUri(directory.absolute.uri.resolve(fileName)) {
    _last = _read();
    clear();
  }

  /// The file's name.
  static const fileName = 'app-failure.txt';

  final AppLog _log;
  final File? _file;
  String? _last;
  String? _newest;

  /// Why the last run failed; null when it ended well.
  String? get last => _last;

  /// Notes that nothing in the app handled [error]. The next start tells the first one of this run: the others often
  /// follow from it.
  void note(Object error, StackTrace? trace) {
    final reason = _log.clean(_describe(error));
    // The same failure can come back with every frame.
    if (reason == _newest) return;
    final isFirst = _newest == null;
    _newest = reason;
    final frames = '${trace ?? ''}'.trim().split('\n').take(12);
    _log.error('app', ['unhandled: $reason', ...frames.where((line) => line.isNotEmpty)].join('\n'));
    if (!isFirst) return;
    try {
      _file
        ?..parent.createSync(recursive: true)
        ..writeAsStringSync(reason, flush: true);
    } on FileSystemException catch (error) {
      _log.warn('app', 'could not remember the failure: ${error.message}');
    }
  }

  /// Forgets this run's failure, because the user ends the app.
  void clear() {
    try {
      if (_file?.existsSync() ?? false) _file!.deleteSync();
    } on FileSystemException catch (error) {
      _log.warn('app', 'could not forget the last failure: ${error.message}');
    }
  }

  String? _read() {
    try {
      final reason = _file?.readAsStringSync().trim() ?? '';
      return reason.isEmpty ? null : reason;
    } on FileSystemException {
      return null;
    }
  }

  /// Without the text that could not be read: it may be the user's, such as a part of `config.yaml`.
  static String _describe(Object error) => switch (error) {
    FormatException(:final message) => 'FormatException: $message',
    _ => '$error',
  };
}
