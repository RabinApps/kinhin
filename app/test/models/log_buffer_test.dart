import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/log_buffer.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

LogEntry _entry(int seq, {String level = 'info', String component = 'fleet', String message = 'hello'}) => LogEntry(
  seq: seq,
  level: level,
  component: component,
  message: message,
  timestamp: ReferenceDate.fromDateTime(DateTime(2026, 12, 24, 12, 4, 11)),
);

void main() {
  test('the search looks at the message, the component and the level', () {
    final entry = _entry(1, level: 'warn', component: 'forge', message: 'Poll slow');
    for (final query in ['', 'poll', 'FORGE', 'Warn']) {
      expect(LogFilter(query: query).matches(entry), isTrue, reason: query);
    }
    expect(const LogFilter(query: 'image').matches(entry), isFalse);
  });

  test('a level shows itself and what is worse', () {
    List<String> shown(LogLevel least) => [
      for (final level in ['debug', 'info', 'warn', 'error', 'trace'])
        if (LogFilter(minLevel: least).matches(_entry(1, level: level))) level,
    ];
    expect(shown(LogLevel.debug), ['debug', 'info', 'warn', 'error', 'trace']);
    expect(shown(LogLevel.info), ['info', 'warn', 'error']);
    expect(shown(LogLevel.warn), ['warn', 'error']);
    expect(shown(LogLevel.error), ['error']);
  });

  test('adds only new lines, also from a daemon that started again', () {
    final buffer = LogBuffer()
      ..add([_entry(1), _entry(2)])
      ..add([_entry(1), _entry(2), _entry(3)])
      ..add([]);
    expect(buffer.entries.map((entry) => entry.seq), [1, 2, 3]);
    buffer.add([_entry(1)]);
    expect(buffer.entries.map((entry) => entry.seq), [1, 2, 3, 1]);
  });

  test('drops the oldest lines when it is full', () {
    const full = LogBuffer.capacity + LogBuffer.slack;
    final buffer = LogBuffer()..add([for (var seq = 1; seq <= full; seq++) _entry(seq)]);
    expect(buffer.entries, hasLength(full));
    buffer.add([_entry(full + 1)]);
    expect(buffer.entries, hasLength(LogBuffer.capacity));
    expect(buffer.entries.last.seq, full + 1);
  });

  test('a copied message cannot pass for another line', () {
    expect(
      logLine(_entry(1, message: 'one\n2026-12-24 12:04:12 [error] [fleet] two')),
      '2026-12-24 12:04:11 [info] [fleet] one\n    2026-12-24 12:04:12 [error] [fleet] two',
    );
  });

  test('finds every place of a text, in capitals or not', () {
    LogEntry entry(int seq, String message) =>
        LogEntry(seq: seq, timestamp: const ReferenceDate(0), level: 'info', component: 'fleet', message: message);
    final entries = [entry(1, 'Fleet up, fleet.'), entry(2, 'x'), entry(3, 'a.b')];
    expect(
      [for (final match in findInLog(entries, 'FLEET')) (match.entry.seq, match.start, match.end)],
      [(1, 0, 5), (1, 7, 12), (1, 17, 22), (2, 0, 5), (3, 0, 5)],
    );
    expect(findInLog(entries, '.'), hasLength(2), reason: 'it is a text and not a pattern');
    expect(findInLog(entries, ''), isEmpty);
    expect({...findInLog(entries, 'x'), ...findInLog(entries, 'x')}, hasLength(1));
  });
}
