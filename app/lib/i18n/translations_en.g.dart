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
  late final Translations$fleet$en fleet = Translations$fleet$en.internal(_root);
  late final Translations$isolation$en isolation = Translations$isolation$en.internal(_root);
  late final Translations$toolchains$en toolchains = Translations$toolchains$en.internal(_root);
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

  /// en: 'Copied'
  String get copied => 'Copied';

  /// en: 'Copy {name}'
  String copyNamed({required Object name}) => 'Copy ${name}';

  /// en: 'Couldn't open the link'
  String get linkFailed => 'Couldn\'t open the link';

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

// Path: isolation
class Translations$isolation$en {
  Translations$isolation$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'How jobs and tasks are kept apart from your Mac and from each other.'
  String get subtitle => 'How jobs and tasks are kept apart from your Mac and from each other.';

  /// en: 'How jobs and tasks are kept apart from this machine and from each other.'
  String get subtitleMachine => 'How jobs and tasks are kept apart from this machine and from each other.';

  /// en: 'Open config.yaml'
  String get openConfig => 'Open config.yaml';

  /// en: 'Couldn't open the file'
  String get openConfigFailed => 'Couldn\'t open the file';

  /// en: 'Couldn't save the setting'
  String get saveFailed => 'Couldn\'t save the setting';

  late final Translations$isolation$banner$en banner = Translations$isolation$banner$en.internal(_root);
  late final Translations$isolation$reach$en reach = Translations$isolation$reach$en.internal(_root);
  late final Translations$isolation$levels$en levels = Translations$isolation$levels$en.internal(_root);
  late final Translations$isolation$jobs$en jobs = Translations$isolation$jobs$en.internal(_root);
  late final Translations$isolation$accounts$en accounts = Translations$isolation$accounts$en.internal(_root);
  late final Translations$isolation$runners$en runners = Translations$isolation$runners$en.internal(_root);
  late final Translations$isolation$profile$en profile = Translations$isolation$profile$en.internal(_root);
  late final Translations$isolation$cache$en cache = Translations$isolation$cache$en.internal(_root);
  late final Translations$isolation$engine$en engine = Translations$isolation$engine$en.internal(_root);
  late final Translations$isolation$ownUser$en ownUser = Translations$isolation$ownUser$en.internal(_root);
  late final Translations$isolation$users$en users = Translations$isolation$users$en.internal(_root);
  late final Translations$isolation$host$en host = Translations$isolation$host$en.internal(_root);
}

// Path: toolchains
class Translations$toolchains$en {
  Translations$toolchains$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'What every runner image has installed.'
  String get subtitle => 'What every runner image has installed.';

  /// en: 'config.yaml has a problem — {reason}. Fix it in Runtimes → Edit YAML.'
  String configProblem({required Object reason}) =>
      'config.yaml has a problem — ${reason}. Fix it in Runtimes → Edit YAML.';

  late final Translations$toolchains$guide$en guide = Translations$toolchains$guide$en.internal(_root);
  late final Translations$toolchains$repos$en repos = Translations$toolchains$repos$en.internal(_root);
  late final Translations$toolchains$images$en images = Translations$toolchains$images$en.internal(_root);
  late final Translations$toolchains$inspect$en inspect = Translations$toolchains$inspect$en.internal(_root);
  late final Translations$toolchains$base$en base = Translations$toolchains$base$en.internal(_root);
  late final Translations$toolchains$catalog$en catalog = Translations$toolchains$catalog$en.internal(_root);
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

// Path: isolation.banner
class Translations$isolation$banner$en {
  Translations$isolation$banner$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs, and the xcode profile also reaches launchd and your temp folder.'
  String get ownUserAllowed =>
      'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs, and the xcode profile also reaches launchd and your temp folder.';

  /// en: 'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs.'
  String get ownUserAllowedMachine =>
      'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs.';

  /// en: 'Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.'
  String get ownUserOff =>
      'Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.';

  /// en: 'Tested live against hostile jobs. Tasks sandboxed as your own user are off.'
  String get ownUserOffMachine => 'Tested live against hostile jobs. Tasks sandboxed as your own user are off.';
}

// Path: isolation.reach
class Translations$isolation$reach$en {
  Translations$isolation$reach$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'What a sandboxed task can still reach'
  String get title => 'What a sandboxed task can still reach';

  /// en: 'Details'
  String get details => 'Details';

  /// en: 'As your own user (`isolation: shared`)'
  String get ownUser => 'As your own user (`isolation: shared`)';

  /// en: 'The variables and arguments of your other programs, and files outside your home folder such as /Applications, /opt and /usr/local.'
  String get ownUserText =>
      'The variables and arguments of your other programs, and files outside your home folder such as /Applications, /opt and /usr/local.';

  /// en: 'With the xcode profile, as your own user'
  String get xcode => 'With the xcode profile, as your own user';

  /// en: 'Also your temp folder and launchd: it can read the variables set in launchd and start, disable or remove loaded jobs. kinhin puts back what it can.'
  String get xcodeText =>
      'Also your temp folder and launchd: it can read the variables set in launchd and start, disable or remove loaded jobs. kinhin puts back what it can.';

  /// en: 'As a sandbox user (`isolation: strict`)'
  String get sandboxUser => 'As a sandbox user (`isolation: strict`)';

  /// en: 'Only what every user of this Mac can read. The hostile tests found nothing more.'
  String get sandboxUserText => 'Only what every user of this Mac can read. The hostile tests found nothing more.';

  /// en: 'Network'
  String get network => 'Network';

  /// en: 'Only the hosts in `network:`. An allowed host can be asked for other sites it serves, unless the task sets `inspect_tls: true`.'
  String get networkText =>
      'Only the hosts in `network:`. An allowed host can be asked for other sites it serves, unless the task sets `inspect_tls: true`.';

  /// en: 'Closed'
  String get closed => 'Closed';

  /// en: 'Shared memory is refused, and a git hook a task plants stays in its run.'
  String get closedText => 'Shared memory is refused, and a git hook a task plants stays in its run.';

  /// en: 'Read the Isolation guide'
  String get guide => 'Read the Isolation guide';
}

// Path: isolation.levels
class Translations$isolation$levels$en {
  Translations$isolation$levels$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Isolation level'
  String get title => 'Isolation level';

  /// en: 'What a job or task can see and touch. Set in config.yaml.'
  String get subtitle => 'What a job or task can see and touch. Set in config.yaml.';

  late final Translations$isolation$levels$vm$en vm = Translations$isolation$levels$vm$en.internal(_root);
  late final Translations$isolation$levels$sandboxed$en sandboxed = Translations$isolation$levels$sandboxed$en.internal(
    _root,
  );
  late final Translations$isolation$levels$none$en none = Translations$isolation$levels$none$en.internal(_root);
}

// Path: isolation.jobs
class Translations$isolation$jobs$en {
  Translations$isolation$jobs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'CI jobs'
  String get title => 'CI jobs';

  /// en: 'Fleet-wide `isolation:`'
  String get fleet => 'Fleet-wide `isolation:`';

  /// en: 'not set (strict)'
  String get unset => 'not set (strict)';

  /// en: 'Project {pattern}'
  String project({required Object pattern}) => 'Project ${pattern}';

  /// en: 'Route {pattern}'
  String route({required Object pattern}) => 'Route ${pattern}';

  /// en: 'Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.'
  String get runnerSandbox =>
      'Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.';

  /// en: 'No effect: every runner here is strict.'
  String get runnerSandboxIdle => 'No effect: every runner here is strict.';

  /// en: 'On'
  String get on => 'On';

  /// en: 'Off'
  String get off => 'Off';

  /// en: 'gVisor (runsc) for strict containers'
  String get gvisor => 'gVisor (runsc) for strict containers';

  /// en: 'Runs each strict container job under gVisor, a user-space kernel. Slower, with a smaller kernel attack surface.'
  String get gvisorDetail =>
      'Runs each strict container job under gVisor, a user-space kernel. Slower, with a smaller kernel attack surface.';

  /// en: 'Checking for a runsc runtime…'
  String get gvisorUnknown => 'Checking for a runsc runtime…';

  /// en: 'Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.'
  String get gvisorMissing => 'Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.';

  /// en: 'Unavailable: no runsc runtime was found on this machine. Install gVisor to turn this on.'
  String get gvisorMissingMachine =>
      'Unavailable: no runsc runtime was found on this machine. Install gVisor to turn this on.';

  /// en: 'runsc was found, but config.yaml has no gVisor setting to turn on yet.'
  String get gvisorFound => 'runsc was found, but config.yaml has no gVisor setting to turn on yet.';

  /// en: 'Unset means strict: each runner serves one job, whatever its origin. For an account with many repositories, only its own or the top-level `isolation:` can loosen it.'
  String get unsetMeans =>
      'Unset means strict: each runner serves one job, whatever its origin. For an account with many repositories, only its own or the top-level `isolation:` can loosen it.';

  /// en: 'Gitea or Forgejo runners on older servers can take a second job before they are deleted.'
  String get olderServers => 'Gitea or Forgejo runners on older servers can take a second job before they are deleted.';
}

// Path: isolation.accounts
class Translations$isolation$accounts$en {
  Translations$isolation$accounts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Accounts'
  String get title => 'Accounts';

  /// en: 'An account can choose its own level for its runners. Unset follows the fleet.'
  String get subtitle => 'An account can choose its own level for its runners. Unset follows the fleet.';

  /// en: 'Isolation level of {name}'
  String level({required Object name}) => 'Isolation level of ${name}';

  /// en: 'Fleet ({mode})'
  String followsFleet({required Object mode}) => 'Fleet (${mode})';

  /// en: 'Strict starts no runner for this account, so its jobs wait.'
  String get refused => 'Strict starts no runner for this account, so its jobs wait.';

  /// en: '`shared` or `none` means you trust everything that account runs.'
  String get trust => '`shared` or `none` means you trust everything that account runs.';
}

// Path: isolation.runners
class Translations$isolation$runners$en {
  Translations$isolation$runners$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Runners per strict VM'
  String get title => 'Runners per strict VM';

  /// en: 'runners_per_vm in config.yaml. Off by default.'
  String get subtitle => 'runners_per_vm in config.yaml. Off by default.';

  /// en: 'Runners per VM'
  String get label => 'Runners per VM';

  /// en: '1 to 8. At 1, every job has a VM to itself. Above 1, runners share one Tart VM as separate guest users. There is no VM boundary between those jobs.'
  String get help =>
      '1 to 8. At 1, every job has a VM to itself. Above 1, runners share one Tart VM as separate guest users. There is no VM boundary between those jobs.';

  /// en: 'Held at 1'
  String get held => 'Held at 1';

  /// en: 'Runners share each VM. Those jobs share the guest's network, disk, memory and kernel.'
  String get shared => 'Runners share each VM. Those jobs share the guest\'s network, disk, memory and kernel.';

  /// en: 'Jobs share each strict macOS VM as separate guest users without sudo, with no VM boundary between them. Linux VMs and containers take one job each.'
  String get strictShared =>
      'Jobs share each strict macOS VM as separate guest users without sudo, with no VM boundary between them. Linux VMs and containers take one job each.';

  /// en: 'Held at 1: {names} can't share a strict VM, so every VM and container takes one job.'
  String heldByAccounts({required Object names}) =>
      'Held at 1: ${names} can\'t share a strict VM, so every VM and container takes one job.';

  /// en: 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.'
  String get heldWithoutMacVm => 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.';
}

// Path: isolation.profile
class Translations$isolation$profile$en {
  Translations$isolation$profile$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandbox profile'
  String get title => 'Sandbox profile';

  /// en: 'A task picks one with `profile:`, and adds hosts with `network:` and paths with `allow_read:`.'
  String get subtitle =>
      'A task picks one with `profile:`, and adds hosts with `network:` and paths with `allow_read:`.';

  /// en: 'Can write'
  String get canWrite => 'Can write';

  /// en: 'Cannot read'
  String get cannotRead => 'Cannot read';

  /// en: 'Other tasks' folders'
  String get otherRuns => 'Other tasks\' folders';

  /// en: 'The run’s own folder, its tools and what `allow_read:` names can still be read.'
  String get stillReadable => 'The run’s own folder, its tools and what `allow_read:` names can still be read.';

  /// en: 'This profile opens the temporary folder your apps share: use it for code you trust.'
  String get sharedTemp => 'This profile opens the temporary folder your apps share: use it for code you trust.';

  /// en: 'Network allow-list'
  String get hosts => 'Network allow-list';

  /// en: 'No network.'
  String get noNetwork => 'No network.';

  /// en: 'The iOS Simulator and code signing with the login Keychain are not available.'
  String get noSimulator => 'The iOS Simulator and code signing with the login Keychain are not available.';
}

// Path: isolation.cache
class Translations$isolation$cache$en {
  Translations$isolation$cache$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Shared toolchain cache'
  String get title => 'Shared toolchain cache';

  /// en: 'Only for projects that turn `share_cache` on. Strict instances don’t mount it; shared ones get a private copy, seeded read-only.'
  String get text =>
      'Only for projects that turn `share_cache` on. Strict instances don’t mount it; shared ones get a private copy, seeded read-only.';
}

// Path: isolation.engine
class Translations$isolation$engine$en {
  Translations$isolation$engine$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandbox engine'
  String get title => 'Sandbox engine';

  /// en: 'kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.'
  String get subtitle => 'kinhin uses Anthropic\'s open-source sandbox-runtime (srt), a beta, to build the sandbox.';

  /// en: 'Sandboxed tasks can't start until everything below is installed.'
  String get missing => 'Sandboxed tasks can\'t start until everything below is installed.';

  /// en: 'Copy command'
  String get copyCommand => 'Copy command';

  /// en: 'Needs {version} or newer'
  String minimum({required Object version}) => 'Needs ${version} or newer';

  /// en: 'Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.'
  String get seatbelt => 'Sandboxes use Apple\'s Seatbelt, which Apple has deprecated but still ships.';
}

// Path: isolation.ownUser
class Translations$isolation$ownUser$en {
  Translations$isolation$ownUser$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandbox as your own user'
  String get title => 'Sandbox as your own user';

  /// en: 'Allow tasks sandboxed as you'
  String get allow => 'Allow tasks sandboxed as you';

  /// en: '`isolation: shared` with `runtime: sandboxed`'
  String get keys => '`isolation: shared` with `runtime: sandboxed`';

  /// en: 'Off until an administrator turns it on, because such a task can read the variables of your other programs. Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and `isolation: strict` runs them as a sandbox user.'
  String get text =>
      'Off until an administrator turns it on, because such a task can read the variables of your other programs. Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and `isolation: strict` runs them as a sandbox user.';

  /// en: 'The setting was not changed'
  String get failed => 'The setting was not changed';
}

// Path: isolation.users
class Translations$isolation$users$en {
  Translations$isolation$users$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandbox users'
  String get title => 'Sandbox users';

  /// en: 'Tasks with `isolation: strict` and `runtime: sandboxed` run as one of these macOS users, not as you, so they can't read your processes.'
  String get text =>
      'Tasks with `isolation: strict` and `runtime: sandboxed` run as one of these macOS users, not as you, so they can\'t read your processes.';

  /// en: 'Status'
  String get status => 'Status';

  /// en: 'Installed'
  String get installed => 'Installed';

  /// en: 'Not installed'
  String get notInstalled => 'Not installed';

  /// en: 'Needs attention'
  String get needsAttention => 'Needs attention';

  /// en: 'uid {uid}'
  String uid({required Object uid}) => 'uid ${uid}';

  /// en: 'Busy'
  String get busy => 'Busy';

  /// en: 'Idle'
  String get idle => 'Idle';

  /// en: 'Ephemeral per-task users'
  String get perTask => 'Ephemeral per-task users';

  /// en: 'Doctor: each task gets a fresh macOS user, deleted when it finishes.'
  String get perTaskYes => 'Doctor: each task gets a fresh macOS user, deleted when it finishes.';

  /// en: 'Doctor: this Mac can’t create per-task users.'
  String get perTaskNo => 'Doctor: this Mac can’t create per-task users.';

  /// en: 'Doctor has not checked this yet. Run kinhin doctor to see it.'
  String get perTaskUnknown => 'Doctor has not checked this yet. Run kinhin doctor to see it.';

  /// en: 'Available'
  String get available => 'Available';

  /// en: 'Not available'
  String get notAvailable => 'Not available';

  /// en: 'Not checked'
  String get notChecked => 'Not checked';

  /// en: 'The app does not install them. Settings → Sandbox can remove them.'
  String get removeHint => 'The app does not install them. Settings → Sandbox can remove them.';

  /// en: 'The app does not install them. Run these commands yourself.'
  String get installHint => 'The app does not install them. Run these commands yourself.';

  /// en: 'The sandbox users aren't installed. Strict sandboxed tasks are refused until they are.'
  String get missingBanner => 'The sandbox users aren\'t installed. Strict sandboxed tasks are refused until they are.';

  /// en: 'The sandbox users aren't ready. Strict sandboxed tasks may be refused.'
  String get brokenBanner => 'The sandbox users aren\'t ready. Strict sandboxed tasks may be refused.';

  /// en: 'Install the sandbox users and their tools in Terminal (one command):'
  String get installCommand => 'Install the sandbox users and their tools in Terminal (one command):';

  /// en: 'Repair them in Terminal (one command):'
  String get repairCommand => 'Repair them in Terminal (one command):';
}

// Path: isolation.host
class Translations$isolation$host$en {
  Translations$isolation$host$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Host (this Mac)'
  String get title => 'Host (this Mac)';

  /// en: 'Host (this machine)'
  String get titleMachine => 'Host (this machine)';

  /// en: 'Tasks and routes that run directly on your Mac.'
  String get subtitle => 'Tasks and routes that run directly on your Mac.';

  /// en: 'Tasks and routes that run directly on this machine.'
  String get subtitleMachine => 'Tasks and routes that run directly on this machine.';

  /// en: 'Unisolated'
  String get unisolated => 'Unisolated';

  /// en: 'kinhin can't sandbox a CI runner yet, so no host runner starts ({route} asks for isolation).'
  String refused({required Object route}) =>
      'kinhin can\'t sandbox a CI runner yet, so no host runner starts (${route} asks for isolation).';

  /// en: 'host route {pattern}'
  String refusedRoute({required Object pattern}) => 'host route ${pattern}';

  /// en: 'Host routes run unisolated. A coming release sandboxes them, which would block:'
  String get warning => 'Host routes run unisolated. A coming release sandboxes them, which would block:';

  /// en: 'installing git hooks, and writing .gitconfig or shell startup files in the job's work directory'
  String get blocksHooks =>
      'installing git hooks, and writing .gitconfig or shell startup files in the job\'s work directory';

  /// en: 'reading ~/.ssh and the login Keychain, so no code signing with an identity stored there'
  String get blocksKeys => 'reading ~/.ssh and the login Keychain, so no code signing with an identity stored there';

  /// en: 'reading ~/.ssh'
  String get blocksKeysMachine => 'reading ~/.ssh';

  /// en: 'the iOS Simulator'
  String get blocksSimulator => 'the iOS Simulator';

  /// en: 'writes outside the job's own directory'
  String get blocksWrites => 'writes outside the job\'s own directory';

  /// en: 'network access to hosts that are not on an allow-list'
  String get blocksNetwork => 'network access to hosts that are not on an allow-list';

  /// en: 'Nothing is configured to run unisolated on this Mac.'
  String get nothing => 'Nothing is configured to run unisolated on this Mac.';

  /// en: 'Nothing is configured to run unisolated on this machine.'
  String get nothingMachine => 'Nothing is configured to run unisolated on this machine.';
}

// Path: toolchains.guide
class Translations$toolchains$guide$en {
  Translations$toolchains$guide$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'How toolchains work'
  String get title => 'How toolchains work';

  /// en: 'Nothing is chosen in this app — repos describe what they need.'
  String get subtitle => 'Nothing is chosen in this app — repos describe what they need.';

  /// en: 'Collapse'
  String get collapse => 'Collapse';

  /// en: 'Expand'
  String get expand => 'Expand';

  /// en: 'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo's .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.'
  String get intro =>
      'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo\'s .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.';

  /// en: 'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.'
  String get neither =>
      'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.';

  /// en: 'Read the docs: per-project toolchains'
  String get docs => 'Read the docs: per-project toolchains';

  late final Translations$toolchains$guide$repoFile$en repoFile = Translations$toolchains$guide$repoFile$en.internal(
    _root,
  );
  late final Translations$toolchains$guide$honor$en honor = Translations$toolchains$guide$honor$en.internal(_root);
  late final Translations$toolchains$guide$direct$en direct = Translations$toolchains$guide$direct$en.internal(_root);
}

// Path: toolchains.repos
class Translations$toolchains$repos$en {
  Translations$toolchains$repos$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repos'
  String get title => 'Repos';

  /// en: '(one) {{n} repo uses derived images} (other) {{n} repos use derived images}'
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} repo uses derived images',
    other: '${n} repos use derived images',
  );

  /// en: 'config.yaml could not be read; see the message above.'
  String get unreadable => 'config.yaml could not be read; see the message above.';

  /// en: 'Other repos'
  String get others => 'Other repos';

  /// en: 'Tools {names}'
  String tools({required Object names}) => 'Tools ${names}';

  /// en: 'Homebrew {names}'
  String homebrew({required Object names}) => 'Homebrew ${names}';

  /// en: 'Stacks {names}'
  String stacks({required Object names}) => 'Stacks ${names}';

  /// en: 'Base image: {name}'
  String baseImage({required Object name}) => 'Base image: ${name}';

  /// en: 'Derived image: {name}'
  String derivedImage({required Object name}) => 'Derived image: ${name}';

  late final Translations$toolchains$repos$source$en source = Translations$toolchains$repos$source$en.internal(_root);
  late final Translations$toolchains$repos$detail$en detail = Translations$toolchains$repos$detail$en.internal(_root);
}

// Path: toolchains.images
class Translations$toolchains$images$en {
  Translations$toolchains$images$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{n} GB'
  String size({required Object n}) => '${n} GB';

  /// en: 'last used {when}'
  String lastUsed({required Object when}) => 'last used ${when}';

  /// en: 'just now'
  String get justNow => 'just now';

  /// en: '(one) {{n} minute ago} (other) {{n} minutes ago}'
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} minute ago',
    other: '${n} minutes ago',
  );

  /// en: '(one) {{n} hour ago} (other) {{n} hours ago}'
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} hour ago',
    other: '${n} hours ago',
  );

  /// en: '(one) {{n} day ago} (other) {{n} days ago}'
  String daysAgo({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: '${n} day ago', other: '${n} days ago');

  /// en: 'Images from .kinhin/config.yml files'
  String get repoFileTitle => 'Images from .kinhin/config.yml files';

  /// en: 'Derived images that no fixed toolchain list accounts for. Their versions came from repo files at job time.'
  String get repoFileSubtitle =>
      'Derived images that no fixed toolchain list accounts for. Their versions came from repo files at job time.';
}

// Path: toolchains.inspect
class Translations$toolchains$inspect$en {
  Translations$toolchains$inspect$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Inspect repos'
  String get title => 'Inspect repos';

  /// en: 'What each repo needs, and whether its config already declares it.'
  String get subtitle => 'What each repo needs, and whether its config already declares it.';

  /// en: 'Inspect repos'
  String get start => 'Inspect repos';

  /// en: 'Inspect again'
  String get again => 'Inspect again';

  /// en: 'Couldn't inspect the repos'
  String get failed => 'Couldn\'t inspect the repos';

  /// en: 'Not inspected yet.'
  String get never => 'Not inspected yet.';

  /// en: 'Reading the repos config.yaml selects…'
  String get running => 'Reading the repos config.yaml selects…';

  /// en: 'Filter repos'
  String get filter => 'Filter repos';

  /// en: 'No repos selected by config.yaml.'
  String get noneSelected => 'No repos selected by config.yaml.';

  /// en: 'No repo matches the filter.'
  String get noneMatch => 'No repo matches the filter.';

  /// en: '(one) {{n} repo} (other) {{n} repos}'
  String repos({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: '${n} repo', other: '${n} repos');

  /// en: '(one) {{n} owner} (other) {{n} owners}'
  String owners({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: '${n} owner', other: '${n} owners');

  /// en: '{n} with .kinhin/config.yml'
  String withRepoFile({required Object n}) => '${n} with .kinhin/config.yml';

  /// en: '{n} with recommendations'
  String withRecommendations({required Object n}) => '${n} with recommendations';

  /// en: '{n} covered'
  String coveredCount({required Object n}) => '${n} covered';

  /// en: '{n} missing'
  String missingCount({required Object n}) => '${n} missing';

  /// en: '{n} not inspected'
  String notInspectedCount({required Object n}) => '${n} not inspected';

  /// en: 'Covered'
  String get covered => 'Covered';

  /// en: 'Missing'
  String get missing => 'Missing';

  /// en: 'No recommendations'
  String get noRecommendations => 'No recommendations';

  /// en: 'Not inspected'
  String get notInspected => 'Not inspected';

  /// en: 'No toolchain files found · base image only'
  String get nothingFound => 'No toolchain files found · base image only';

  /// en: 'Recommends {names} · all declared'
  String allDeclared({required Object names}) => 'Recommends ${names} · all declared';

  /// en: 'Recommends {names} · missing {missing}'
  String someMissing({required Object names, required Object missing}) => 'Recommends ${names} · missing ${missing}';

  /// en: 'Dependencies'
  String get dependencies => 'Dependencies';

  /// en: 'What the repo's files need, with the file each came from.'
  String get dependenciesNote => 'What the repo\'s files need, with the file each came from.';

  /// en: 'No dependency files found in this repo.'
  String get noDependencies => 'No dependency files found in this repo.';

  /// en: 'Recommended'
  String get recommended => 'Recommended';

  /// en: 'The toolchains kinhin would declare for this repo.'
  String get recommendedNote => 'The toolchains kinhin would declare for this repo.';

  /// en: 'Nothing to recommend: the repo's files name no toolchain kinhin can install.'
  String get nothingToRecommend => 'Nothing to recommend: the repo\'s files name no toolchain kinhin can install.';

  /// en: 'Declared'
  String get declared => 'Declared';

  /// en: 'The toolchains the repo's .kinhin/config.yml gives it.'
  String get declaredInRepo => 'The toolchains the repo\'s .kinhin/config.yml gives it.';

  /// en: 'The toolchains config.yaml gives this repo.'
  String get declaredInConfig => 'The toolchains config.yaml gives this repo.';

  /// en: 'None declared.'
  String get noneDeclared => 'None declared.';

  /// en: 'Missing: {names}. Add them to the projects: entry for this repo.'
  String addMissing({required Object names}) => 'Missing: ${names}. Add them to the projects: entry for this repo.';

  /// en: 'Image'
  String get image => 'Image';

  /// en: 'The derived image this repo's jobs use.'
  String get imageNote => 'The derived image this repo\'s jobs use.';

  /// en: 'No derived image yet. The first job for this repo builds one.'
  String get noImage => 'No derived image yet. The first job for this repo builds one.';
}

// Path: toolchains.base
class Translations$toolchains$base$en {
  Translations$toolchains$base$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Base images'
  String get title => 'Base images';

  /// en: 'The image every job starts from. Per-repo images with toolchains are cloned from it.'
  String get subtitle => 'The image every job starts from. Per-repo images with toolchains are cloned from it.';

  /// en: 'No runtime is set up yet. Set one up in Runtimes.'
  String get none => 'No runtime is set up yet. Set one up in Runtimes.';

  /// en: 'default'
  String get defaultImage => 'default';

  /// en: 'macOS image (tart)'
  String get macos => 'macOS image (tart)';

  /// en: 'Linux image (Apple container)'
  String get appleContainer => 'Linux image (Apple container)';

  /// en: 'Linux image (Docker)'
  String get docker => 'Linux image (Docker)';

  /// en: 'Rebuild base image…'
  String get rebuild => 'Rebuild base image…';

  /// en: 'Rebuild the {image}?'
  String confirmTitle({required Object image}) => 'Rebuild the ${image}?';

  /// en: 'This replaces the base image with a fresh one that has only the runner agents. It can take 10–30 minutes and downloads a lot. Per-repo images with toolchains are baked separately, when a job needs them.'
  String get confirmMessage =>
      'This replaces the base image with a fresh one that has only the runner agents. It can take 10–30 minutes and downloads a lot. Per-repo images with toolchains are baked separately, when a job needs them.';

  /// en: 'Rebuild Image'
  String get confirm => 'Rebuild Image';

  /// en: 'Couldn't start the rebuild'
  String get failed => 'Couldn\'t start the rebuild';

  /// en: 'Rebuilding the {image}… this can take a while.'
  String running({required Object image}) => 'Rebuilding the ${image}… this can take a while.';

  /// en: 'Rebuilt the {image} ✓'
  String succeeded({required Object image}) => 'Rebuilt the ${image} ✓';

  /// en: 'Cancelled — the previous image is untouched'
  String get cancelled => 'Cancelled — the previous image is untouched';
}

// Path: toolchains.catalog
class Translations$toolchains$catalog$en {
  Translations$toolchains$catalog$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Catalog'
  String get title => 'Catalog';

  /// en: 'What you can ask for. Copy a line into a repo's .kinhin/config.yml.'
  String get subtitle => 'What you can ask for. Copy a line into a repo\'s .kinhin/config.yml.';

  /// en: 'Group'
  String get group => 'Group';

  /// en: 'Languages'
  String get languages => 'Languages';

  /// en: 'JavaScript'
  String get javascript => 'JavaScript';

  /// en: 'Build tools'
  String get build => 'Build tools';

  /// en: 'Cloud'
  String get cloud => 'Cloud';

  /// en: 'Stacks'
  String get stacks => 'Stacks';

  /// en: 'Examples'
  String get examples => 'Examples';

  /// en: 'Bundled recipes: several tools installed together.'
  String get stacksNote => 'Bundled recipes: several tools installed together.';

  /// en: 'Copy into .kinhin/config.yml in a repo (or into config.yaml).'
  String get examplesNote => 'Copy into .kinhin/config.yml in a repo (or into config.yaml).';

  /// en: 'macOS · Linux'
  String get bothSystems => 'macOS · Linux';

  /// en: 'macOS only'
  String get macosOnly => 'macOS only';

  /// en: 'Linux only'
  String get linuxOnly => 'Linux only';

  /// en: 'latest'
  String get latest => 'latest';

  /// en: 'no @version'
  String get noVersion => 'no @version';

  /// en: 'needs {names} in specs (never installed implicitly)'
  String requires({required Object names}) => 'needs ${names} in specs (never installed implicitly)';

  /// en: 'How images bake'
  String get bakeTitle => 'How images bake';

  /// en: 'Each project's toolchains are baked once into an image cloned from the base image, so identical sets across repos share an image. A queued job resolves its set from the repo's .kinhin/config.yml (or .kinhin.yml) at the job's branch or tag (only when the project entry has repo_file: true), then the project entry's own toolchains. Repos with neither get the plain base image and can still run kinhin-toolchain install per job. If the image is not baked yet, the bake starts in the background and the job runs on the base image meanwhile; later jobs use the baked image. Fork pull requests never use the repo's own file. Derived images that go unused, or exceed the image limit, are pruned.'
  String get bake =>
      'Each project\'s toolchains are baked once into an image cloned from the base image, so identical sets across repos share an image. A queued job resolves its set from the repo\'s .kinhin/config.yml (or .kinhin.yml) at the job\'s branch or tag (only when the project entry has repo_file: true), then the project entry\'s own toolchains. Repos with neither get the plain base image and can still run kinhin-toolchain install per job. If the image is not baked yet, the bake starts in the background and the job runs on the base image meanwhile; later jobs use the baked image. Fork pull requests never use the repo\'s own file. Derived images that go unused, or exceed the image limit, are pruned.';

  /// en: 'macOS-only entries (for example react-native) are skipped in Linux images. Tools without @version (php, dotnet, yamllint, composer) install the platform's current release.'
  String get platforms =>
      'macOS-only entries (for example react-native) are skipped in Linux images. Tools without @version (php, dotnet, yamllint, composer) install the platform\'s current release.';

  late final Translations$toolchains$catalog$goNode$en goNode = Translations$toolchains$catalog$goNode$en.internal(
    _root,
  );
  late final Translations$toolchains$catalog$web$en web = Translations$toolchains$catalog$web$en.internal(_root);
  late final Translations$toolchains$catalog$flutter$en flutter = Translations$toolchains$catalog$flutter$en.internal(
    _root,
  );
  late final Translations$toolchains$catalog$expo$en expo = Translations$toolchains$catalog$expo$en.internal(_root);
  late final Translations$toolchains$catalog$jvm$en jvm = Translations$toolchains$catalog$jvm$en.internal(_root);
}

// Path: isolation.levels.vm
class Translations$isolation$levels$vm$en {
  Translations$isolation$levels$vm$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Virtual machine'
  String get name => 'Virtual machine';

  /// en: 'Default'
  String get badge => 'Default';

  /// en: 'A fresh Tart VM or Apple container. The default, `isolation: strict`.'
  String get summary => 'A fresh Tart VM or Apple container. The default, `isolation: strict`.';

  /// en: 'Own kernel, disk and processes'
  String get ownKernel => 'Own kernel, disk and processes';

  /// en: 'One runner per VM by default'
  String get oneRunner => 'One runner per VM by default';

  /// en: 'Tart VMs boot behind Softnet'
  String get softnet => 'Tart VMs boot behind Softnet';

  /// en: 'Apple containers can reach your LAN'
  String get lan => 'Apple containers can reach your LAN';

  /// en: 'Only two macOS VMs run at once'
  String get twoVms => 'Only two macOS VMs run at once';
}

// Path: isolation.levels.sandboxed
class Translations$isolation$levels$sandboxed$en {
  Translations$isolation$levels$sandboxed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandboxed'
  String get name => 'Sandboxed';

  /// en: 'Tasks'
  String get badge => 'Tasks';

  /// en: 'A task runs on this Mac in a sandbox with its own home and temp folders.'
  String get summary => 'A task runs on this Mac in a sandbox with its own home and temp folders.';

  /// en: 'A task runs on this machine in a sandbox with its own home and temp folders.'
  String get summaryMachine => 'A task runs on this machine in a sandbox with its own home and temp folders.';

  /// en: 'Writes are limited to listed folders'
  String get writes => 'Writes are limited to listed folders';

  /// en: 'Cannot read your home folder or other volumes'
  String get home => 'Cannot read your home folder or other volumes';

  /// en: 'No network unless hosts are listed'
  String get network => 'No network unless hosts are listed';

  /// en: 'Shares the Mac's kernel: not a VM boundary'
  String get kernel => 'Shares the Mac\'s kernel: not a VM boundary';

  /// en: 'Shares the machine's kernel: not a VM boundary'
  String get kernelMachine => 'Shares the machine\'s kernel: not a VM boundary';

  /// en: 'No iOS Simulator or login-Keychain signing'
  String get simulator => 'No iOS Simulator or login-Keychain signing';
}

// Path: isolation.levels.none
class Translations$isolation$levels$none$en {
  Translations$isolation$levels$none$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'None'
  String get name => 'None';

  /// en: 'Unisolated'
  String get badge => 'Unisolated';

  /// en: 'Runs as your user with full access.'
  String get summary => 'Runs as your user with full access.';

  /// en: 'Xcode, simulators and Keychain work as for you'
  String get xcode => 'Xcode, simulators and Keychain work as for you';

  /// en: 'Anything it runs can read your files'
  String get files => 'Anything it runs can read your files';
}

// Path: toolchains.guide.repoFile
class Translations$toolchains$guide$repoFile$en {
  Translations$toolchains$guide$repoFile$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'In the repo: .kinhin/config.yml'
  String get title => 'In the repo: .kinhin/config.yml';

  /// en: 'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.'
  String get note =>
      'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.';
}

// Path: toolchains.guide.honor
class Translations$toolchains$guide$honor$en {
  Translations$toolchains$guide$honor$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'In config.yaml: honor the repo file'
  String get title => 'In config.yaml: honor the repo file';

  /// en: 'Off by default: a repo file chooses what is installed on this Mac.'
  String get note => 'Off by default: a repo file chooses what is installed on this Mac.';

  /// en: 'Off by default: a repo file chooses what is installed on this machine.'
  String get noteMachine => 'Off by default: a repo file chooses what is installed on this machine.';
}

// Path: toolchains.guide.direct
class Translations$toolchains$guide$direct$en {
  Translations$toolchains$guide$direct$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'In config.yaml: toolchains listed directly'
  String get title => 'In config.yaml: toolchains listed directly';

  /// en: 'No repo file needed. These versions apply to every matching repo.'
  String get note => 'No repo file needed. These versions apply to every matching repo.';
}

// Path: toolchains.repos.source
class Translations$toolchains$repos$source$en {
  Translations$toolchains$repos$source$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '.kinhin/config.yml honored'
  String get repoFile => '.kinhin/config.yml honored';

  /// en: 'Project toolchains'
  String get project => 'Project toolchains';

  /// en: 'No toolchains'
  String get none => 'No toolchains';

  /// en: 'No toolchains baked'
  String get others => 'No toolchains baked';
}

// Path: toolchains.repos.detail
class Translations$toolchains$repos$detail$en {
  Translations$toolchains$repos$detail$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Versions come from .kinhin/config.yml (or the older .kinhin.yml) in the repo at each job's branch/tag. Used when a repo has no usable file: the project toolchains below.'
  String get repoFileWithFallback =>
      'Versions come from .kinhin/config.yml (or the older .kinhin.yml) in the repo at each job\'s branch/tag. Used when a repo has no usable file: the project toolchains below.';

  /// en: 'Versions come from .kinhin/config.yml (or the older .kinhin.yml) in the repo at each job's branch/tag. With no usable file, jobs use the base image.'
  String get repoFile =>
      'Versions come from .kinhin/config.yml (or the older .kinhin.yml) in the repo at each job\'s branch/tag. With no usable file, jobs use the base image.';

  /// en: 'The repo's .kinhin/config.yml is ignored (repo_file is off); these versions apply.'
  String get project => 'The repo\'s .kinhin/config.yml is ignored (repo_file is off); these versions apply.';

  /// en: 'No toolchains on this project entry and repo_file is off: jobs use the base image.'
  String get none => 'No toolchains on this project entry and repo_file is off: jobs use the base image.';

  /// en: 'No toolchains baked: jobs use the base image (they can still run `kinhin-toolchain install` per job).'
  String get others =>
      'No toolchains baked: jobs use the base image (they can still run `kinhin-toolchain install` per job).';
}

// Path: toolchains.catalog.goNode
class Translations$toolchains$catalog$goNode$en {
  Translations$toolchains$catalog$goNode$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Go + Node'
  String get title => 'Go + Node';

  /// en: 'Two pinned languages. Repos that resolve to the same set share one image.'
  String get note => 'Two pinned languages. Repos that resolve to the same set share one image.';
}

// Path: toolchains.catalog.web
class Translations$toolchains$catalog$web$en {
  Translations$toolchains$catalog$web$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Web app with pnpm and Playwright'
  String get title => 'Web app with pnpm and Playwright';

  /// en: 'pnpm and Playwright need Node, so node is listed too.'
  String get note => 'pnpm and Playwright need Node, so node is listed too.';
}

// Path: toolchains.catalog.flutter
class Translations$toolchains$catalog$flutter$en {
  Translations$toolchains$catalog$flutter$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Flutter stack'
  String get title => 'Flutter stack';

  /// en: 'macOS and Linux. The version after @ is the Flutter SDK version.'
  String get note => 'macOS and Linux. The version after @ is the Flutter SDK version.';
}

// Path: toolchains.catalog.expo
class Translations$toolchains$catalog$expo$en {
  Translations$toolchains$catalog$expo$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Expo (React Native with Node)'
  String get title => 'Expo (React Native with Node)';

  /// en: 'The expo stack needs Node, so node is in specs.'
  String get note => 'The expo stack needs Node, so node is in specs.';
}

// Path: toolchains.catalog.jvm
class Translations$toolchains$catalog$jvm$en {
  Translations$toolchains$catalog$jvm$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'JVM with Gradle'
  String get title => 'JVM with Gradle';

  /// en: 'gradle needs a JDK, so java is listed too.'
  String get note => 'gradle needs a JDK, so java is listed too.';
}
