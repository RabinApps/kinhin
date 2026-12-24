import '../isolation_client.dart';
import 'fake_connection.dart';

/// The Isolation page, in memory.
final class FakeIsolationClient implements IsolationClient {
  /// Creates it on [connection].
  FakeIsolationClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
