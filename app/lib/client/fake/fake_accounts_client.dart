import '../accounts_client.dart';
import 'fake_connection.dart';

/// The Accounts page and the setup wizard, in memory.
final class FakeAccountsClient implements AccountsClient {
  /// Creates it on [connection].
  FakeAccountsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
