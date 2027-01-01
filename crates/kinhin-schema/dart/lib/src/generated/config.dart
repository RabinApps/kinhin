// Generated from docs/schema/config.schema.json by crates/kinhin-schema/tests/codegen. Do not edit.
// dart format off

import '../wire.dart';

/// The whole file.
final class Config {
  /// Creates the value from its fields.
  const Config({
    this.accounts,
    this.alerts,
    this.autoResume,
    this.autostart,
    this.baseImage,
    this.container,
    this.containerAppRoot,
    this.diskGb,
    this.docker,
    this.eta,
    this.healing,
    this.image,
    this.imageBakeTimeout,
    this.imageLabels,
    this.imageMinIdle,
    this.imageUpdates,
    this.images,
    this.isolation,
    this.jobResources,
    this.labels,
    this.maxProjectImages,
    this.maxRunners,
    this.minRunners,
    this.placement,
    this.pollInterval,
    this.projects,
    this.registryCachePath,
    this.reserve,
    this.runnerSandbox,
    this.runnerUserSudo,
    this.runnersPerVm,
    this.runtimes,
    this.tart,
    this.tartCache,
    this.tartHome,
    this.tartPath,
    this.tartSoftnet,
    this.tasks,
    this.telemetry,
    this.tokenTtl,
    this.toolchainCache,
    this.toolchainCachePath,
    this.toolchains,
    this.version,
    this.vm,
    this.vmBootTimeout,
    this.warmMaxAgeMinutes,
    this.warmPool,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory Config.fromJson(Object? json) {
    final object = readObject(json);
    return Config(
      accounts: readOptional(object, 'accounts', listOf(ConfigAccount.fromJson)),
      alerts: readOptional(object, 'alerts', ConfigAlerts.fromJson),
      autoResume: readOptional(object, 'auto_resume', Toggle.fromJson),
      autostart: readOptional(object, 'autostart', Toggle.fromJson),
      baseImage: readOptional(object, 'base_image', Scalar.fromJson),
      container: readOptional(object, 'container', ConfigContainer.fromJson),
      containerAppRoot: readOptional(object, 'container_app_root', readString),
      diskGb: readOptional(object, 'disk_gb', readInt),
      docker: readOptional(object, 'docker', ConfigDocker.fromJson),
      eta: readOptional(object, 'eta', ConfigEta.fromJson),
      healing: readOptional(object, 'healing', ConfigHealing.fromJson),
      image: readOptional(object, 'image', Scalar.fromJson),
      imageBakeTimeout: readOptional(object, 'image_bake_timeout', Scalar.fromJson),
      imageLabels: readOptional(object, 'image_labels', listOf(nullable(Scalar.fromJson))),
      imageMinIdle: readOptional(object, 'image_min_idle', readInt),
      imageUpdates: readOptional(object, 'image_updates', ConfigImageUpdates.fromJson),
      images: readOptional(object, 'images', listOf(ConfigImage.fromJson)),
      isolation: readOptional(object, 'isolation', readString),
      jobResources: readOptional(object, 'job_resources', ConfigJobResources.fromJson),
      labels: readOptional(object, 'labels', listOf(nullable(Scalar.fromJson))),
      maxProjectImages: readOptional(object, 'max_project_images', readInt),
      maxRunners: readOptional(object, 'max_runners', readInt),
      minRunners: readOptional(object, 'min_runners', readInt),
      placement: readOptional(object, 'placement', ConfigPlacement.fromJson),
      pollInterval: readOptional(object, 'poll_interval', readInt),
      projects: readOptional(object, 'projects', listOf(ConfigProject.fromJson)),
      registryCachePath: readOptional(object, 'registry_cache_path', readString),
      reserve: readOptional(object, 'reserve', ConfigReserve.fromJson),
      runnerSandbox: readOptional(object, 'runner_sandbox', Toggle.fromJson),
      runnerUserSudo: readOptional(object, 'runner_user_sudo', Toggle.fromJson),
      runnersPerVm: readOptional(object, 'runners_per_vm', readInt),
      runtimes: readOptional(object, 'runtimes', ConfigRuntimes.fromJson),
      tart: readOptional(object, 'tart', ConfigTart.fromJson),
      tartCache: readOptional(object, 'tart_cache', ConfigTartCache.fromJson),
      tartHome: readOptional(object, 'tart_home', readString),
      tartPath: readOptional(object, 'tart_path', Scalar.fromJson),
      tartSoftnet: readOptional(object, 'tart_softnet', Toggle.fromJson),
      tasks: readOptional(object, 'tasks', listOf(ConfigTask.fromJson)),
      telemetry: readOptional(object, 'telemetry', ConfigTelemetry.fromJson),
      tokenTtl: readOptional(object, 'token_ttl', readInt),
      toolchainCache: readOptional(object, 'toolchain_cache', ConfigToolchainCache.fromJson),
      toolchainCachePath: readOptional(object, 'toolchain_cache_path', readString),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
      version: readOptional(object, 'version', readInt),
      vm: readOptional(object, 'vm', ConfigVm.fromJson),
      vmBootTimeout: readOptional(object, 'vm_boot_timeout', readInt),
      warmMaxAgeMinutes: readOptional(object, 'warm_max_age_minutes', readInt),
      warmPool: readOptional(object, 'warm_pool', readInt),
    );
  }

  /// `accounts`.
  final List<ConfigAccount>? accounts;

  /// `alerts`.
  final ConfigAlerts? alerts;

  /// `auto_resume`.
  final Toggle? autoResume;

  /// `autostart`.
  final Toggle? autostart;

  /// `base_image`.
  final Scalar? baseImage;

  /// `container`.
  final ConfigContainer? container;

  /// `container_app_root`.
  final String? containerAppRoot;

  /// `disk_gb`.
  final int? diskGb;

  /// `docker`.
  final ConfigDocker? docker;

  /// `eta`.
  final ConfigEta? eta;

  /// `healing`.
  final ConfigHealing? healing;

  /// `image`.
  final Scalar? image;

  /// `image_bake_timeout`.
  final Scalar? imageBakeTimeout;

  /// `image_labels`.
  final List<Scalar?>? imageLabels;

  /// `image_min_idle`.
  final int? imageMinIdle;

  /// `image_updates`.
  final ConfigImageUpdates? imageUpdates;

  /// `images`.
  final List<ConfigImage>? images;

  /// `isolation`.
  final String? isolation;

  /// `job_resources`.
  final ConfigJobResources? jobResources;

  /// `labels`.
  final List<Scalar?>? labels;

  /// `max_project_images`.
  final int? maxProjectImages;

  /// `max_runners`.
  final int? maxRunners;

  /// `min_runners`.
  final int? minRunners;

  /// `placement`.
  final ConfigPlacement? placement;

  /// `poll_interval`.
  final int? pollInterval;

  /// `projects`.
  final List<ConfigProject>? projects;

  /// `registry_cache_path`.
  final String? registryCachePath;

  /// `reserve`.
  final ConfigReserve? reserve;

  /// `runner_sandbox`.
  final Toggle? runnerSandbox;

  /// `runner_user_sudo`.
  final Toggle? runnerUserSudo;

  /// `runners_per_vm`.
  final int? runnersPerVm;

  /// `runtimes`.
  final ConfigRuntimes? runtimes;

  /// `tart`.
  final ConfigTart? tart;

  /// `tart_cache`.
  final ConfigTartCache? tartCache;

  /// `tart_home`.
  final String? tartHome;

  /// `tart_path`.
  final Scalar? tartPath;

  /// `tart_softnet`.
  final Toggle? tartSoftnet;

  /// `tasks`.
  final List<ConfigTask>? tasks;

  /// `telemetry`.
  final ConfigTelemetry? telemetry;

  /// `token_ttl`.
  final int? tokenTtl;

  /// `toolchain_cache`.
  final ConfigToolchainCache? toolchainCache;

  /// `toolchain_cache_path`.
  final String? toolchainCachePath;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// `version`.
  final int? version;

  /// `vm`.
  final ConfigVm? vm;

  /// `vm_boot_timeout`.
  final int? vmBootTimeout;

  /// `warm_max_age_minutes`.
  final int? warmMaxAgeMinutes;

  /// `warm_pool`.
  final int? warmPool;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'accounts': ?accounts,
    'alerts': ?alerts,
    'auto_resume': ?autoResume,
    'autostart': ?autostart,
    'base_image': ?baseImage,
    'container': ?container,
    'container_app_root': ?containerAppRoot,
    'disk_gb': ?diskGb,
    'docker': ?docker,
    'eta': ?eta,
    'healing': ?healing,
    'image': ?image,
    'image_bake_timeout': ?imageBakeTimeout,
    'image_labels': ?imageLabels,
    'image_min_idle': ?imageMinIdle,
    'image_updates': ?imageUpdates,
    'images': ?images,
    'isolation': ?isolation,
    'job_resources': ?jobResources,
    'labels': ?labels,
    'max_project_images': ?maxProjectImages,
    'max_runners': ?maxRunners,
    'min_runners': ?minRunners,
    'placement': ?placement,
    'poll_interval': ?pollInterval,
    'projects': ?projects,
    'registry_cache_path': ?registryCachePath,
    'reserve': ?reserve,
    'runner_sandbox': ?runnerSandbox,
    'runner_user_sudo': ?runnerUserSudo,
    'runners_per_vm': ?runnersPerVm,
    'runtimes': ?runtimes,
    'tart': ?tart,
    'tart_cache': ?tartCache,
    'tart_home': ?tartHome,
    'tart_path': ?tartPath,
    'tart_softnet': ?tartSoftnet,
    'tasks': ?tasks,
    'telemetry': ?telemetry,
    'token_ttl': ?tokenTtl,
    'toolchain_cache': ?toolchainCache,
    'toolchain_cache_path': ?toolchainCachePath,
    'toolchains': ?toolchains,
    'version': ?version,
    'vm': ?vm,
    'vm_boot_timeout': ?vmBootTimeout,
    'warm_max_age_minutes': ?warmMaxAgeMinutes,
    'warm_pool': ?warmPool,
  };
}

/// `accounts[]`.
final class ConfigAccount {
  /// Creates the value from its fields.
  const ConfigAccount({
    this.allowInsecureHttp,
    this.forge,
    this.instance,
    this.isolation,
    this.labels,
    this.name,
    this.scaleSet,
    this.scope,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigAccount.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigAccount(
      allowInsecureHttp: readOptional(object, 'allow_insecure_http', Toggle.fromJson),
      forge: readOptional(object, 'forge', ConfigAccountForge.fromJson),
      instance: readOptional(object, 'instance', Scalar.fromJson),
      isolation: readOptional(object, 'isolation', readString),
      labels: readOptional(object, 'labels', listOf(nullable(Scalar.fromJson))),
      name: readOptional(object, 'name', Scalar.fromJson),
      scaleSet: readOptional(object, 'scale_set', ConfigAccountScaleSet.fromJson),
      scope: readOptional(object, 'scope', Scalar.fromJson),
    );
  }

  /// `allow_insecure_http`.
  final Toggle? allowInsecureHttp;

  /// `forge`.
  final ConfigAccountForge? forge;

  /// `instance`.
  final Scalar? instance;

  /// `isolation`.
  final String? isolation;

  /// `labels`.
  final List<Scalar?>? labels;

  /// `name`.
  final Scalar? name;

  /// `scale_set`.
  final ConfigAccountScaleSet? scaleSet;

  /// `scope`.
  final Scalar? scope;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allow_insecure_http': ?allowInsecureHttp,
    'forge': ?forge,
    'instance': ?instance,
    'isolation': ?isolation,
    'labels': ?labels,
    'name': ?name,
    'scale_set': ?scaleSet,
    'scope': ?scope,
  };
}

/// `accounts[].forge`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigAccountForge(String raw) {
  /// Reads the JSON form.
  factory ConfigAccountForge.fromJson(Object? json) => ConfigAccountForge(readString(json));

  /// `github`.
  static const github = ConfigAccountForge('github');
  /// `gitlab`.
  static const gitlab = ConfigAccountForge('gitlab');
  /// `gitea`.
  static const gitea = ConfigAccountForge('gitea');
  /// `forgejo`.
  static const forgejo = ConfigAccountForge('forgejo');
  /// `buildkite`.
  static const buildkite = ConfigAccountForge('buildkite');
  /// `azuredevops`.
  static const azuredevops = ConfigAccountForge('azuredevops');
  /// `bitbucket`.
  static const bitbucket = ConfigAccountForge('bitbucket');

  /// Every value this version knows.
  static const List<ConfigAccountForge> known = [github, gitlab, gitea, forgejo, buildkite, azuredevops, bitbucket];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `accounts[].scale_set`.
final class ConfigAccountScaleSet {
  /// Creates the value from its fields.
  const ConfigAccountScaleSet({
    this.name,
    this.runnerGroup,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigAccountScaleSet.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigAccountScaleSet(
      name: readOptional(object, 'name', Scalar.fromJson),
      runnerGroup: readOptional(object, 'runner_group', Scalar.fromJson),
    );
  }

  /// `name`.
  final Scalar? name;

  /// `runner_group`.
  final Scalar? runnerGroup;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'name': ?name,
    'runner_group': ?runnerGroup,
  };
}

/// `alerts`.
final class ConfigAlerts {
  /// Creates the value from its fields.
  const ConfigAlerts({
    this.cooldownSeconds,
    this.enabled,
    this.minSeverity,
    this.notifyOnResolve,
    this.webhook,
    this.webhooks,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigAlerts.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigAlerts(
      cooldownSeconds: readOptional(object, 'cooldown_seconds', readInt),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      minSeverity: readOptional(object, 'min_severity', ConfigAlertsMinSeverity.fromJson),
      notifyOnResolve: readOptional(object, 'notify_on_resolve', Toggle.fromJson),
      webhook: readOptional(object, 'webhook', ConfigAlertsWebhook.fromJson),
      webhooks: readOptional(object, 'webhooks', listOf(ConfigAlertsWebhook.fromJson)),
    );
  }

  /// `cooldown_seconds`.
  final int? cooldownSeconds;

  /// `enabled`.
  final Toggle? enabled;

  /// `min_severity`.
  final ConfigAlertsMinSeverity? minSeverity;

  /// `notify_on_resolve`.
  final Toggle? notifyOnResolve;

  /// `webhook`.
  final ConfigAlertsWebhook? webhook;

  /// `webhooks`.
  final List<ConfigAlertsWebhook>? webhooks;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cooldown_seconds': ?cooldownSeconds,
    'enabled': ?enabled,
    'min_severity': ?minSeverity,
    'notify_on_resolve': ?notifyOnResolve,
    'webhook': ?webhook,
    'webhooks': ?webhooks,
  };
}

/// `alerts.min_severity`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigAlertsMinSeverity(String raw) {
  /// Reads the JSON form.
  factory ConfigAlertsMinSeverity.fromJson(Object? json) => ConfigAlertsMinSeverity(readString(json));

  /// `warning`.
  static const warning = ConfigAlertsMinSeverity('warning');
  /// `critical`.
  static const critical = ConfigAlertsMinSeverity('critical');

  /// Every value this version knows.
  static const List<ConfigAlertsMinSeverity> known = [warning, critical];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `alerts.webhook`.
final class ConfigAlertsWebhook {
  /// Creates the value from its fields.
  const ConfigAlertsWebhook({
    this.events,
    this.format,
    this.headersKeychain,
    this.minSeverity,
    this.name,
    this.notifyOnResolve,
    this.url,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigAlertsWebhook.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigAlertsWebhook(
      events: readOptional(object, 'events', listOf(ConfigAlertsWebhookEvent.fromJson)),
      format: readOptional(object, 'format', ConfigAlertsWebhookFormat.fromJson),
      headersKeychain: readOptional(object, 'headers_keychain', Scalar.fromJson),
      minSeverity: readOptional(object, 'min_severity', ConfigAlertsMinSeverity.fromJson),
      name: readOptional(object, 'name', Scalar.fromJson),
      notifyOnResolve: readOptional(object, 'notify_on_resolve', Toggle.fromJson),
      url: readOptional(object, 'url', readString),
    );
  }

  /// `events`.
  final List<ConfigAlertsWebhookEvent>? events;

  /// `format`.
  final ConfigAlertsWebhookFormat? format;

  /// `headers_keychain`.
  final Scalar? headersKeychain;

  /// `min_severity`.
  final ConfigAlertsMinSeverity? minSeverity;

  /// `name`.
  final Scalar? name;

  /// `notify_on_resolve`.
  final Toggle? notifyOnResolve;

  /// `url`.
  final String? url;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'events': ?events,
    'format': ?format,
    'headers_keychain': ?headersKeychain,
    'min_severity': ?minSeverity,
    'name': ?name,
    'notify_on_resolve': ?notifyOnResolve,
    'url': ?url,
  };
}

/// `alerts.webhook.events[]`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigAlertsWebhookEvent(String raw) {
  /// Reads the JSON form.
  factory ConfigAlertsWebhookEvent.fromJson(Object? json) => ConfigAlertsWebhookEvent(readString(json));

  /// `disk`.
  static const disk = ConfigAlertsWebhookEvent('disk');
  /// `credentials`.
  static const credentials = ConfigAlertsWebhookEvent('credentials');
  /// `queue`.
  static const queue = ConfigAlertsWebhookEvent('queue');
  /// `spawn-backoff`.
  static const spawnBackoff = ConfigAlertsWebhookEvent('spawn-backoff');
  /// `orphans`.
  static const orphans = ConfigAlertsWebhookEvent('orphans');
  /// `startup`.
  static const startup = ConfigAlertsWebhookEvent('startup');
  /// `image-update`.
  static const imageUpdate = ConfigAlertsWebhookEvent('image-update');

  /// Every value this version knows.
  static const List<ConfigAlertsWebhookEvent> known = [disk, credentials, queue, spawnBackoff, orphans, startup, imageUpdate];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `alerts.webhook.format`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigAlertsWebhookFormat(String raw) {
  /// Reads the JSON form.
  factory ConfigAlertsWebhookFormat.fromJson(Object? json) => ConfigAlertsWebhookFormat(readString(json));

  /// `generic`.
  static const generic = ConfigAlertsWebhookFormat('generic');
  /// `slack`.
  static const slack = ConfigAlertsWebhookFormat('slack');
  /// `discord`.
  static const discord = ConfigAlertsWebhookFormat('discord');
  /// `ntfy`.
  static const ntfy = ConfigAlertsWebhookFormat('ntfy');

  /// Every value this version knows.
  static const List<ConfigAlertsWebhookFormat> known = [generic, slack, discord, ntfy];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `container`.
final class ConfigContainer {
  /// Creates the value from its fields.
  const ConfigContainer({
    this.baseImage,
    this.cpus,
    this.diskGb,
    this.docker,
    this.enabled,
    this.flags,
    this.fleetLabels,
    this.image,
    this.labels,
    this.memoryGb,
    this.minIdle,
    this.platform,
    this.pools,
    this.provisionScript,
    this.registryCacheTtlHours,
    this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigContainer.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigContainer(
      baseImage: readOptional(object, 'base_image', Scalar.fromJson),
      cpus: readOptional(object, 'cpus', readInt),
      diskGb: readOptional(object, 'disk_gb', readInt),
      docker: readOptional(object, 'docker', ConfigContainerDockerValue.fromJson),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      flags: readOptional(object, 'flags', listOf(nullable(Scalar.fromJson))),
      fleetLabels: readOptional(object, 'fleet_labels', Toggle.fromJson),
      image: readOptional(object, 'image', Scalar.fromJson),
      labels: readOptional(object, 'labels', listOf(nullable(Scalar.fromJson))),
      memoryGb: readOptional(object, 'memory_gb', readInt),
      minIdle: readOptional(object, 'min_idle', readInt),
      platform: readOptional(object, 'platform', readString),
      pools: readOptional(object, 'pools', mapOf(ConfigContainerPool.fromJson)),
      provisionScript: readOptional(object, 'provision_script', Scalar.fromJson),
      registryCacheTtlHours: readOptional(object, 'registry_cache_ttl_hours', readInt),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
    );
  }

  /// `base_image`.
  final Scalar? baseImage;

  /// `cpus`.
  final int? cpus;

  /// `disk_gb`.
  final int? diskGb;

  /// `docker`.
  final ConfigContainerDockerValue? docker;

  /// `enabled`.
  final Toggle? enabled;

  /// `flags`.
  final List<Scalar?>? flags;

  /// `fleet_labels`.
  final Toggle? fleetLabels;

  /// `image`.
  final Scalar? image;

  /// `labels`.
  final List<Scalar?>? labels;

  /// `memory_gb`.
  final int? memoryGb;

  /// `min_idle`.
  final int? minIdle;

  /// `platform`.
  final String? platform;

  /// `pools`.
  final Map<String, ConfigContainerPool>? pools;

  /// `provision_script`.
  final Scalar? provisionScript;

  /// `registry_cache_ttl_hours`.
  final int? registryCacheTtlHours;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base_image': ?baseImage,
    'cpus': ?cpus,
    'disk_gb': ?diskGb,
    'docker': ?docker,
    'enabled': ?enabled,
    'flags': ?flags,
    'fleet_labels': ?fleetLabels,
    'image': ?image,
    'labels': ?labels,
    'memory_gb': ?memoryGb,
    'min_idle': ?minIdle,
    'platform': ?platform,
    'pools': ?pools,
    'provision_script': ?provisionScript,
    'registry_cache_ttl_hours': ?registryCacheTtlHours,
    'toolchains': ?toolchains,
  };
}

/// `container.docker`.
final class ConfigContainerDocker {
  /// Creates the value from its fields.
  const ConfigContainerDocker({
    this.buildCache,
    this.buildCacheGb,
    this.cache,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigContainerDocker.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigContainerDocker(
      buildCache: readOptional(object, 'build_cache', Toggle.fromJson),
      buildCacheGb: readOptional(object, 'build_cache_gb', readInt),
      cache: readOptional(object, 'cache', Toggle.fromJson),
    );
  }

  /// `build_cache`.
  final Toggle? buildCache;

  /// `build_cache_gb`.
  final int? buildCacheGb;

  /// `cache`.
  final Toggle? cache;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'build_cache': ?buildCache,
    'build_cache_gb': ?buildCacheGb,
    'cache': ?cache,
  };
}

/// `container.docker`.
///
/// Written as one value or as a section.
sealed class ConfigContainerDockerValue {
  /// Reads the JSON form.
  factory ConfigContainerDockerValue.fromJson(Object? json) => json is Map
      ? ConfigContainerDockerValueSection(ConfigContainerDocker.fromJson(json))
      : ConfigContainerDockerValueScalar(Toggle.fromJson(json));

  const ConfigContainerDockerValue._();

  /// The JSON form.
  Object? toJson();
}

/// [ConfigContainerDockerValue] written as one value.
final class ConfigContainerDockerValueScalar extends ConfigContainerDockerValue {
  /// Wraps the value.
  const ConfigContainerDockerValueScalar(this.value) : super._();

  /// The value.
  final Toggle value;

  @override
  Object? toJson() => value;
}

/// [ConfigContainerDockerValue] written as a section.
final class ConfigContainerDockerValueSection extends ConfigContainerDockerValue {
  /// Wraps the section.
  const ConfigContainerDockerValueSection(this.section) : super._();

  /// The section.
  final ConfigContainerDocker section;

  @override
  Object? toJson() => section.toJson();
}

/// `container.pools{}`.
final class ConfigContainerPool {
  /// Creates the value from its fields.
  const ConfigContainerPool({
    this.baseImage,
    this.cpus,
    this.default_,
    this.diskGb,
    this.docker,
    this.enabled,
    this.flags,
    this.fleetLabels,
    this.image,
    this.labels,
    this.max,
    this.memoryGb,
    this.minIdle,
    this.platform,
    this.provisionScript,
    this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigContainerPool.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigContainerPool(
      baseImage: readOptional(object, 'base_image', Scalar.fromJson),
      cpus: readOptional(object, 'cpus', readInt),
      default_: readOptional(object, 'default', Toggle.fromJson),
      diskGb: readOptional(object, 'disk_gb', readInt),
      docker: readOptional(object, 'docker', ConfigContainerDockerValue.fromJson),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      flags: readOptional(object, 'flags', listOf(nullable(Scalar.fromJson))),
      fleetLabels: readOptional(object, 'fleet_labels', Toggle.fromJson),
      image: readOptional(object, 'image', Scalar.fromJson),
      labels: readOptional(object, 'labels', listOf(nullable(Scalar.fromJson))),
      max: readOptional(object, 'max', readInt),
      memoryGb: readOptional(object, 'memory_gb', readInt),
      minIdle: readOptional(object, 'min_idle', readInt),
      platform: readOptional(object, 'platform', readString),
      provisionScript: readOptional(object, 'provision_script', Scalar.fromJson),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
    );
  }

  /// `base_image`.
  final Scalar? baseImage;

  /// `cpus`.
  final int? cpus;

  /// `default`.
  final Toggle? default_;

  /// `disk_gb`.
  final int? diskGb;

  /// `docker`.
  final ConfigContainerDockerValue? docker;

  /// `enabled`.
  final Toggle? enabled;

  /// `flags`.
  final List<Scalar?>? flags;

  /// `fleet_labels`.
  final Toggle? fleetLabels;

  /// `image`.
  final Scalar? image;

  /// `labels`.
  final List<Scalar?>? labels;

  /// `max`.
  final int? max;

  /// `memory_gb`.
  final int? memoryGb;

  /// `min_idle`.
  final int? minIdle;

  /// `platform`.
  final String? platform;

  /// `provision_script`.
  final Scalar? provisionScript;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base_image': ?baseImage,
    'cpus': ?cpus,
    'default': ?default_,
    'disk_gb': ?diskGb,
    'docker': ?docker,
    'enabled': ?enabled,
    'flags': ?flags,
    'fleet_labels': ?fleetLabels,
    'image': ?image,
    'labels': ?labels,
    'max': ?max,
    'memory_gb': ?memoryGb,
    'min_idle': ?minIdle,
    'platform': ?platform,
    'provision_script': ?provisionScript,
    'toolchains': ?toolchains,
  };
}

/// `docker`.
final class ConfigDocker {
  /// Creates the value from its fields.
  const ConfigDocker({
    this.baseImage,
    this.cpus,
    this.diskGb,
    this.enabled,
    this.fleetLabels,
    this.image,
    this.maxSlots,
    this.memoryGb,
    this.minIdle,
    this.platform,
    this.provisionScript,
    this.runtimeSandbox,
    this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigDocker.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigDocker(
      baseImage: readOptional(object, 'base_image', Scalar.fromJson),
      cpus: readOptional(object, 'cpus', readInt),
      diskGb: readOptional(object, 'disk_gb', readInt),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      fleetLabels: readOptional(object, 'fleet_labels', Toggle.fromJson),
      image: readOptional(object, 'image', Scalar.fromJson),
      maxSlots: readOptional(object, 'max_slots', readInt),
      memoryGb: readOptional(object, 'memory_gb', readInt),
      minIdle: readOptional(object, 'min_idle', readInt),
      platform: readOptional(object, 'platform', readString),
      provisionScript: readOptional(object, 'provision_script', Scalar.fromJson),
      runtimeSandbox: readOptional(object, 'runtime_sandbox', readString),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
    );
  }

  /// `base_image`.
  final Scalar? baseImage;

  /// `cpus`.
  final int? cpus;

  /// `disk_gb`.
  final int? diskGb;

  /// `enabled`.
  final Toggle? enabled;

  /// `fleet_labels`.
  final Toggle? fleetLabels;

  /// `image`.
  final Scalar? image;

  /// `max_slots`.
  final int? maxSlots;

  /// `memory_gb`.
  final int? memoryGb;

  /// `min_idle`.
  final int? minIdle;

  /// `platform`.
  final String? platform;

  /// `provision_script`.
  final Scalar? provisionScript;

  /// `runtime_sandbox`.
  final String? runtimeSandbox;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base_image': ?baseImage,
    'cpus': ?cpus,
    'disk_gb': ?diskGb,
    'enabled': ?enabled,
    'fleet_labels': ?fleetLabels,
    'image': ?image,
    'max_slots': ?maxSlots,
    'memory_gb': ?memoryGb,
    'min_idle': ?minIdle,
    'platform': ?platform,
    'provision_script': ?provisionScript,
    'runtime_sandbox': ?runtimeSandbox,
    'toolchains': ?toolchains,
  };
}

/// `eta`.
final class ConfigEta {
  /// Creates the value from its fields.
  const ConfigEta({
    this.enabled,
    this.lookbackDays,
    this.maxSamples,
    this.minSamples,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigEta.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigEta(
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      lookbackDays: readOptional(object, 'lookback_days', readInt),
      maxSamples: readOptional(object, 'max_samples', readInt),
      minSamples: readOptional(object, 'min_samples', readInt),
    );
  }

  /// `enabled`.
  final Toggle? enabled;

  /// `lookback_days`.
  final int? lookbackDays;

  /// `max_samples`.
  final int? maxSamples;

  /// `min_samples`.
  final int? minSamples;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': ?enabled,
    'lookback_days': ?lookbackDays,
    'max_samples': ?maxSamples,
    'min_samples': ?minSamples,
  };
}

/// `healing`.
final class ConfigHealing {
  /// Creates the value from its fields.
  const ConfigHealing({
    this.ai,
    this.auto,
    this.enabled,
    this.idleGrace,
    this.idleReclaim,
    this.maxAttempts,
    this.ollama,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigHealing.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigHealing(
      ai: readOptional(object, 'ai', ConfigHealingAi.fromJson),
      auto: readOptional(object, 'auto', ConfigHealingAuto.fromJson),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      idleGrace: readOptional(object, 'idle_grace', readInt),
      idleReclaim: readOptional(object, 'idle_reclaim', ConfigHealingIdleReclaim.fromJson),
      maxAttempts: readOptional(object, 'max_attempts', readInt),
      ollama: readOptional(object, 'ollama', ConfigHealingOllama.fromJson),
    );
  }

  /// `ai`.
  final ConfigHealingAi? ai;

  /// `auto`.
  final ConfigHealingAuto? auto;

  /// `enabled`.
  final Toggle? enabled;

  /// `idle_grace`.
  final int? idleGrace;

  /// `idle_reclaim`.
  final ConfigHealingIdleReclaim? idleReclaim;

  /// `max_attempts`.
  final int? maxAttempts;

  /// `ollama`.
  final ConfigHealingOllama? ollama;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'ai': ?ai,
    'auto': ?auto,
    'enabled': ?enabled,
    'idle_grace': ?idleGrace,
    'idle_reclaim': ?idleReclaim,
    'max_attempts': ?maxAttempts,
    'ollama': ?ollama,
  };
}

/// `healing.ai`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigHealingAi(String raw) {
  /// Reads the JSON form.
  factory ConfigHealingAi.fromJson(Object? json) => ConfigHealingAi(readString(json));

  /// `auto`.
  static const auto = ConfigHealingAi('auto');
  /// `off`.
  static const off = ConfigHealingAi('off');
  /// `ollama`.
  static const ollama = ConfigHealingAi('ollama');

  /// Every value this version knows.
  static const List<ConfigHealingAi> known = [auto, off, ollama];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `healing.auto`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigHealingAuto(String raw) {
  /// Reads the JSON form.
  factory ConfigHealingAuto.fromJson(Object? json) => ConfigHealingAuto(readString(json));

  /// `safe`.
  static const safe = ConfigHealingAuto('safe');
  /// `none`.
  static const none = ConfigHealingAuto('none');

  /// Every value this version knows.
  static const List<ConfigHealingAuto> known = [safe, none];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `healing.idle_reclaim`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigHealingIdleReclaim(String raw) {
  /// Reads the JSON form.
  factory ConfigHealingIdleReclaim.fromJson(Object? json) => ConfigHealingIdleReclaim(readString(json));

  /// `auto`.
  static const auto = ConfigHealingIdleReclaim('auto');
  /// `approval`.
  static const approval = ConfigHealingIdleReclaim('approval');
  /// `off`.
  static const off = ConfigHealingIdleReclaim('off');

  /// Every value this version knows.
  static const List<ConfigHealingIdleReclaim> known = [auto, approval, off];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `healing.ollama`.
final class ConfigHealingOllama {
  /// Creates the value from its fields.
  const ConfigHealingOllama({
    this.fastModel,
    this.host,
    this.keepAlive,
    this.model,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigHealingOllama.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigHealingOllama(
      fastModel: readOptional(object, 'fast_model', Scalar.fromJson),
      host: readOptional(object, 'host', Scalar.fromJson),
      keepAlive: readOptional(object, 'keep_alive', Scalar.fromJson),
      model: readOptional(object, 'model', Scalar.fromJson),
    );
  }

  /// `fast_model`.
  final Scalar? fastModel;

  /// `host`.
  final Scalar? host;

  /// `keep_alive`.
  final Scalar? keepAlive;

  /// `model`.
  final Scalar? model;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'fast_model': ?fastModel,
    'host': ?host,
    'keep_alive': ?keepAlive,
    'model': ?model,
  };
}

/// `images[]`.
final class ConfigImage {
  /// Creates the value from its fields.
  const ConfigImage({
    this.baseImage,
    this.labels,
    this.minIdle,
    this.name,
    this.provisionScript,
    this.toolchains,
    this.update,
    this.warmPool,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigImage.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigImage(
      baseImage: readOptional(object, 'base_image', Scalar.fromJson),
      labels: readOptional(object, 'labels', listOf(nullable(Scalar.fromJson))),
      minIdle: readOptional(object, 'min_idle', readInt),
      name: readOptional(object, 'name', Scalar.fromJson),
      provisionScript: readOptional(object, 'provision_script', Scalar.fromJson),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
      update: readOptional(object, 'update', ConfigImageUpdatesMode.fromJson),
      warmPool: readOptional(object, 'warm_pool', readInt),
    );
  }

  /// `base_image`.
  final Scalar? baseImage;

  /// `labels`.
  final List<Scalar?>? labels;

  /// `min_idle`.
  final int? minIdle;

  /// `name`.
  final Scalar? name;

  /// `provision_script`.
  final Scalar? provisionScript;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// `update`.
  final ConfigImageUpdatesMode? update;

  /// `warm_pool`.
  final int? warmPool;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base_image': ?baseImage,
    'labels': ?labels,
    'min_idle': ?minIdle,
    'name': ?name,
    'provision_script': ?provisionScript,
    'toolchains': ?toolchains,
    'update': ?update,
    'warm_pool': ?warmPool,
  };
}

/// `image_updates`.
final class ConfigImageUpdates {
  /// Creates the value from its fields.
  const ConfigImageUpdates({
    this.checkIntervalHours,
    this.mode,
    this.quietMinutes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigImageUpdates.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigImageUpdates(
      checkIntervalHours: readOptional(object, 'check_interval_hours', readInt),
      mode: readOptional(object, 'mode', ConfigImageUpdatesMode.fromJson),
      quietMinutes: readOptional(object, 'quiet_minutes', readInt),
    );
  }

  /// `check_interval_hours`.
  final int? checkIntervalHours;

  /// `mode`.
  final ConfigImageUpdatesMode? mode;

  /// `quiet_minutes`.
  final int? quietMinutes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'check_interval_hours': ?checkIntervalHours,
    'mode': ?mode,
    'quiet_minutes': ?quietMinutes,
  };
}

/// `image_updates.mode`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigImageUpdatesMode(String raw) {
  /// Reads the JSON form.
  factory ConfigImageUpdatesMode.fromJson(Object? json) => ConfigImageUpdatesMode(readString(json));

  /// `off`.
  static const off = ConfigImageUpdatesMode('off');
  /// `notify`.
  static const notify = ConfigImageUpdatesMode('notify');
  /// `approve`.
  static const approve = ConfigImageUpdatesMode('approve');
  /// `auto`.
  static const auto = ConfigImageUpdatesMode('auto');

  /// Every value this version knows.
  static const List<ConfigImageUpdatesMode> known = [off, notify, approve, auto];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `job_resources`.
final class ConfigJobResources {
  /// Creates the value from its fields.
  const ConfigJobResources({
    this.enabled,
    this.maxCpus,
    this.maxMemoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigJobResources.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigJobResources(
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      maxCpus: readOptional(object, 'max_cpus', readInt),
      maxMemoryGb: readOptional(object, 'max_memory_gb', readInt),
    );
  }

  /// `enabled`.
  final Toggle? enabled;

  /// `max_cpus`.
  final int? maxCpus;

  /// `max_memory_gb`.
  final int? maxMemoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': ?enabled,
    'max_cpus': ?maxCpus,
    'max_memory_gb': ?maxMemoryGb,
  };
}

/// `placement`.
final class ConfigPlacement {
  /// Creates the value from its fields.
  const ConfigPlacement({
    this.enabled,
    this.exclude,
    this.sizes,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigPlacement.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigPlacement(
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      exclude: readOptional(object, 'exclude', listOf(nullable(Scalar.fromJson))),
      sizes: readOptional(object, 'sizes', mapOf(ConfigPlacementSize.fromJson)),
    );
  }

  /// `enabled`.
  final Toggle? enabled;

  /// `exclude`.
  final List<Scalar?>? exclude;

  /// `sizes`.
  final Map<String, ConfigPlacementSize>? sizes;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': ?enabled,
    'exclude': ?exclude,
    'sizes': ?sizes,
  };
}

/// `placement.sizes{}`.
final class ConfigPlacementSize {
  /// Creates the value from its fields.
  const ConfigPlacementSize({
    this.cpus,
    this.diskGb,
    this.memoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigPlacementSize.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigPlacementSize(
      cpus: readOptional(object, 'cpus', readInt),
      diskGb: readOptional(object, 'disk_gb', readInt),
      memoryGb: readOptional(object, 'memory_gb', readInt),
    );
  }

  /// `cpus`.
  final int? cpus;

  /// `disk_gb`.
  final int? diskGb;

  /// `memory_gb`.
  final int? memoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cpus': ?cpus,
    'disk_gb': ?diskGb,
    'memory_gb': ?memoryGb,
  };
}

/// `projects[]`.
final class ConfigProject {
  /// Creates the value from its fields.
  const ConfigProject({
    this.isolation,
    this.pattern,
    this.repoFile,
    this.shareCache,
    this.toolchains,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigProject.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigProject(
      isolation: readOptional(object, 'isolation', readString),
      pattern: readOptional(object, 'pattern', readString),
      repoFile: readOptional(object, 'repo_file', Toggle.fromJson),
      shareCache: readOptional(object, 'share_cache', Toggle.fromJson),
      toolchains: readOptional(object, 'toolchains', ConfigToolchains.fromJson),
    );
  }

  /// `isolation`.
  final String? isolation;

  /// `pattern`.
  final String? pattern;

  /// `repo_file`.
  final Toggle? repoFile;

  /// `share_cache`.
  final Toggle? shareCache;

  /// `toolchains`.
  final ConfigToolchains? toolchains;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'isolation': ?isolation,
    'pattern': ?pattern,
    'repo_file': ?repoFile,
    'share_cache': ?shareCache,
    'toolchains': ?toolchains,
  };
}

/// `reserve`.
final class ConfigReserve {
  /// Creates the value from its fields.
  const ConfigReserve({
    this.cpu,
    this.diskGb,
    this.memoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigReserve.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigReserve(
      cpu: readOptional(object, 'cpu', readInt),
      diskGb: readOptional(object, 'disk_gb', readInt),
      memoryGb: readOptional(object, 'memory_gb', readInt),
    );
  }

  /// `cpu`.
  final int? cpu;

  /// `disk_gb`.
  final int? diskGb;

  /// `memory_gb`.
  final int? memoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cpu': ?cpu,
    'disk_gb': ?diskGb,
    'memory_gb': ?memoryGb,
  };
}

/// `runtimes`.
final class ConfigRuntimes {
  /// Creates the value from its fields.
  const ConfigRuntimes({
    this.borrowIdle,
    this.budget,
    this.default_,
    this.routes,
    this.tart,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigRuntimes.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigRuntimes(
      borrowIdle: readOptional(object, 'borrow_idle', Toggle.fromJson),
      budget: readOptional(object, 'budget', mapOf(readDouble)),
      default_: readOptional(object, 'default', ConfigRuntimesDefault.fromJson),
      routes: readOptional(object, 'routes', listOf(ConfigRuntimesRoute.fromJson)),
      tart: readOptional(object, 'tart', ConfigRuntimesTart.fromJson),
    );
  }

  /// `borrow_idle`.
  final Toggle? borrowIdle;

  /// `budget`.
  final Map<String, double>? budget;

  /// `default`.
  final ConfigRuntimesDefault? default_;

  /// `routes`.
  final List<ConfigRuntimesRoute>? routes;

  /// `tart`.
  final ConfigRuntimesTart? tart;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'borrow_idle': ?borrowIdle,
    'budget': ?budget,
    'default': ?default_,
    'routes': ?routes,
    'tart': ?tart,
  };
}

/// `runtimes.default`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigRuntimesDefault(String raw) {
  /// Reads the JSON form.
  factory ConfigRuntimesDefault.fromJson(Object? json) => ConfigRuntimesDefault(readString(json));

  /// `tart`.
  static const tart = ConfigRuntimesDefault('tart');
  /// `appleContainer`.
  static const appleContainer = ConfigRuntimesDefault('appleContainer');
  /// `docker`.
  static const docker = ConfigRuntimesDefault('docker');

  /// Every value this version knows.
  static const List<ConfigRuntimesDefault> known = [tart, appleContainer, docker];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `runtimes.routes[]`.
final class ConfigRuntimesRoute {
  /// Creates the value from its fields.
  const ConfigRuntimesRoute({
    this.consent,
    this.isolation,
    this.pattern,
    this.runtime,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigRuntimesRoute.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigRuntimesRoute(
      consent: readOptional(object, 'consent', Toggle.fromJson),
      isolation: readOptional(object, 'isolation', readString),
      pattern: readOptional(object, 'pattern', readString),
      runtime: readOptional(object, 'runtime', ConfigRuntimesRouteRuntime.fromJson),
    );
  }

  /// `consent`.
  final Toggle? consent;

  /// `isolation`.
  final String? isolation;

  /// `pattern`.
  final String? pattern;

  /// `runtime`.
  final ConfigRuntimesRouteRuntime? runtime;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'consent': ?consent,
    'isolation': ?isolation,
    'pattern': ?pattern,
    'runtime': ?runtime,
  };
}

/// `runtimes.routes[].runtime`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigRuntimesRouteRuntime(String raw) {
  /// Reads the JSON form.
  factory ConfigRuntimesRouteRuntime.fromJson(Object? json) => ConfigRuntimesRouteRuntime(readString(json));

  /// `tart`.
  static const tart = ConfigRuntimesRouteRuntime('tart');
  /// `appleContainer`.
  static const appleContainer = ConfigRuntimesRouteRuntime('appleContainer');
  /// `docker`.
  static const docker = ConfigRuntimesRouteRuntime('docker');
  /// `host`.
  static const host = ConfigRuntimesRouteRuntime('host');

  /// Every value this version knows.
  static const List<ConfigRuntimesRouteRuntime> known = [tart, appleContainer, docker, host];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `runtimes.tart`.
final class ConfigRuntimesTart {
  /// Creates the value from its fields.
  const ConfigRuntimesTart({
    this.enabled,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigRuntimesTart.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigRuntimesTart(
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
    );
  }

  /// `enabled`.
  final Toggle? enabled;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'enabled': ?enabled,
  };
}

/// `tart`.
final class ConfigTart {
  /// Creates the value from its fields.
  const ConfigTart({
    this.linux,
    this.macos,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTart.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTart(
      linux: readOptional(object, 'linux', ConfigTartLinux.fromJson),
      macos: readOptional(object, 'macos', ConfigTartLinux.fromJson),
    );
  }

  /// `linux`.
  final ConfigTartLinux? linux;

  /// `macos`.
  final ConfigTartLinux? macos;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'linux': ?linux,
    'macos': ?macos,
  };
}

/// `tart_cache`.
final class ConfigTartCache {
  /// Creates the value from its fields.
  const ConfigTartCache({
    this.maxAgeDays,
    this.maxGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTartCache.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTartCache(
      maxAgeDays: readOptional(object, 'max_age_days', readInt),
      maxGb: readOptional(object, 'max_gb', readInt),
    );
  }

  /// `max_age_days`.
  final int? maxAgeDays;

  /// `max_gb`.
  final int? maxGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'max_age_days': ?maxAgeDays,
    'max_gb': ?maxGb,
  };
}

/// `tart.linux`.
final class ConfigTartLinux {
  /// Creates the value from its fields.
  const ConfigTartLinux({
    this.provisionScript,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTartLinux.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTartLinux(
      provisionScript: readOptional(object, 'provision_script', Scalar.fromJson),
    );
  }

  /// `provision_script`.
  final Scalar? provisionScript;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'provision_script': ?provisionScript,
  };
}

/// `tasks[]`.
final class ConfigTask {
  /// Creates the value from its fields.
  const ConfigTask({
    this.allowRead,
    this.artifacts,
    this.concurrency,
    this.env,
    this.image,
    this.inspectTls,
    this.isolation,
    this.missed,
    this.name,
    this.network,
    this.notify,
    this.profile,
    this.retries,
    this.run,
    this.runtime,
    this.schedule,
    this.secrets,
    this.timeout,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTask.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTask(
      allowRead: readOptional(object, 'allow_read', listOf(readString)),
      artifacts: readOptional(object, 'artifacts', listOf(nullable(Scalar.fromJson))),
      concurrency: readOptional(object, 'concurrency', ConfigTaskConcurrency.fromJson),
      env: readOptional(object, 'env', mapOf(nullable(Scalar.fromJson))),
      image: readOptional(object, 'image', Scalar.fromJson),
      inspectTls: readOptional(object, 'inspect_tls', Toggle.fromJson),
      isolation: readOptional(object, 'isolation', ConfigTaskIsolation.fromJson),
      missed: readOptional(object, 'missed', ConfigTaskMissed.fromJson),
      name: readOptional(object, 'name', Scalar.fromJson),
      network: readOptional(object, 'network', listOf(nullable(Scalar.fromJson))),
      notify: readOptional(object, 'notify', Toggle.fromJson),
      profile: readOptional(object, 'profile', ConfigTaskProfile.fromJson),
      retries: readOptional(object, 'retries', readInt),
      run: readOptional(object, 'run', Scalar.fromJson),
      runtime: readOptional(object, 'runtime', ConfigTaskRuntime.fromJson),
      schedule: readOptional(object, 'schedule', ConfigTaskSchedule.fromJson),
      secrets: readOptional(object, 'secrets', mapOf(ConfigTaskSecretValue.fromJson)),
      timeout: readOptional(object, 'timeout', Scalar.fromJson),
    );
  }

  /// `allow_read`.
  final List<String>? allowRead;

  /// `artifacts`.
  final List<Scalar?>? artifacts;

  /// `concurrency`.
  final ConfigTaskConcurrency? concurrency;

  /// `env`.
  final Map<String, Scalar?>? env;

  /// `image`.
  final Scalar? image;

  /// `inspect_tls`.
  final Toggle? inspectTls;

  /// `isolation`.
  final ConfigTaskIsolation? isolation;

  /// `missed`.
  final ConfigTaskMissed? missed;

  /// `name`.
  final Scalar? name;

  /// `network`.
  final List<Scalar?>? network;

  /// `notify`.
  final Toggle? notify;

  /// `profile`.
  final ConfigTaskProfile? profile;

  /// `retries`.
  final int? retries;

  /// `run`.
  final Scalar? run;

  /// `runtime`.
  final ConfigTaskRuntime? runtime;

  /// `schedule`.
  final ConfigTaskSchedule? schedule;

  /// `secrets`.
  final Map<String, ConfigTaskSecretValue>? secrets;

  /// `timeout`.
  final Scalar? timeout;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'allow_read': ?allowRead,
    'artifacts': ?artifacts,
    'concurrency': ?concurrency,
    'env': ?env,
    'image': ?image,
    'inspect_tls': ?inspectTls,
    'isolation': ?isolation,
    'missed': ?missed,
    'name': ?name,
    'network': ?network,
    'notify': ?notify,
    'profile': ?profile,
    'retries': ?retries,
    'run': ?run,
    'runtime': ?runtime,
    'schedule': ?schedule,
    'secrets': ?secrets,
    'timeout': ?timeout,
  };
}

/// `tasks[].concurrency`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTaskConcurrency(String raw) {
  /// Reads the JSON form.
  factory ConfigTaskConcurrency.fromJson(Object? json) => ConfigTaskConcurrency(readString(json));

  /// `forbid`.
  static const forbid = ConfigTaskConcurrency('forbid');
  /// `queue`.
  static const queue = ConfigTaskConcurrency('queue');
  /// `allow`.
  static const allow = ConfigTaskConcurrency('allow');

  /// Every value this version knows.
  static const List<ConfigTaskConcurrency> known = [forbid, queue, allow];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `tasks[].isolation`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTaskIsolation(String raw) {
  /// Reads the JSON form.
  factory ConfigTaskIsolation.fromJson(Object? json) => ConfigTaskIsolation(readString(json));

  /// `strict`.
  static const strict = ConfigTaskIsolation('strict');
  /// `shared`.
  static const shared = ConfigTaskIsolation('shared');
  /// `none`.
  static const none = ConfigTaskIsolation('none');

  /// Every value this version knows.
  static const List<ConfigTaskIsolation> known = [strict, shared, none];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `tasks[].missed`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTaskMissed(String raw) {
  /// Reads the JSON form.
  factory ConfigTaskMissed.fromJson(Object? json) => ConfigTaskMissed(readString(json));

  /// `skip`.
  static const skip = ConfigTaskMissed('skip');
  /// `run-once`.
  static const runOnce = ConfigTaskMissed('run-once');

  /// Every value this version knows.
  static const List<ConfigTaskMissed> known = [skip, runOnce];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `tasks[].profile`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTaskProfile(String raw) {
  /// Reads the JSON form.
  factory ConfigTaskProfile.fromJson(Object? json) => ConfigTaskProfile(readString(json));

  /// `generic`.
  static const generic = ConfigTaskProfile('generic');
  /// `node`.
  static const node = ConfigTaskProfile('node');
  /// `xcode`.
  static const xcode = ConfigTaskProfile('xcode');

  /// Every value this version knows.
  static const List<ConfigTaskProfile> known = [generic, node, xcode];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `tasks[].runtime`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTaskRuntime(String raw) {
  /// Reads the JSON form.
  factory ConfigTaskRuntime.fromJson(Object? json) => ConfigTaskRuntime(readString(json));

  /// `tart`.
  static const tart = ConfigTaskRuntime('tart');
  /// `container`.
  static const container = ConfigTaskRuntime('container');
  /// `docker`.
  static const docker = ConfigTaskRuntime('docker');
  /// `sandboxed`.
  static const sandboxed = ConfigTaskRuntime('sandboxed');

  /// Every value this version knows.
  static const List<ConfigTaskRuntime> known = [tart, container, docker, sandboxed];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `tasks[].schedule`.
final class ConfigTaskSchedule {
  /// Creates the value from its fields.
  const ConfigTaskSchedule({
    this.cron,
    this.every,
    this.timezone,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTaskSchedule.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTaskSchedule(
      cron: readOptional(object, 'cron', Scalar.fromJson),
      every: readOptional(object, 'every', Scalar.fromJson),
      timezone: readOptional(object, 'timezone', Scalar.fromJson),
    );
  }

  /// `cron`.
  final Scalar? cron;

  /// `every`.
  final Scalar? every;

  /// `timezone`.
  final Scalar? timezone;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cron': ?cron,
    'every': ?every,
    'timezone': ?timezone,
  };
}

/// `tasks[].secrets{}`.
final class ConfigTaskSecret {
  /// Creates the value from its fields.
  const ConfigTaskSecret({
    this.env,
    this.keychain,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTaskSecret.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTaskSecret(
      env: readOptional(object, 'env', Toggle.fromJson),
      keychain: readOptional(object, 'keychain', Scalar.fromJson),
    );
  }

  /// `env`.
  final Toggle? env;

  /// `keychain`.
  final Scalar? keychain;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'env': ?env,
    'keychain': ?keychain,
  };
}

/// `tasks[].secrets{}`.
///
/// Written as one value or as a section.
sealed class ConfigTaskSecretValue {
  /// Reads the JSON form.
  factory ConfigTaskSecretValue.fromJson(Object? json) => json is Map
      ? ConfigTaskSecretValueSection(ConfigTaskSecret.fromJson(json))
      : ConfigTaskSecretValueScalar(Scalar.fromJson(json));

  const ConfigTaskSecretValue._();

  /// The JSON form.
  Object? toJson();
}

/// [ConfigTaskSecretValue] written as one value.
final class ConfigTaskSecretValueScalar extends ConfigTaskSecretValue {
  /// Wraps the value.
  const ConfigTaskSecretValueScalar(this.value) : super._();

  /// The value.
  final Scalar value;

  @override
  Object? toJson() => value;
}

/// [ConfigTaskSecretValue] written as a section.
final class ConfigTaskSecretValueSection extends ConfigTaskSecretValue {
  /// Wraps the section.
  const ConfigTaskSecretValueSection(this.section) : super._();

  /// The section.
  final ConfigTaskSecret section;

  @override
  Object? toJson() => section.toJson();
}

/// `telemetry`.
final class ConfigTelemetry {
  /// Creates the value from its fields.
  const ConfigTelemetry({
    this.caFile,
    this.enabled,
    this.endpoint,
    this.exportInterval,
    this.exportIntervalSeconds,
    this.headersKeychain,
    this.jobAttributes,
    this.logFormat,
    this.logLevel,
    this.persist,
    this.prometheusListen,
    this.protocol,
    this.resourceAttributes,
    this.samplingRatio,
    this.signals,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigTelemetry.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigTelemetry(
      caFile: readOptional(object, 'ca_file', Scalar.fromJson),
      enabled: readOptional(object, 'enabled', Toggle.fromJson),
      endpoint: readOptional(object, 'endpoint', readString),
      exportInterval: readOptional(object, 'export_interval', readInt),
      exportIntervalSeconds: readOptional(object, 'export_interval_seconds', readInt),
      headersKeychain: readOptional(object, 'headers_keychain', Scalar.fromJson),
      jobAttributes: readOptional(object, 'job_attributes', listOf(ConfigTelemetryJobAttribute.fromJson)),
      logFormat: readOptional(object, 'log_format', ConfigTelemetryLogFormat.fromJson),
      logLevel: readOptional(object, 'log_level', ConfigTelemetryLogLevel.fromJson),
      persist: readOptional(object, 'persist', Toggle.fromJson),
      prometheusListen: readOptional(object, 'prometheus_listen', Scalar.fromJson),
      protocol: readOptional(object, 'protocol', ConfigTelemetryProtocol.fromJson),
      resourceAttributes: readOptional(object, 'resource_attributes', mapOf(nullable(Scalar.fromJson))),
      samplingRatio: readOptional(object, 'sampling_ratio', readDouble),
      signals: readOptional(object, 'signals', listOf(ConfigTelemetrySignal.fromJson)),
    );
  }

  /// `ca_file`.
  final Scalar? caFile;

  /// `enabled`.
  final Toggle? enabled;

  /// `endpoint`.
  final String? endpoint;

  /// `export_interval`.
  final int? exportInterval;

  /// `export_interval_seconds`.
  final int? exportIntervalSeconds;

  /// `headers_keychain`.
  final Scalar? headersKeychain;

  /// `job_attributes`.
  final List<ConfigTelemetryJobAttribute>? jobAttributes;

  /// `log_format`.
  final ConfigTelemetryLogFormat? logFormat;

  /// `log_level`.
  final ConfigTelemetryLogLevel? logLevel;

  /// `persist`.
  final Toggle? persist;

  /// `prometheus_listen`.
  final Scalar? prometheusListen;

  /// `protocol`.
  final ConfigTelemetryProtocol? protocol;

  /// `resource_attributes`.
  final Map<String, Scalar?>? resourceAttributes;

  /// `sampling_ratio`.
  final double? samplingRatio;

  /// `signals`.
  final List<ConfigTelemetrySignal>? signals;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'ca_file': ?caFile,
    'enabled': ?enabled,
    'endpoint': ?endpoint,
    'export_interval': ?exportInterval,
    'export_interval_seconds': ?exportIntervalSeconds,
    'headers_keychain': ?headersKeychain,
    'job_attributes': ?jobAttributes,
    'log_format': ?logFormat,
    'log_level': ?logLevel,
    'persist': ?persist,
    'prometheus_listen': ?prometheusListen,
    'protocol': ?protocol,
    'resource_attributes': ?resourceAttributes,
    'sampling_ratio': ?samplingRatio,
    'signals': ?signals,
  };
}

/// `telemetry.job_attributes[]`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTelemetryJobAttribute(String raw) {
  /// Reads the JSON form.
  factory ConfigTelemetryJobAttribute.fromJson(Object? json) => ConfigTelemetryJobAttribute(readString(json));

  /// `repository`.
  static const repository = ConfigTelemetryJobAttribute('repository');
  /// `workflow`.
  static const workflow = ConfigTelemetryJobAttribute('workflow');

  /// Every value this version knows.
  static const List<ConfigTelemetryJobAttribute> known = [repository, workflow];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `telemetry.log_format`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTelemetryLogFormat(String raw) {
  /// Reads the JSON form.
  factory ConfigTelemetryLogFormat.fromJson(Object? json) => ConfigTelemetryLogFormat(readString(json));

  /// `text`.
  static const text = ConfigTelemetryLogFormat('text');
  /// `json`.
  static const json = ConfigTelemetryLogFormat('json');

  /// Every value this version knows.
  static const List<ConfigTelemetryLogFormat> known = [text, json];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `telemetry.log_level`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTelemetryLogLevel(String raw) {
  /// Reads the JSON form.
  factory ConfigTelemetryLogLevel.fromJson(Object? json) => ConfigTelemetryLogLevel(readString(json));

  /// `debug`.
  static const debug = ConfigTelemetryLogLevel('debug');
  /// `info`.
  static const info = ConfigTelemetryLogLevel('info');
  /// `warn`.
  static const warn = ConfigTelemetryLogLevel('warn');
  /// `error`.
  static const error = ConfigTelemetryLogLevel('error');

  /// Every value this version knows.
  static const List<ConfigTelemetryLogLevel> known = [debug, info, warn, error];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `telemetry.protocol`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTelemetryProtocol(String raw) {
  /// Reads the JSON form.
  factory ConfigTelemetryProtocol.fromJson(Object? json) => ConfigTelemetryProtocol(readString(json));

  /// `http/protobuf`.
  static const httpProtobuf = ConfigTelemetryProtocol('http/protobuf');
  /// `grpc`.
  static const grpc = ConfigTelemetryProtocol('grpc');

  /// Every value this version knows.
  static const List<ConfigTelemetryProtocol> known = [httpProtobuf, grpc];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `telemetry.signals[]`.
///
/// An open set: a value this version does not know is kept as it was read, and [isKnown] is false.
extension type const ConfigTelemetrySignal(String raw) {
  /// Reads the JSON form.
  factory ConfigTelemetrySignal.fromJson(Object? json) => ConfigTelemetrySignal(readString(json));

  /// `metrics`.
  static const metrics = ConfigTelemetrySignal('metrics');
  /// `traces`.
  static const traces = ConfigTelemetrySignal('traces');
  /// `logs`.
  static const logs = ConfigTelemetrySignal('logs');

  /// Every value this version knows.
  static const List<ConfigTelemetrySignal> known = [metrics, traces, logs];

  /// Whether this version knows the value.
  bool get isKnown => known.contains(this);
}

/// `toolchain_cache`.
final class ConfigToolchainCache {
  /// Creates the value from its fields.
  const ConfigToolchainCache({
    this.autoPrune,
    this.maxAgeDays,
    this.maxGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigToolchainCache.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigToolchainCache(
      autoPrune: readOptional(object, 'auto_prune', Toggle.fromJson),
      maxAgeDays: readOptional(object, 'max_age_days', readInt),
      maxGb: readOptional(object, 'max_gb', readInt),
    );
  }

  /// `auto_prune`.
  final Toggle? autoPrune;

  /// `max_age_days`.
  final int? maxAgeDays;

  /// `max_gb`.
  final int? maxGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'auto_prune': ?autoPrune,
    'max_age_days': ?maxAgeDays,
    'max_gb': ?maxGb,
  };
}

/// `toolchains`.
final class ConfigToolchains {
  /// Creates the value from its fields.
  const ConfigToolchains({
    this.brew,
    this.releases,
    this.specs,
    this.stacks,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigToolchains.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigToolchains(
      brew: readOptional(object, 'brew', listOf(nullable(Scalar.fromJson))),
      releases: readOptional(object, 'releases', mapOf(ConfigToolchainsRelease.fromJson)),
      specs: readOptional(object, 'specs', listOf(nullable(Scalar.fromJson))),
      stacks: readOptional(object, 'stacks', listOf(Scalar.fromJson)),
    );
  }

  /// `brew`.
  final List<Scalar?>? brew;

  /// `releases`.
  final Map<String, ConfigToolchainsRelease>? releases;

  /// `specs`.
  final List<Scalar?>? specs;

  /// `stacks`.
  final List<Scalar>? stacks;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'brew': ?brew,
    'releases': ?releases,
    'specs': ?specs,
    'stacks': ?stacks,
  };
}

/// `toolchains.releases{}`.
final class ConfigToolchainsRelease {
  /// Creates the value from its fields.
  const ConfigToolchainsRelease({
    this.baseUrl,
    this.checksum,
    this.repository,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigToolchainsRelease.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigToolchainsRelease(
      baseUrl: readOptional(object, 'base_url', readString),
      checksum: readOptional(object, 'checksum', readString),
      repository: readOptional(object, 'repository', readString),
    );
  }

  /// `base_url`.
  final String? baseUrl;

  /// `checksum`.
  final String? checksum;

  /// `repository`.
  final String? repository;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'base_url': ?baseUrl,
    'checksum': ?checksum,
    'repository': ?repository,
  };
}

/// `vm`.
final class ConfigVm {
  /// Creates the value from its fields.
  const ConfigVm({
    this.cpu,
    this.diskGb,
    this.ephemeral,
    this.memoryGb,
  });

  /// Reads the JSON form, ignoring keys it does not know. Throws a [FormatException] when a key is missing
  /// or has the wrong type.
  factory ConfigVm.fromJson(Object? json) {
    final object = readObject(json);
    return ConfigVm(
      cpu: readOptional(object, 'cpu', readInt),
      diskGb: readOptional(object, 'disk_gb', readInt),
      ephemeral: readOptional(object, 'ephemeral', Toggle.fromJson),
      memoryGb: readOptional(object, 'memory_gb', readInt),
    );
  }

  /// `cpu`.
  final int? cpu;

  /// `disk_gb`.
  final int? diskGb;

  /// `ephemeral`.
  final Toggle? ephemeral;

  /// `memory_gb`.
  final int? memoryGb;

  /// The JSON form, for `jsonEncode`. A null field is left out.
  Map<String, Object?> toJson() => {
    'cpu': ?cpu,
    'disk_gb': ?diskGb,
    'ephemeral': ?ephemeral,
    'memory_gb': ?memoryGb,
  };
}
