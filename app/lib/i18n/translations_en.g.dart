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
  late final Translations$pipeline$en pipeline = Translations$pipeline$en.internal(_root);
  late final Translations$tools$en tools = Translations$tools$en.internal(_root);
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

  /// en: 'background daemon'
  String get daemonBadge => 'background daemon';

  late final Translations$fleet$eta$en eta = Translations$fleet$eta$en.internal(_root);
}

// Path: pipeline
class Translations$pipeline$en {
  Translations$pipeline$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Pipeline'
  String get title => 'Pipeline';

  /// en: '{forge} · {title}'
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';

  /// en: '{job} — {repo}'
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';

  /// en: '{job} — steps'
  String stepsHeading({required Object job}) => '${job} — steps';

  /// en: '{m}m {s}s'
  String minutes({required Object m, required Object s}) => '${m}m ${s}s';

  /// en: '≈ {time} left'
  String timeLeft({required Object time}) => '≈ ${time} left';

  late final Translations$pipeline$states$en states = Translations$pipeline$states$en.internal(_root);

  /// en: 'pending'
  String get waiting => 'pending';

  /// en: 'Running for {time}'
  String runningFor({required Object time}) => 'Running for ${time}';

  /// en: 'finished just now'
  String get finishedNow => 'finished just now';

  /// en: 'finished {time} ago'
  String finishedAgo({required Object time}) => 'finished ${time} ago';

  /// en: 'this VM'
  String get thisVm => 'this VM';

  /// en: 'Runner {name}'
  String runner({required Object name}) => 'Runner ${name}';

  /// en: 'Loading…'
  String get loading => 'Loading…';

  /// en: 'No job is running on this VM.'
  String get none => 'No job is running on this VM.';

  /// en: 'This job has finished; showing its last known state.'
  String get ended => 'This job has finished; showing its last known state.';

  /// en: '{forge} reports jobs, not individual steps.'
  String jobsOnly({required Object forge}) => '${forge} reports jobs, not individual steps.';

  /// en: '{forge} exposes no steps for this job.'
  String noSteps({required Object forge}) => '${forge} exposes no steps for this job.';

  /// en: 'Steps are loaded from the forge. Open in browser for the full log.'
  String get stepsNote => 'Steps are loaded from the forge. Open in browser for the full log.';

  /// en: 'Whole job output'
  String get wholeJob => 'Whole job output';

  /// en: 'live'
  String get live => 'live';

  /// en: 'Loading output…'
  String get loadingOutput => 'Loading output…';

  /// en: 'Not started yet.'
  String get notStarted => 'Not started yet.';

  /// en: '{forge} has no output for this job (yet).'
  String noJobOutput({required Object forge}) => '${forge} has no output for this job (yet).';

  /// en: '{forge} has no output for this step (yet).'
  String noStepOutput({required Object forge}) => '${forge} has no output for this step (yet).';

  /// en: 'No output yet.'
  String get noOutput => 'No output yet.';

  /// en: 'Showing only the most recent output.'
  String get truncated => 'Showing only the most recent output.';

  /// en: 'All jobs'
  String get allJobs => 'All jobs';

  /// en: 'Steps'
  String get steps => 'Steps';

  /// en: 'Open in browser'
  String get openInBrowser => 'Open in browser';

  /// en: 'Couldn't open the browser'
  String get openFailed => 'Couldn\'t open the browser';
}

// Path: tools
class Translations$tools$en {
  Translations$tools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$tools$workflow$en workflow = Translations$tools$workflow$en.internal(_root);
  late final Translations$tools$video$en video = Translations$tools$video$en.internal(_root);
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

  /// en: 'Pipeline'
  String get pipeline => 'Pipeline';

  /// en: 'View job'
  String get viewJob => 'View job';

  /// en: 'Requeue'
  String get requeue => 'Requeue';

  /// en: 'Skip'
  String get skip => 'Skip';

  /// en: 'Move up'
  String get moveUp => 'Move up';

  /// en: 'Move down'
  String get moveDown => 'Move down';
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

  /// en: 'Couldn't requeue the queued jobs'
  String get requeue => 'Couldn\'t requeue the queued jobs';

  /// en: 'Couldn't skip the queued jobs'
  String get skip => 'Couldn\'t skip the queued jobs';
}

// Path: fleet.notes
class Translations$fleet$notes$en {
  Translations$fleet$notes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Checking the fleet…'
  String get checking => 'Checking the fleet…';

  /// en: 'Fleet is stopped. Start it to pick up queued jobs.'
  String get stopped => 'Fleet is stopped. Start it to pick up queued jobs.';

  /// en: 'Auto-resume is on — the fleet releases itself when the queue is empty.'
  String get autoResume => 'Auto-resume is on — the fleet releases itself when the queue is empty.';

  /// en: 'Starting the fleet… (controls disabled)'
  String get starting => 'Starting the fleet… (controls disabled)';

  /// en: 'Stopping the fleet… (controls disabled)'
  String get stopping => 'Stopping the fleet… (controls disabled)';

  /// en: 'This build of kinhin can't install the background daemon. Run `kinhin daemon` in Terminal to start it.'
  String get startDaemon =>
      'This build of kinhin can\'t install the background daemon. Run `kinhin daemon` in Terminal to start it.';

  /// en: 'Your config change was saved but couldn't be applied: {reason}. The fleet is still using the previous config.'
  String configProblem({required Object reason}) =>
      'Your config change was saved but couldn\'t be applied: ${reason}. The fleet is still using the previous config.';

  /// en: 'The background daemon runs {daemon}, this app is {app}.'
  String daemonDiffers({required Object daemon, required Object app}) =>
      'The background daemon runs ${daemon}, this app is ${app}.';

  /// en: 'Run `kinhin daemon install` in Terminal to run this app's version.'
  String get updateDaemon => 'Run `kinhin daemon install` in Terminal to run this app\'s version.';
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

  /// en: '{summary} · unisolated'
  String unisolated({required Object summary}) => '${summary} · unisolated';

  late final Translations$fleet$lane$hostWarning$en hostWarning = Translations$fleet$lane$hostWarning$en.internal(
    _root,
  );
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

  /// en: 'No forges attached — queue will always be empty.'
  String get noForges => 'No forges attached — queue will always be empty.';

  /// en: 'Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.'
  String get pinnedNote =>
      'Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.';

  /// en: 'Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes.'
  String get dragNote =>
      'Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes.';

  /// en: 'Move {name}'
  String move({required Object name}) => 'Move ${name}';
}

// Path: fleet.eta
class Translations$fleet$eta$en {
  Translations$fleet$eta$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queue ETA'
  String get title => 'Queue ETA';

  /// en: '(one) {From {n} finished job} (other) {From {n} finished jobs}'
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'From ${n} finished job',
    other: 'From ${n} finished jobs',
  );

  /// en: '(one) {last {n} day} (other) {last {n} days}'
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'last ${n} day',
    other: 'last ${n} days',
  );

  /// en: 'Building samples'
  String get building => 'Building samples';

  /// en: 'Store empty'
  String get empty => 'Store empty';

  /// en: 'Off'
  String get off => 'Off';

  /// en: '(one) {≈ {time} to clear {n} queued job} (other) {≈ {time} to clear {n} queued jobs}'
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
        n,
        one: '≈ ${time} to clear ${n} queued job',
        other: '≈ ${time} to clear ${n} queued jobs',
      );

  /// en: 'Queue is empty — nothing to clear'
  String get nothingToClear => 'Queue is empty — nothing to clear';

  /// en: 'No estimate — a queued job has nowhere to run'
  String get blocked => 'No estimate — a queued job has nowhere to run';

  /// en: 'Mean {mean} · median {median}'
  String typical({required Object mean, required Object median}) => 'Mean ${mean} · median ${median}';

  /// en: '{n} of {needed} finished jobs recorded'
  String recorded({required Object n, required Object needed}) => '${n} of ${needed} finished jobs recorded';

  /// en: 'The estimate appears once {needed} finished jobs are recorded.'
  String buildingHint({required Object needed}) => 'The estimate appears once ${needed} finished jobs are recorded.';

  /// en: 'No finished jobs recorded yet. Timings appear as jobs finish.'
  String get emptyHint => 'No finished jobs recorded yet. Timings appear as jobs finish.';

  /// en: 'Set eta.enabled: true in config.yaml to record finished-job timings.'
  String get offHint => 'Set eta.enabled: true in config.yaml to record finished-job timings.';

  late final Translations$fleet$eta$confidence$en confidence = Translations$fleet$eta$confidence$en.internal(_root);
  late final Translations$fleet$eta$help$en help = Translations$fleet$eta$help$en.internal(_root);
}

// Path: pipeline.states
class Translations$pipeline$states$en {
  Translations$pipeline$states$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Queued'
  String get pending => 'Queued';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Succeeded'
  String get succeeded => 'Succeeded';

  /// en: 'Failed'
  String get failed => 'Failed';

  /// en: 'Skipped'
  String get skipped => 'Skipped';

  /// en: 'Cancelled'
  String get cancelled => 'Cancelled';
}

// Path: tools.workflow
class Translations$tools$workflow$en {
  Translations$tools$workflow$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Test a workflow'
  String get title => 'Test a workflow';

  /// en: 'Run a workflow file locally before pushing'
  String get subtitle => 'Run a workflow file locally before pushing';

  /// en: 'Choose Workflow File…'
  String get choose => 'Choose Workflow File…';

  /// en: 'Workflow'
  String get name => 'Workflow';

  /// en: 'Job'
  String get job => 'Job';

  /// en: 'Workflow job'
  String get jobLabel => 'Workflow job';

  /// en: 'All jobs'
  String get allJobs => 'All jobs';

  /// en: 'No jobs to run'
  String get noJobs => 'No jobs to run';

  /// en: 'Run Workflow'
  String get run => 'Run Workflow';

  /// en: 'Run again'
  String get runAgain => 'Run again';

  /// en: 'Done'
  String get done => 'Done';

  /// en: 'pending'
  String get pending => 'pending';

  /// en: 'running'
  String get running => 'running';

  /// en: 'partial — {n} skipped as unsupported'
  String partial({required Object n}) => 'partial — ${n} skipped as unsupported';

  /// en: '{n} failed'
  String failedJobs({required Object n}) => '${n} failed';
}

// Path: tools.video
class Translations$tools$video$en {
  Translations$tools$video$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Make a video'
  String get title => 'Make a video';

  /// en: 'Launch videos built in a container'
  String get subtitle => 'Launch videos built in a container';

  /// en: 'Choose Repository…'
  String get chooseRepository => 'Choose Repository…';

  /// en: 'Change Repository…'
  String get changeRepository => 'Change Repository…';

  /// en: 'Pick the repository whose .kinhin/videos/ folder holds your videos.'
  String get repositoryHint => 'Pick the repository whose .kinhin/videos/ folder holds your videos.';

  /// en: 'Video'
  String get video => 'Video';

  /// en: 'No videos here yet. Create one below.'
  String get none => 'No videos here yet. Create one below.';

  /// en: 'New video name (default: launch)'
  String get newName => 'New video name (default: launch)';

  /// en: 'New Video'
  String get create => 'New Video';

  /// en: 'Couldn't create the video'
  String get createFailed => 'Couldn\'t create the video';

  /// en: 'Couldn't read the videos'
  String get openFailed => 'Couldn\'t read the videos';

  /// en: 'Couldn't start the build'
  String get buildFailed => 'Couldn\'t start the build';

  /// en: 'Fast preview'
  String get fast => 'Fast preview';

  /// en: 'Build'
  String get build => 'Build';

  late final Translations$tools$video$showWhenDone$en showWhenDone = Translations$tools$video$showWhenDone$en.internal(
    _root,
  );
  late final Translations$tools$video$show$en show = Translations$tools$video$show$en.internal(_root);

  /// en: 'Couldn't open the folder'
  String get showFailed => 'Couldn\'t open the folder';

  /// en: 'Builds run in a container (Apple container or Docker); the first build downloads the video image.'
  String get imageNote =>
      'Builds run in a container (Apple container or Docker); the first build downloads the video image.';

  /// en: 'Make Video'
  String get make => 'Make Video';

  /// en: 'Music'
  String get music => 'Music';

  /// en: 'Search free music (CC0 and public domain)'
  String get searchHint => 'Search free music (CC0 and public domain)';

  /// en: 'Search'
  String get search => 'Search';

  /// en: 'Add to video'
  String get addToVideo => 'Add to video';

  /// en: 'built in'
  String get builtIn => 'built in';

  /// en: 'Added “{title}” to {video}.'
  String added({required Object title, required Object video}) => 'Added “${title}” to ${video}.';

  /// en: 'Saved “{title}”. Add this to the video's config: {lines}'
  String saved({required Object title, required Object lines}) =>
      'Saved “${title}”. Add this to the video\'s config:\n${lines}';

  /// en: 'Licenses are as declared by the source. You are responsible for how you use a track.'
  String get license => 'Licenses are as declared by the source. You are responsible for how you use a track.';
}

// Path: fleet.lane.hostWarning
class Translations$fleet$lane$hostWarning$en {
  Translations$fleet$lane$hostWarning$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'These run unisolated on this Mac. Open Isolation for details.'
  String get mac => 'These run unisolated on this Mac. Open Isolation for details.';

  /// en: 'These run unisolated on this machine. Open Isolation for details.'
  String get other => 'These run unisolated on this machine. Open Isolation for details.';
}

// Path: fleet.eta.confidence
class Translations$fleet$eta$confidence$en {
  Translations$fleet$eta$confidence$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Low confidence'
  String get low => 'Low confidence';

  /// en: 'Medium confidence'
  String get medium => 'Medium confidence';

  /// en: 'High confidence'
  String get high => 'High confidence';
}

// Path: fleet.eta.help
class Translations$fleet$eta$help$en {
  Translations$fleet$eta$help$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'How Queue ETA works'
  String get title => 'How Queue ETA works';

  /// en: 'Kinhin records how long finished jobs and their steps take.'
  String get recording => 'Kinhin records how long finished jobs and their steps take.';

  /// en: 'Queue ETA uses the mean of successful samples in the lookback window, grouped by runtime when enough samples exist, and subtracts time already spent by running jobs.'
  String get mean =>
      'Queue ETA uses the mean of successful samples in the lookback window, grouped by runtime when enough samples exist, and subtracts time already spent by running jobs.';

  /// en: 'Each queued job is placed in the next free job slot for its runtime. Each running job and step shows the time left from its typical duration.'
  String get slots =>
      'Each queued job is placed in the next free job slot for its runtime. Each running job and step shows the time left from its typical duration.';

  /// en: 'Step estimates match finished steps by name, preferring the job's runtime.'
  String get steps => 'Step estimates match finished steps by name, preferring the job\'s runtime.';

  /// en: 'Failed, cancelled, timed-out and skipped jobs do not count as samples.'
  String get excluded => 'Failed, cancelled, timed-out and skipped jobs do not count as samples.';

  /// en: 'Confidence reflects sample spread, recency and runtime coverage.'
  String get confidence => 'Confidence reflects sample spread, recency and runtime coverage.';
}

// Path: tools.video.showWhenDone
class Translations$tools$video$showWhenDone$en {
  Translations$tools$video$showWhenDone$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Show in Finder when done'
  String get mac => 'Show in Finder when done';

  /// en: 'Open the folder when done'
  String get other => 'Open the folder when done';
}

// Path: tools.video.show
class Translations$tools$video$show$en {
  Translations$tools$video$show$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Show in Finder'
  String get mac => 'Show in Finder';

  /// en: 'Open Folder'
  String get other => 'Open Folder';
}
