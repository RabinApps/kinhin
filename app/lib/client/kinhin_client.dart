import 'package:kinhin_schema/kinhin_schema.dart';

import 'accounts_client.dart';
import 'config_client.dart';
import 'diagnostics_client.dart';
import 'host_client.dart';
import 'isolation_client.dart';
import 'jobs_client.dart';
import 'pipelines_client.dart';
import 'runtimes_client.dart';
import 'settings_client.dart';
import 'tasks_client.dart';
import 'toolchains_client.dart';

/// What the app can ask of the daemon, as Dart calls. Every method throws an `RpcFailure` when it gets no good answer.
///
/// The fleet's own calls are here; every other area has a client of its own.
///
/// Pages and state depend on this, never on the socket, so tests and demos run on `FakeKinhinClient`.
abstract interface class KinhinClient {
  /// The machine it runs on.
  HostClient get host;

  /// `config.yaml`.
  ConfigClient get config;

  /// Long work.
  JobsClient get jobs;

  /// The Tasks page.
  TasksClient get tasks;

  /// The Accounts page and the setup wizard.
  AccountsClient get accounts;

  /// The Toolchains page.
  ToolchainsClient get toolchains;

  /// The Runtimes page.
  RuntimesClient get runtimes;

  /// The Isolation page.
  IsolationClient get isolation;

  /// The Diagnostics page.
  DiagnosticsClient get diagnostics;

  /// The Settings page.
  SettingsClient get settings;

  /// The pipeline sheet and the queue's ETA.
  PipelinesClient get pipelines;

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

  /// Runs the queued job [id] next, after the jobs already pinned, or at the place [index] among them.
  Future<void> pinQueuedJob(String id, {int? index});

  /// Puts the queued job [id] back in its place.
  Future<void> unpinQueuedJob(String id);
}
