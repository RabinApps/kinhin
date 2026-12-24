import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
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

/// Every client whose methods the daemon does not have yet: each call fails with [DaemonTooOld], and the page says
/// "Update the daemon". When the daemon gets the methods of an area, a real client replaces this one for that area.
final class NotInDaemon
    implements
        HostClient,
        ConfigClient,
        JobsClient,
        TasksClient,
        AccountsClient,
        ToolchainsClient,
        RuntimesClient,
        IsolationClient,
        DiagnosticsClient,
        SettingsClient,
        PipelinesClient {
  /// Creates it.
  const NotInDaemon();

  /// It has no work to offer.
  @override
  bool canStart(JobKind kind) => false;

  /// All other methods of the clients return futures, so this answers any of them.
  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}
