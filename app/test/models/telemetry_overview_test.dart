import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/telemetry_overview.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24, 12);
  TelemetryStatus status({bool enabled = true, String? prometheus, Duration? failedAgo}) => TelemetryStatus(
    enabled: enabled,
    signals: const ['metrics', 'traces'],
    endpoints: const {'metrics': 'https://collector.example/v1/metrics'},
    exportFailures: 3,
    jobAttributes: const [],
    prometheus: prometheus,
    lastFailure: failedAgo == null ? null : 'connection refused',
    lastFailureAt: failedAgo == null ? null : ReferenceDate.fromDateTime(now.subtract(failedAgo)),
  );
  TelemetryOverview overview(TelemetryStatus? status, {bool configured = true}) =>
      TelemetryOverview(status, configured: configured, now: now);

  test('tells the states apart', () {
    expect(overview(null, configured: false).state, TelemetryState.off);
    expect(overview(status(enabled: false), configured: false).state, TelemetryState.off);
    expect(overview(null).state, TelemetryState.waiting);
    expect(overview(status(enabled: false)).state, TelemetryState.notRunning);
    expect(overview(status()).state, TelemetryState.on);
  });

  test('shows where the signals go only while it runs', () {
    final on = overview(status(prometheus: '127.0.0.1:9464'));
    expect(on.destinations, {'metrics': 'https://collector.example/v1/metrics', 'traces': ''});
    expect(on.prometheusUrl, 'http://127.0.0.1:9464/metrics');
    expect((on.problem, overview(status()).prometheusUrl), (null, null));
    final off = overview(status(enabled: false, prometheus: 'x', failedAgo: Duration.zero));
    expect((off.destinations.length, off.prometheusUrl, off.problem), (0, null, null));
  });

  test('an old problem is history', () {
    final recent = overview(status(failedAgo: const Duration(seconds: 30))).problem!;
    expect((recent.message, recent.count, recent.isRecent), ('connection refused', 3, true));
    expect(recent.age, const Duration(seconds: 30));
    expect(overview(status(failedAgo: const Duration(hours: 1))).problem!.isRecent, isFalse);
  });
}
