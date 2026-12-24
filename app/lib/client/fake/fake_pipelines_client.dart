import '../pipelines_client.dart';
import 'fake_connection.dart';

/// The pipeline sheet and the queue's ETA, in memory.
final class FakePipelinesClient implements PipelinesClient {
  /// Creates it on [connection].
  FakePipelinesClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
