import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../words/common_words.dart';

/// The words that several panes of Diagnostics use.
extension DiagnosticsText on Translations {
  /// How long before [now] something happened: "2m ago".
  String ago(DateTime date, DateTime now) {
    final age = now.difference(date);
    return diagnostics.ago(time: shortTime(age.isNegative ? Duration.zero : age));
  }

  /// A load: "CPU 80% · RAM 2/4 GB". Empty when nothing was measured.
  String load(ResourceUsage? usage) => [
    if (usage?.cpuPercent case final percent?) fleet.lane.cpu(percent: percent.round()),
    if (usage?.memoryUsedMb case final used?)
      switch (usage?.memoryLimitMb) {
        final limit? when limit > 0 => fleet.lane.memoryOf(used: _short(used / 1024), limit: _short(limit / 1024)),
        _ => fleet.lane.memory(used: _short(used / 1024)),
      },
  ].join(' · ');
}

/// A size in the units of a file manager: "1.2 GB", "245 MB".
String fileSize(num bytes) => switch (bytes) {
  >= 1e9 => '${_short(bytes / 1e9)} GB',
  >= 1e6 => '${(bytes / 1e6).round()} MB',
  _ => '${(bytes / 1e3).ceil()} KB',
};

/// A measured time: "820 ms", "6.2 s", "1.6 min".
String measuredTime(double milliseconds) => switch (milliseconds) {
  < 1000 => '${_short(milliseconds)} ms',
  < 60000 => '${_short(milliseconds / 1000)} s',
  _ => '${_short(milliseconds / 60000)} min',
};

/// At most one decimal, and none when it is zero: 8, 7.5.
String _short(double number) {
  final text = number.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
