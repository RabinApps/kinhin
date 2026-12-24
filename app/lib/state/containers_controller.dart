import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/diagnostics_client.dart';
import '../schema/container_listing.dart';
import 'live_controller.dart';

/// The containers and volumes of the chosen tool.
final class ContainersController extends LiveController<ContainerListing> {
  /// Creates the controller. The daemon chooses the first tool.
  ContainersController(this._client);

  final DiagnosticsClient _client;
  RuntimeId? _tool;

  @override
  Future<ContainerListing> fetch() async {
    final asked = _tool;
    final listing = await _client.containers(asked);
    final ContainerListing(:tool, :installed) = listing;
    // The user may have chosen another one meanwhile.
    if (installed.isEmpty || installed.contains(tool) || _tool != asked) return listing;
    // The chosen tool is gone, and only the others are offered.
    return _client.containers(_tool = installed.first);
  }

  /// The tools that are installed, as far as the last answer said.
  List<RuntimeId> get installed => value?.installed ?? const [];

  /// The chosen tool; null until the first answer.
  RuntimeId? get tool => _tool ?? value?.tool;

  /// The containers of the chosen [tool]; null until they are there.
  ContainerListing? get listing => value?.tool == tool ? value : null;

  /// Shows [tool].
  Future<void> select(RuntimeId tool) {
    _tool = tool;
    notify();
    return refresh();
  }

  /// Does [action] with [container].
  Future<void> change(ContainerItem container, ContainerAction action) {
    final tool = this.tool!;
    return act(#change, () => _client.changeContainer(tool, container.id, action));
  }

  /// Removes the volume [name] with everything in it.
  Future<void> deleteVolume(String name) {
    final tool = this.tool!;
    return act(#deleteVolume, () => _client.deleteVolume(tool, name));
  }
}
