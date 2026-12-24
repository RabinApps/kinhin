import 'package:kinhin_schema/kinhin_schema.dart';

import 'base_images.dart';
import 'runtime_settings.dart';

/// Whose idle runners a rule is about.
enum IdleFloor {
  /// The default Tart image.
  defaultImage,

  /// A named Tart image.
  namedImage,

  /// Apple container, without named pools.
  container,

  /// A named container pool.
  pool,

  /// Docker.
  docker,

  /// All of them together.
  total,

  /// All macOS images together.
  macOs,
}

/// What a number of idle runners is too high for.
enum IdleLimit {
  /// `max_runners`.
  fleet,

  /// `docker.max_slots`.
  dockerSlots,

  /// The `max` of a container pool.
  poolMax,

  /// The macOS VMs that Apple allows on one Mac.
  macOsVms,
}

/// A rule that the idle runners break. The daemon would refuse the file for it.
final class IdleIssue {
  const IdleIssue._(this.floor, this.limit, this.allowed, this.wanted, [this.name]);

  /// Whose idle runners they are.
  final IdleFloor floor;

  /// The name of the image or pool.
  final String? name;

  /// What they are too many for.
  final IdleLimit limit;

  /// How many there may be.
  final int allowed;

  /// How many there would be, with the warm VMs where those count.
  final int wanted;
}

/// Apple lets a Mac run this many macOS VMs at a time.
const macOsVmsPerMac = 2;

/// Every rule about idle runners that [settings] breaks, in the daemon's order. What is switched off keeps its number
/// and is not held to the fleet's limit.
List<IdleIssue> idleIssues(RuntimeSettings settings) {
  final most = settings.maxRunners;
  final container = settings.container;
  final docker = settings.docker;
  final images = settings.tartEnabled ? settings.images : const <NamedImage>[];
  final defaultImage = settings.tartEnabled ? settings.imageMinIdle : 0;
  final withWarm = settings.tartEnabled ? defaultImage + settings.warmPool : 0;
  final plainContainer = container != null && container.pools.isEmpty && container.enabled ? container.minIdle : 0;
  final enabledPools = container?.enabledPools ?? const <ContainerPool>[];
  final dockerIdle = docker != null && docker.enabled ? docker.minIdle : 0;
  final total = [
    defaultImage,
    for (final image in images) image.minIdle,
    plainContainer,
    for (final pool in enabledPools) pool.minIdle,
    dockerIdle,
  ].fold(0, (sum, count) => sum + count);
  final macOs = [
    if (!settings.tartRunsLinux) defaultImage,
    for (final image in images)
      if (!ImageCatalog.isTartLinux(image.baseImage)) image.minIdle,
  ].fold(0, (sum, count) => sum + count);
  return [
    if (withWarm > most) IdleIssue._(IdleFloor.defaultImage, IdleLimit.fleet, most, withWarm),
    for (final image in images)
      if (image.minIdle + image.warmPool > most)
        IdleIssue._(IdleFloor.namedImage, IdleLimit.fleet, most, image.minIdle + image.warmPool, image.name),
    if (plainContainer > most) IdleIssue._(IdleFloor.container, IdleLimit.fleet, most, plainContainer),
    for (final pool in container?.pools ?? const <ContainerPool>[]) ...[
      if (enabledPools.contains(pool) && pool.minIdle > most)
        IdleIssue._(IdleFloor.pool, IdleLimit.fleet, most, pool.minIdle, pool.name),
      if (pool.max case final max? when pool.minIdle > max)
        IdleIssue._(IdleFloor.pool, IdleLimit.poolMax, max, pool.minIdle, pool.name),
    ],
    if (dockerIdle > most) IdleIssue._(IdleFloor.docker, IdleLimit.fleet, most, dockerIdle),
    if (docker != null && docker.minIdle > docker.maxSlots)
      IdleIssue._(IdleFloor.docker, IdleLimit.dockerSlots, docker.maxSlots, docker.minIdle),
    if (total > most) IdleIssue._(IdleFloor.total, IdleLimit.fleet, most, total),
    if (macOs > macOsVmsPerMac) IdleIssue._(IdleFloor.macOs, IdleLimit.macOsVms, macOsVmsPerMac, macOs),
  ];
}

/// The runtime of [floor], for its name in a sentence; null for the fleet as a whole.
RuntimeId? runtimeOfFloor(IdleFloor floor) => switch (floor) {
  IdleFloor.defaultImage || IdleFloor.namedImage || IdleFloor.macOs => RuntimeId.tart,
  IdleFloor.container || IdleFloor.pool => RuntimeId.appleContainer,
  IdleFloor.docker => RuntimeId.docker,
  IdleFloor.total => null,
};
