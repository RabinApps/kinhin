import 'package:kinhin_schema/kinhin_schema.dart';

/// The containers and volumes of one container tool.
final class ContainerListing {
  /// Creates the listing.
  const ContainerListing({
    required this.tool,
    required this.installed,
    this.containers = const [],
    this.volumes = const [],
  });

  /// The tool: Docker or Apple container.
  final RuntimeId tool;

  /// The tools that are installed.
  final List<RuntimeId> installed;

  /// Its containers.
  final List<ContainerItem> containers;

  /// The names of its volumes.
  final List<String> volumes;
}

/// One container, made by kinhin or by someone else.
final class ContainerItem {
  /// Creates the container.
  const ContainerItem({
    required this.id,
    required this.name,
    required this.image,
    required this.state,
    this.status = '',
    this.pool,
    this.usage,
  });

  /// Its id.
  final String id;

  /// Its name.
  final String name;

  /// Its image.
  final String image;

  /// `running`, `exited`, `stopped` or another word of the tool.
  final String state;

  /// The state in more words, where the tool has them: "Up 2 hours".
  final String status;

  /// The container pool of the fleet it belongs to, when that has a name.
  final String? pool;

  /// Its load while it runs.
  final ResourceUsage? usage;

  /// Whether it runs.
  bool get isRunning => state == 'running';

  /// Whether kinhin made it for jobs. Then to stop it is to cancel a job.
  bool get isRunner => name.startsWith('kinhin');
}

/// What can be done with a container.
enum ContainerAction {
  /// Starts it.
  start,

  /// Stops it.
  stop,

  /// Stops and starts it.
  restart,

  /// Removes it. One that runs is stopped first.
  delete,
}
