import '../runtimes_client.dart';
import 'fake_connection.dart';

/// The Runtimes page, in memory.
final class FakeRuntimesClient implements RuntimesClient {
  /// Creates it on [connection].
  FakeRuntimesClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
