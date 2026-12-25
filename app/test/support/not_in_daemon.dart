import 'package:kinhin_app/client/accounts_client.dart';
import 'package:kinhin_app/client/config_client.dart';
import 'package:kinhin_app/client/diagnostics_client.dart';
import 'package:kinhin_app/client/host_client.dart';
import 'package:kinhin_app/client/isolation_client.dart';
import 'package:kinhin_app/client/pipelines_client.dart';
import 'package:kinhin_app/client/runtimes_client.dart';
import 'package:kinhin_app/client/settings_client.dart';
import 'package:kinhin_app/client/tasks_client.dart';
import 'package:kinhin_app/client/toolchains_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';

/// An area whose methods the daemon does not have: each call fails with [DaemonTooOld].
final class NotInDaemon
    implements
        HostClient,
        ConfigClient,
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

  /// All methods of the clients return futures, so this answers any of them.
  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}
