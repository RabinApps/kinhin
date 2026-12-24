import 'dart:math';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/host_info.dart';
import 'budget.dart';
import 'runtime_settings.dart';

/// How many instances each runtime may have on [host] at the split [budget]. It counts as the daemon does: a share of
/// the cores and of the memory, whole instances only, and what is left over goes to the default runtime.
Map<RuntimeId, int> instanceCaps(RuntimeSettings settings, HostInfo host, Budget budget) {
  final cpus = max(0, host.cpus - settings.reserve.cpus);
  final memory = max(0, host.memoryGb - settings.reserve.memoryGb);
  final parts = {
    for (final MapEntry(key: runtime, value: share) in budget.shares.entries)
      if (runtime != budget.defaultRuntime)
        // A hair more, because 0.3 of 10 is a little less than 3 in a computer.
        runtime: Shape((cpus * share + 1e-9).floor(), (memory * share + 1e-9).floor()),
  };
  parts[budget.defaultRuntime] = Shape(
    cpus - parts.values.fold(0, (sum, part) => sum + part.cpus),
    memory - parts.values.fold(0, (sum, part) => sum + part.memoryGb),
  );
  return parts.map((runtime, part) {
    final shape = _shapeOf(runtime, settings);
    final fits = max(0, min(part.cpus ~/ shape.cpus, part.memoryGb ~/ shape.memoryGb));
    final slots = runtime == RuntimeId.docker ? settings.docker?.maxSlots : null;
    return MapEntry(runtime, slots == null ? fits : min(fits, slots));
  });
}

/// The size of one instance. The pools of Apple container count as the smallest of them, so their cap is the most that
/// could ever fit.
Shape _shapeOf(RuntimeId runtime, RuntimeSettings settings) {
  final shape = switch (runtime) {
    RuntimeId.tart => settings.vm,
    RuntimeId.appleContainer => switch (settings.container) {
      final container? when container.enabledPools.isNotEmpty => Shape(
        container.enabledPools.map((pool) => pool.shape.cpus).reduce(min),
        container.enabledPools.map((pool) => pool.shape.memoryGb).reduce(min),
      ),
      final container => container?.shape ?? const Shape(4, 8),
    },
    RuntimeId.docker => settings.docker?.shape ?? const Shape(2, 4),
    _ => const Shape(1, 1),
  };
  return Shape(max(1, shape.cpus), max(1, shape.memoryGb));
}

/// The runtimes that have routes and no room for a single instance, with the number of those routes.
Map<RuntimeId, int> starvedRoutes(RuntimeSettings settings, Map<RuntimeId, int> caps) {
  final starved = <RuntimeId, int>{};
  for (final JobRoute(:runtime) in settings.routes) {
    // The host has no cap. A route to a runtime that is off is the daemon's to refuse.
    if (runtime == RuntimeId.host || settings.stateOf(runtime) != PoolState.on || (caps[runtime] ?? 0) > 0) continue;
    starved.update(runtime, (count) => count + 1, ifAbsent: () => 1);
  }
  return starved;
}
