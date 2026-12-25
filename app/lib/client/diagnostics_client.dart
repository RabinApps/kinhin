import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/container_action.dart';
import '../schema/doctor_report.dart';

/// Health, logs, benchmarks and containers.
abstract interface class DiagnosticsClient {
  /// Checks the machine. It takes some seconds.
  Future<DoctorReport> doctor();

  /// Asks the Keychain for every stored token, so that the user can allow this build to read them. It waits for the user.
  Future<CredentialRepairReply> repairCredentials();

  /// What kinhin repaired by itself, and what waits for the user. The newest event is first.
  Future<HealingSnapshot> healing();

  /// Carries out the fix of the event [id].
  Future<void> approveHealing(String id);

  /// Closes the event [id] without a fix.
  Future<void> dismissHealing(String id);

  /// The newest lines of the daemon's log, the oldest first.
  Future<List<LogEntry>> logs();

  /// The folder with the log files.
  Future<String> logsFolder();

  /// Starts a benchmark. It goes on when the app closes, and pauses the fleet meanwhile.
  Future<void> startBenchmark(BenchmarkOptions options);

  /// The latest benchmark since the daemon started; null when there was none.
  Future<BenchmarkRunStatus?> benchmark();

  /// Stops the benchmark [runId]. It removes what it made before it ends.
  Future<void> cancelBenchmark(String runId);

  /// The runs that left a report, the newest first.
  Future<List<BenchReportEntry>> benchmarkHistory();

  /// The saved report of the run [runId].
  Future<BenchmarkReport> benchmarkReport(String runId);

  /// The containers and volumes of [tool]; without one, of the first tool that is installed.
  Future<ContainersListReply> containers(RuntimeId? tool);

  /// Does [action] with the container [id] of [tool]. The daemon refuses that for one of its own that is in use.
  Future<void> changeContainer(RuntimeId tool, String id, ContainerAction action);

  /// Removes the volume [name] of [tool] with everything in it.
  Future<void> deleteVolume(RuntimeId tool, String name);
}
