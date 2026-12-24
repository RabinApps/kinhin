import 'package:kinhin_schema/kinhin_schema.dart';

/// The system a daemon runs on.
enum HostSystem {
  /// macOS.
  macos,

  /// Linux.
  linux,

  /// Windows.
  windows,
}

/// The machine the daemon runs on. The app asks this and never decides from its own system what a host can do.
final class HostInfo {
  /// Creates the answer.
  const HostInfo({
    required this.system,
    required this.name,
    required this.chip,
    required this.cpus,
    required this.memoryGb,
    required this.runtimes,
    required this.setupComplete,
    required this.daemonVersion,
  });

  /// Its system.
  final HostSystem system;

  /// Its name on the network.
  final String name;

  /// Its processor.
  final String chip;

  /// Its cores.
  final int cpus;

  /// Its memory.
  final int memoryGb;

  /// The runtimes that can work here. The cards of others are left out.
  final List<RuntimeId> runtimes;

  /// False until the setup wizard was finished.
  final bool setupComplete;

  /// The daemon's version.
  final String daemonVersion;
}
