import 'package:kinhin_schema/kinhin_schema.dart';

/// Whether telemetry works.
enum TelemetryState {
  /// The daemon exports.
  on,

  /// It is on in the file, but the daemon does not export.
  notRunning,

  /// It is on in the file, and no daemon runs.
  waiting,

  /// It is off.
  off,
}

/// The daemon's telemetry as the Settings page shows it.
final class TelemetryOverview {
  /// Arranges [status], which is null when no daemon runs. [configured] is the switch in `config.yaml`.
  TelemetryOverview(this._status, {required bool configured, required this._now})
    : state = switch (_status) {
        TelemetryStatus(enabled: true) => TelemetryState.on,
        _ when !configured => TelemetryState.off,
        null => TelemetryState.waiting,
        _ => TelemetryState.notRunning,
      };

  final TelemetryStatus? _status;
  final DateTime _now;

  /// Whether it works.
  final TelemetryState state;

  TelemetryStatus? get _running => state == TelemetryState.on ? _status : null;

  /// Each signal with the collector it goes to.
  Map<String, String> get destinations => {
    for (final signal in _running?.signals ?? const <String>[]) signal: _running!.endpoints[signal] ?? '',
  };

  /// Where Prometheus finds the metrics; null when it cannot.
  String? get prometheusUrl => _running?.prometheus == null ? null : 'http://${_running!.prometheus}/metrics';

  /// The last export that failed; null when none did.
  ExportProblem? get problem => switch (_running) {
    TelemetryStatus(:final lastFailure?, :final lastFailureAt?, :final exportFailures) => ExportProblem(
      message: lastFailure,
      age: _now.difference(lastFailureAt.toDateTime()),
      count: exportFailures,
    ),
    _ => null,
  };
}

/// An export that failed.
final class ExportProblem {
  /// Creates the problem.
  const ExportProblem({required this.message, required this.age, required this.count});

  /// Why, in the exporter's words.
  final String message;

  /// How long ago.
  final Duration age;

  /// How many there were so far.
  final int count;

  /// Whether it is likely still so. The exporters report failures only, never that one works again.
  bool get isRecent => age < const Duration(minutes: 5);
}
