import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../schema/host_info.dart';
import 'host_client.dart';
import 'rpc_ask.dart';

/// The machine of a daemon.
final class RpcHostClient implements HostClient {
  /// Creates a client that calls over [_channel].
  const RpcHostClient(this._channel);

  final RpcChannel _channel;

  /// Leaves out the runtimes that this app does not know: it has no card for them.
  @override
  Future<HostInfo> info() async {
    final info = await _channel.ask(RpcMethod.hostInfo, HostInfoReply.fromJson);
    return HostInfo(
      chip: info.chip,
      cpus: info.cpus,
      daemonVersion: info.daemonVersion,
      memoryGb: info.memoryGb,
      name: info.name,
      runtimes: info.runtimes.where((runtime) => runtime.isKnown).toList(),
      setupComplete: info.setupComplete || !_needsWizard.contains(info.setupProblem),
      setupProblem: info.setupProblem,
      system: info.system,
    );
  }

  /// Why nobody finished the setup. The daemon says that setup is not complete for as long as it has no engine, so also
  /// when a mistake in the config or a lost token is the reason. As in the Swift app, only a config that is missing or
  /// names no account needs the wizard; the pages say what is wrong with any other.
  static const _needsWizard = {SetupProblem.configMissing, SetupProblem.noAccounts};
}
