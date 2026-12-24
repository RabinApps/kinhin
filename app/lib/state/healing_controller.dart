import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import 'live_controller.dart';

/// What kinhin repairs by itself, and what waits for the user.
final class HealingController extends LiveController<HealingSnapshot> {
  /// Creates the controller.
  HealingController(this._client);

  final DiagnosticsClient _client;

  @override
  Future<HealingSnapshot> fetch() => _client.healing();

  /// Carries out the fix of the event [id].
  Future<void> approve(String id) => act(#approve, () => _client.approveHealing(id));

  /// Closes the event [id] without a fix.
  Future<void> dismiss(String id) => act(#dismiss, () => _client.dismissHealing(id));
}
