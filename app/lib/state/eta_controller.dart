import '../client/pipelines_client.dart';
import '../schema/queue_eta.dart';
import 'live_controller.dart';

/// When the queue will be clear, and how long each job still needs.
final class EtaController extends LiveController<QueueEta> {
  /// Creates the controller of the estimates behind [_client].
  EtaController(this._client);

  final PipelinesClient _client;

  @override
  Future<QueueEta> fetch() => _client.eta();
}
