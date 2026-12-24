import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/config_file.dart';
import 'budget.dart';
import 'runtime_settings.dart';

/// The runtimes of the split: those of the machine that take jobs. The host is only one of them when the file gives it
/// a share.
List<RuntimeId> splitPools(RuntimeSettings settings, List<RuntimeId> onMachine) => [
  for (final runtime in onMachine)
    if (runtime == RuntimeId.host
        ? settings.budget.containsKey(RuntimeId.host.raw)
        : settings.stateOf(runtime) == PoolState.on)
      runtime,
];

/// Where jobs without a route go: as the file says, else the first runtime of the machine, as in the daemon.
RuntimeId defaultRuntimeOf(RuntimeSettings settings, List<RuntimeId> onMachine) =>
    settings.defaultRuntime ?? onMachine.first;

/// Those of [pools] that can take the jobs without a route. The daemon never lets that be the host, which needs consent
/// for each route.
List<RuntimeId> defaultableRuntimes(List<RuntimeId> pools) => [
  for (final runtime in pools)
    if (runtime != RuntimeId.host) runtime,
];

/// The runtimes a new route can name. The host needs no set-up, only consent.
List<RuntimeId> routableRuntimes(RuntimeSettings settings, List<RuntimeId> onMachine) => [
  for (final runtime in onMachine)
    if (settings.stateOf(runtime) == PoolState.on) runtime,
];

/// Whether [runtime] can be switched off: jobs without a route and the routes in the file must not lose theirs, and one
/// runtime must stay.
bool canSwitchOff(RuntimeId runtime, RuntimeSettings settings, List<RuntimeId> onMachine) =>
    runtime != defaultRuntimeOf(settings, onMachine) &&
    !settings.routes.any((route) => route.runtime == runtime) &&
    splitPools(settings, onMachine).length > 1;

/// The changes that switch [runtime] on or off. One that was never set up gets a section with the usual values, which the
/// daemon knows.
List<ConfigEdit> switchEdits(RuntimeId runtime, RuntimeSettings settings, {required bool on}) {
  final pools = settings.container?.pools ?? const <ContainerPool>[];
  return switch (runtime) {
    RuntimeId.tart => [
      SetValues({'runtimes.tart.enabled': on}),
    ],
    RuntimeId.appleContainer => [
      SetValues({'container.enabled': on}),
      // With every pool switched off by itself, the section's switch alone would change nothing.
      if (on && pools.every((pool) => !pool.enabled))
        for (final pool in pools) UpdateEntry(ConfigList.containerPools, pool.name, const {'enabled': null}),
    ],
    _ => [
      SetValues({'docker.enabled': on}),
    ],
  };
}

/// The change that writes [budget], with the runtime that takes the rest.
ConfigEdit budgetEdit(Budget budget) =>
    SetValues({'runtimes.default': budget.defaultRuntime.raw, 'runtimes.budget': budget.written});

/// The change that sends jobs without a route to [runtime]. The shares stay what they are.
ConfigEdit defaultRuntimeEdit(RuntimeId runtime, RuntimeSettings settings, Budget budget) =>
    settings.budget.isEmpty ? SetValues({'runtimes.default': runtime.raw}) : budgetEdit(budget.withDefault(runtime));

/// [labels] as the value of a key, which no labels remove.
List<String>? labelsOrNone(List<String> labels) => labels.isEmpty ? null : labels;

/// The labels in what the user typed, between commas. A forge allows spaces in a label.
List<String> parseLabels(String text) => [
  for (final label in text.split(','))
    if (label.trim() case final label when label.isNotEmpty) label,
];

/// Why a route cannot be added.
enum RouteProblem {
  /// It has no pattern.
  empty,

  /// Another route has the pattern.
  exists,

  /// It goes to the host, and the user did not agree.
  consent,

  /// The daemon named no runtime that it could go to.
  noRuntime,
}

/// What is wrong with a new route for [pattern] to [runtime], which is null when there is none; null when it can be added.
RouteProblem? routeProblem(
  String pattern, {
  required RuntimeId? runtime,
  required bool consent,
  required List<JobRoute> existing,
}) {
  if (pattern.trim().isEmpty) return RouteProblem.empty;
  if (existing.any((route) => route.pattern == pattern.trim())) return RouteProblem.exists;
  if (runtime == null) return RouteProblem.noRuntime;
  return runtime == RuntimeId.host && !consent ? RouteProblem.consent : null;
}

/// The change that adds a route after the existing ones.
ConfigEdit addRouteEdit(String pattern, RuntimeId runtime) => AddEntry(ConfigList.routes, pattern.trim(), {
  'runtime': runtime.raw,
  if (runtime == RuntimeId.host) 'consent': true,
});

/// The change that adds a Tart image called [name] on [baseImage].
ConfigEdit addImageEdit(String name, String? baseImage) =>
    AddEntry(ConfigList.images, name.trim(), {'base_image': ?baseImage});
