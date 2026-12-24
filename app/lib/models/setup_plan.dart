import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/accounts.dart';
import '../schema/background_job.dart';
import '../schema/config_file.dart';
import '../schema/host_info.dart';

/// The steps of the setup wizard.
enum SetupStep {
  /// Connect the forges.
  connect,

  /// Install what runs the jobs.
  machine,

  /// Look over it and start.
  review,
}

/// What still has to be done before the fleet can start.
enum SetupBlocker {
  /// No account has a token and something to serve.
  connect,

  /// There is nothing to run jobs on.
  runtime,
}

/// What runs Linux jobs.
enum LinuxChoice {
  /// Apple container.
  appleContainer(RuntimeId.appleContainer),

  /// Docker.
  docker(RuntimeId.docker),

  /// A Linux VM on tart.
  tart(RuntimeId.tart);

  const LinuxChoice(this.runtime);

  /// The runtime whose tool it needs.
  final RuntimeId runtime;
}

/// How ready the machine is to run jobs, by its tools and by `config.yaml`.
final class SetupPlan {
  /// Creates the plan for [host]. [connected] says whether an account is ready, and `buildingImage` whether tart's image
  /// is on its way.
  const SetupPlan({
    required this.host,
    required this.config,
    required this.status,
    required this.connected,
    required this._buildingImage,
  });

  /// The machine.
  final HostInfo host;

  /// The settings.
  final Config config;

  /// The machine's tools.
  final SetupStatus status;

  /// Whether an account has a token and something to serve.
  final bool connected;

  final bool _buildingImage;

  /// What turning on "Tart (Linux VM)" starts from.
  static const linuxVmImage = 'ghcr.io/cirruslabs/ubuntu:latest';

  static final _linuxVmImages = RegExp(r'^ghcr\.io/cirruslabs/(ubuntu|debian|fedora)(:latest)?(@|$)');

  /// The tool of [runtime]; null when this machine has no use for it.
  SetupTool? tool(RuntimeId runtime) =>
      host.runtimes.contains(runtime) ? status.tools.where((tool) => tool.runtime == runtime).firstOrNull : null;

  /// Whether the tool of [runtime] is there. A stopped service counts: it only has to be started.
  bool isInstalled(RuntimeId runtime) => switch (tool(runtime)?.state) {
    ToolState.installed || ToolState.stopped => true,
    _ => false,
  };

  /// The command that does by hand what [request] did, when that was an install.
  String? installCommand(JobRequest request) => request.kind != JobKind.installTool
      ? null
      : status.tools
            .where((tool) => tool.runtime.raw == request.arguments['runtime'])
            .expand((tool) => tool.options)
            .where((option) => option.method == request.arguments['method'])
            .firstOrNull
            ?.command;

  /// Whether tart runs Linux VMs: its base image is one of the Linux images kinhin knows.
  bool get tartRunsLinux => _linuxVmImages.hasMatch('${config.baseImage?.value ?? ''}');

  /// Whether tart would get macOS jobs although it runs Linux VMs, because the fleet's labels say so.
  bool get sendsMacJobsToLinux =>
      tartRunsLinux && (config.labels ?? const []).any((label) => '${label?.value}'.toLowerCase() == 'macos');

  /// Whether [choice] is switched on.
  bool isOn(LinuxChoice choice) => switch (choice) {
    LinuxChoice.appleContainer => config.container != null && _isYes(config.container!.enabled),
    LinuxChoice.docker => config.docker != null && _isYes(config.docker!.enabled),
    LinuxChoice.tart => tartRunsLinux,
  };

  /// A switch in the file: true, or text such as `yes`. It is on when it is not there.
  static bool _isYes(Toggle? toggle) => switch (toggle?.value) {
    null => true,
    final bool value => value,
    final value => const ['yes', 'on', 'true'].contains('$value'.toLowerCase()),
  };

  /// What this machine can offer for Linux jobs.
  List<LinuxChoice> get linuxChoices => [
    for (final choice in LinuxChoice.values)
      if (tool(choice.runtime) case SetupTool(:final state) when state != ToolState.unsupported) choice,
  ];

  /// The container runtimes that are switched on and installed.
  List<RuntimeId> get activeContainers => [
    for (final choice in const [LinuxChoice.appleContainer, LinuxChoice.docker])
      if (isOn(choice) && isInstalled(choice.runtime)) choice.runtime,
  ];

  /// Whether tart can run jobs now.
  bool get tartReady => isInstalled(RuntimeId.tart) && status.imageState == SetupImageState.ready;

  /// Whether tart's image is on its way. The fleet can start meanwhile.
  bool get buildingImage => _buildingImage || status.imageState == SetupImageState.building;

  /// What keeps the user from leaving [step]. The last step needs all of it.
  List<SetupBlocker> blockers(SetupStep step) => [
    if (step != SetupStep.machine && !connected) SetupBlocker.connect,
    if (step != SetupStep.connect && !tartReady && !buildingImage && activeContainers.isEmpty) SetupBlocker.runtime,
  ];

  /// The runtime to switch on without being asked: something for Linux jobs is installed, and nothing else is there to
  /// run jobs on. Null when there is no such one.
  LinuxChoice? get obviousChoice {
    if (isInstalled(RuntimeId.tart) || LinuxChoice.values.any(isOn)) return null;
    return const [LinuxChoice.docker, LinuxChoice.appleContainer].where((it) => isInstalled(it.runtime)).firstOrNull;
  }

  /// The edits that switch [choice]. A section that is there keeps its other settings.
  List<ConfigEdit> switchEdits(LinuxChoice choice, {required bool on}) {
    List<ConfigEdit> section(String key, {required bool exists, required Map<String, Object> fresh}) => [
      if (exists) SetValue([key, 'enabled'], on) else if (on) SetValue([key], fresh),
    ];
    return switch (choice) {
      LinuxChoice.appleContainer => section(
        'container',
        exists: config.container != null,
        fresh: const {'enabled': true, 'image': 'kinhin-ci-linux', 'cpus': 4, 'memory_gb': 8},
      ),
      LinuxChoice.docker => section(
        'docker',
        exists: config.docker != null,
        fresh: const {'enabled': true, 'image': 'kinhin-ci-linux', 'cpus': 2, 'memory_gb': 4, 'max_slots': 8},
      ),
      LinuxChoice.tart => [
        if (on) const SetValue(['base_image'], linuxVmImage) else const RemoveValue(['base_image']),
      ],
    };
  }

  /// The runtimes that share the machine.
  List<RuntimeId> get pools => [if (isInstalled(RuntimeId.tart)) RuntimeId.tart, ...activeContainers];

  /// The runtime that gets what the others leave: the default one, if it is among the [pools].
  RuntimeId get remainderPool {
    final standard = RuntimeId(config.runtimes?.default_?.raw ?? RuntimeId.tart.raw);
    return pools.contains(standard) ? standard : pools.first;
  }

  /// Whether the user has split the machine between the [pools].
  bool get isSplit => pools.length > 1 && (config.runtimes?.budget?.isNotEmpty ?? false);

  /// The share of each pool in percent, 100 together.
  Map<RuntimeId, int> get shares {
    int saved(RuntimeId runtime) => ((config.runtimes?.budget?[runtime.raw] ?? 0) * 100).round();
    final others = pools.where((pool) => pool != remainderPool).fold(0, (sum, pool) => sum + saved(pool));
    return {for (final pool in pools) pool: pool == remainderPool ? (100 - others).clamp(0, 100) : saved(pool)};
  }

  /// The edit that gives [runtime] a share of [percent], and what is left to the [remainderPool].
  ConfigEdit shareEdit(RuntimeId runtime, int percent) {
    final next = {...shares, runtime: percent};
    next[remainderPool] = 100 - next.entries.fold(0, (sum, it) => it.key == remainderPool ? sum : sum + it.value);
    return SetValue(
      ['runtimes', 'budget'],
      // The daemon reads a missing runtime as nothing, and refuses a zero.
      {
        for (final MapEntry(:key, :value) in next.entries)
          if (value > 0) key.raw: value / 100,
      },
    );
  }
}
