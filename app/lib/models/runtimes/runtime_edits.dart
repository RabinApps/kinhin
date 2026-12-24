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

/// The changes that switch [runtime] on or off. One that was never set up gets a section with the usual values.
List<ConfigEdit> switchEdits(RuntimeId runtime, RuntimeSettings settings, {required bool on}) => switch (runtime) {
  RuntimeId.tart => [
    SetValue(const ['runtimes', 'tart', 'enabled'], on),
  ],
  RuntimeId.appleContainer => switch (settings.container) {
    null => const [
      SetValue(['container'], {'image': defaultLinuxImage, 'cpus': 4, 'memory_gb': 8}),
    ],
    final container => [
      SetValue(const ['container', 'enabled'], on),
      // With every pool switched off by itself, the section's switch alone would change nothing.
      if (on && container.pools.every((pool) => !pool.enabled))
        for (final pool in container.pools) RemoveValue(['container', 'pools', pool.name, 'enabled']),
    ],
  },
  _ => [
    if (settings.docker == null)
      const SetValue(['docker'], {'image': defaultLinuxImage, 'cpus': 2, 'memory_gb': 4, 'max_slots': 8})
    else
      SetValue(const ['docker', 'enabled'], on),
  ],
};

/// The change that writes [budget], with the runtime that takes the rest.
List<ConfigEdit> budgetEdits(Budget budget) => [
  SetValue(const ['runtimes', 'default'], budget.defaultRuntime.raw),
  SetValue(const ['runtimes', 'budget'], budget.written),
];

/// The change that sends jobs without a route to [runtime]. The shares stay what they are.
List<ConfigEdit> defaultRuntimeEdits(RuntimeId runtime, RuntimeSettings settings, Budget budget) =>
    settings.budget.isEmpty
    ? [
        SetValue(const ['runtimes', 'default'], runtime.raw),
      ]
    : budgetEdits(budget.withDefault(runtime));

/// The change that writes what [path] ends in: [value], or nothing when it is null or empty.
ConfigEdit writeOrRemove(List<Object> path, Object? value) =>
    value == null || (value is List && value.isEmpty) ? RemoveValue(path) : SetValue(path, value);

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
}

/// What is wrong with a new route for [pattern] to [runtime]; null when it can be added.
RouteProblem? routeProblem(
  String pattern, {
  required RuntimeId runtime,
  required bool consent,
  required List<JobRoute> existing,
}) {
  if (pattern.trim().isEmpty) return RouteProblem.empty;
  if (existing.any((route) => route.pattern == pattern.trim())) return RouteProblem.exists;
  return runtime == RuntimeId.host && !consent ? RouteProblem.consent : null;
}

/// The change that adds a route after the [existing] ones.
ConfigEdit addRouteEdit(String pattern, RuntimeId runtime, {required List<JobRoute> existing}) => SetValue(
  existing.isEmpty ? const ['runtimes', 'routes'] : ['runtimes', 'routes', existing.length],
  _entry(existing, {'pattern': pattern.trim(), 'runtime': runtime.raw, if (runtime == RuntimeId.host) 'consent': true}),
);

/// The first entry comes with its list.
Object _entry(List<Object?> existing, Map<String, Object> entry) => existing.isEmpty ? [entry] : entry;

/// The change that adds a Tart image called [name] on [baseImage].
ConfigEdit addImageEdit(String name, String? baseImage, {required List<NamedImage> existing}) => SetValue(
  existing.isEmpty ? const ['images'] : ['images', existing.length],
  _entry(existing, {'name': name.trim(), 'base_image': ?baseImage}),
);
