import '../../schema/config_file.dart';

/// What a key of `config.yaml` takes.
enum KeyKind {
  /// True or false.
  flag('true or false'),

  /// A whole number.
  number('a whole number'),

  /// Any text.
  text('text'),

  /// One of a few words.
  word('text'),

  /// Text that is not blank.
  address('a port or host:port, or removed'),

  /// A list of texts.
  texts('a list'),

  /// A list of words.
  words('a list'),

  /// A list of texts that has to have one, and no blank one.
  labels('a list'),

  /// Shares by name.
  shares('shares'),

  /// All tools of a runtime or an image. A recipe of the library sets them; an edit that the app sends cannot.
  toolchains('toolchains'),

  /// A whole section, which can only be removed.
  section('removed or changed key by key');

  const KeyKind(this.expected);

  /// What the daemon calls it.
  final String expected;
}

const _toolchains = {
  'toolchains': KeyKind.toolchains,
  'toolchains.specs': KeyKind.texts,
  'toolchains.brew': KeyKind.texts,
  'toolchains.stacks': KeyKind.texts,
};

/// The keys that the daemon can edit: those from the top level under null, and those of an entry under its list. A copy
/// of `crates/kinhin-config/src/edit/keys.rs`; a test compares them.
const Map<ConfigList?, Map<String, KeyKind>> editableKeys = {
  null: {
    'labels': KeyKind.labels,
    'min_runners': KeyKind.number,
    'max_runners': KeyKind.number,
    'warm_pool': KeyKind.number,
    'warm_max_age_minutes': KeyKind.number,
    'runners_per_vm': KeyKind.number,
    'isolation': KeyKind.word,
    'strict_runners_per_vm': KeyKind.number,
    'poll_interval': KeyKind.number,
    'auto_resume': KeyKind.flag,
    'autostart': KeyKind.flag,
    'image': KeyKind.text,
    'base_image': KeyKind.text,
    'image_min_idle': KeyKind.number,
    'vm.cpu': KeyKind.number,
    'vm.memory_gb': KeyKind.number,
    'vm.ephemeral': KeyKind.flag,
    'reserve.cpu': KeyKind.number,
    'reserve.memory_gb': KeyKind.number,
    'reserve.disk_gb': KeyKind.number,
    'container': KeyKind.section,
    'container.enabled': KeyKind.flag,
    'container.image': KeyKind.text,
    'container.base_image': KeyKind.text,
    'container.platform': KeyKind.text,
    'container.cpus': KeyKind.number,
    'container.memory_gb': KeyKind.number,
    'container.min_idle': KeyKind.number,
    'container.labels': KeyKind.labels,
    'container.docker': KeyKind.flag,
    'container.provision_script': KeyKind.text,
    'container.toolchains': KeyKind.toolchains,
    'container.toolchains.specs': KeyKind.texts,
    'container.toolchains.brew': KeyKind.texts,
    'container.toolchains.stacks': KeyKind.texts,
    'docker': KeyKind.section,
    'docker.enabled': KeyKind.flag,
    'docker.image': KeyKind.text,
    'docker.base_image': KeyKind.text,
    'docker.platform': KeyKind.text,
    'docker.cpus': KeyKind.number,
    'docker.memory_gb': KeyKind.number,
    'docker.min_idle': KeyKind.number,
    'docker.max_slots': KeyKind.number,
    'docker.provision_script': KeyKind.text,
    'docker.toolchains': KeyKind.toolchains,
    'docker.toolchains.specs': KeyKind.texts,
    'docker.toolchains.brew': KeyKind.texts,
    'docker.toolchains.stacks': KeyKind.texts,
    'hyperv': KeyKind.section,
    'hyperv.enabled': KeyKind.flag,
    'hyperv.image': KeyKind.text,
    'hyperv.user': KeyKind.text,
    'hyperv.switch': KeyKind.text,
    'hyperv.cpus': KeyKind.number,
    'hyperv.memory_gb': KeyKind.number,
    'hyperv.min_idle': KeyKind.number,
    'hyperv.max_slots': KeyKind.number,
    'runtimes.default': KeyKind.word,
    'runtimes.tart.enabled': KeyKind.flag,
    'runtimes.borrow_idle': KeyKind.flag,
    'runtimes.budget': KeyKind.shares,
    'telemetry.enabled': KeyKind.flag,
    'telemetry.prometheus_listen': KeyKind.address,
    'alerts.enabled': KeyKind.flag,
    ..._toolchains,
  },
  ConfigList.accounts: {
    'forge': KeyKind.word,
    'scope': KeyKind.text,
    'instance': KeyKind.text,
    'labels': KeyKind.texts,
    'allow_insecure_http': KeyKind.flag,
    'scale_set.name': KeyKind.text,
    'scale_set.runner_group': KeyKind.text,
    'isolation': KeyKind.word,
  },
  ConfigList.images: {
    'base_image': KeyKind.text,
    'labels': KeyKind.texts,
    'warm_pool': KeyKind.number,
    'min_idle': KeyKind.number,
    'update': KeyKind.word,
    'provision_script': KeyKind.text,
    ..._toolchains,
  },
  ConfigList.containerPools: {
    'enabled': KeyKind.flag,
    'default': KeyKind.flag,
    'image': KeyKind.text,
    'base_image': KeyKind.text,
    'cpus': KeyKind.number,
    'memory_gb': KeyKind.number,
    'labels': KeyKind.texts,
    'fleet_labels': KeyKind.flag,
    'min_idle': KeyKind.number,
    'docker': KeyKind.flag,
    'flags': KeyKind.texts,
    'max': KeyKind.number,
    'platform': KeyKind.text,
    'disk_gb': KeyKind.number,
    'provision_script': KeyKind.text,
    ..._toolchains,
  },
  ConfigList.routes: {
    'runtime': KeyKind.word,
    'consent': KeyKind.flag,
    'isolation': KeyKind.word, //
  },
  ConfigList.webhooks: {
    'url': KeyKind.text,
    'format': KeyKind.word,
    'headers_keychain': KeyKind.text,
    'min_severity': KeyKind.word,
    'events': KeyKind.words,
    'notify_on_resolve': KeyKind.flag,
  },
};
