import '../schema/host_info.dart';

/// Asks about the daemon's machine.
abstract interface class HostClient {
  /// The machine, and whether setup is done.
  Future<HostInfo> info();
}
