import '../tasks_client.dart';
import 'fake_connection.dart';

/// The Tasks page, in memory.
final class FakeTasksClient implements TasksClient {
  /// Creates it on [connection].
  FakeTasksClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
