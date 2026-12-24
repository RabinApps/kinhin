import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/host_info.dart';
import '../host_client.dart';
import 'fake_connection.dart';

/// A Mac in memory, or with [system] another machine.
final class FakeHostClient implements HostClient {
  /// Creates it on [connection].
  FakeHostClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// The machine's system. It decides the runtimes.
  HostSystem system = HostSystem.macos;

  /// Whether the daemon can run jobs on the machine itself.
  bool hasHostMode = true;

  /// Whether the wizard was finished.
  bool setupComplete = true;

  /// Why there is no fleet; null while there is one.
  SetupProblem? setupProblem;

  /// Its version. Another one is another daemon.
  String daemonVersion = '1.8.0';

  @override
  Future<HostInfo> info() async {
    connection.check();
    final mac = system == HostSystem.macos;
    return HostInfo(
      system: system,
      name: mac ? 'mac-studio' : 'runner-01',
      chip: mac ? 'Apple M2 Max' : 'AMD Ryzen 9',
      cpus: 12,
      memoryGb: 32,
      runtimes: [
        if (mac) ...[RuntimeId.tart, RuntimeId.appleContainer],
        RuntimeId.docker,
        if (hasHostMode) RuntimeId.host,
      ],
      setupComplete: setupComplete,
      setupProblem: setupProblem,
      daemonVersion: daemonVersion,
    );
  }
}
