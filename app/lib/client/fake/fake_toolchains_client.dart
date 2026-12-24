import '../toolchains_client.dart';
import 'fake_connection.dart';

/// The Toolchains page, in memory.
final class FakeToolchainsClient implements ToolchainsClient {
  /// Creates it on [connection].
  FakeToolchainsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
