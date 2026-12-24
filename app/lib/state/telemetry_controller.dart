import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/settings_client.dart';
import 'live_controller.dart';

/// What the daemon exports.
final class TelemetryController extends LiveController<TelemetryStatus> {
  /// Creates the controller of the telemetry behind [_client].
  TelemetryController(this._client);

  /// How long the daemon takes to start or stop its exporters after a change of `config.yaml`.
  static const settlingTime = Duration(seconds: 2);

  final SettingsClient _client;
  String? _addressDraft;

  /// What the user typed as the Prometheus address and has not saved; null when that is nothing. It is here because the
  /// page is built anew when the window crosses a breakpoint.
  String? get addressDraft => _addressDraft;
  set addressDraft(String? address) {
    _addressDraft = address;
    notify();
  }

  /// Whether a change is on its way to the exporters, so that the last answer is about the time before it.
  bool get settling => pending != null;

  @override
  Future<TelemetryStatus> fetch() => _client.telemetry();

  /// Waits until the daemon has applied a change, and then looks.
  Future<void> settle() => act(#settle, () => Future.delayed(settlingTime));
}
