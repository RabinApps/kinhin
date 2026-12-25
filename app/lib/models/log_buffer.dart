import 'package:kinhin_schema/kinhin_schema.dart';

/// The least a line of the log must be to show.
enum LogLevel {
  /// Every line.
  debug,

  /// Information and up.
  info,

  /// Warnings and errors.
  warn,

  /// Only errors.
  error,
}

/// The lines of the log to show.
final class LogFilter {
  /// Creates a filter. An empty [query] matches every line.
  const LogFilter({this.query = '', this.minLevel = LogLevel.debug});

  /// What the message, the component or the level contains, in capitals or not.
  final String query;

  /// The least level.
  final LogLevel minLevel;

  /// Whether it can hide a line.
  bool get isActive => query.isNotEmpty || minLevel != LogLevel.debug;

  /// Whether [entry] shows. A level that this version does not know shows only among all lines.
  bool matches(LogEntry entry) {
    final level = LogLevel.values.asNameMap()[entry.level] ?? LogLevel.debug;
    if (level.index < minLevel.index) return false;
    final wanted = query.toLowerCase();
    return [entry.message, entry.component, entry.level].any((text) => text.toLowerCase().contains(wanted));
  }
}

/// The daemon's log as far as this app saw it. It keeps lines that the daemon has dropped, or lost in a restart.
final class LogBuffer {
  /// How many lines it keeps.
  static const capacity = 2000;

  /// How far it grows past [capacity], so that lines are dropped seldom and many at once.
  static const slack = 500;

  final List<LogEntry> _entries = [];
  int _lastSeq = 0;

  /// The lines, the oldest first.
  List<LogEntry> get entries => List.unmodifiable(_entries);

  /// Adds what is new in [answer], the daemon's newest lines.
  void add(List<LogEntry> answer) {
    if (answer.isEmpty) return;
    // A restarted daemon counts from the start again.
    if (answer.last.seq < _lastSeq) _lastSeq = 0;
    _entries.addAll(answer.where((entry) => entry.seq > _lastSeq));
    _lastSeq = answer.last.seq;
    if (_entries.length > capacity + slack) _entries.removeRange(0, _entries.length - capacity);
  }
}

/// A line for the clipboard: `2026-12-24 12:04:11 [info] [fleet] runner vm-a1 started`, in local time, as in the log
/// files.
String logLine(LogEntry entry) {
  // Further lines are indented, so text inside a message cannot pass for a line of its own.
  final message = entry.message.replaceAll('\n', '\n    ');
  final time = entry.timestamp.toDateTime().toLocal().toIso8601String().substring(0, 19).replaceFirst('T', ' ');
  return '$time [${entry.level}] [${entry.component}] $message';
}

/// What a line of the log says after its time and level: "fleet: runner vm-a1 started".
String logText(LogEntry entry) => '${entry.component}: ${entry.message}';

/// One place in the log where a searched text is.
final class LogMatch {
  /// Creates the place.
  const LogMatch(this.entry, this.start, this.end);

  /// The line.
  final LogEntry entry;

  /// Where the text starts in [logText].
  final int start;

  /// Where it ends.
  final int end;

  @override
  bool operator ==(Object other) => other is LogMatch && identical(other.entry, entry) && other.start == start;

  @override
  int get hashCode => Object.hash(identityHashCode(entry), start);
}

/// Every place in [entries] that has [text], in capitals or not. There is none for an empty text.
List<LogMatch> findInLog(List<LogEntry> entries, String text) {
  if (text.isEmpty) return const [];
  final pattern = RegExp(RegExp.escape(text), caseSensitive: false, unicode: true);
  return [
    for (final entry in entries)
      for (final match in pattern.allMatches(logText(entry))) LogMatch(entry, match.start, match.end),
  ];
}
