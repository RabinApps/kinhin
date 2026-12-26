import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import 'base_images.dart';

/// What `config.yaml` says about where jobs run, with the daemon's defaults in place of everything it leaves out.
final class RuntimeSettings {
  /// Reads [config]. Without [hasTart] the machine cannot run Tart, which is then off unless the file says otherwise.
  RuntimeSettings(this.config, {bool hasTart = true})
    : maxRunners = config.maxRunners ?? 2,
      runnersPerVm = config.runnersPerVm ?? 1,
      warmPool = config.warmPool ?? 0,
      imageMinIdle = config.imageMinIdle ?? 0,
      image = _text(config.image) ?? 'tahoe-base',
      baseImage = _text(config.baseImage),
      labels = _texts(config.labels) ?? const ['self-hosted', 'macos', 'arm64'],
      vm = Shape(config.vm?.cpu ?? 4, config.vm?.memoryGb ?? 8),
      reserve = Shape(config.reserve?.cpu ?? 2, config.reserve?.memoryGb ?? 4),
      tartEnabled = _on(config.runtimes?.tart?.enabled) ?? hasTart,
      images = [for (final image in config.images ?? const <ConfigImage>[]) NamedImage._(image)],
      container = config.container == null ? null : ContainerSettings._(config.container!),
      docker = config.docker == null ? null : DockerSettings._(config.docker!),
      budget = config.runtimes?.budget ?? const {},
      defaultRuntime = config.runtimes?.default_ == null ? null : RuntimeId(config.runtimes!.default_!.raw),
      routes = [
        for (final route in config.runtimes?.routes ?? const <ConfigRuntimesRoute>[])
          JobRoute(
            route.pattern ?? '',
            RuntimeId(route.runtime?.raw ?? RuntimeId.tart.raw),
            isolation: route.isolation,
          ),
      ];

  /// What it was read from.
  final Config config;

  /// `max_runners`: the most instances at once.
  final int maxRunners;

  /// `runners_per_vm`.
  final int runnersPerVm;

  /// `warm_pool`: booted VMs without a runner.
  final int warmPool;

  /// `image_min_idle`: idle runners on the default Tart image.
  final int imageMinIdle;

  /// The name of the default Tart image.
  final String image;

  /// What the default Tart image is built on; null for the usual one.
  final String? baseImage;

  /// The labels of every runner.
  final List<String> labels;

  /// The size of a Tart VM.
  final Shape vm;

  /// What the fleet leaves to the machine.
  final Shape reserve;

  /// Whether Tart takes jobs.
  final bool tartEnabled;

  /// The further Tart images, in the order of the file.
  final List<NamedImage> images;

  /// Apple container; null when it was never set up.
  final ContainerSettings? container;

  /// Docker; null when it was never set up.
  final DockerSettings? docker;

  /// The share of each runtime, from 0 to 1, as written.
  final Map<String, double> budget;

  /// Where jobs without a route go; null when the file does not say.
  final RuntimeId? defaultRuntime;

  /// The routes in the order of the file.
  final List<JobRoute> routes;

  /// Whether Tart's default image is a Linux one.
  bool get tartRunsLinux => ImageCatalog.isTartLinux(baseImage);

  /// Whether [runtime] takes jobs, is switched off, or was never set up.
  PoolState stateOf(RuntimeId runtime) => switch (runtime) {
    RuntimeId.tart => tartEnabled ? PoolState.on : PoolState.off,
    RuntimeId.appleContainer => _state(container?.active),
    RuntimeId.docker => _state(docker?.enabled),
    _ => PoolState.on,
  };

  static PoolState _state(bool? on) => switch (on) {
    null => PoolState.unconfigured,
    true => PoolState.on,
    false => PoolState.off,
  };
}

/// Whether a runtime takes jobs.
enum PoolState {
  /// It does.
  on,

  /// It is set up and switched off.
  off,

  /// The file has no section for it.
  unconfigured,
}

/// Cores and memory.
final class Shape {
  /// Creates the shape.
  const Shape(this.cpus, this.memoryGb);

  /// Cores.
  final int cpus;

  /// Memory in GB.
  final int memoryGb;
}

/// An entry of `images:`: a Tart image beside the default one.
final class NamedImage {
  NamedImage._(ConfigImage image)
    : name = _text(image.name) ?? '',
      baseImage = _text(image.baseImage),
      labels = _texts(image.labels) ?? const [],
      minIdle = image.minIdle ?? 0,
      warmPool = image.warmPool ?? 0;

  /// Its name, which is also the VM's.
  final String name;

  /// What it is built on; null for the usual one.
  final String? baseImage;

  /// The labels that ask for it.
  final List<String> labels;

  /// Idle runners.
  final int minIdle;

  /// Booted VMs without a runner.
  final int warmPool;
}

/// The `container:` section.
final class ContainerSettings {
  ContainerSettings._(ConfigContainer section)
    : enabled = _on(section.enabled) ?? true,
      image = _text(section.image) ?? defaultLinuxImage,
      namesImage = section.image != null,
      baseImage = _text(section.baseImage),
      platform = section.platform,
      labels = _texts(section.labels) ?? const [],
      shape = Shape(section.cpus ?? 4, section.memoryGb ?? 8),
      minIdle = section.minIdle ?? 0,
      docker = _docker(section.docker) ?? false,
      pools = [
        for (final MapEntry(:key, :value) in (section.pools ?? const <String, ConfigContainerPool>{}).entries)
          ContainerPool._(key, value, section),
      ];

  /// The switch of the whole section.
  final bool enabled;

  /// The image its pools use when they name none.
  final String image;

  /// Whether the file names [image].
  final bool namesImage;

  /// What [image] is built on; null for the usual one.
  final String? baseImage;

  /// The architecture its pools use when they name none.
  final String? platform;

  /// The labels its runners carry beside the fleet's.
  final List<String> labels;

  /// The size its pools use when they name none.
  final Shape shape;

  /// The idle runners of a pool that names no number.
  final int minIdle;

  /// Whether its jobs can use Docker.
  final bool docker;

  /// The named pools, in the order of the file.
  final List<ContainerPool> pools;

  /// The pools that take jobs.
  Iterable<ContainerPool> get enabledPools => pools.where((pool) => enabled && pool.enabled);

  /// Whether anything in it takes jobs.
  bool get active => enabled && (pools.isEmpty || pools.any((pool) => pool.enabled));

  /// The pool for the jobs that no pool's labels claim: the marked one, else the one with the fewest labels.
  ContainerPool? get defaultPool {
    final candidates = enabledPools.toList()
      ..sort((a, b) {
        if (a.isMarked != b.isMarked) return a.isMarked ? -1 : 1;
        final byLabels = a.labels.length.compareTo(b.labels.length);
        return byLabels != 0 ? byLabels : a.name.compareTo(b.name);
      });
    return candidates.firstOrNull;
  }
}

/// A named pool of Apple containers, with what it takes over from its section.
final class ContainerPool {
  ContainerPool._(this.name, this.written, ConfigContainer section)
    : enabled = _on(written.enabled) ?? true,
      image = _text(written.image) ?? _text(section.image) ?? defaultLinuxImage,
      labels = _texts(written.labels) ?? _texts(section.labels) ?? const [],
      shape = Shape(written.cpus ?? section.cpus ?? 4, written.memoryGb ?? section.memoryGb ?? 8),
      max = written.max,
      minIdle = written.minIdle ?? section.minIdle ?? 0,
      docker = _docker(written.docker) ?? _docker(section.docker) ?? false,
      platform = written.platform ?? section.platform,
      isMarked = _on(written.default_) ?? false;

  /// Its name in the file.
  final String name;

  /// Only what the file says about it.
  final ConfigContainerPool written;

  /// Its own switch.
  final bool enabled;

  /// The image of its containers.
  final String image;

  /// The labels its runners carry beside the fleet's.
  final List<String> labels;

  /// The size of each container.
  final Shape shape;

  /// The most at once; null for no limit.
  final int? max;

  /// Idle runners.
  final int minIdle;

  /// Whether its jobs can use Docker.
  final bool docker;

  /// Its architecture; null for the usual one.
  final String? platform;

  /// Whether it is marked as the default pool.
  final bool isMarked;

  /// The label that names this pool and no other.
  String get marker => 'kinhin-container-$name';

  /// Whether the file switches Docker on or off for it; null when it follows the section.
  bool? get writtenDocker => _docker(written.docker);

  /// Its labels as written; none when it follows the section.
  List<String> get writtenLabels => _texts(written.labels) ?? const [];

  /// Its flags for the container command as written.
  List<String> get writtenFlags => _texts(written.flags) ?? const [];
}

/// The `docker:` section.
final class DockerSettings {
  DockerSettings._(ConfigDocker section)
    : enabled = _on(section.enabled) ?? true,
      isWindows = section.platform == windowsPlatform,
      image = _text(section.image) ?? (section.platform == windowsPlatform ? defaultWindowsImage : defaultLinuxImage),
      baseImage = _text(section.baseImage),
      architecture = section.platform?.split('/').elementAtOrNull(1),
      shape = Shape(section.cpus ?? 2, section.memoryGb ?? 4),
      maxSlots = section.maxSlots ?? 8,
      minIdle = section.minIdle ?? 0;

  /// Its switch.
  final bool enabled;

  /// The image of its containers.
  final String image;

  /// Whether its containers are Windows ones.
  final bool isWindows;

  /// Whether [image] is one that kinhin builds. Microsoft's own can only be pulled.
  bool get isImageOurs => !isWindows || !image.startsWith('mcr.microsoft.com/');

  /// The command that gets [image] in a terminal. It reads the rest from the settings.
  String get imageCommand {
    if (!isImageOurs) return 'docker pull $image';
    final usual = isWindows ? defaultWindowsImage : defaultLinuxImage;
    return 'kinhin image prepare --docker${image == usual ? '' : ' --target $image'}';
  }

  /// What the images to build [image] on are.
  ImageCatalog get catalog => isWindows ? ImageCatalog.windowsContainer : ImageCatalog.linuxContainer;

  /// The settings that give its containers [platform], null for Linux on the machine's own architecture. An image is of
  /// one system, so its name and base start again when that changes.
  Map<String, Object?> onPlatform(String? platform) {
    final toWindows = platform == windowsPlatform;
    return {
      'docker.platform': platform,
      if (toWindows != isWindows) ...{
        'docker.image': toWindows ? defaultWindowsImage : defaultLinuxImage,
        'docker.base_image': null,
      },
    };
  }

  /// What [image] is built on; null for the usual one.
  final String? baseImage;

  /// The architecture that was chosen for its containers, such as `amd64`; null for that of the machine.
  final String? architecture;

  /// The size of each container.
  final Shape shape;

  /// The most at once.
  final int maxSlots;

  /// Idle runners.
  final int minIdle;
}

/// An entry of `runtimes.routes`.
final class JobRoute {
  /// Creates the route.
  const JobRoute(this.pattern, this.runtime, {this.isolation});

  /// `owner/repo`, or `owner/repo@Workflow Name`.
  final String pattern;

  /// Whether it is for one workflow only.
  bool get isWorkflow => pattern.contains('@');

  /// Where its jobs go.
  final RuntimeId runtime;

  /// The isolation it asks for.
  final String? isolation;
}

/// The image name the app writes when it sets up a Linux runtime.
const defaultLinuxImage = 'kinhin-ci-linux';

/// The image name for Windows containers when the file names none.
const defaultWindowsImage = 'kinhin-ci-windows';

/// The `docker.platform` of Windows containers.
const windowsPlatform = 'windows/amd64';

String? _text(Scalar? scalar) => scalar == null || '${scalar.value}'.isEmpty ? null : '${scalar.value}';

List<String>? _texts(List<Scalar?>? list) => list == null ? null : [for (final item in list) ?_text(item)];

/// YAML writes a switch in many ways.
bool? _on(Toggle? toggle) =>
    toggle == null ? null : const {'true', 'yes', 'on'}.contains('${toggle.value}'.toLowerCase());

bool? _docker(ConfigContainerDockerValue? docker) => switch (docker) {
  null => null,
  ConfigContainerDockerValueScalar(:final value) => _on(value),
  // A section describes its caches, so it is on.
  ConfigContainerDockerValueSection() => true,
};

/// The switch [toggle], or [orElse] when the file leaves it out.
bool isOn(Toggle? toggle, {required bool orElse}) => _on(toggle) ?? orElse;

/// [config] as plain maps and lists, to be changed freely.
Map<String, Object?> configJson(Config config) => jsonDecode(jsonEncode(config)) as Map<String, Object?>;

/// What the file says about [pool], as plain maps and lists.
Map<String, Object?> poolJson(ContainerPool pool) => jsonDecode(jsonEncode(pool.written)) as Map<String, Object?>;
