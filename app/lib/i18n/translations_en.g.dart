///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import

part of 'translations.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element

class Translations with BaseTranslations<AppLocale, Translations> {
  /// Returns the current translations of the given [context].
  ///
  /// Usage:
  /// final t = Translations.of(context);
  static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  Translations({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.en,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           );

  /// Metadata for the translations of <en>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final Translations _root = this; // ignore: unused_field

  Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      Translations(meta: meta ?? this.$meta);

  // Translations
  late final Translations$sections$en sections = Translations$sections$en.internal(_root);
  late final Translations$shell$en shell = Translations$shell$en.internal(_root);
  late final Translations$common$en common = Translations$common$en.internal(_root);
  late final Translations$time$en time = Translations$time$en.internal(_root);
  late final Translations$runtimes$en runtimes = Translations$runtimes$en.internal(_root);
  late final Translations$phases$en phases = Translations$phases$en.internal(_root);
  late final Translations$failures$en failures = Translations$failures$en.internal(_root);
  late final Translations$jobs$en jobs = Translations$jobs$en.internal(_root);
  late final Translations$diagnostics$en diagnostics = Translations$diagnostics$en.internal(_root);
  late final Translations$fleet$en fleet = Translations$fleet$en.internal(_root);
}

// Path: sections
class Translations$sections$en {
  Translations$sections$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Fleet'
  String get fleet => 'Fleet';

  /// en: 'Tasks'
  String get tasks => 'Tasks';

  /// en: 'Runtimes'
  String get runtimes => 'Runtimes';

  /// en: 'Accounts'
  String get accounts => 'Accounts';

  /// en: 'Toolchains'
  String get toolchains => 'Toolchains';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'Diagnostics'
  String get diagnostics => 'Diagnostics';

  /// en: 'Settings'
  String get settings => 'Settings';
}

// Path: shell
class Translations$shell$en {
  Translations$shell$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Open navigation'
  String get openNavigation => 'Open navigation';

  /// en: 'This page is not in the Flutter app yet. Use the current kinhin app for it.'
  String get pageNotBuilt => 'This page is not in the Flutter app yet. Use the current kinhin app for it.';

  /// en: 'This page needs a newer daemon. Update the daemon to use it.'
  String get updateDaemon => 'This page needs a newer daemon. Update the daemon to use it.';

  /// en: 'Connecting…'
  String get connecting => 'Connecting…';

  /// en: 'Fleet not responding — {reason}'
  String notResponding({required Object reason}) => 'Fleet not responding — ${reason}';
}

// Path: common
class Translations$common$en {
  Translations$common$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Cancel'
  String get cancel => 'Cancel';

  /// en: 'OK'
  String get ok => 'OK';

  /// en: 'Dismiss'
  String get dismiss => 'Dismiss';

  /// en: 'Delete'
  String get delete => 'Delete';

  /// en: 'Save'
  String get save => 'Save';

  /// en: 'Back'
  String get back => 'Back';

  /// en: 'Close'
  String get close => 'Close';

  /// en: 'Copy'
  String get copy => 'Copy';

  /// en: 'Add'
  String get add => 'Add';

  /// en: 'Remove'
  String get remove => 'Remove';

  /// en: 'Edit'
  String get edit => 'Edit';

  /// en: 'Retry'
  String get retry => 'Retry';

  /// en: 'Refresh'
  String get refresh => 'Refresh';

  /// en: 'Apply'
  String get apply => 'Apply';

  /// en: 'Revert'
  String get revert => 'Revert';

  /// en: '{name}: less'
  String less({required Object name}) => '${name}: less';

  /// en: '{name}: more'
  String more({required Object name}) => '${name}: more';

  /// en: 'Show value'
  String get showValue => 'Show value';

  /// en: 'Hide value'
  String get hideValue => 'Hide value';
}

// Path: time
class Translations$time$en {
  Translations$time$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{n}s'
  String seconds({required Object n}) => '${n}s';

  /// en: '{n}m'
  String minutes({required Object n}) => '${n}m';

  /// en: '{h}h {m}m'
  String hours({required Object h, required Object m}) => '${h}h ${m}m';

  /// en: '{d}d {h}h'
  String days({required Object d, required Object h}) => '${d}d ${h}h';
}

// Path: runtimes
class Translations$runtimes$en {
  Translations$runtimes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS (Tart)'
  String get tart => 'macOS (Tart)';

  /// en: 'Linux (Apple container)'
  String get appleContainer => 'Linux (Apple container)';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Host'
  String get host => 'Host';
}

// Path: phases
class Translations$phases$en {
  Translations$phases$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'cloning'
  String get cloning => 'cloning';

  /// en: 'booting'
  String get booting => 'booting';

  /// en: 'registering'
  String get registering => 'registering';

  /// en: 'warm'
  String get warm => 'warm';

  /// en: 'ready'
  String get ready => 'ready';

  /// en: 'busy'
  String get busy => 'busy';

  /// en: 'deleting'
  String get deleting => 'deleting';

  /// en: 'failed'
  String get failed => 'failed';
}

// Path: failures
class Translations$failures$en {
  Translations$failures$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'the daemon isn't running'
  String get notRunning => 'the daemon isn\'t running';

  /// en: 'the path of its socket is too long: {path}'
  String pathTooLong({required Object path}) => 'the path of its socket is too long: ${path}';

  /// en: 'no answer within {seconds}s'
  String timedOut({required Object seconds}) => 'no answer within ${seconds}s';

  /// en: '{message}'
  String refused({required Object message}) => '${message}';

  /// en: 'its answer could not be read ({detail})'
  String unreadable({required Object detail}) => 'its answer could not be read (${detail})';

  /// en: 'the daemon is older than this app — update it'
  String get tooOld => 'the daemon is older than this app — update it';

  /// en: 'config.yaml changed in the meantime. It was read again; check it and try once more'
  String get configChanged => 'config.yaml changed in the meantime. It was read again; check it and try once more';
}

// Path: jobs
class Translations$jobs$en {
  Translations$jobs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Working…'
  String get running => 'Working…';

  /// en: 'Done.'
  String get succeeded => 'Done.';

  /// en: 'It failed: {reason}'
  String failed({required Object reason}) => 'It failed: ${reason}';

  /// en: 'Cancelled.'
  String get cancelled => 'Cancelled.';

  /// en: 'No news from it at the moment: {reason}'
  String lost({required Object reason}) => 'No news from it at the moment: ${reason}';

  /// en: 'Couldn't stop it'
  String get cancelFailed => 'Couldn\'t stop it';
}

// Path: diagnostics
class Translations$diagnostics$en {
  Translations$diagnostics$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Health, logs, benchmarks and tools in one place.'
  String get subtitle => 'Health, logs, benchmarks and tools in one place.';

  /// en: 'Diagnostics sections'
  String get sections => 'Diagnostics sections';

  /// en: '{time} ago'
  String ago({required Object time}) => '${time} ago';

  late final Translations$diagnostics$panes$en panes = Translations$diagnostics$panes$en.internal(_root);
  late final Translations$diagnostics$health$en health = Translations$diagnostics$health$en.internal(_root);
  late final Translations$diagnostics$checks$en checks = Translations$diagnostics$checks$en.internal(_root);
  late final Translations$diagnostics$posture$en posture = Translations$diagnostics$posture$en.internal(_root);
  late final Translations$diagnostics$healing$en healing = Translations$diagnostics$healing$en.internal(_root);
  late final Translations$diagnostics$outcomes$en outcomes = Translations$diagnostics$outcomes$en.internal(_root);
  late final Translations$diagnostics$keychain$en keychain = Translations$diagnostics$keychain$en.internal(_root);
  late final Translations$diagnostics$logs$en logs = Translations$diagnostics$logs$en.internal(_root);
  late final Translations$diagnostics$suites$en suites = Translations$diagnostics$suites$en.internal(_root);
  late final Translations$diagnostics$benchmarks$en benchmarks = Translations$diagnostics$benchmarks$en.internal(_root);
  late final Translations$diagnostics$containers$en containers = Translations$diagnostics$containers$en.internal(_root);
  late final Translations$diagnostics$tools$en tools = Translations$diagnostics$tools$en.internal(_root);
  late final Translations$diagnostics$workflow$en workflow = Translations$diagnostics$workflow$en.internal(_root);
  late final Translations$diagnostics$video$en video = Translations$diagnostics$video$en.internal(_root);
}

// Path: fleet
class Translations$fleet$en {
  Translations$fleet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$fleet$state$en state = Translations$fleet$state$en.internal(_root);
  late final Translations$fleet$actions$en actions = Translations$fleet$actions$en.internal(_root);
  late final Translations$fleet$actionFailed$en actionFailed = Translations$fleet$actionFailed$en.internal(_root);
  late final Translations$fleet$notes$en notes = Translations$fleet$notes$en.internal(_root);
  late final Translations$fleet$deleteInstance$en deleteInstance = Translations$fleet$deleteInstance$en.internal(_root);
  late final Translations$fleet$summary$en summary = Translations$fleet$summary$en.internal(_root);
  late final Translations$fleet$lane$en lane = Translations$fleet$lane$en.internal(_root);
  late final Translations$fleet$jobs$en jobs = Translations$fleet$jobs$en.internal(_root);
  late final Translations$fleet$queue$en queue = Translations$fleet$queue$en.internal(_root);
}

// Path: diagnostics.panes
class Translations$diagnostics$panes$en {
  Translations$diagnostics$panes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Health'
  String get health => 'Health';

  /// en: 'Logs'
  String get logs => 'Logs';

  /// en: 'Benchmarks'
  String get benchmarks => 'Benchmarks';

  /// en: 'Containers'
  String get containers => 'Containers';

  /// en: 'Tools'
  String get tools => 'Tools';

  /// en: 'Isolation'
  String get isolation => 'Isolation';
}

// Path: diagnostics.health
class Translations$diagnostics$health$en {
  Translations$diagnostics$health$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Health'
  String get title => 'Health';

  /// en: 'Isolation posture'
  String get posture => 'Isolation posture';

  /// en: 'Re-check'
  String get recheck => 'Re-check';

  /// en: 'Probing this Mac…'
  String get probingMac => 'Probing this Mac…';

  /// en: 'Probing this machine…'
  String get probingMachine => 'Probing this machine…';

  /// en: 'Checked {time}'
  String checked({required Object time}) => 'Checked ${time}';

  /// en: 'probes run when you open Diagnostics'
  String get whenProbed => 'probes run when you open Diagnostics';

  /// en: 'none'
  String get none => 'none';
}

// Path: diagnostics.checks
class Translations$diagnostics$checks$en {
  Translations$diagnostics$checks$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Host'
  String get host => 'Host';

  /// en: '{cores} cores · {memory} GB RAM · {disk} GB free · Apple silicon'
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cores · ${memory} GB RAM · ${disk} GB free · Apple silicon';

  /// en: '{cores} cores · {memory} GB RAM · {disk} GB free · Intel'
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cores · ${memory} GB RAM · ${disk} GB free · Intel';

  /// en: '{cores} cores · {memory} GB RAM · {disk} GB free'
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cores · ${memory} GB RAM · ${disk} GB free';

  /// en: 'Command Line Tools'
  String get clt => 'Command Line Tools';

  /// en: 'Tart (macOS VMs)'
  String get tart => 'Tart (macOS VMs)';

  /// en: 'healthy'
  String get healthy => 'healthy';

  /// en: 'Fix: {command}'
  String fix({required Object command}) => 'Fix: ${command}';

  /// en: 'Base image (macOS VMs)'
  String get baseImage => 'Base image (macOS VMs)';

  /// en: 'Apple container (Linux)'
  String get container => 'Apple container (Linux)';

  /// en: 'Docker (Linux)'
  String get docker => 'Docker (Linux)';

  /// en: 'ready — image {image}'
  String imageReady({required Object image}) => 'ready — image ${image}';

  /// en: 'image {image} not built yet (kinhin image prepare --container)'
  String containerImageMissing({required Object image}) =>
      'image ${image} not built yet (kinhin image prepare --container)';

  /// en: 'image {image} not built yet (kinhin image prepare --docker)'
  String dockerImageMissing({required Object image}) => 'image ${image} not built yet (kinhin image prepare --docker)';

  /// en: 'not supported on this Mac — {reason}'
  String dockerUnsupportedMac({required Object reason}) => 'not supported on this Mac — ${reason}';

  /// en: 'not supported on this machine — {reason}'
  String dockerUnsupportedMachine({required Object reason}) => 'not supported on this machine — ${reason}';

  /// en: 'installed — not enabled for Linux jobs (turn it on in Runtimes)'
  String get dockerNotEnabled => 'installed — not enabled for Linux jobs (turn it on in Runtimes)';

  /// en: 'not installed — optional, runs Linux jobs (install it from Runtimes)'
  String get dockerNotInstalled => 'not installed — optional, runs Linux jobs (install it from Runtimes)';

  /// en: 'Image disk usage'
  String get images => 'Image disk usage';

  /// en: 'Unused images'
  String get unusedImages => 'Unused images';

  /// en: 'Capacity'
  String get capacity => 'Capacity';

  /// en: '{vms} VMs · {slots} job slots — {limit}'
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} job slots — ${limit}';

  /// en: 'Disk pressure'
  String get diskPressure => 'Disk pressure';

  /// en: 'Isolation & transport'
  String get isolation => 'Isolation & transport';

  /// en: 'Softnet is required but not installed — {fix}. Runner VMs will not boot.'
  String softnetMissing({required Object fix}) =>
      'Softnet is required but not installed — ${fix}. Runner VMs will not boot.';

  /// en: 'Softnet on — runner VMs are isolated from each other and the LAN'
  String get softnetOn => 'Softnet on — runner VMs are isolated from each other and the LAN';

  /// en: 'Softnet on for strict VMs only — other runner VMs share one network'
  String get softnetStrict => 'Softnet on for strict VMs only — other runner VMs share one network';

  /// en: 'Softnet off — runner VMs share one network'
  String get softnetOff => 'Softnet off — runner VMs share one network';

  /// en: 'Toolchain cache'
  String get toolchainCache => 'Toolchain cache';

  /// en: '{size} cached'
  String cached({required Object size}) => '${size} cached';

  /// en: '{size} cached — shared with runners but empty (run image prepare)'
  String cachedEmpty({required Object size}) => '${size} cached — shared with runners but empty (run image prepare)';

  /// en: 'Project images'
  String get projectImages => 'Project images';

  /// en: 'Storage · {key}'
  String storage({required Object key}) => 'Storage · ${key}';

  /// en: '{path} · on {mount} ✓'
  String storageOn({required Object path, required Object mount}) => '${path} · on ${mount} ✓';

  /// en: '{path} ✓'
  String storageOk({required Object path}) => '${path} ✓';

  /// en: '{path} — {problem}'
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';

  /// en: '{path} — not usable'
  String storageUnusable({required Object path}) => '${path} — not usable';

  /// en: 'Docker Hub cache'
  String get hubCache => 'Docker Hub cache';

  /// en: 'running at {address} ✓'
  String hubRunningAt({required Object address}) => 'running at ${address} ✓';

  /// en: 'running ✓'
  String get hubRunning => 'running ✓';

  /// en: 'not running — {reason}'
  String hubProblem({required Object reason}) => 'not running — ${reason}';

  /// en: 'not running — it starts with the first Docker runner'
  String get hubIdle => 'not running — it starts with the first Docker runner';

  /// en: '{size} cached in {folder}'
  String hubCached({required Object size, required Object folder}) => '${size} cached in ${folder}';

  /// en: 'nothing cached in {folder}'
  String hubEmpty({required Object folder}) => 'nothing cached in ${folder}';

  /// en: 'TTL off — nothing expires'
  String get hubTtlOff => 'TTL off — nothing expires';

  /// en: 'TTL {time}'
  String hubTtl({required Object time}) => 'TTL ${time}';

  /// en: 'config.yaml says {time}; it applies at the cache's next start'
  String hubTtlNext({required Object time}) => 'config.yaml says ${time}; it applies at the cache\'s next start';

  /// en: 'UNHEALTHY — broken entries: {count}. Pulls of them fail with unexpected EOF; the next Docker runner deletes them so they are fetched again.'
  String hubBroken({required Object count}) =>
      'UNHEALTHY — broken entries: ${count}. Pulls of them fail with unexpected EOF; the next Docker runner deletes them so they are fetched again.';

  /// en: 'e.g. {names}'
  String hubExamples({required Object names}) => 'e.g. ${names}';

  /// en: 'entries intact ✓'
  String get hubIntact => 'entries intact ✓';
}

// Path: diagnostics.posture
class Translations$diagnostics$posture$en {
  Translations$diagnostics$posture$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'required but not installed — VMs will not start'
  String get softnetMissing => 'required but not installed — VMs will not start';

  /// en: 'on — runner VMs cannot reach each other or your LAN'
  String get softnetOn => 'on — runner VMs cannot reach each other or your LAN';

  /// en: 'on for strict VMs only — other runner VMs share one network'
  String get softnetStrict => 'on for strict VMs only — other runner VMs share one network';

  /// en: 'off — runner VMs can reach each other and your LAN'
  String get softnetOff => 'off — runner VMs can reach each other and your LAN';

  /// en: 'Sandbox engine'
  String get engine => 'Sandbox engine';

  /// en: 'not checked — nothing in the config uses the sandbox'
  String get engineUnused => 'not checked — nothing in the config uses the sandbox';

  /// en: 'Shared guests'
  String get sharedGuests => 'Shared guests';

  /// en: 'runners can read each other's credentials: {names}'
  String sharedGuestsDetail({required Object names}) => 'runners can read each other\'s credentials: ${names}';

  /// en: 'Unisolated routes and tasks'
  String get unisolated => 'Unisolated routes and tasks';

  /// en: 'Shared toolchain cache'
  String get sharedCache => 'Shared toolchain cache';

  /// en: 'writable by jobs with isolation: none'
  String get sharedCacheWritable => 'writable by jobs with isolation: none';

  /// en: 'no job writes the shared cache directly'
  String get sharedCacheSafe => 'no job writes the shared cache directly';

  /// en: 'Runner sandbox'
  String get runnerSandbox => 'Runner sandbox';

  /// en: 'on — each runner of a non-strict Linux guest is sandboxed'
  String get runnerSandboxOn => 'on — each runner of a non-strict Linux guest is sandboxed';

  /// en: 'off'
  String get off => 'off';

  /// en: 'Hostile-job test suite'
  String get hostileSuite => 'Hostile-job test suite';

  /// en: 'run — a task sandboxed as you can read the variables of your other programs (docs/isolation.md)'
  String get hostileSuiteDetail =>
      'run — a task sandboxed as you can read the variables of your other programs (docs/isolation.md)';
}

// Path: diagnostics.healing
class Translations$diagnostics$healing$en {
  Translations$diagnostics$healing$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Healing'
  String get title => 'Healing';

  /// en: 'Off — kinhin does not fix problems on its own (healing.enabled is false).'
  String get off => 'Off — kinhin does not fix problems on its own (healing.enabled is false).';

  /// en: 'Safe fixes run automatically; the rest wait for your approval.'
  String get automatic => 'Safe fixes run automatically; the rest wait for your approval.';

  /// en: 'Approval only: every fix waits for you.'
  String get approvalOnly => 'Approval only: every fix waits for you.';

  /// en: 'Advisor: {name}'
  String advisor({required Object name}) => 'Advisor: ${name}';

  /// en: 'Rules only — no advisor available.'
  String get noAdvisor => 'Rules only — no advisor available.';

  /// en: 'Waiting for your approval'
  String get waiting => 'Waiting for your approval';

  /// en: 'Needs you'
  String get needsYou => 'Needs you';

  /// en: 'Fixing now'
  String get fixing => 'Fixing now';

  /// en: 'Recent'
  String get recent => 'Recent';

  /// en: 'Nothing to fix so far.'
  String get quiet => 'Nothing to fix so far.';

  /// en: 'Approve'
  String get approve => 'Approve';

  /// en: 'Advisor's reasoning: {text}'
  String reasoning({required Object text}) => 'Advisor\'s reasoning: ${text}';

  /// en: 'Couldn't approve fix {id}'
  String approveFailed({required Object id}) => 'Couldn\'t approve fix ${id}';

  /// en: 'Couldn't dismiss {id}'
  String dismissFailed({required Object id}) => 'Couldn\'t dismiss ${id}';
}

// Path: diagnostics.outcomes
class Translations$diagnostics$outcomes$en {
  Translations$diagnostics$outcomes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Needs approval'
  String get pending => 'Needs approval';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Fixed'
  String get succeeded => 'Fixed';

  /// en: 'Fix failed'
  String get failed => 'Fix failed';

  /// en: 'Needs you'
  String get surfaced => 'Needs you';

  /// en: 'Dismissed'
  String get dismissed => 'Dismissed';

  /// en: 'Went away'
  String get resolved => 'Went away';

  /// en: 'Expired'
  String get expired => 'Expired';
}

// Path: diagnostics.keychain
class Translations$diagnostics$keychain$en {
  Translations$diagnostics$keychain$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Keychain access'
  String get title => 'Keychain access';

  /// en: 'Restore this build's access to tokens saved by an earlier build. Click Always Allow on every prompt.'
  String get subtitle =>
      'Restore this build\'s access to tokens saved by an earlier build. Click Always Allow on every prompt.';

  /// en: 'Restore Keychain access'
  String get restore => 'Restore Keychain access';

  /// en: 'Restoring…'
  String get restoring => 'Restoring…';

  /// en: 'Couldn't restore Keychain access'
  String get failed => 'Couldn\'t restore Keychain access';

  /// en: 'Environment mode: no Keychain access to repair.'
  String get environment => 'Environment mode: no Keychain access to repair.';

  /// en: 'No Keychain items found.'
  String get empty => 'No Keychain items found.';

  /// en: 'Restored access to {count} of {total} item(s). Verified in a new process.'
  String restored({required Object count, required Object total}) =>
      'Restored access to ${count} of ${total} item(s). Verified in a new process.';

  /// en: 'Restored {count} of {total}; still blocked: {names}. Click Always Allow on each prompt and run again.'
  String blocked({required Object count, required Object total, required Object names}) =>
      'Restored ${count} of ${total}; still blocked: ${names}. Click Always Allow on each prompt and run again.';

  /// en: 'Prompt read {count} of {total} item(s). Could not verify in a new process.'
  String unverified({required Object count, required Object total}) =>
      'Prompt read ${count} of ${total} item(s). Could not verify in a new process.';

  /// en: 'Prompt read {count} of {total} item(s); prompt failed for: {names}. Could not verify in a new process. Click Always Allow on each prompt and run again.'
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      'Prompt read ${count} of ${total} item(s); prompt failed for: ${names}. Could not verify in a new process. Click Always Allow on each prompt and run again.';

  /// en: 'No longer in the Keychain: {names}.'
  String gone({required Object names}) => 'No longer in the Keychain: ${names}.';
}

// Path: diagnostics.logs
class Translations$diagnostics$logs$en {
  Translations$diagnostics$logs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Logs'
  String get title => 'Logs';

  /// en: 'Search logs (message, component, level)'
  String get search => 'Search logs (message, component, level)';

  /// en: 'Search logs'
  String get searchShort => 'Search logs';

  /// en: 'Filter by log level'
  String get level => 'Filter by log level';

  /// en: 'All'
  String get all => 'All';

  /// en: 'Info+'
  String get info => 'Info+';

  /// en: 'Warnings+'
  String get warnings => 'Warnings+';

  /// en: 'Errors'
  String get errors => 'Errors';

  /// en: 'Follow'
  String get follow => 'Follow';

  /// en: '(one) {{n} line} (other) {{n} lines}'
  String lines({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: '${n} line', other: '${n} lines');

  /// en: 'No log lines yet.'
  String get empty => 'No log lines yet.';

  /// en: 'No lines match.'
  String get noMatch => 'No lines match.';

  /// en: 'Log output'
  String get output => 'Log output';

  /// en: 'Open logs folder'
  String get openFolder => 'Open logs folder';

  /// en: 'Couldn't open the logs folder'
  String get openFailed => 'Couldn\'t open the logs folder';

  /// en: 'No app opened {path}'
  String notOpened({required Object path}) => 'No app opened ${path}';
}

// Path: diagnostics.suites
class Translations$diagnostics$suites$en {
  Translations$diagnostics$suites$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Boot'
  String get boot => 'Boot';

  /// en: 'How long each runtime takes to boot'
  String get bootDetail => 'How long each runtime takes to boot';

  /// en: 'Casual'
  String get casual => 'Casual';

  /// en: 'File I/O, git and a Swift build in one guest'
  String get casualDetail => 'File I/O, git and a Swift build in one guest';

  /// en: 'Xcode'
  String get xcode => 'Xcode';

  /// en: 'Clean and incremental xcodebuild builds'
  String get xcodeDetail => 'Clean and incremental xcodebuild builds';

  /// en: 'Large'
  String get large => 'Large';

  /// en: 'Multi-gigabyte disk and multi-core CPU throughput'
  String get largeDetail => 'Multi-gigabyte disk and multi-core CPU throughput';

  /// en: 'Toolchains'
  String get toolchains => 'Toolchains';

  /// en: 'Install, verify and build with every catalog toolchain'
  String get toolchainsDetail => 'Install, verify and build with every catalog toolchain';

  /// en: 'Video'
  String get video => 'Video';

  /// en: 'Image pull and clean and cached video builds in a container'
  String get videoDetail => 'Image pull and clean and cached video builds in a container';
}

// Path: diagnostics.benchmarks
class Translations$diagnostics$benchmarks$en {
  Translations$diagnostics$benchmarks$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Run a benchmark'
  String get title => 'Run a benchmark';

  /// en: 'Measure how fast runtimes boot, workloads run and toolchains install on this Mac. Temporary VMs and containers are removed afterwards.'
  String get subtitleMac =>
      'Measure how fast runtimes boot, workloads run and toolchains install on this Mac. Temporary VMs and containers are removed afterwards.';

  /// en: 'Measure how fast runtimes boot, workloads run and toolchains install on this machine. Temporary VMs and containers are removed afterwards.'
  String get subtitleMachine =>
      'Measure how fast runtimes boot, workloads run and toolchains install on this machine. Temporary VMs and containers are removed afterwards.';

  /// en: 'Last run {when} on {chip}'
  String lastRun({required Object when, required Object chip}) => 'Last run ${when} on ${chip}';

  /// en: 'Quick'
  String get quick => 'Quick';

  /// en: 'Thorough'
  String get thorough => 'Thorough';

  /// en: 'Run…'
  String get run => 'Run…';

  /// en: 'A thorough toolchains run installs every tool in the catalog on a fresh guest and takes 15 to 30 minutes or more.'
  String get toolchainsWarning =>
      'A thorough toolchains run installs every tool in the catalog on a fresh guest and takes 15 to 30 minutes or more.';

  /// en: 'Run the benchmark?'
  String get confirmTitle => 'Run the benchmark?';

  /// en: '(one) {The fleet has {n} live VM. It is paused while the benchmark runs and resumed afterwards; busy VMs finish their jobs first.} (other) {The fleet has {n} live VMs. It is paused while the benchmark runs and resumed afterwards; busy VMs finish their jobs first.}'
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one:
        'The fleet has ${n} live VM. It is paused while the benchmark runs and resumed afterwards; busy VMs finish their jobs first.',
    other:
        'The fleet has ${n} live VMs. It is paused while the benchmark runs and resumed afterwards; busy VMs finish their jobs first.',
  );

  /// en: 'The benchmark creates temporary VMs and containers and removes them when it ends.'
  String get confirmIdle => 'The benchmark creates temporary VMs and containers and removes them when it ends.';

  /// en: 'Run'
  String get confirm => 'Run';

  /// en: 'Couldn't start the benchmark'
  String get startFailed => 'Couldn\'t start the benchmark';

  /// en: 'Couldn't stop the benchmark'
  String get cancelFailed => 'Couldn\'t stop the benchmark';

  /// en: 'Couldn't read that report'
  String get readFailed => 'Couldn\'t read that report';

  /// en: 'Benchmark finished.'
  String get finished => 'Benchmark finished.';

  /// en: 'Benchmark cancelled.'
  String get cancelled => 'Benchmark cancelled.';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Boot comparison'
  String get comparison => 'Boot comparison';

  /// en: '(one) {Median of {n} run} (other) {Median of {n} runs}'
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'Median of ${n} run',
    other: 'Median of ${n} runs',
  );

  /// en: 'Median per phase'
  String get median => 'Median per phase';

  /// en: 'Skipped — {reason}'
  String skipped({required Object reason}) => 'Skipped — ${reason}';

  /// en: 'Failed — {reason}'
  String failed({required Object reason}) => 'Failed — ${reason}';

  /// en: 'skipped'
  String get stepSkipped => 'skipped';

  /// en: '{size}/s'
  String throughput({required Object size}) => '${size}/s';

  /// en: 'Tool'
  String get tool => 'Tool';

  /// en: 'Install'
  String get install => 'Install';

  /// en: 'Verify'
  String get verify => 'Verify';

  /// en: 'Workload'
  String get workload => 'Workload';

  /// en: 'Sort by {column}'
  String sortBy({required Object column}) => 'Sort by ${column}';

  /// en: 'History'
  String get history => 'History';

  /// en: 'The newest reports are kept; click one to see it.'
  String get historyHint => 'The newest reports are kept; click one to see it.';
}

// Path: diagnostics.containers
class Translations$diagnostics$containers$en {
  Translations$diagnostics$containers$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Tool'
  String get tool => 'Tool';

  /// en: 'Containers'
  String get title => 'Containers';

  /// en: 'Volumes'
  String get volumes => 'Volumes';

  /// en: 'Apple container'
  String get appleContainer => 'Apple container';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'No containers.'
  String get none => 'No containers.';

  /// en: 'No volumes.'
  String get noVolumes => 'No volumes.';

  /// en: '{tool} isn't installed on this Mac. Install Docker Desktop, OrbStack or colima, or Apple's container CLI.'
  String notInstalledMac({required Object tool}) =>
      '${tool} isn\'t installed on this Mac. Install Docker Desktop, OrbStack or colima, or Apple\'s container CLI.';

  /// en: '{tool} isn't installed on this machine.'
  String notInstalledMachine({required Object tool}) => '${tool} isn\'t installed on this machine.';

  /// en: 'Start'
  String get start => 'Start';

  /// en: 'Stop'
  String get stop => 'Stop';

  /// en: 'Restart'
  String get restart => 'Restart';

  /// en: 'Delete…'
  String get delete => 'Delete…';

  /// en: 'Stop container “{name}”?'
  String stopTitle({required Object name}) => 'Stop container “${name}”?';

  /// en: 'This looks like a kinhin CI runner — stopping it cancels any job it is running.'
  String get stopMessage => 'This looks like a kinhin CI runner — stopping it cancels any job it is running.';

  /// en: 'Restart container “{name}”?'
  String restartTitle({required Object name}) => 'Restart container “${name}”?';

  /// en: 'This looks like a kinhin CI runner — restarting it cancels any job it is running.'
  String get restartMessage => 'This looks like a kinhin CI runner — restarting it cancels any job it is running.';

  /// en: 'Delete container “{name}”?'
  String deleteTitle({required Object name}) => 'Delete container “${name}”?';

  /// en: '“{name}” will be permanently removed. This can’t be undone.'
  String deleteMessage({required Object name}) => '“${name}” will be permanently removed. This can’t be undone.';

  /// en: '“{name}” will be permanently removed. It is running and will be stopped first. This can’t be undone.'
  String deleteRunning({required Object name}) =>
      '“${name}” will be permanently removed. It is running and will be stopped first. This can’t be undone.';

  /// en: '“{name}” will be permanently removed. This looks like a kinhin CI runner — deleting it cancels any job it is running. This can’t be undone.'
  String deleteRunner({required Object name}) =>
      '“${name}” will be permanently removed. This looks like a kinhin CI runner — deleting it cancels any job it is running. This can’t be undone.';

  /// en: '“{name}” will be permanently removed. It is running and will be stopped first. This looks like a kinhin CI runner — deleting it cancels any job it is running. This can’t be undone.'
  String deleteRunningRunner({required Object name}) =>
      '“${name}” will be permanently removed. It is running and will be stopped first. This looks like a kinhin CI runner — deleting it cancels any job it is running. This can’t be undone.';

  /// en: 'Deleted container “{name}”.'
  String deleted({required Object name}) => 'Deleted container “${name}”.';

  /// en: 'Delete volume “{name}”?'
  String deleteVolumeTitle({required Object name}) => 'Delete volume “${name}”?';

  /// en: 'The volume and all data stored in it will be permanently deleted. This can’t be undone.'
  String get deleteVolumeMessage =>
      'The volume and all data stored in it will be permanently deleted. This can’t be undone.';

  /// en: 'Deleted volume “{name}”.'
  String deletedVolume({required Object name}) => 'Deleted volume “${name}”.';

  /// en: 'Couldn't do that with “{name}”'
  String actionFailed({required Object name}) => 'Couldn\'t do that with “${name}”';
}

// Path: diagnostics.tools
class Translations$diagnostics$tools$en {
  Translations$diagnostics$tools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Test a workflow'
  String get workflowTitle => 'Test a workflow';

  /// en: 'Run a workflow file locally before pushing'
  String get workflowSubtitle => 'Run a workflow file locally before pushing';

  /// en: 'Choose Workflow File…'
  String get chooseWorkflow => 'Choose Workflow File…';

  /// en: 'Make a video'
  String get videoTitle => 'Make a video';

  /// en: 'Launch videos built in a container'
  String get videoSubtitle => 'Launch videos built in a container';

  /// en: 'Make a Video…'
  String get makeVideo => 'Make a Video…';

  /// en: 'Builds download the video image on first run.'
  String get videoHint => 'Builds download the video image on first run.';
}

// Path: diagnostics.workflow
class Translations$diagnostics$workflow$en {
  Translations$diagnostics$workflow$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Job'
  String get job => 'Job';

  /// en: 'All jobs'
  String get allJobs => 'All jobs';

  /// en: 'Workflow'
  String get name => 'Workflow';

  /// en: 'Jobs'
  String get jobs => 'Jobs';

  /// en: 'Run Workflow'
  String get run => 'Run Workflow';

  /// en: 'Run again'
  String get runAgain => 'Run again';

  /// en: 'Done'
  String get done => 'Done';

  /// en: 'Couldn't run the workflow'
  String get startFailed => 'Couldn\'t run the workflow';
}

// Path: diagnostics.video
class Translations$diagnostics$video$en {
  Translations$diagnostics$video$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Choose Repository…'
  String get chooseRepository => 'Choose Repository…';

  /// en: 'Change Repository…'
  String get changeRepository => 'Change Repository…';

  /// en: 'Pick the repository whose .kinhin/videos/ folder holds your videos.'
  String get pick => 'Pick the repository whose .kinhin/videos/ folder holds your videos.';

  /// en: 'Videos'
  String get videos => 'Videos';

  /// en: 'No videos here yet. Create one below.'
  String get none => 'No videos here yet. Create one below.';

  /// en: 'New video name (default: launch)'
  String get newName => 'New video name (default: launch)';

  /// en: 'New Video'
  String get create => 'New Video';

  /// en: 'Couldn't create the video'
  String get createFailed => 'Couldn\'t create the video';

  /// en: 'Couldn't read that folder'
  String get readFailed => 'Couldn\'t read that folder';

  /// en: 'Fast preview'
  String get fast => 'Fast preview';

  /// en: 'Build'
  String get build => 'Build';

  /// en: 'Couldn't start the build'
  String get buildFailed => 'Couldn\'t start the build';

  /// en: 'Show in Finder'
  String get showMac => 'Show in Finder';

  /// en: 'Show the folder'
  String get showMachine => 'Show the folder';

  /// en: 'Music'
  String get music => 'Music';

  /// en: 'Search free music (CC0 and public domain)'
  String get searchMusic => 'Search free music (CC0 and public domain)';

  /// en: 'Search'
  String get search => 'Search';

  /// en: 'Couldn't search for music'
  String get searchFailed => 'Couldn\'t search for music';

  /// en: 'Add to video'
  String get add => 'Add to video';

  /// en: 'Couldn't add the music'
  String get addFailed => 'Couldn\'t add the music';

  /// en: 'Added “{title}” to {video}.'
  String added({required Object title, required Object video}) => 'Added “${title}” to ${video}.';

  /// en: 'Saved “{title}”. Add this to the video's config: {snippet}'
  String saved({required Object title, required Object snippet}) =>
      'Saved “${title}”. Add this to the video\'s config:\n${snippet}';

  /// en: 'built in'
  String get builtIn => 'built in';

  /// en: 'Licenses are as declared by the source. You are responsible for how you use a track.'
  String get licenses => 'Licenses are as declared by the source. You are responsible for how you use a track.';

  /// en: 'Builds run in a container (Apple container or Docker); the first build downloads the video image.'
  String get hint =>
      'Builds run in a container (Apple container or Docker); the first build downloads the video image.';
}

// Path: fleet.state
class Translations$fleet$state$en {
  Translations$fleet$state$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Checking…'
  String get checking => 'Checking…';

  /// en: 'Not responding'
  String get unreachable => 'Not responding';

  /// en: 'Stopped'
  String get stopped => 'Stopped';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Paused'
  String get paused => 'Paused';

  /// en: 'Starting…'
  String get starting => 'Starting…';

  /// en: 'Stopping…'
  String get stopping => 'Stopping…';
}

// Path: fleet.actions
class Translations$fleet$actions$en {
  Translations$fleet$actions$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Start'
  String get start => 'Start';

  /// en: 'Stop'
  String get stop => 'Stop';

  /// en: 'Pause'
  String get pause => 'Pause';

  /// en: 'Resume'
  String get resume => 'Resume';

  /// en: 'Run next'
  String get runNext => 'Run next';

  /// en: 'Clear'
  String get clearNext => 'Clear';
}

// Path: fleet.actionFailed
class Translations$fleet$actionFailed$en {
  Translations$fleet$actionFailed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Couldn't start the fleet'
  String get start => 'Couldn\'t start the fleet';

  /// en: 'Couldn't stop the fleet'
  String get stop => 'Couldn\'t stop the fleet';

  /// en: 'Couldn't pause the fleet'
  String get pause => 'Couldn\'t pause the fleet';

  /// en: 'Couldn't resume the fleet'
  String get resume => 'Couldn\'t resume the fleet';

  /// en: 'Couldn't delete {id}'
  String deleteInstance({required Object id}) => 'Couldn\'t delete ${id}';

  /// en: 'Couldn't pin {name}'
  String pinJob({required Object name}) => 'Couldn\'t pin ${name}';

  /// en: 'Couldn't clear {name}'
  String unpinJob({required Object name}) => 'Couldn\'t clear ${name}';
}

// Path: fleet.notes
class Translations$fleet$notes$en {
  Translations$fleet$notes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Checking the fleet…'
  String get checking => 'Checking the fleet…';

  /// en: 'Fleet not responding — {reason}'
  String unreachable({required Object reason}) => 'Fleet not responding — ${reason}';

  /// en: 'Fleet is stopped. Start it to pick up queued jobs.'
  String get stopped => 'Fleet is stopped. Start it to pick up queued jobs.';

  /// en: 'Auto-resume is on — the fleet releases itself when the queue is empty.'
  String get autoResume => 'Auto-resume is on — the fleet releases itself when the queue is empty.';
}

// Path: fleet.deleteInstance
class Translations$fleet$deleteInstance$en {
  Translations$fleet$deleteInstance$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Delete {id}?'
  String title({required Object id}) => 'Delete ${id}?';

  /// en: 'This stops the VM and removes it. Any job running on it is cancelled.'
  String get message => 'This stops the VM and removes it. Any job running on it is cancelled.';
}

// Path: fleet.summary
class Translations$fleet$summary$en {
  Translations$fleet$summary$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queue {queue} · Desired {desired} · Cap {cap}'
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'Queue ${queue} · Desired ${desired} · Cap ${cap}';

  /// en: '{n} job slots'
  String jobSlots({required Object n}) => '${n} job slots';

  /// en: 'Queue age {age}'
  String queueAge({required Object age}) => 'Queue age ${age}';

  /// en: 'checking every {seconds}s'
  String checkingEvery({required Object seconds}) => 'checking every ${seconds}s';

  /// en: 'Host'
  String get host => 'Host';

  /// en: 'queued: {repos}'
  String queued({required Object repos}) => 'queued: ${repos}';

  /// en: 'running: {repos}'
  String running({required Object repos}) => 'running: ${repos}';
}

// Path: fleet.lane
class Translations$fleet$lane$en {
  Translations$fleet$lane$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'idle'
  String get idle => 'idle';

  /// en: '(one) {{n} instance} (other) {{n} instances}'
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} instance',
    other: '${n} instances',
  );

  /// en: '(one) {{n} instance · cap {cap}} (other) {{n} instances · cap {cap}}'
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
        n,
        one: '${n} instance · cap ${cap}',
        other: '${n} instances · cap ${cap}',
      );

  /// en: 'pool {name}'
  String pool({required Object name}) => 'pool ${name}';

  /// en: '{n} jobs: {names}'
  String jobs({required Object n, required Object names}) => '${n} jobs: ${names}';

  /// en: 'CPU {percent}%'
  String cpu({required Object percent}) => 'CPU ${percent}%';

  /// en: 'RAM {used} GB'
  String memory({required Object used}) => 'RAM ${used} GB';

  /// en: 'RAM {used}/{limit} GB'
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
}

// Path: fleet.jobs
class Translations$fleet$jobs$en {
  Translations$fleet$jobs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Current jobs'
  String get title => 'Current jobs';

  /// en: 'No jobs running.'
  String get none => 'No jobs running.';

  /// en: 'Running a job'
  String get unnamed => 'Running a job';
}

// Path: fleet.queue
class Translations$fleet$queue$en {
  Translations$fleet$queue$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queued work'
  String get title => 'Queued work';

  /// en: 'Oldest first'
  String get empty => 'Oldest first';

  /// en: 'Oldest first · {total} queued'
  String total({required Object total}) => 'Oldest first · ${total} queued';

  /// en: 'Oldest first · {pinned} pinned · {total} queued'
  String totalPinned({required Object pinned, required Object total}) =>
      'Oldest first · ${pinned} pinned · ${total} queued';

  /// en: 'Next'
  String get next => 'Next';

  /// en: 'waiting {time}'
  String waiting({required Object time}) => 'waiting ${time}';

  /// en: '{n} more'
  String more({required Object n}) => '${n} more';
}
