import '../settings_client.dart';
import 'fake_connection.dart';

/// The Settings page, in memory.
final class FakeSettingsClient implements SettingsClient {
  /// Creates it on [connection].
  FakeSettingsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;
}
