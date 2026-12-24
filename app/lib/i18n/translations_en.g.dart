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
  late final Translations$runtimesPage$en runtimesPage = Translations$runtimesPage$en.internal(_root);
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

// Path: runtimesPage
class Translations$runtimesPage$en {
  Translations$runtimesPage$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Where jobs run, how many, and how they're routed.'
  String get subtitle => 'Where jobs run, how many, and how they\'re routed.';

  late final Translations$runtimesPage$configProblem$en configProblem =
      Translations$runtimesPage$configProblem$en.internal(_root);

  /// en: 'Edit YAML…'
  String get editYaml => 'Edit YAML…';

  /// en: 'Couldn't update the routing config'
  String get updateFailed => 'Couldn\'t update the routing config';

  /// en: 'labels: {labels}'
  String labels({required Object labels}) => 'labels: ${labels}';

  /// en: 'Host (this machine)'
  String get thisMachine => 'Host (this machine)';

  /// en: 'Host (this Mac)'
  String get thisMac => 'Host (this Mac)';

  /// en: 'Apple container'
  String get appleContainer => 'Apple container';

  late final Translations$runtimesPage$capacity$en capacity = Translations$runtimesPage$capacity$en.internal(_root);
  late final Translations$runtimesPage$idle$en idle = Translations$runtimesPage$idle$en.internal(_root);
  late final Translations$runtimesPage$apply$en apply = Translations$runtimesPage$apply$en.internal(_root);
  late final Translations$runtimesPage$split$en split = Translations$runtimesPage$split$en.internal(_root);
  late final Translations$runtimesPage$card$en card = Translations$runtimesPage$card$en.internal(_root);
  late final Translations$runtimesPage$tool$en tool = Translations$runtimesPage$tool$en.internal(_root);
  late final Translations$runtimesPage$image$en image = Translations$runtimesPage$image$en.internal(_root);
  late final Translations$runtimesPage$rebuild$en rebuild = Translations$runtimesPage$rebuild$en.internal(_root);
  late final Translations$runtimesPage$images$en images = Translations$runtimesPage$images$en.internal(_root);
  late final Translations$runtimesPage$tartLinux$en tartLinux = Translations$runtimesPage$tartLinux$en.internal(_root);
  late final Translations$runtimesPage$docker$en docker = Translations$runtimesPage$docker$en.internal(_root);
  late final Translations$runtimesPage$pools$en pools = Translations$runtimesPage$pools$en.internal(_root);
  late final Translations$runtimesPage$poolSheet$en poolSheet = Translations$runtimesPage$poolSheet$en.internal(_root);
  late final Translations$runtimesPage$host$en host = Translations$runtimesPage$host$en.internal(_root);
  late final Translations$runtimesPage$routes$en routes = Translations$runtimesPage$routes$en.internal(_root);
  late final Translations$runtimesPage$addRoute$en addRoute = Translations$runtimesPage$addRoute$en.internal(_root);
  late final Translations$runtimesPage$editConfig$en editConfig = Translations$runtimesPage$editConfig$en.internal(
    _root,
  );
  late final Translations$runtimesPage$install$en install = Translations$runtimesPage$install$en.internal(_root);
  late final Translations$runtimesPage$homebrew$en homebrew = Translations$runtimesPage$homebrew$en.internal(_root);
  late final Translations$runtimesPage$linux$en linux = Translations$runtimesPage$linux$en.internal(_root);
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

// Path: runtimesPage.configProblem
class Translations$runtimesPage$configProblem$en {
  Translations$runtimesPage$configProblem$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Config problem'
  String get subtitle => 'Config problem';

  /// en: 'config.yaml has a problem — {reason}. Fix it with Edit YAML…'
  String banner({required Object reason}) => 'config.yaml has a problem — ${reason}. Fix it with Edit YAML…';

  /// en: 'Capacity and routing are read-only until config.yaml loads.'
  String get readOnly => 'Capacity and routing are read-only until config.yaml loads.';
}

// Path: runtimesPage.capacity
class Translations$runtimesPage$capacity$en {
  Translations$runtimesPage$capacity$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Fleet capacity'
  String get title => 'Fleet capacity';

  /// en: 'Applies to every runtime. Changes stage until you press Apply.'
  String get subtitle => 'Applies to every runtime. Changes stage until you press Apply.';

  /// en: 'Most VMs at once'
  String get maxRunners => 'Most VMs at once';

  /// en: 'Fewest kept ready'
  String get minRunners => 'Fewest kept ready';

  /// en: 'Jobs per VM'
  String get runnersPerVm => 'Jobs per VM';

  /// en: 'Look for jobs every (s)'
  String get pollInterval => 'Look for jobs every (s)';

  /// en: 'Resume on its own once the queue is empty'
  String get autoResume => 'Resume on its own once the queue is empty';

  /// en: 'Fresh VM for every job (recommended)'
  String get ephemeral => 'Fresh VM for every job (recommended)';

  /// en: 'Each VM'
  String get eachVm => 'Each VM';

  /// en: 'CPU cores'
  String get cpuCores => 'CPU cores';

  /// en: 'Memory (GB)'
  String get memory => 'Memory (GB)';

  /// en: 'Keep free for your Mac'
  String get keepFreeMac => 'Keep free for your Mac';

  /// en: 'Keep free for this machine'
  String get keepFreeOther => 'Keep free for this machine';

  /// en: 'CPU'
  String get cpu => 'CPU';

  /// en: 'Disk (GB)'
  String get disk => 'Disk (GB)';

  /// en: 'Jobs share each strict macOS VM as separate guest users without sudo, with no VM boundary between them. Linux VMs and containers take one job each.'
  String get sharesMacOs =>
      'Jobs share each strict macOS VM as separate guest users without sudo, with no VM boundary between them. Linux VMs and containers take one job each.';

  /// en: 'Held at 1: {names} can't share a strict VM, so every VM and container takes one job.'
  String heldByAccounts({required Object names}) =>
      'Held at 1: ${names} can\'t share a strict VM, so every VM and container takes one job.';

  /// en: 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.'
  String get noMacOsVm => 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.';

  /// en: 'Look every (s)'
  String get pollIntervalShort => 'Look every (s)';
}

// Path: runtimesPage.idle
class Translations$runtimesPage$idle$en {
  Translations$runtimesPage$idle$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Keep idle'
  String get keepIdle => 'Keep idle';

  /// en: 'Warm VMs'
  String get warmVms => 'Warm VMs';

  /// en: 'Booted but unregistered; ≤ most VMs at once'
  String get warmHint => 'Booted but unregistered; ≤ most VMs at once';

  /// en: 'VMs kept ready'
  String get vmsKeptReady => 'VMs kept ready';

  /// en: 'macOS allows {n} VMs per Mac across all images'
  String macOsLimit({required Object n}) => 'macOS allows ${n} VMs per Mac across all images';

  /// en: 'Used by the default pool'
  String get defaultPoolHint => 'Used by the default pool';

  /// en: 'Applies without restart'
  String get withoutRestart => 'Applies without restart';

  /// en: 'Exceeds most at once ({n})'
  String exceedsMost({required Object n}) => 'Exceeds most at once (${n})';

  /// en: 'Exceeds most VMs at once ({n})'
  String exceedsFleet({required Object n}) => 'Exceeds most VMs at once (${n})';

  /// en: 'Keep idle adds up to {total}, more than most VMs at once ({n})'
  String totalExceedsFleet({required Object total, required Object n}) =>
      'Keep idle adds up to ${total}, more than most VMs at once (${n})';

  /// en: '{name}: {problem}'
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
}

// Path: runtimesPage.apply
class Translations$runtimesPage$apply$en {
  Translations$runtimesPage$apply$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '(one) {{n} unapplied change — Apply restarts the fleet if needed.} (other) {{n} unapplied changes — Apply restarts the fleet if needed.}'
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} unapplied change — Apply restarts the fleet if needed.',
    other: '${n} unapplied changes — Apply restarts the fleet if needed.',
  );

  /// en: 'No unapplied changes'
  String get none => 'No unapplied changes';

  /// en: 'Applied ✓'
  String get applied => 'Applied ✓';

  /// en: 'Not applied — {reason}'
  String notApplied({required Object reason}) => 'Not applied — ${reason}';
}

// Path: runtimesPage.split
class Translations$runtimesPage$split$en {
  Translations$runtimesPage$split$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Split between runtimes'
  String get title => 'Split between runtimes';

  /// en: 'Shares always total 100%. Drag or type a number; lock a pool to keep its share.'
  String get subtitle => 'Shares always total 100%. Drag or type a number; lock a pool to keep its share.';

  /// en: 'Only one runtime is enabled, so there's nothing to split. Enable another to share capacity.'
  String get single => 'Only one runtime is enabled, so there\'s nothing to split. Enable another to share capacity.';

  /// en: 'Instance counts update once you Apply'
  String get afterApply => 'Instance counts update once you Apply';

  /// en: 'Lock'
  String get lock => 'Lock';

  /// en: 'Unlock'
  String get unlock => 'Unlock';

  /// en: 'Lock {name} share'
  String lockShare({required Object name}) => 'Lock ${name} share';

  /// en: 'Unlock {name} share'
  String unlockShare({required Object name}) => 'Unlock ${name} share';

  /// en: '{name} budget share'
  String share({required Object name}) => '${name} budget share';

  /// en: '{name} budget percent'
  String percent({required Object name}) => '${name} budget percent';

  /// en: 'cap {n}'
  String cap({required Object n}) => 'cap ${n}';

  /// en: 'n/a'
  String get noCap => 'n/a';

  /// en: 'Capacity split: {parts}'
  String summary({required Object parts}) => 'Capacity split: ${parts}';

  /// en: 'Capped at {limit} — {name} is locked.'
  String cappedOne({required Object limit, required Object name}) => 'Capped at ${limit} — ${name} is locked.';

  /// en: 'Capped at {limit} — {names} are locked.'
  String cappedMany({required Object limit, required Object names}) => 'Capped at ${limit} — ${names} are locked.';

  /// en: '(one) {{name} has a cap of 0 at this split — {n} route to it will never get a runner} (other) {{name} has a cap of 0 at this split — {n} routes to it will never get a runner}'
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
        n,
        one: '${name} has a cap of 0 at this split — ${n} route to it will never get a runner',
        other: '${name} has a cap of 0 at this split — ${n} routes to it will never get a runner',
      );
}

// Path: runtimesPage.card
class Translations$runtimesPage$card$en {
  Translations$runtimesPage$card$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'ready'
  String get ready => 'ready';

  /// en: '{tool} missing'
  String missing({required Object tool}) => '${tool} missing';

  /// en: 'needs attention'
  String get needsAttention => 'needs attention';

  /// en: 'default'
  String get kDefault => 'default';

  /// en: 'unisolated'
  String get unisolated => 'unisolated';

  /// en: 'Enable {name} pool'
  String enable({required Object name}) => 'Enable ${name} pool';

  /// en: 'The default runtime, or a runtime a route uses, stays on.'
  String get staysOn => 'The default runtime, or a runtime a route uses, stays on.';

  /// en: 'Install Apple container to turn this on.'
  String get installContainerFirst => 'Install Apple container to turn this on.';

  /// en: 'Docker isn't installed — optional.'
  String get dockerOptional => 'Docker isn\'t installed — optional.';

  /// en: 'Open Docker'
  String get openDocker => 'Open Docker';

  /// en: 'Couldn't open Docker'
  String get openDockerFailed => 'Couldn\'t open Docker';
}

// Path: runtimesPage.tool
class Translations$runtimesPage$tool$en {
  Translations$runtimesPage$tool$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Container service'
  String get containerService => 'Container service';

  /// en: 'installed ✓'
  String get installed => 'installed ✓';

  /// en: 'service running'
  String get serviceRunning => 'service running';

  /// en: 'installed, but its service isn't running'
  String get serviceStopped => 'installed, but its service isn\'t running';

  /// en: 'not installed'
  String get notInstalled => 'not installed';

  /// en: 'not installed — tart_path: {path} does not exist'
  String missingPath({required Object path}) => 'not installed — tart_path: ${path} does not exist';

  /// en: 'not supported — {reason}'
  String unsupported({required Object reason}) => 'not supported — ${reason}';

  /// en: 'Install…'
  String get install => 'Install…';

  /// en: 'Start service'
  String get startService => 'Start service';

  /// en: 'Couldn't start the container service'
  String get startFailed => 'Couldn\'t start the container service';
}

// Path: runtimesPage.image
class Translations$runtimesPage$image$en {
  Translations$runtimesPage$image$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Base image'
  String get base => 'Base image';

  /// en: 'needs tart first'
  String get needsTart => 'needs tart first';

  /// en: 'ready ✓'
  String get ready => 'ready ✓';

  /// en: 'not prepared yet'
  String get notPrepared => 'not prepared yet';

  /// en: 'Prepare image'
  String get prepare => 'Prepare image';

  /// en: 'Rebuild image…'
  String get rebuild => 'Rebuild image…';

  /// en: 'Build image…'
  String get build => 'Build image…';

  /// en: 'Preparing the macOS image downloads and stores about {gb} GB and takes roughly {time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.'
  String cost({required Object gb, required Object time}) =>
      'Preparing the macOS image downloads and stores about ${gb} GB and takes roughly ${time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.';

  /// en: 'Other…'
  String get other => 'Other…';

  /// en: '{title} (default)'
  String usual({required Object title}) => '${title} (default)';

  /// en: 'Custom base image'
  String get custom => 'Custom base image';

  /// en: 'e.g. debian:12 or ghcr.io/org/image:tag'
  String get customHint => 'e.g. debian:12 or ghcr.io/org/image:tag';

  /// en: 'Pin…'
  String get pin => 'Pin…';

  /// en: 'Resolving…'
  String get resolving => 'Resolving…';

  /// en: 'Ask the registry which digest it serves and store the pinned reference, so every bake uses identical bits'
  String get pinHelp =>
      'Ask the registry which digest it serves and store the pinned reference, so every bake uses identical bits';

  /// en: 'Base image saved. Rebuild the image for it to take effect.'
  String get saved => 'Base image saved. Rebuild the image for it to take effect.';

  /// en: 'Base image saved. Rebuild '{name}' for it to take effect.'
  String savedNamed({required Object name}) => 'Base image saved. Rebuild \'${name}\' for it to take effect.';

  late final Translations$runtimesPage$image$problem$en problem = Translations$runtimesPage$image$problem$en.internal(
    _root,
  );

  /// en: 'Couldn't build the image'
  String get startFailed => 'Couldn\'t build the image';

  /// en: '20 to 60 minutes'
  String get costTime => '20 to 60 minutes';
}

// Path: runtimesPage.rebuild
class Translations$runtimesPage$rebuild$en {
  Translations$runtimesPage$rebuild$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Rebuild the runner image?'
  String get tartTitle => 'Rebuild the runner image?';

  /// en: 'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.'
  String get tartMessage =>
      'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.';

  /// en: 'Rebuild image “{name}”?'
  String namedTitle({required Object name}) => 'Rebuild image “${name}”?';

  /// en: 'This replaces the existing image with a fresh bake from its base image and takes a while.'
  String get namedMessage =>
      'This replaces the existing image with a fresh bake from its base image and takes a while.';

  /// en: 'Rebuild'
  String get confirm => 'Rebuild';

  /// en: 'Rebuild the Linux image?'
  String get linuxTitle => 'Rebuild the Linux image?';

  /// en: 'This takes a while and pauses new Linux jobs.'
  String get linuxMessage => 'This takes a while and pauses new Linux jobs.';

  /// en: 'Rebuild Linux image'
  String get linuxConfirm => 'Rebuild Linux image';
}

// Path: runtimesPage.images
class Translations$runtimesPage$images$en {
  Translations$runtimesPage$images$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'More images'
  String get title => 'More images';

  /// en: 'Run jobs with labels'
  String get labels => 'Run jobs with labels';

  /// en: 'e.g. xcode'
  String get labelsHint => 'e.g. xcode';

  /// en: 'Prepare'
  String get prepare => 'Prepare';

  /// en: 'Rebuild…'
  String get rebuild => 'Rebuild…';

  /// en: 'New image name'
  String get newName => 'New image name';

  /// en: 'Add image'
  String get add => 'Add image';

  /// en: 'An image named '{name}' already exists.'
  String exists({required Object name}) => 'An image named \'${name}\' already exists.';

  /// en: 'Removed '{name}' from the config. Its prepared VM is still on disk (tart delete {name}).'
  String removed({required Object name}) =>
      'Removed \'${name}\' from the config. Its prepared VM is still on disk (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class Translations$runtimesPage$tartLinux$en {
  Translations$runtimesPage$tartLinux$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Also serve Linux jobs with tart (Linux VM)'
  String get toggle => 'Also serve Linux jobs with tart (Linux VM)';

  /// en: 'Tart Linux serves jobs with the macos label removed.'
  String get hint => 'Tart Linux serves jobs with the macos label removed.';

  /// en: 'Linux base image'
  String get base => 'Linux base image';

  /// en: 'tart is serving Linux jobs — its base image is chosen below. Add a macOS image under More images so macOS jobs still have somewhere to run.'
  String get chosenBelow =>
      'tart is serving Linux jobs — its base image is chosen below. Add a macOS image under More images so macOS jobs still have somewhere to run.';

  /// en: 'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).'
  String get labelWarning =>
      'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).';
}

// Path: runtimesPage.docker
class Translations$runtimesPage$docker$en {
  Translations$runtimesPage$docker$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Architecture'
  String get architecture => 'Architecture';

  /// en: 'arm64 (native)'
  String get native => 'arm64 (native)';

  /// en: 'amd64 (emulated)'
  String get emulated => 'amd64 (emulated)';

  /// en: 'Most at once'
  String get mostAtOnce => 'Most at once';

  /// en: 'linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/arm64 unless a job needs x86_64. Emulation is provided by your Docker provider; kinhin does not configure it.'
  String get emulationNotice =>
      'linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/arm64 unless a job needs x86_64. Emulation is provided by your Docker provider; kinhin does not configure it.';

  /// en: 'Rebuild the Docker image after changing architecture.'
  String get rebuildAfter => 'Rebuild the Docker image after changing architecture.';
}

// Path: runtimesPage.pools
class Translations$runtimesPage$pools$en {
  Translations$runtimesPage$pools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Pools'
  String get title => 'Pools';

  /// en: 'No named pools — every container job runs in the one pool container: describes.'
  String get none => 'No named pools — every container job runs in the one pool container: describes.';

  /// en: 'Add Container Pool…'
  String get add => 'Add Container Pool…';

  /// en: 'Edit…'
  String get edit => 'Edit…';

  /// en: 'Edit container pool {name}'
  String editNamed({required Object name}) => 'Edit container pool ${name}';

  /// en: 'Remove container pool {name}'
  String removeNamed({required Object name}) => 'Remove container pool ${name}';

  /// en: 'built'
  String get built => 'built';

  /// en: 'not built'
  String get notBuilt => 'not built';

  /// en: 'Off'
  String get off => 'Off';

  /// en: 'Default'
  String get kDefault => 'Default';

  /// en: 'Default pool {name}'
  String defaultNamed({required Object name}) => 'Default pool ${name}';

  /// en: '{cpus} vCPU · {memory} GB'
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';

  /// en: 'at most {n} at once'
  String max({required Object n}) => 'at most ${n} at once';

  /// en: 'min idle {n}'
  String minIdle({required Object n}) => 'min idle ${n}';

  /// en: 'Docker on'
  String get dockerOn => 'Docker on';

  /// en: 'Docker off'
  String get dockerOff => 'Docker off';

  /// en: 'takes unmatched jobs'
  String get takesUnmatched => 'takes unmatched jobs';

  /// en: 'takes unmatched jobs (fewest labels)'
  String get takesUnmatchedFewest => 'takes unmatched jobs (fewest labels)';

  /// en: 'image: {name}'
  String image({required Object name}) => 'image: ${name}';

  /// en: 'takes no jobs, and its runners drain.'
  String get takesNone => 'takes no jobs, and its runners drain.';

  /// en: 'takes no jobs, and the Default mark applies again when it is back on.'
  String get takesNoneMarked => 'takes no jobs, and the Default mark applies again when it is back on.';

  /// en: 'Not built yet, so its jobs wait. Build it: kinhin image prepare --container --pool {name}'
  String buildIt({required Object name}) =>
      'Not built yet, so its jobs wait. Build it: kinhin image prepare --container --pool ${name}';

  /// en: 'Remove container pool “{name}”?'
  String removeTitle({required Object name}) => 'Remove container pool “${name}”?';

  /// en: 'kinhin stops starting runners for this pool, and jobs that ask for its labels wait. Its image stays on disk.'
  String get removeMessage =>
      'kinhin stops starting runners for this pool, and jobs that ask for its labels wait. Its image stays on disk.';
}

// Path: runtimesPage.poolSheet
class Translations$runtimesPage$poolSheet$en {
  Translations$runtimesPage$poolSheet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Add Container Pool'
  String get addTitle => 'Add Container Pool';

  /// en: 'Edit Container Pool'
  String get editTitle => 'Edit Container Pool';

  /// en: 'Named pools replace the single container pool: the keys under container: become each pool's defaults, and a job no pool's labels claim goes to the default pool — the one marked Default that is on and can run the job (its architecture, x64 or arm64, and the tool labels it asks for match), else the enabled pool with the fewest labels that can run it.'
  String get firstPool =>
      'Named pools replace the single container pool: the keys under container: become each pool\'s defaults, and a job no pool\'s labels claim goes to the default pool — the one marked Default that is on and can run the job (its architecture, x64 or arm64, and the tool labels it asks for match), else the enabled pool with the fewest labels that can run it.';

  /// en: 'Name'
  String get name => 'Name';

  /// en: 'e.g. big'
  String get nameHint => 'e.g. big';

  /// en: 'Labels'
  String get labels => 'Labels';

  /// en: 'e.g. linux, big'
  String get labelsHint => 'e.g. linux, big';

  /// en: 'CPUs'
  String get cpus => 'CPUs';

  /// en: 'Most at once'
  String get most => 'Most at once';

  /// en: 'Idle floor'
  String get idleFloor => 'Idle floor';

  /// en: 'inherits {value}'
  String inherits({required Object value}) => 'inherits ${value}';

  /// en: 'no limit'
  String get noLimit => 'no limit';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Default (on)'
  String get dockerDefaultOn => 'Default (on)';

  /// en: 'Default (off)'
  String get dockerDefaultOff => 'Default (off)';

  /// en: 'On'
  String get on => 'On';

  /// en: 'Off'
  String get off => 'Off';

  /// en: 'Takes the jobs no pool's labels claim'
  String get takesUnclaimed => 'Takes the jobs no pool\'s labels claim';

  /// en: 'One pool is the default: it takes the container jobs no pool's labels claim that it can run — the job's architecture (x64 or arm64) and any tool labels it asks for match — and the instances whose pool is unknown. Marking this pool clears another pool's mark. If the marked pool is off or cannot run a job, the enabled pool with the fewest labels that can run it takes the job; with no mark, that pool is the default.'
  String get defaultHelp =>
      'One pool is the default: it takes the container jobs no pool\'s labels claim that it can run — the job\'s architecture (x64 or arm64) and any tool labels it asks for match — and the instances whose pool is unknown. Marking this pool clears another pool\'s mark. If the marked pool is off or cannot run a job, the enabled pool with the fewest labels that can run it takes the job; with no mark, that pool is the default.';

  /// en: 'Image'
  String get image => 'Image';

  /// en: 'Base image'
  String get baseImage => 'Base image';

  /// en: 'Run flags (one per line)'
  String get flags => 'Run flags (one per line)';

  /// en: 'Leave a field blank to use the container: section's value. Run flags take one argument per line. The pool's runners also carry the label kinhin-container-<name>; build its image with kinhin image prepare --container --pool <name>.'
  String get help =>
      'Leave a field blank to use the container: section\'s value. Run flags take one argument per line. The pool\'s runners also carry the label kinhin-container-<name>; build its image with kinhin image prepare --container --pool <name>.';

  late final Translations$runtimesPage$poolSheet$problem$en problem =
      Translations$runtimesPage$poolSheet$problem$en.internal(_root);
}

// Path: runtimesPage.host
class Translations$runtimesPage$host$en {
  Translations$runtimesPage$host$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Runs jobs directly on your Mac, no isolation. Used only by routes you add.'
  String get detailMac => 'Runs jobs directly on your Mac, no isolation. Used only by routes you add.';

  /// en: 'Runs jobs directly on this machine, no isolation. Used only by routes you add.'
  String get detailOther => 'Runs jobs directly on this machine, no isolation. Used only by routes you add.';

  /// en: 'No enable switch — add a route to a repo you trust. Each Host route needs explicit consent.'
  String get noSwitch => 'No enable switch — add a route to a repo you trust. Each Host route needs explicit consent.';
}

// Path: runtimesPage.routes
class Translations$runtimesPage$routes$en {
  Translations$runtimesPage$routes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Routes'
  String get title => 'Routes';

  /// en: 'Send a repository, or one workflow, to a runtime.'
  String get subtitle => 'Send a repository, or one workflow, to a runtime.';

  /// en: 'Add Route…'
  String get add => 'Add Route…';

  /// en: 'No routes — every job uses the default pool.'
  String get none => 'No routes — every job uses the default pool.';

  /// en: 'Remove route {pattern}'
  String removeNamed({required Object pattern}) => 'Remove route ${pattern}';

  /// en: 'Jobs with no route run on'
  String get defaultRuntime => 'Jobs with no route run on';

  /// en: 'The default pool also keeps whatever share the others leave.'
  String get defaultHelp => 'The default pool also keeps whatever share the others leave.';

  /// en: 'Unmatched jobs → {name}'
  String unmatched({required Object name}) => 'Unmatched jobs → ${name}';

  /// en: 'Fleet base labels (every runner)'
  String get fleetLabels => 'Fleet base labels (every runner)';

  /// en: 'Container extra labels'
  String get containerLabels => 'Container extra labels';

  /// en: 'Jobs must request a subset of these via runs-on.'
  String get labelsHelp => 'Jobs must request a subset of these via runs-on.';

  /// en: 'Every setting without a control lives in config.yaml.'
  String get yamlHelp => 'Every setting without a control lives in config.yaml.';
}

// Path: runtimesPage.addRoute
class Translations$runtimesPage$addRoute$en {
  Translations$runtimesPage$addRoute$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Add Route'
  String get title => 'Add Route';

  /// en: 'Send a repository, or one workflow, to a runtime. Use owner/repo or owner/repo@Workflow Name.'
  String get subtitle =>
      'Send a repository, or one workflow, to a runtime. Use owner/repo or owner/repo@Workflow Name.';

  /// en: 'Repository or workflow pattern'
  String get pattern => 'Repository or workflow pattern';

  /// en: 'acme/api or acme/api@Workflow Name'
  String get patternHint => 'acme/api  or  acme/api@Workflow Name';

  /// en: 'Runtime'
  String get runtime => 'Runtime';

  /// en: 'Host only: run this repo's code directly on my Mac, unisolated'
  String get consentMac => 'Host only: run this repo\'s code directly on my Mac, unisolated';

  /// en: 'Host only: run this repo's code directly on this machine, unisolated'
  String get consentOther => 'Host only: run this repo\'s code directly on this machine, unisolated';

  late final Translations$runtimesPage$addRoute$problem$en problem =
      Translations$runtimesPage$addRoute$problem$en.internal(_root);
}

// Path: runtimesPage.editConfig
class Translations$runtimesPage$editConfig$en {
  Translations$runtimesPage$editConfig$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Edit config.yaml'
  String get title => 'Edit config.yaml';

  /// en: 'Can't open config.yaml'
  String get openFailed => 'Can\'t open config.yaml';

  /// en: 'config.yaml editor'
  String get editor => 'config.yaml editor';

  /// en: 'Saved only if it loads. The fleet restarts if needed.'
  String get help => 'Saved only if it loads. The fleet restarts if needed.';
}

// Path: runtimesPage.install
class Translations$runtimesPage$install$en {
  Translations$runtimesPage$install$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Install {tool}?'
  String title({required Object tool}) => 'Install ${tool}?';

  /// en: 'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.'
  String get withHomebrew =>
      'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.';

  /// en: 'This one needs your password, so run it yourself in a terminal.'
  String get inTerminal => 'This one needs your password, so run it yourself in a terminal.';

  /// en: 'Download the base image afterwards'
  String get prepareImage => 'Download the base image afterwards';

  /// en: 'About 60 GB; takes 20–60 minutes.'
  String get prepareImageCost => 'About 60 GB; takes 20–60 minutes.';

  /// en: 'Copy Command'
  String get copyCommand => 'Copy Command';

  /// en: 'Copied'
  String get copied => 'Copied';

  /// en: 'Open guide'
  String get openGuide => 'Open guide';

  /// en: 'Install'
  String get install => 'Install';

  /// en: 'Couldn't start the install'
  String get startFailed => 'Couldn\'t start the install';
}

// Path: runtimesPage.homebrew
class Translations$runtimesPage$homebrew$en {
  Translations$runtimesPage$homebrew$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Homebrew isn't installed'
  String get title => 'Homebrew isn\'t installed';

  /// en: 'kinhin installs {tool} with Homebrew. Install Homebrew first, or download {tool} yourself.'
  String message({required Object tool}) =>
      'kinhin installs ${tool} with Homebrew. Install Homebrew first, or download ${tool} yourself.';

  /// en: 'Download {tool}'
  String download({required Object tool}) => 'Download ${tool}';

  /// en: 'Get Homebrew'
  String get get => 'Get Homebrew';
}

// Path: runtimesPage.linux
class Translations$runtimesPage$linux$en {
  Translations$runtimesPage$linux$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Set up Linux jobs…'
  String get open => 'Set up Linux jobs…';

  /// en: 'Choose a Linux runtime'
  String get title => 'Choose a Linux runtime';

  /// en: 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.'
  String get subtitle => 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.';

  /// en: 'Tart (Linux VM)'
  String get tart => 'Tart (Linux VM)';

  /// en: 'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.'
  String get containerSummary =>
      'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.';

  /// en: 'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.'
  String get dockerSummary =>
      'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.';

  /// en: 'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.'
  String get tartSummary =>
      'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.';

  /// en: 'Apple container CLI (brew install container)'
  String get containerNeeds => 'Apple container CLI (brew install container)';

  /// en: 'Docker Desktop, OrbStack or colima'
  String get dockerNeeds => 'Docker Desktop, OrbStack or colima';

  /// en: 'tart (for macOS VMs too)'
  String get tartNeeds => 'tart (for macOS VMs too)';

  /// en: 'Start install'
  String get startInstall => 'Start install';

  /// en: 'Use it'
  String get useIt => 'Use it';
}

// Path: runtimesPage.image.problem
class Translations$runtimesPage$image$problem$en {
  Translations$runtimesPage$image$problem$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Base image must not be empty.'
  String get empty => 'Base image must not be empty.';

  /// en: 'Base image must not start with '-'.'
  String get leadingDash => 'Base image must not start with \'-\'.';

  /// en: 'Base image must not contain spaces.'
  String get containsSpace => 'Base image must not contain spaces.';

  /// en: 'Base image must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>).'
  String get badDigest => 'Base image must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>).';
}

// Path: runtimesPage.poolSheet.problem
class Translations$runtimesPage$poolSheet$problem$en {
  Translations$runtimesPage$poolSheet$problem$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Enter a pool name.'
  String get noName => 'Enter a pool name.';

  /// en: 'A pool name is lowercase letters, digits and inner hyphens, up to 32 characters (it becomes part of a runner label).'
  String get badName =>
      'A pool name is lowercase letters, digits and inner hyphens, up to 32 characters (it becomes part of a runner label).';

  /// en: 'A pool named '{name}' already exists.'
  String takenName({required Object name}) => 'A pool named \'${name}\' already exists.';

  /// en: 'CPUs must be a whole number, 1 or more.'
  String get badCpus => 'CPUs must be a whole number, 1 or more.';

  /// en: 'Memory must be a whole number of GB, 1 or more.'
  String get badMemory => 'Memory must be a whole number of GB, 1 or more.';

  /// en: 'Most at once must be a whole number, 1 or more.'
  String get badMax => 'Most at once must be a whole number, 1 or more.';

  /// en: 'Idle floor must be a whole number, 0 or more.'
  String get badIdle => 'Idle floor must be a whole number, 0 or more.';

  /// en: 'Idle floor must be at most Most at once ({n}).'
  String idleOverMax({required Object n}) => 'Idle floor must be at most Most at once (${n}).';
}

// Path: runtimesPage.addRoute.problem
class Translations$runtimesPage$addRoute$problem$en {
  Translations$runtimesPage$addRoute$problem$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Enter a repository (owner/repo) first.'
  String get empty => 'Enter a repository (owner/repo) first.';

  /// en: 'A route for '{pattern}' already exists.'
  String exists({required Object pattern}) => 'A route for \'${pattern}\' already exists.';

  /// en: 'Host routes run this repo's code directly on your Mac with your privileges. Tick the box to confirm, or pick another runtime.'
  String get consentMac =>
      'Host routes run this repo\'s code directly on your Mac with your privileges. Tick the box to confirm, or pick another runtime.';

  /// en: 'Host routes run this repo's code directly on this machine with your privileges. Tick the box to confirm, or pick another runtime.'
  String get consentOther =>
      'Host routes run this repo\'s code directly on this machine with your privileges. Tick the box to confirm, or pick another runtime.';
}
