import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import '../models/log_buffer.dart';
import '../rpc/rpc_failure.dart';
import 'app_log.dart';
import 'live_controller.dart';

/// The lines of the daemon and of the app itself in the order of time, and how the user looks at them.
final class LogsController extends LiveController<List<LogEntry>> {
  /// Creates the controller. It looks for new lines every second.
  LogsController(this._client, {this._log}) : super(watchedInterval: const Duration(seconds: 1));

  final DiagnosticsClient _client;
  final AppLog? _log;
  final LogBuffer _buffer = LogBuffer();
  List<LogEntry>? _lines;
  int _appSeq = 0;
  int _daemonSeq = 0;
  int _seq = 0;
  LogFilter _filter = const LogFilter();
  bool _follow = true;

  @override
  Future<List<LogEntry>> fetch() async {
    try {
      return _merge(await _client.logs());
    } on RpcFailure {
      _merge(const []);
      rethrow;
    }
  }

  /// Also without the daemon there are the app's own lines, which may say why.
  @override
  List<LogEntry>? get value => (_lines?.isEmpty ?? true) ? super.value : _lines;

  /// Adds what is new in both logs. Each counts its own lines, so they get new numbers here.
  List<LogEntry> _merge(List<LogEntry> daemon) {
    // A restarted daemon counts from the start again.
    if (daemon.isNotEmpty && daemon.last.seq < _daemonSeq) _daemonSeq = 0;
    final app = _log?.entries ?? const [];
    final fresh = [...app.where((it) => it.seq > _appSeq), ...daemon.where((it) => it.seq > _daemonSeq)];
    if (app.isNotEmpty) _appSeq = app.last.seq;
    if (daemon.isNotEmpty) _daemonSeq = daemon.last.seq;
    // Lines of the same moment stay in their order.
    final order = [for (final (index, line) in fresh.indexed) (line.timestamp.toDateTime(), index, line)]
      ..sort(
        (a, b) => switch (a.$1.compareTo(b.$1)) {
          0 => a.$2 - b.$2,
          final order => order,
        },
      );
    _buffer.add([
      for (final (_, _, line) in order)
        LogEntry(
          timestamp: line.timestamp,
          level: line.level,
          component: line.component,
          message: line.message,
          seq: ++_seq,
        ),
    ]);
    return _lines = _buffer.entries;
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
