import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/log_buffer.dart';
import 'log_file.dart';
import 'log_redactor.dart';

/// What the app itself did and what went wrong with it, beside the daemon's own log. It has the format of
/// `kinhin.log`, and never holds a credential.
final class AppLog {
  /// Creates the log. Its lines also go to [file].
  AppLog({this.file, this.now = DateTime.now});

  /// Where the lines stay after the app ends; null when they do not.
  final LogFile? file;

  /// The clock.
  final DateTime Function() now;

  final LogRedactor _redactor = LogRedactor();
  final LogBuffer _lines = LogBuffer();
  int _lastSeq = 0;

  /// The newest lines, the oldest first.
  List<LogEntry> get entries => _lines.entries;

  /// Notes something that happened, in the part [component] of the app.
  void info(String component, String message) => _add(LogLevel.info, component, message);

  /// Notes something that the user may need to know.
  void warn(String component, String message) => _add(LogLevel.warn, component, message);

  /// Notes something that went wrong.
  void error(String component, String message) => _add(LogLevel.error, component, message);

  /// Hides [secret] in every later line. Called for each credential that the user gives the app.
  void hide(String secret) => _redactor.hide(secret);

  /// [text] as a line would have it: without credentials and without anything that a terminal would act on.
  ///
  /// The control characters go first, so that a credential which one of them splits is whole again.
  String clean(String text) => _redactor.redact(text.replaceAll(_controls, '').replaceAll(_lineSeparators, ' '));

  void _add(LogLevel level, String component, String message) {
    final entry = LogEntry(
      timestamp: ReferenceDate.fromDateTime(now()),
      level: level.name,
      component: component,
      message: clean(message),
      seq: ++_lastSeq,
    );
    _lines.add([entry]);
    file?.write(logLine(entry));
  }
}

/// Escape sequences (titles, clipboard writes, cursor movement and colours), every other control character but tab and
/// line break, and what reorders the text around it.
final _controls = RegExp(
  r'(?:\x1B[\]PX^_]|[\x90\x98\x9D-\x9F])[^\x07\x18\x1A\x1B\x9C\n]*(?:\x07|\x18|\x1A|\x9C|\x1B\\)?'
  r'|(?:\x1B\[|\x9B)[\x20-\x3F]*[\x40-\x7E]?'
  r'|\x1B[\x20-\x2F]*[\x30-\x7E]?'
  r'|[\x00-\x08\x0B-\x1F\x7F-\x9F\u202A-\u202E\u2066-\u2069]',
);
final _lineSeparators = RegExp(r'[\u2028\u2029]');
