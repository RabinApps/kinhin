import '../diagnostics_client.dart';
import 'fake_connection.dart';

/// The Diagnostics page, in memory.
final class FakeDiagnosticsClient implements DiagnosticsClient {
  /// Creates it on [connection].
  FakeDiagnosticsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
