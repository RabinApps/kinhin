import 'package:kinhin_schema/kinhin_schema.dart';

/// What the app can ask of the daemon, as Dart calls. Every method throws an `RpcFailure` when it gets no good answer.
///
/// Pages and state depend on this, never on the socket, so tests and demos run on `FakeKinhinClient`.
abstract interface class KinhinClient {
  /// The fleet right now. [includeUsage] adds CPU and memory, which the daemon has to sample.
  Future<FleetStatus> status({required bool includeUsage});

  /// Starts the fleet.
  Future<void> start();

  /// Stops the fleet.
  Future<void> stop();

  /// Pauses the fleet: running jobs finish, no new ones start.
  Future<void> pause();

  /// Ends a pause.
  Future<void> resume();

  /// Stops the instance [id] and removes it, with any job on it.
  Future<void> deleteVm(String id);

  /// Runs the queued job [id] next, after the jobs already pinned.
  Future<void> pinQueuedJob(String id);

  /// Puts the queued job [id] back in its place.
  Future<void> unpinQueuedJob(String id);
}
