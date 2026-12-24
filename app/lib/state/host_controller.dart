import '../client/host_client.dart';
import '../schema/host_info.dart';
import 'live_controller.dart';

/// The daemon's machine, and whether setup is done.
final class HostController extends LiveController<HostInfo> {
  /// Creates the controller of the machine behind [_client].
  HostController(this._client) : super(watchedInterval: const Duration(seconds: 30));

  final HostClient _client;

  @override
  Future<HostInfo> fetch() => _client.info();
}
