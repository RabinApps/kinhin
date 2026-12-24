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
  late final Translations$tasks$en tasks = Translations$tasks$en.internal(_root);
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

// Path: tasks
class Translations$tasks$en {
  Translations$tasks$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Cron jobs and one-off tasks, each run on its own.'
  String get subtitle => 'Cron jobs and one-off tasks, each run on its own.';

  /// en: 'New Task…'
  String get newTask => 'New Task…';

  /// en: 'Run a Command…'
  String get runCommand => 'Run a Command…';

  /// en: 'The kinhin daemon isn't running, so no scheduled task will start. Missed runs follow each task's missed setting when it returns.'
  String get stopped =>
      'The kinhin daemon isn\'t running, so no scheduled task will start. Missed runs follow each task\'s missed setting when it returns.';

  /// en: 'Open Daemon Settings'
  String get openDaemonSettings => 'Open Daemon Settings';

  /// en: 'Tasks are read-only until the daemon is back.'
  String get readOnly => 'Tasks are read-only until the daemon is back.';

  /// en: 'Open config.yaml'
  String get openConfig => 'Open config.yaml';

  /// en: 'Couldn't open {path}'
  String cannotOpen({required Object path}) => 'Couldn\'t open ${path}';

  late final Translations$tasks$empty$en empty = Translations$tasks$empty$en.internal(_root);

  /// en: 'A scheduled run was missed. {name} ran once to catch up.'
  String caughtUp({required Object name}) => 'A scheduled run was missed. ${name} ran once to catch up.';

  /// en: '{name} missed a scheduled run while kinhin was not running.'
  String missedRun({required Object name}) => '${name} missed a scheduled run while kinhin was not running.';

  /// en: 'See run'
  String get seeRun => 'See run';

  late final Translations$tasks$tiles$en tiles = Translations$tasks$tiles$en.internal(_root);
  late final Translations$tasks$list$en list = Translations$tasks$list$en.internal(_root);

  /// en: 'Select a task'
  String get select => 'Select a task';

  /// en: '‹ All tasks'
  String get back => '‹ All tasks';

  /// en: 'Run now'
  String get runNow => 'Run now';

  /// en: 'Edit…'
  String get edit => 'Edit…';

  /// en: 'Cancel run'
  String get cancelRun => 'Cancel run';

  /// en: '{schedule} · next run {time}'
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · next run ${time}';

  late final Translations$tasks$running$en running = Translations$tasks$running$en.internal(_root);
  late final Translations$tasks$places$en places = Translations$tasks$places$en.internal(_root);
  late final Translations$tasks$states$en states = Translations$tasks$states$en.internal(_root);
  late final Translations$tasks$triggers$en triggers = Translations$tasks$triggers$en.internal(_root);
  late final Translations$tasks$reasons$en reasons = Translations$tasks$reasons$en.internal(_root);
  late final Translations$tasks$schedule$en schedule = Translations$tasks$schedule$en.internal(_root);
  late final Translations$tasks$time$en time = Translations$tasks$time$en.internal(_root);
  late final Translations$tasks$bytes$en bytes = Translations$tasks$bytes$en.internal(_root);
  late final Translations$tasks$overlap$en overlap = Translations$tasks$overlap$en.internal(_root);
  late final Translations$tasks$whenMissed$en whenMissed = Translations$tasks$whenMissed$en.internal(_root);
  late final Translations$tasks$check$en check = Translations$tasks$check$en.internal(_root);
  late final Translations$tasks$history$en history = Translations$tasks$history$en.internal(_root);
  late final Translations$tasks$log$en log = Translations$tasks$log$en.internal(_root);
  late final Translations$tasks$artifacts$en artifacts = Translations$tasks$artifacts$en.internal(_root);
  late final Translations$tasks$settings$en settings = Translations$tasks$settings$en.internal(_root);
  late final Translations$tasks$isolationDetail$en isolationDetail = Translations$tasks$isolationDetail$en.internal(
    _root,
  );
  late final Translations$tasks$failures$en failures = Translations$tasks$failures$en.internal(_root);
  late final Translations$tasks$form$en form = Translations$tasks$form$en.internal(_root);
  late final Translations$tasks$command$en command = Translations$tasks$command$en.internal(_root);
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

// Path: tasks.empty
class Translations$tasks$empty$en {
  Translations$tasks$empty$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'No tasks yet'
  String get title => 'No tasks yet';

  /// en: 'Schedule a script or command. Each run gets a fresh VM or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.'
  String get text =>
      'Schedule a script or command. Each run gets a fresh VM or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.';
}

// Path: tasks.tiles
class Translations$tasks$tiles$en {
  Translations$tasks$tiles$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Next run'
  String get nextRun => 'Next run';

  /// en: 'Last 24 hours'
  String get lastDay => 'Last 24 hours';

  /// en: '(one) {{n} succeeded} (other) {{n} succeeded}'
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} succeeded',
    other: '${n} succeeded',
  );

  /// en: '{failed} failed · {missed} missed'
  String failedMissed({required Object failed, required Object missed}) => '${failed} failed · ${missed} missed';

  /// en: 'Running now'
  String get runningNow => 'Running now';

  /// en: '(one) {{n} task} (other) {{n} tasks}'
  String tasks({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: '${n} task', other: '${n} tasks');

  /// en: '{sandboxed} sandboxed · {vm} in a VM · {unisolated} unisolated'
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} sandboxed · ${vm} in a VM · ${unisolated} unisolated';

  /// en: '{n} in Docker'
  String docker({required Object n}) => '${n} in Docker';
}

// Path: tasks.list
class Translations$tasks$list$en {
  Translations$tasks$list$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'All tasks'
  String get title => 'All tasks';

  /// en: 'CI jobs stay on Fleet. These are runs kinhin starts itself.'
  String get subtitle => 'CI jobs stay on Fleet. These are runs kinhin starts itself.';

  /// en: 'Task'
  String get task => 'Task';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'Next run'
  String get nextRun => 'Next run';

  /// en: 'Last run'
  String get lastRun => 'Last run';

  /// en: 'On'
  String get on => 'On';

  /// en: 'Disabled'
  String get disabled => 'Disabled';

  /// en: '{place} · next {next} · last {last}'
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · next ${next} · last ${last}';

  /// en: 'Schedule {name}'
  String schedule({required Object name}) => 'Schedule ${name}';

  /// en: '{name} is unisolated: it runs as your user with no sandbox.'
  String unisolated({required Object name}) => '${name} is unisolated: it runs as your user with no sandbox.';

  /// en: '{name} can't run: on a Mac, isolation strict doesn't allow Docker. Set runtime to tart, container or sandboxed, or isolation to shared, in config.yaml.'
  String cannotRunMac({required Object name}) =>
      '${name} can\'t run: on a Mac, isolation strict doesn\'t allow Docker. Set runtime to tart, container or sandboxed, or isolation to shared, in config.yaml.';

  /// en: '{name} can't run on this machine with its isolation and runtime. Change them in its settings.'
  String cannotRun({required Object name}) =>
      '${name} can\'t run on this machine with its isolation and runtime. Change them in its settings.';
}

// Path: tasks.running
class Translations$tasks$running$en {
  Translations$tasks$running$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Running · started {time}'
  String since({required Object time}) => 'Running · started ${time}';

  /// en: '{used} of {all} retries used'
  String retries({required Object used, required Object all}) => '${used} of ${all} retries used';

  /// en: 'Output shows the newest 500 lines. The full log is saved when the run ends.'
  String get note => 'Output shows the newest 500 lines. The full log is saved when the run ends.';
}

// Path: tasks.places
class Translations$tasks$places$en {
  Translations$tasks$places$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'VM'
  String get vm => 'VM';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Sandboxed'
  String get sandboxed => 'Sandboxed';

  /// en: 'Sandbox user'
  String get sandboxUser => 'Sandbox user';

  /// en: 'Sandbox (you)'
  String get sandboxYou => 'Sandbox (you)';

  /// en: 'Unisolated'
  String get unisolated => 'Unisolated';

  /// en: 'Can't run'
  String get unavailable => 'Can\'t run';
}

// Path: tasks.states
class Translations$tasks$states$en {
  Translations$tasks$states$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'never run'
  String get neverRun => 'never run';

  /// en: 'running'
  String get running => 'running';

  /// en: 'succeeded'
  String get succeeded => 'succeeded';

  /// en: 'failed'
  String get failed => 'failed';

  /// en: 'timed out'
  String get timedOut => 'timed out';

  /// en: 'cancelled'
  String get cancelled => 'cancelled';

  /// en: 'skipped'
  String get skipped => 'skipped';

  /// en: 'missed'
  String get missed => 'missed';
}

// Path: tasks.triggers
class Translations$tasks$triggers$en {
  Translations$tasks$triggers$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'schedule'
  String get schedule => 'schedule';

  /// en: 'manual'
  String get manual => 'manual';

  /// en: 'missed → run once'
  String get catchUp => 'missed → run once';

  /// en: 'check'
  String get check => 'check';
}

// Path: tasks.reasons
class Translations$tasks$reasons$en {
  Translations$tasks$reasons$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'exited with code {code}'
  String exited({required Object code}) => 'exited with code ${code}';

  /// en: 'exceeded the {limit} timeout and was stopped'
  String timedOut({required Object limit}) => 'exceeded the ${limit} timeout and was stopped';

  /// en: 'interrupted: the process running it ended'
  String get interrupted => 'interrupted: the process running it ended';

  /// en: 'skipped: an earlier run is still going (concurrency: forbid)'
  String get overlapped => 'skipped: an earlier run is still going (concurrency: forbid)';

  /// en: 'skipped: the queue of waiting runs is full'
  String get queueFull => 'skipped: the queue of waiting runs is full';

  /// en: '(one) {missed {n} scheduled run since {time} while kinhin was not running} (other) {missed {n} scheduled runs since {time} while kinhin was not running}'
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
        n,
        one: 'missed ${n} scheduled run since ${time} while kinhin was not running',
        other: 'missed ${n} scheduled runs since ${time} while kinhin was not running',
      );
}

// Path: tasks.schedule
class Translations$tasks$schedule$en {
  Translations$tasks$schedule$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Run by hand'
  String get byHand => 'Run by hand';

  /// en: 'Every {time}'
  String every({required Object time}) => 'Every ${time}';

  /// en: '{schedule} · {zone}'
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';

  /// en: 'Every hour'
  String get hourly => 'Every hour';

  /// en: 'Every day at {time}'
  String daily({required Object time}) => 'Every day at ${time}';

  /// en: 'Weekdays at {time}'
  String weekdays({required Object time}) => 'Weekdays at ${time}';

  /// en: 'First of the month at {time}'
  String monthly({required Object time}) => 'First of the month at ${time}';

  late final Translations$tasks$schedule$days$en days = Translations$tasks$schedule$days$en.internal(_root);
}

// Path: tasks.time
class Translations$tasks$time$en {
  Translations$tasks$time$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'now'
  String get now => 'now';

  /// en: 'in {n} min'
  String inMinutes({required Object n}) => 'in ${n} min';

  /// en: 'in {n} h'
  String inHours({required Object n}) => 'in ${n} h';

  /// en: '(one) {in {n} day} (other) {in {n} days}'
  String inDays({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n, one: 'in ${n} day', other: 'in ${n} days');

  /// en: 'Today {time}'
  String today({required Object time}) => 'Today ${time}';

  /// en: 'Yesterday {time}'
  String yesterday({required Object time}) => 'Yesterday ${time}';

  /// en: '{day} {time}'
  String dayAt({required Object day, required Object time}) => '${day} ${time}';

  /// en: '{s} s'
  String seconds({required Object s}) => '${s} s';

  /// en: '{m} min'
  String minutes({required Object m}) => '${m} min';

  /// en: '{m} min {s} s'
  String minutesSeconds({required Object m, required Object s}) => '${m} min ${s} s';

  /// en: '{h} h'
  String hours({required Object h}) => '${h} h';

  /// en: '{h} h {m} min'
  String hoursMinutes({required Object h, required Object m}) => '${h} h ${m} min';
}

// Path: tasks.bytes
class Translations$tasks$bytes$en {
  Translations$tasks$bytes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{n} B'
  String b({required Object n}) => '${n} B';

  /// en: '{n} KB'
  String kb({required Object n}) => '${n} KB';

  /// en: '{n} MB'
  String mb({required Object n}) => '${n} MB';

  /// en: '{n} GB'
  String gb({required Object n}) => '${n} GB';
}

// Path: tasks.overlap
class Translations$tasks$overlap$en {
  Translations$tasks$overlap$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Skip the new run'
  String get skip => 'Skip the new run';

  /// en: 'Queue the new run'
  String get queue => 'Queue the new run';

  /// en: 'Run both'
  String get both => 'Run both';
}

// Path: tasks.whenMissed
class Translations$tasks$whenMissed$en {
  Translations$tasks$whenMissed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Skip it'
  String get skip => 'Skip it';

  /// en: 'Run once on wake'
  String get runOnce => 'Run once on wake';
}

// Path: tasks.check
class Translations$tasks$check$en {
  Translations$tasks$check$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Check'
  String get title => 'Check';

  /// en: 'Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.'
  String get subtitle =>
      'Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.';

  /// en: 'Check'
  String get button => 'Check';

  /// en: 'Checking on the runner…'
  String get running => 'Checking on the runner…';

  /// en: 'Not checked yet. A check starts the task's VM, container or sandbox once and runs the command as written.'
  String get never =>
      'Not checked yet. A check starts the task\'s VM, container or sandbox once and runs the command as written.';

  /// en: 'The check did not work: {reason}'
  String failed({required Object reason}) => 'The check did not work: ${reason}';

  /// en: 'found'
  String get found => 'found';

  /// en: 'found · {version}'
  String foundVersion({required Object version}) => 'found · ${version}';

  /// en: 'missing'
  String get missing => 'missing';

  /// en: 'unknown'
  String get unknown => 'unknown';

  late final Translations$tasks$check$summary$en summary = Translations$tasks$check$summary$en.internal(_root);
}

// Path: tasks.history
class Translations$tasks$history$en {
  Translations$tasks$history$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Run history'
  String get title => 'Run history';

  /// en: 'The last 50 runs, with their logs and artifacts.'
  String get subtitle => 'The last 50 runs, with their logs and artifacts.';

  /// en: 'No runs yet.'
  String get none => 'No runs yet.';

  /// en: 'Started'
  String get started => 'Started';

  /// en: 'Trigger'
  String get trigger => 'Trigger';

  /// en: 'Duration'
  String get duration => 'Duration';

  /// en: 'Exit'
  String get exit => 'Exit';

  /// en: 'Result'
  String get result => 'Result';

  /// en: '{trigger} · {duration} · {exit}'
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';

  /// en: 'exit {code}'
  String exitCode({required Object code}) => 'exit ${code}';

  /// en: 'timeout'
  String get timeout => 'timeout';
}

// Path: tasks.log
class Translations$tasks$log$en {
  Translations$tasks$log$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Log'
  String get title => 'Log';

  /// en: 'live'
  String get live => 'live';

  /// en: 'finished'
  String get finished => 'finished';

  /// en: 'No output.'
  String get none => 'No output.';

  /// en: 'Output shows the newest 500 lines.'
  String get newest => 'Output shows the newest 500 lines.';
}

// Path: tasks.artifacts
class Translations$tasks$artifacts$en {
  Translations$tasks$artifacts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Artifacts'
  String get title => 'Artifacts';

  /// en: 'Copied out before the run's folder was deleted.'
  String get subtitle => 'Copied out before the run\'s folder was deleted.';
}

// Path: tasks.settings
class Translations$tasks$settings$en {
  Translations$tasks$settings$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Settings'
  String get title => 'Settings';

  /// en: 'Changes apply to the next run.'
  String get subtitle => 'Changes apply to the next run.';

  /// en: 'Schedule'
  String get schedule => 'Schedule';

  /// en: 'Command'
  String get command => 'Command';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'When a run overlaps'
  String get overlap => 'When a run overlaps';

  /// en: 'When missed'
  String get missed => 'When missed';

  /// en: 'Timeout'
  String get timeout => 'Timeout';

  /// en: 'Network'
  String get network => 'Network';

  /// en: 'No network'
  String get noNetwork => 'No network';

  /// en: 'Keep artifacts'
  String get artifacts => 'Keep artifacts';

  /// en: 'Environment'
  String get environment => 'Environment';

  /// en: 'Secret {name}'
  String secret({required Object name}) => 'Secret ${name}';

  /// en: 'Also an env var'
  String get alsoEnv => 'Also an env var';

  /// en: 'stored'
  String get stored => 'stored';

  /// en: 'missing'
  String get missing => 'missing';

  /// en: '{env} · {state}'
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
}

// Path: tasks.isolationDetail
class Translations$tasks$isolationDetail$en {
  Translations$tasks$isolationDetail$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'A fresh Tart VM per run, deleted afterwards'
  String get vm => 'A fresh Tart VM per run, deleted afterwards';

  /// en: 'A fresh Apple container per run, deleted afterwards'
  String get container => 'A fresh Apple container per run, deleted afterwards';

  /// en: 'A fresh Docker container per run, deleted afterwards · shares its kernel'
  String get docker => 'A fresh Docker container per run, deleted afterwards · shares its kernel';

  /// en: 'Profile: {profile} · runs as a separate sandbox user'
  String sandboxUser({required Object profile}) => 'Profile: ${profile} · runs as a separate sandbox user';

  /// en: 'Profile: {profile} · runs as you, so it can read your other processes'
  String sandboxYou({required Object profile}) =>
      'Profile: ${profile} · runs as you, so it can read your other processes';
}

// Path: tasks.failures
class Translations$tasks$failures$en {
  Translations$tasks$failures$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Couldn't run {name}'
  String run({required Object name}) => 'Couldn\'t run ${name}';

  /// en: 'Couldn't cancel the run'
  String get cancel => 'Couldn\'t cancel the run';

  /// en: 'Couldn't change {name}'
  String enabled({required Object name}) => 'Couldn\'t change ${name}';

  /// en: 'Couldn't run the command'
  String get command => 'Couldn\'t run the command';
}

// Path: tasks.form
class Translations$tasks$form$en {
  Translations$tasks$form$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'New task'
  String get newTitle => 'New task';

  /// en: 'Edit {name}'
  String editTitle({required Object name}) => 'Edit ${name}';

  /// en: 'Add Task'
  String get add => 'Add Task';

  late final Translations$tasks$form$source$en source = Translations$tasks$form$source$en.internal(_root);

  /// en: 'Task'
  String get task => 'Task';

  /// en: 'Name'
  String get name => 'Name';

  /// en: 'Command or script'
  String get command => 'Command or script';

  /// en: 'Schedule'
  String get schedule => 'Schedule';

  /// en: 'Every…'
  String get everyInterval => 'Every…';

  /// en: 'Cron expression'
  String get cronExpression => 'Cron expression';

  /// en: 'By hand'
  String get byHand => 'By hand';

  /// en: 'Time zone'
  String get timeZone => 'Time zone';

  /// en: 'Interval (for example 30m or 6h)'
  String get interval => 'Interval (for example 30m or 6h)';

  /// en: 'Next: {times}'
  String next({required Object times}) => 'Next: ${times}';

  /// en: 'If the previous run is still going'
  String get overlap => 'If the previous run is still going';

  /// en: 'Skip'
  String get overlapSkip => 'Skip';

  /// en: 'Queue'
  String get overlapQueue => 'Queue';

  /// en: 'Allow overlap'
  String get overlapAllow => 'Allow overlap';

  /// en: 'If the Mac was asleep at the time'
  String get missedMac => 'If the Mac was asleep at the time';

  /// en: 'If this machine was asleep at the time'
  String get missed => 'If this machine was asleep at the time';

  /// en: 'Timeout (min)'
  String get timeout => 'Timeout (min)';

  /// en: 'Retries'
  String get retries => 'Retries';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'None'
  String get modeNone => 'None';

  /// en: 'None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.'
  String get noneWarning =>
      'None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.';

  /// en: 'None runs as your user with full access. Choose another isolation unless this task needs your own files.'
  String get noneWarningOther =>
      'None runs as your user with full access. Choose another isolation unless this task needs your own files.';

  /// en: 'I understand this task is not isolated'
  String get consent => 'I understand this task is not isolated';

  /// en: 'Runtime'
  String get runtime => 'Runtime';

  /// en: 'Tart VM'
  String get tart => 'Tart VM';

  /// en: 'Container'
  String get container => 'Container';

  /// en: 'Image (optional)'
  String get image => 'Image (optional)';

  /// en: 'A fresh Tart VM or Apple container per run, deleted afterwards. The image must be one `kinhin image prepare` built, and it must already have the tools the check lists.'
  String get vmHelp =>
      'A fresh Tart VM or Apple container per run, deleted afterwards. The image must be one `kinhin image prepare` built, and it must already have the tools the check lists.';

  /// en: 'A fresh, locked-down Docker container per run, deleted afterwards. It is weaker than a VM: it shares one Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools the check lists. Leave the image empty to use the one your Docker runners use.'
  String get dockerHelp =>
      'A fresh, locked-down Docker container per run, deleted afterwards. It is weaker than a VM: it shares one Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools the check lists. Leave the image empty to use the one your Docker runners use.';

  /// en: 'Profile'
  String get profile => 'Profile';

  /// en: 'Generic'
  String get generic => 'Generic';

  /// en: 'Node'
  String get node => 'Node';

  /// en: 'Xcode'
  String get xcode => 'Xcode';

  /// en: 'Network hosts (optional)'
  String get network => 'Network hosts (optional)';

  /// en: 'Inspect HTTPS'
  String get inspect => 'Inspect HTTPS';

  /// en: 'The sandbox decrypts HTTPS to these hosts and refuses a request meant for another site. Programs that pin certificates stop working.'
  String get inspectHelp =>
      'The sandbox decrypts HTTPS to these hosts and refuses a request meant for another site. Programs that pin certificates stop working.';

  /// en: 'Inspect HTTPS needs a network host.'
  String get inspectNeedsHost => 'Inspect HTTPS needs a network host.';

  /// en: 'Runs as a separate sandbox user, not as you, so it can't read your processes. No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts. To run it as you instead, set `isolation: shared` in config.yaml.'
  String get sandboxUserHelp =>
      'Runs as a separate sandbox user, not as you, so it can\'t read your processes. No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts. To run it as you instead, set `isolation: shared` in config.yaml.';

  /// en: 'Runs in the sandbox as you, so it can read your other processes. It has no network unless hosts are listed here.'
  String get sandboxYouHelp =>
      'Runs in the sandbox as you, so it can read your other processes. It has no network unless hosts are listed here.';

  /// en: 'Environment'
  String get environment => 'Environment';

  /// en: 'Plain variables. Values are stored as text in config.yaml.'
  String get environmentHelp => 'Plain variables. Values are stored as text in config.yaml.';

  /// en: 'Value'
  String get value => 'Value';

  /// en: 'Add variable'
  String get addVariable => 'Add variable';

  /// en: 'Remove variable'
  String get removeVariable => 'Remove variable';

  /// en: 'Secrets'
  String get secrets => 'Secrets';

  /// en: 'Values go to the Keychain, never to a file.'
  String get secretsHelp => 'Values go to the Keychain, never to a file.';

  /// en: 'The daemon keeps the values in its own secret file, never in config.yaml.'
  String get secretsHelpOther => 'The daemon keeps the values in its own secret file, never in config.yaml.';

  /// en: 'Keychain item'
  String get item => 'Keychain item';

  /// en: 'Secret name'
  String get itemOther => 'Secret name';

  /// en: 'Paste value'
  String get pasteValue => 'Paste value';

  /// en: 'Add secret'
  String get addSecret => 'Add secret';

  /// en: 'Remove secret'
  String get removeSecret => 'Remove secret';

  /// en: 'Also set as an environment variable'
  String get secretEnv => 'Also set as an environment variable';

  /// en: 'A Docker task gets its secrets as files only. For Env, choose VM or Sandboxed.'
  String get secretEnvDocker => 'A Docker task gets its secrets as files only. For Env, choose VM or Sandboxed.';

  /// en: 'Env needs Isolation VM or Sandboxed (isolation strict). Under None, another job of your user can read the environment.'
  String get secretEnvNone =>
      'Env needs Isolation VM or Sandboxed (isolation strict). Under None, another job of your user can read the environment.';

  /// en: 'Only isolation strict can also set secrets as environment variables. Otherwise another job of your user could read them.'
  String get secretEnvOther =>
      'Only isolation strict can also set secrets as environment variables. Otherwise another job of your user could read them.';

  /// en: 'Runs the task once on its runner, with a probe for each tool it needs.'
  String get checkSubtitle => 'Runs the task once on its runner, with a probe for each tool it needs.';

  /// en: 'Not checked yet. A check is a real run, so it can have side effects.'
  String get checkNever => 'Not checked yet. A check is a real run, so it can have side effects.';

  late final Translations$tasks$form$problems$en problems = Translations$tasks$form$problems$en.internal(_root);
}

// Path: tasks.command
class Translations$tasks$command$en {
  Translations$tasks$command$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Run a Command'
  String get title => 'Run a Command';

  /// en: 'Runs once, in a fresh sandbox. Nothing is scheduled.'
  String get subtitle => 'Runs once, in a fresh sandbox. Nothing is scheduled.';

  /// en: 'Command'
  String get command => 'Command';

  /// en: 'Isolation'
  String get isolation => 'Isolation';

  /// en: 'Timeout'
  String get timeout => 'Timeout';

  /// en: 'Run'
  String get run => 'Run';
}

// Path: tasks.schedule.days
class Translations$tasks$schedule$days$en {
  Translations$tasks$schedule$days$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sundays at {time}'
  String sunday({required Object time}) => 'Sundays at ${time}';

  /// en: 'Mondays at {time}'
  String monday({required Object time}) => 'Mondays at ${time}';

  /// en: 'Tuesdays at {time}'
  String tuesday({required Object time}) => 'Tuesdays at ${time}';

  /// en: 'Wednesdays at {time}'
  String wednesday({required Object time}) => 'Wednesdays at ${time}';

  /// en: 'Thursdays at {time}'
  String thursday({required Object time}) => 'Thursdays at ${time}';

  /// en: 'Fridays at {time}'
  String friday({required Object time}) => 'Fridays at ${time}';

  /// en: 'Saturdays at {time}'
  String saturday({required Object time}) => 'Saturdays at ${time}';
}

// Path: tasks.check.summary
class Translations$tasks$check$summary$en {
  Translations$tasks$check$summary$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'missing {tools}'
  String missing({required Object tools}) => 'missing ${tools}';

  /// en: '(one) {{n} tool not probed} (other) {{n} tools not probed}'
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} tool not probed',
    other: '${n} tools not probed',
  );

  /// en: 'no tools named'
  String get noTools => 'no tools named';

  /// en: '1 tool found'
  String get oneFound => '1 tool found';

  /// en: '(one) {all {n} tools found} (other) {all {n} tools found}'
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'all ${n} tools found',
    other: 'all ${n} tools found',
  );

  /// en: 'the run succeeded'
  String get succeeded => 'the run succeeded';

  /// en: 'the run failed (exit {code})'
  String failed({required Object code}) => 'the run failed (exit ${code})';

  /// en: 'the run timed out'
  String get timedOut => 'the run timed out';

  /// en: 'the run was cancelled'
  String get cancelled => 'the run was cancelled';

  /// en: 'the run was skipped'
  String get skipped => 'the run was skipped';

  /// en: 'the run is still going'
  String get running => 'the run is still going';

  /// en: 'the run was missed'
  String get missed => 'the run was missed';

  /// en: '{tools} · {run}'
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
}

// Path: tasks.form.source
class Translations$tasks$form$source$en {
  Translations$tasks$form$source$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'From the source'
  String get title => 'From the source';

  /// en: 'Choose a File or Folder…'
  String get choose => 'Choose a File or Folder…';

  /// en: 'Choose a File…'
  String get file => 'Choose a File…';

  /// en: 'Choose a Folder…'
  String get folder => 'Choose a Folder…';

  /// en: 'kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.'
  String get help =>
      'kinhin reads the folder\'s manifests, or the script\'s shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.';

  /// en: 'kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner sees no folder of this machine, so a script is copied into the task.'
  String get helpOther =>
      'kinhin reads the folder\'s manifests, or the script\'s shebang and commands, and fills the task in. A runner sees no folder of this machine, so a script is copied into the task.';

  /// en: 'Reading the source…'
  String get reading => 'Reading the source…';

  /// en: 'Language'
  String get language => 'Language';

  /// en: 'detected'
  String get detected => 'detected';

  /// en: 'the script calls {command}'
  String called({required Object command}) => 'the script calls ${command}';

  /// en: '{spec} · {source}'
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';

  /// en: 'No tool was detected; the command below is a starting point.'
  String get noTools => 'No tool was detected; the command below is a starting point.';
}

// Path: tasks.form.problems
class Translations$tasks$form$problems$en {
  Translations$tasks$form$problems$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Enter a name.'
  String get noName => 'Enter a name.';

  /// en: 'Enter a command or script.'
  String get noCommand => 'Enter a command or script.';

  /// en: 'Each environment variable needs a name.'
  String get envWithoutName => 'Each environment variable needs a name.';

  /// en: 'Each secret needs a name.'
  String get secretWithoutName => 'Each secret needs a name.';

  /// en: 'Confirm that this task is not isolated.'
  String get noConsent => 'Confirm that this task is not isolated.';
}
