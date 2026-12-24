import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import '../models/log_buffer.dart';
import 'live_controller.dart';

/// The daemon's log, and how the user looks at it.
final class LogsController extends LiveController<List<LogEntry>> {
  /// Creates the controller. It looks for new lines every second.
  LogsController(this._client) : super(watchedInterval: const Duration(seconds: 1));

  final DiagnosticsClient _client;
  final LogBuffer _buffer = LogBuffer();
  LogFilter _filter = const LogFilter();
  bool _follow = true;

  @override
  Future<List<LogEntry>> fetch() async {
    _buffer.add(await _client.logs());
    return _buffer.entries;
  }

  /// Which lines show.
  LogFilter get filter => _filter;
  set filter(LogFilter filter) {
    _filter = filter;
    notify();
  }

  /// Whether the newest line stays in view.
  bool get follow => _follow;
  set follow(bool follow) {
    _follow = follow;
    notify();
  }

  /// The lines that match the [filter].
  List<LogEntry> get visible => (value ?? const []).where(_filter.matches).toList();

  /// The folder with the log files.
  Future<String> folder() => _client.logsFolder();
}
