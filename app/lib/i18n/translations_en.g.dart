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
  late final Translations$daemonStart$en daemonStart = Translations$daemonStart$en.internal(_root);
  late final Translations$jobs$en jobs = Translations$jobs$en.internal(_root);
  late final Translations$accounts$en accounts = Translations$accounts$en.internal(_root);
  late final Translations$diagnostics$en diagnostics = Translations$diagnostics$en.internal(_root);
  late final Translations$fleet$en fleet = Translations$fleet$en.internal(_root);
  late final Translations$intents$en intents = Translations$intents$en.internal(_root);
  late final Translations$isolation$en isolation = Translations$isolation$en.internal(_root);
  late final Translations$menu$en menu = Translations$menu$en.internal(_root);
  late final Translations$pipeline$en pipeline = Translations$pipeline$en.internal(_root);
  late final Translations$runtimesPage$en runtimesPage = Translations$runtimesPage$en.internal(_root);
  late final Translations$settings$en settings = Translations$settings$en.internal(_root);
  late final Translations$setup$en setup = Translations$setup$en.internal(_root);
  late final Translations$system$en system = Translations$system$en.internal(_root);
  late final Translations$tasks$en tasks = Translations$tasks$en.internal(_root);
  late final Translations$toolchains$en toolchains = Translations$toolchains$en.internal(_root);
  late final Translations$tools$en tools = Translations$tools$en.internal(_root);
  late final Translations$tray$en tray = Translations$tray$en.internal(_root);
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

  /// en: 'Show sidebar'
  String get showSidebar => 'Show sidebar';

  /// en: 'Hide sidebar'
  String get hideSidebar => 'Hide sidebar';

  /// en: 'Widen the window to show the sidebar'
  String get sidebarNeedsRoom => 'Widen the window to show the sidebar';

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

  /// en: 'Delete {name}'
  String deleteNamed({required Object name}) => 'Delete ${name}';

  /// en: '{action}: {name}'
  String about({required Object action, required Object name}) => '${action}: ${name}';

  /// en: 'Working'
  String get working => 'Working';

  /// en: 'Couldn't open it'
  String get openFailed => 'Couldn\'t open it';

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

  /// en: 'this build of kinhin has no command line tool in it'
  String get cliMissing => 'this build of kinhin has no command line tool in it';

  /// en: 'the command line tool in this app can't do that yet'
  String get cliTooOld => 'the command line tool in this app can\'t do that yet';

  /// en: 'it was cancelled'
  String get stopped => 'it was cancelled';
}

// Path: daemonStart
class Translations$daemonStart$en {
  Translations$daemonStart$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Start daemon'
  String get start => 'Start daemon';

  /// en: 'The background daemon is still starting. Reopen kinhin in a minute.'
  String get stillStarting => 'The background daemon is still starting. Reopen kinhin in a minute.';

  /// en: 'kinhin couldn't start its background daemon: {reason}'
  String failed({required Object reason}) => 'kinhin couldn\'t start its background daemon: ${reason}';

  /// en: 'it isn't answering'
  String get noAnswer => 'it isn\'t answering';

  /// en: 'kinhin couldn't start its background daemon: move kinhin to your Applications folder, then reopen it.'
  String get needsMove =>
      'kinhin couldn\'t start its background daemon: move kinhin to your Applications folder, then reopen it.';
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

  /// en: ' You can also run this in Terminal: {command}'
  String byHand({required Object command}) => '\nYou can also run this in Terminal: ${command}';

  /// en: ' You can also run this in a terminal: {command}'
  String byHandMachine({required Object command}) => '\nYou can also run this in a terminal: ${command}';

  /// en: 'Cancelled.'
  String get cancelled => 'Cancelled.';

  /// en: 'No news from it at the moment: {reason}'
  String lost({required Object reason}) => 'No news from it at the moment: ${reason}';

  /// en: 'Couldn't stop it'
  String get cancelFailed => 'Couldn\'t stop it';
}

// Path: accounts
class Translations$accounts$en {
  Translations$accounts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$accounts$subtitle$en subtitle = Translations$accounts$subtitle$en.internal(_root);

  /// en: 'config.yaml has a problem — {reason}. Fix it in Runtimes → Edit YAML.'
  String configProblem({required Object reason}) =>
      'config.yaml has a problem — ${reason}. Fix it in Runtimes → Edit YAML.';

  /// en: 'Open config'
  String get openConfig => 'Open config';

  late final Translations$accounts$picker$en picker = Translations$accounts$picker$en.internal(_root);
  late final Translations$accounts$status$en status = Translations$accounts$status$en.internal(_root);
  late final Translations$accounts$card$en card = Translations$accounts$card$en.internal(_root);
  late final Translations$accounts$scopeLabel$en scopeLabel = Translations$accounts$scopeLabel$en.internal(_root);
  late final Translations$accounts$scopeHint$en scopeHint = Translations$accounts$scopeHint$en.internal(_root);
  late final Translations$accounts$serverHint$en serverHint = Translations$accounts$serverHint$en.internal(_root);
  late final Translations$accounts$removal$en removal = Translations$accounts$removal$en.internal(_root);
  late final Translations$accounts$more$en more = Translations$accounts$more$en.internal(_root);
  late final Translations$accounts$needs$en needs = Translations$accounts$needs$en.internal(_root);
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
}

// Path: fleet
class Translations$fleet$en {
  Translations$fleet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$fleet$state$en state = Translations$fleet$state$en.internal(_root);
  late final Translations$fleet$actions$en actions = Translations$fleet$actions$en.internal(_root);
  late final Translations$fleet$actionNamed$en actionNamed = Translations$fleet$actionNamed$en.internal(_root);
  late final Translations$fleet$actionFailed$en actionFailed = Translations$fleet$actionFailed$en.internal(_root);
  late final Translations$fleet$notes$en notes = Translations$fleet$notes$en.internal(_root);
  late final Translations$fleet$reloadConfig$en reloadConfig = Translations$fleet$reloadConfig$en.internal(_root);
  late final Translations$fleet$stopFleet$en stopFleet = Translations$fleet$stopFleet$en.internal(_root);
  late final Translations$fleet$pauseFleet$en pauseFleet = Translations$fleet$pauseFleet$en.internal(_root);
  late final Translations$fleet$deleteInstance$en deleteInstance = Translations$fleet$deleteInstance$en.internal(_root);
  late final Translations$fleet$summary$en summary = Translations$fleet$summary$en.internal(_root);
  late final Translations$fleet$lane$en lane = Translations$fleet$lane$en.internal(_root);
  late final Translations$fleet$jobs$en jobs = Translations$fleet$jobs$en.internal(_root);
  late final Translations$fleet$queue$en queue = Translations$fleet$queue$en.internal(_root);

  /// en: 'background daemon'
  String get daemonBadge => 'background daemon';

  late final Translations$fleet$eta$en eta = Translations$fleet$eta$en.internal(_root);
}

// Path: intents
class Translations$intents$en {
  Translations$intents$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$intents$status$en status = Translations$intents$status$en.internal(_root);
  late final Translations$intents$pause$en pause = Translations$intents$pause$en.internal(_root);
  late final Translations$intents$resume$en resume = Translations$intents$resume$en.internal(_root);
  late final Translations$intents$start$en start = Translations$intents$start$en.internal(_root);
  late final Translations$intents$stop$en stop = Translations$intents$stop$en.internal(_root);
  late final Translations$intents$vm$en vm = Translations$intents$vm$en.internal(_root);
  late final Translations$intents$diagnosis$en diagnosis = Translations$intents$diagnosis$en.internal(_root);
  late final Translations$intents$autoResume$en autoResume = Translations$intents$autoResume$en.internal(_root);
  late final Translations$intents$doctor$en doctor = Translations$intents$doctor$en.internal(_root);
  late final Translations$intents$failed$en failed = Translations$intents$failed$en.internal(_root);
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

  /// en: 'Couldn't save the setting'
  String get saveFailed => 'Couldn\'t save the setting';

  /// en: 'The daemon can't say whether sandboxed tasks can run here, so nothing in this list counts as ready.'
  String get unchecked =>
      'The daemon can\'t say whether sandboxed tasks can run here, so nothing in this list counts as ready.';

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

// Path: menu
class Translations$menu$en {
  Translations$menu$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$menu$app$en app = Translations$menu$app$en.internal(_root);
  late final Translations$menu$edit$en edit = Translations$menu$edit$en.internal(_root);
  late final Translations$menu$window$en window = Translations$menu$window$en.internal(_root);
  late final Translations$menu$help$en help = Translations$menu$help$en.internal(_root);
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

  /// en: 'this instance'
  String get thisVmMachine => 'this instance';

  /// en: 'Runner {name}'
  String runner({required Object name}) => 'Runner ${name}';

  /// en: 'Loading…'
  String get loading => 'Loading…';

  /// en: 'No job is running on this VM.'
  String get none => 'No job is running on this VM.';

  /// en: 'No job is running on this instance.'
  String get noneMachine => 'No job is running on this instance.';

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

// Path: settings
class Translations$settings$en {
  Translations$settings$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Not saved — {reason}'
  String notSaved({required Object reason}) => 'Not saved — ${reason}';

  /// en: 'Config change not applied'
  String get notApplied => 'Config change not applied';

  /// en: 'config.yaml has a problem — {reason}. Fix it in Runtimes → Edit YAML.'
  String unreadableConfig({required Object reason}) =>
      'config.yaml has a problem — ${reason}. Fix it in Runtimes → Edit YAML.';

  /// en: 'Another change is still being saved — try again in a moment.'
  String get stillSaving => 'Another change is still being saved — try again in a moment.';

  late final Translations$settings$language$en language = Translations$settings$language$en.internal(_root);
  late final Translations$settings$launch$en launch = Translations$settings$launch$en.internal(_root);
  late final Translations$settings$updates$en updates = Translations$settings$updates$en.internal(_root);
  late final Translations$settings$commandLine$en commandLine = Translations$settings$commandLine$en.internal(_root);
  late final Translations$settings$files$en files = Translations$settings$files$en.internal(_root);
  late final Translations$settings$telemetry$en telemetry = Translations$settings$telemetry$en.internal(_root);
  late final Translations$settings$alerts$en alerts = Translations$settings$alerts$en.internal(_root);
  late final Translations$settings$webhook$en webhook = Translations$settings$webhook$en.internal(_root);
  late final Translations$settings$daemon$en daemon = Translations$settings$daemon$en.internal(_root);
  late final Translations$settings$sandbox$en sandbox = Translations$settings$sandbox$en.internal(_root);
  late final Translations$settings$reset$en reset = Translations$settings$reset$en.internal(_root);
  late final Translations$settings$feedback$en feedback = Translations$settings$feedback$en.internal(_root);
  late final Translations$settings$support$en support = Translations$settings$support$en.internal(_root);
}

// Path: setup
class Translations$setup$en {
  Translations$setup$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Step {n} of {total} — {title}'
  String header({required Object n, required Object total, required Object title}) =>
      'Step ${n} of ${total} — ${title}';

  /// en: 'Step {n} of {total}'
  String badge({required Object n, required Object total}) => 'Step ${n} of ${total}';

  late final Translations$setup$steps$en steps = Translations$setup$steps$en.internal(_root);
  late final Translations$setup$subtitles$en subtitles = Translations$setup$subtitles$en.internal(_root);
  late final Translations$setup$buttons$en buttons = Translations$setup$buttons$en.internal(_root);

  /// en: 'Couldn't start the fleet'
  String get startFailed => 'Couldn\'t start the fleet';

  late final Translations$setup$blockers$en blockers = Translations$setup$blockers$en.internal(_root);
  late final Translations$setup$mac$en mac = Translations$setup$mac$en.internal(_root);
  late final Translations$setup$linux$en linux = Translations$setup$linux$en.internal(_root);
  late final Translations$setup$tools$en tools = Translations$setup$tools$en.internal(_root);
  late final Translations$setup$install$en install = Translations$setup$install$en.internal(_root);

  /// en: 'Couldn't start the build'
  String get buildFailed => 'Couldn\'t start the build';

  /// en: 'Not saved — {reason}'
  String notSaved({required Object reason}) => 'Not saved — ${reason}';

  late final Translations$setup$review$en review = Translations$setup$review$en.internal(_root);
  late final Translations$setup$runsOn$en runsOn = Translations$setup$runsOn$en.internal(_root);
  late final Translations$setup$tune$en tune = Translations$setup$tune$en.internal(_root);
}

// Path: system
class Translations$system$en {
  Translations$system$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'kinhin needs attention'
  String get needsAttention => 'kinhin needs attention';

  /// en: 'kinhin fleet not responding'
  String get notResponding => 'kinhin fleet not responding';

  /// en: 'kinhin fixed a problem'
  String get fixedProblem => 'kinhin fixed a problem';

  /// en: 'The task {name} failed'
  String taskFailed({required Object name}) => 'The task ${name} failed';

  /// en: 'The task {name} missed a run'
  String taskMissed({required Object name}) => 'The task ${name} missed a run';

  /// en: 'kinhin is serving CI jobs'
  String get servingJobs => 'kinhin is serving CI jobs';

  late final Translations$system$failure$en failure = Translations$system$failure$en.internal(_root);

  /// en: 'kinhin {version} is available'
  String updateFound({required Object version}) => 'kinhin ${version} is available';

  /// en: 'Open Settings to install it.'
  String get updateHint => 'Open Settings to install it.';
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

  /// en: 'Tasks run on this daemon, but adding, changing and checking one in the app needs a newer one. Until then, write tasks in config.yaml.'
  String get needsNewer =>
      'Tasks run on this daemon, but adding, changing and checking one in the app needs a newer one. Until then, write tasks in config.yaml.';

  late final Translations$tasks$empty$en empty = Translations$tasks$empty$en.internal(_root);

  /// en: 'A scheduled run was missed. {name} ran once to catch up.'
  String caughtUp({required Object name}) => 'A scheduled run was missed. ${name} ran once to catch up.';

  /// en: '{name} missed a scheduled run while kinhin was not running.'
  String missedRun({required Object name}) => '${name} missed a scheduled run while kinhin was not running.';

  /// en: 'See run'
  String get seeRun => 'See run';

  late final Translations$tasks$gallery$en gallery = Translations$tasks$gallery$en.internal(_root);
  late final Translations$tasks$tiles$en tiles = Translations$tasks$tiles$en.internal(_root);
  late final Translations$tasks$list$en list = Translations$tasks$list$en.internal(_root);

  /// en: 'Select a task'
  String get select => 'Select a task';

  /// en: '‹ All tasks'
  String get back => '‹ All tasks';

  /// en: 'Run now'
  String get runNow => 'Run now';

  /// en: 'Run {name} now'
  String runNamed({required Object name}) => 'Run ${name} now';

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

// Path: tools
class Translations$tools$en {
  Translations$tools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$tools$workflow$en workflow = Translations$tools$workflow$en.internal(_root);
  late final Translations$tools$video$en video = Translations$tools$video$en.internal(_root);
}

// Path: tray
class Translations$tray$en {
  Translations$tray$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$tray$label$en label = Translations$tray$label$en.internal(_root);

  /// en: 'Needs setup — open the Setup tab'
  String get needsSetup => 'Needs setup — open the Setup tab';

  late final Translations$tray$status$en status = Translations$tray$status$en.internal(_root);

  /// en: 'VMs'
  String get instances => 'VMs';

  /// en: 'Instances'
  String get instancesMachine => 'Instances';

  /// en: ' (no VMs)'
  String get noInstances => '  (no VMs)';

  /// en: ' (no instances)'
  String get noInstancesMachine => '  (no instances)';

  /// en: '(click a VM to delete it — confirms first)'
  String get deleteHint => '(click a VM to delete it — confirms first)';

  /// en: '(click an instance to delete it — confirms first)'
  String get deleteHintMachine => '(click an instance to delete it — confirms first)';

  /// en: ' Running: {name} · {place}'
  String taskRunning({required Object name, required Object place}) => '  Running: ${name} · ${place}';

  /// en: ' Next: {name} · {when}'
  String taskNext({required Object name, required Object when}) => '  Next: ${name} · ${when}';

  /// en: ' Last failed: {name} · {time}'
  String taskFailed({required Object name, required Object time}) => '  Last failed: ${name} · ${time}';

  /// en: ' Not scheduled — the daemon isn't running'
  String get notScheduled => '  Not scheduled — the daemon isn\'t running';

  /// en: 'Run Task'
  String get runTask => 'Run Task';

  /// en: 'Couldn't ask for the run'
  String get runFailed => 'Couldn\'t ask for the run';

  /// en: 'Open Tasks…'
  String get openTasks => 'Open Tasks…';

  /// en: 'Open Kinhin'
  String get open => 'Open Kinhin';

  /// en: 'Setup…'
  String get setup => 'Setup…';

  /// en: 'Settings…'
  String get settings => 'Settings…';

  /// en: 'Start Fleet'
  String get start => 'Start Fleet';

  /// en: 'Stop Fleet'
  String get stop => 'Stop Fleet';

  /// en: 'Pause Fleet'
  String get pause => 'Pause Fleet';

  /// en: 'Resume Fleet'
  String get resume => 'Resume Fleet';

  /// en: 'Update available — kinhin {version}…'
  String update({required Object version}) => 'Update available — kinhin ${version}…';

  /// en: ' kinhin {version}'
  String version({required Object version}) => '  kinhin ${version}';

  /// en: ' kinhin {version} (up to date)'
  String upToDate({required Object version}) => '  kinhin ${version} (up to date)';

  /// en: 'Open Logs'
  String get logs => 'Open Logs';

  /// en: 'Support kinhin…'
  String get support => 'Support kinhin…';

  /// en: 'Quit'
  String get quit => 'Quit';

  /// en: ' Waiting: {name} · {place}'
  String taskWaiting({required Object name, required Object place}) => '  Waiting: ${name} · ${place}';

  /// en: 'Restart kinhin to use {version}…'
  String restart({required Object version}) => 'Restart kinhin to use ${version}…';
}

// Path: accounts.subtitle
class Translations$accounts$subtitle$en {
  Translations$accounts$subtitle$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.'
  String get mac => 'Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.';

  /// en: 'Where kinhin picks up jobs. Tokens live in this machine's credential store, never in config.yaml.'
  String get computer =>
      'Where kinhin picks up jobs. Tokens live in this machine\'s credential store, never in config.yaml.';
}

// Path: accounts.picker
class Translations$accounts$picker$en {
  Translations$accounts$picker$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Where does your code live?'
  String get title => 'Where does your code live?';

  /// en: 'Select every forge kinhin should serve; each gets its own card below.'
  String get hint => 'Select every forge kinhin should serve; each gets its own card below.';

  /// en: 'Experimental'
  String get experimental => 'Experimental';
}

// Path: accounts.status
class Translations$accounts$status$en {
  Translations$accounts$status$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Not connected yet.'
  String get notConnected => 'Not connected yet.';

  /// en: 'No token yet — paste one to connect.'
  String get noToken => 'No token yet — paste one to connect.';

  late final Translations$accounts$status$stored$en stored = Translations$accounts$status$stored$en.internal(_root);
  late final Translations$accounts$status$locked$en locked = Translations$accounts$status$locked$en.internal(_root);

  /// en: 'Enter your {forge} server address first.'
  String needsServer({required Object forge}) => 'Enter your ${forge} server address first.';

  /// en: 'Paste a token first.'
  String get needsToken => 'Paste a token first.';

  /// en: 'Fill in “{field}” first — kinhin can only check this token together with it.'
  String needsScope({required Object field}) =>
      'Fill in “${field}” first — kinhin can only check this token together with it.';

  /// en: 'Checking the token…'
  String get checking => 'Checking the token…';

  /// en: 'That token didn't work — {reason} It needs — {needs}'
  String refused({required Object reason, required Object needs}) =>
      'That token didn\'t work — ${reason}\nIt needs — ${needs}';

  /// en: '(one) {Connected ✓ — {n} repository visible. Pick one below.} (other) {Connected ✓ — {n} repositories visible. Pick one below.}'
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'Connected ✓ — ${n} repository visible. Pick one below.',
    other: 'Connected ✓ — ${n} repositories visible. Pick one below.',
  );

  /// en: 'Now serving {scope} ✓'
  String serving({required Object scope}) => 'Now serving ${scope} ✓';

  /// en: 'Now serving {scope} on {forge} ✓'
  String servingOn({required Object scope, required Object forge}) => 'Now serving ${scope} on ${forge} ✓';

  /// en: 'Token stored ✓, but the fleet doesn't use it yet — {reason}'
  String notInUse({required Object reason}) => 'Token stored ✓, but the fleet doesn\'t use it yet — ${reason}';

  /// en: 'Couldn't save the token — {reason}'
  String tokenNotSaved({required Object reason}) => 'Couldn\'t save the token — ${reason}';

  /// en: 'Not saved — {reason}'
  String notSaved({required Object reason}) => 'Not saved — ${reason}';

  /// en: 'Couldn't remove — {reason}'
  String notRemoved({required Object reason}) => 'Couldn\'t remove — ${reason}';

  late final Translations$accounts$status$probe$en probe = Translations$accounts$status$probe$en.internal(_root);
}

// Path: accounts.card
class Translations$accounts$card$en {
  Translations$accounts$card$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Server address'
  String get server => 'Server address';

  /// en: '{forge} server address'
  String serverOf({required Object forge}) => '${forge} server address';

  /// en: 'Access token'
  String get token => 'Access token';

  /// en: '{name} access token'
  String tokenOf({required Object name}) => '${name} access token';

  /// en: 'Paste a {forge} access token'
  String pasteToken({required Object forge}) => 'Paste a ${forge} access token';

  /// en: 'Connect'
  String get connect => 'Connect';

  /// en: 'Replace'
  String get replace => 'Replace';

  /// en: 'Connect first to choose a repository'
  String get connectFirst => 'Connect first to choose a repository';

  /// en: 'Show the repositories that the token can see'
  String get showRepositories => 'Show the repositories that the token can see';

  /// en: '{forge} repository or organization to serve'
  String scopeOf({required Object forge}) => '${forge} repository or organization to serve';

  late final Translations$accounts$card$gitHubHint$en gitHubHint = Translations$accounts$card$gitHubHint$en.internal(
    _root,
  );
  late final Translations$accounts$card$hint$en hint = Translations$accounts$card$hint$en.internal(_root);
}

// Path: accounts.scopeLabel
class Translations$accounts$scopeLabel$en {
  Translations$accounts$scopeLabel$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository or org'
  String get repository => 'Repository or org';

  /// en: 'Group or project'
  String get gitlab => 'Group or project';

  /// en: 'Organization and cluster'
  String get buildkite => 'Organization and cluster';

  /// en: 'Agent pool'
  String get azuredevops => 'Agent pool';

  /// en: 'Workspace or workspace/repo'
  String get bitbucket => 'Workspace or workspace/repo';
}

// Path: accounts.scopeHint
class Translations$accounts$scopeHint$en {
  Translations$accounts$scopeHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'owner/name, or an org name'
  String get repository => 'owner/name, or an org name';

  /// en: 'group/subgroup or group/project'
  String get gitlab => 'group/subgroup or group/project';

  /// en: 'org-slug/cluster'
  String get buildkite => 'org-slug/cluster';

  /// en: 'agent pool name'
  String get azuredevops => 'agent pool name';

  /// en: 'workspace, or workspace/repo-slug'
  String get bitbucket => 'workspace, or workspace/repo-slug';
}

// Path: accounts.serverHint
class Translations$accounts$serverHint$en {
  Translations$accounts$serverHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'e.g. https://github.example.com or https://acme.ghe.com'
  String get github => 'e.g. https://github.example.com or https://acme.ghe.com';

  /// en: 'https://gitlab.com (optional)'
  String get gitlab => 'https://gitlab.com (optional)';

  /// en: 'https://gitea.example.com'
  String get gitea => 'https://gitea.example.com';

  /// en: 'https://dev.azure.com/your-org'
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class Translations$accounts$removal$en {
  Translations$accounts$removal$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Stop serving {name}?'
  String title({required Object name}) => 'Stop serving ${name}?';

  /// en: 'This removes its account and token.'
  String get message => 'This removes its account and token.';

  /// en: 'Remove account and token'
  String get confirm => 'Remove account and token';
}

// Path: accounts.more
class Translations$accounts$more$en {
  Translations$accounts$more$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'More accounts…'
  String get title => 'More accounts…';

  /// en: 'Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.'
  String get subtitle =>
      'Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.';

  /// en: 'The add form is hidden until config.yaml loads.'
  String get hidden => 'The add form is hidden until config.yaml loads.';

  /// en: 'Add an account'
  String get add => 'Add an account';

  /// en: 'Forge'
  String get forge => 'Forge';

  /// en: 'Name'
  String get name => 'Name';

  /// en: 'name, e.g. work'
  String get nameHint => 'name, e.g. work';

  /// en: 'Add account'
  String get addButton => 'Add account';

  /// en: 'Added '{name}' — paste its token below.'
  String added({required Object name}) => 'Added \'${name}\' — paste its token below.';

  /// en: 'Removed '{name}'.'
  String removed({required Object name}) => 'Removed \'${name}\'.';

  /// en: 'Not added — {reason}'
  String notAdded({required Object reason}) => 'Not added — ${reason}';

  /// en: 'Not added — enter the {forge} server address.'
  String needsServer({required Object forge}) => 'Not added — enter the ${forge} server address.';

  /// en: 'an account named '{name}' already exists'
  String nameTaken({required Object name}) => 'an account named \'${name}\' already exists';
}

// Path: accounts.needs
class Translations$accounts$needs$en {
  Translations$accounts$needs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Token permissions needed'
  String get title => 'Token permissions needed';

  /// en: 'Create token…'
  String get create => 'Create token…';

  /// en: 'Create token: {kind}'
  String createFor({required Object kind}) => 'Create token: ${kind}';

  late final Translations$accounts$needs$kinds$en kinds = Translations$accounts$needs$kinds$en.internal(_root);
  late final Translations$accounts$needs$github$en github = Translations$accounts$needs$github$en.internal(_root);
  late final Translations$accounts$needs$gitea$en gitea = Translations$accounts$needs$gitea$en.internal(_root);
  late final Translations$accounts$needs$gitlab$en gitlab = Translations$accounts$needs$gitlab$en.internal(_root);
  late final Translations$accounts$needs$buildkite$en buildkite = Translations$accounts$needs$buildkite$en.internal(
    _root,
  );
  late final Translations$accounts$needs$azuredevops$en azuredevops =
      Translations$accounts$needs$azuredevops$en.internal(_root);
  late final Translations$accounts$needs$bitbucket$en bitbucket = Translations$accounts$needs$bitbucket$en.internal(
    _root,
  );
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

  /// en: 'image {image} not built yet'
  String containerImageMissing({required Object image}) => 'image ${image} not built yet';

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

  /// en: '{count}, up to {size}'
  String unusedImagesDetail({required Object count, required Object size}) => '${count}, up to ${size}';

  /// en: 'Capacity'
  String get capacity => 'Capacity';

  /// en: '{vms} VMs · {slots} job slots — {limit}'
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} job slots — ${limit}';

  /// en: '{vms} instances · {slots} job slots — {limit}'
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '${vms} instances · ${slots} job slots — ${limit}';

  /// en: 'Disk pressure'
  String get diskPressure => 'Disk pressure';

  /// en: '{free} GB free, a new {runtime} instance needs {disk} GB + {reserve} GB reserve — the fleet holds spawns'
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) => '${free} GB free, a new ${runtime} instance needs ${disk} GB + ${reserve} GB reserve — the fleet holds spawns';

  /// en: 'Isolation & transport'
  String get isolation => 'Isolation & transport';

  /// en: 'Nothing found that weakens it'
  String get isolationFine => 'Nothing found that weakens it';

  /// en: 'No runner starts for: {names}'
  String isolationRefused({required Object names}) => 'No runner starts for: ${names}';

  /// en: 'Tasks that can't run'
  String get blockedTasks => 'Tasks that can\'t run';

  /// en: '{name}: {problem}'
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';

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

  /// en: 'Not checked'
  String get notChecked => 'Not checked';

  /// en: 'This daemon does not check: {names}'
  String notCheckedDetail({required Object names}) => 'This daemon does not check: ${names}';

  late final Translations$diagnostics$checks$parts$en parts = Translations$diagnostics$checks$parts$en.internal(_root);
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

  /// en: 'not checked by this daemon'
  String get notChecked => 'not checked by this daemon';

  /// en: 'Sandbox engine'
  String get engine => 'Sandbox engine';

  /// en: 'not checked — nothing in the config uses the sandbox'
  String get engineUnused => 'not checked — nothing in the config uses the sandbox';

  /// en: '(one) {{n} installed} (other) {{n} installed}'
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} installed',
    other: '${n} installed',
  );

  /// en: 'installed, with problems'
  String get usersBroken => 'installed, with problems';

  /// en: 'not installed — a task needs them'
  String get usersNeeded => 'not installed — a task needs them';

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

  /// en: 'held on Linux in a cloud container, not tried on a physical machine yet (docs/isolation.md)'
  String get hostileSuiteNotRun =>
      'held on Linux in a cloud container, not tried on a physical machine yet (docs/isolation.md)';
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
  late final Translations$diagnostics$logs$find$en find = Translations$diagnostics$logs$find$en.internal(_root);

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

  /// en: 'Matching lines: {n} of {total}'
  String matching({required Object n, required Object total}) => 'Matching lines: ${n} of ${total}';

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

  /// en: 'Measure how fast runtimes boot, workloads run and toolchains install on this machine. Temporary containers are removed afterwards.'
  String get subtitleMachine =>
      'Measure how fast runtimes boot, workloads run and toolchains install on this machine. Temporary containers are removed afterwards.';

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

  /// en: '(one) {The fleet has {n} live instance. It is paused while the benchmark runs and resumed afterwards; busy instances finish their jobs first.} (other) {The fleet has {n} live instances. It is paused while the benchmark runs and resumed afterwards; busy instances finish their jobs first.}'
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one:
        'The fleet has ${n} live instance. It is paused while the benchmark runs and resumed afterwards; busy instances finish their jobs first.',
    other:
        'The fleet has ${n} live instances. It is paused while the benchmark runs and resumed afterwards; busy instances finish their jobs first.',
  );

  /// en: 'The benchmark creates temporary VMs and containers and removes them when it ends.'
  String get confirmIdle => 'The benchmark creates temporary VMs and containers and removes them when it ends.';

  /// en: 'The benchmark creates temporary containers and removes them when it ends.'
  String get confirmIdleMachine => 'The benchmark creates temporary containers and removes them when it ends.';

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

  /// en: 'kinhin made it, so it can only be deleted.'
  String get managed => 'kinhin made it, so it can only be deleted.';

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

  /// en: 'Start container {name}'
  String startNamed({required Object name}) => 'Start container ${name}';

  /// en: 'Stop container {name}'
  String stopNamed({required Object name}) => 'Stop container ${name}';

  /// en: 'Restart container {name}'
  String restartNamed({required Object name}) => 'Restart container ${name}';

  /// en: 'Delete container {name}'
  String deleteNamed({required Object name}) => 'Delete container ${name}';

  /// en: 'Delete volume {name}'
  String deleteVolumeNamed({required Object name}) => 'Delete volume ${name}';

  /// en: 'Delete container “{name}”?'
  String deleteTitle({required Object name}) => 'Delete container “${name}”?';

  /// en: '“{name}” will be permanently removed. This can’t be undone.'
  String deleteMessage({required Object name}) => '“${name}” will be permanently removed. This can’t be undone.';

  /// en: '“{name}” will be permanently removed. It is running and will be stopped first. This can’t be undone.'
  String deleteRunning({required Object name}) =>
      '“${name}” will be permanently removed. It is running and will be stopped first. This can’t be undone.';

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

  /// en: 'This daemon can't do this yet.'
  String get notInDaemon => 'This daemon can\'t do this yet.';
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

  /// en: 'Stop trying'
  String get stopTrying => 'Stop trying';
}

// Path: fleet.actionNamed
class Translations$fleet$actionNamed$en {
  Translations$fleet$actionNamed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Start the fleet'
  String get start => 'Start the fleet';

  /// en: 'Starting the fleet'
  String get starting => 'Starting the fleet';

  /// en: 'Stop the fleet'
  String get stop => 'Stop the fleet';

  /// en: 'Stopping the fleet'
  String get stopping => 'Stopping the fleet';

  /// en: 'Pause the fleet'
  String get pause => 'Pause the fleet';

  /// en: 'Resume the fleet'
  String get resume => 'Resume the fleet';

  /// en: 'Run {name} next'
  String runNext({required Object name}) => 'Run ${name} next';

  /// en: 'Clear run next on {name}'
  String clearNext({required Object name}) => 'Clear run next on ${name}';

  /// en: 'Show pipeline of {id}'
  String pipeline({required Object id}) => 'Show pipeline of ${id}';

  /// en: 'View job {name}'
  String viewJob({required Object name}) => 'View job ${name}';

  /// en: 'Requeue queued jobs on {account}'
  String requeue({required Object account}) => 'Requeue queued jobs on ${account}';

  /// en: 'Skip queued jobs on {account}'
  String skip({required Object account}) => 'Skip queued jobs on ${account}';

  /// en: 'Dismiss the disk pressure warning'
  String get dismissDisk => 'Dismiss the disk pressure warning';

  /// en: 'Stop trying to start the fleet'
  String get stopTrying => 'Stop trying to start the fleet';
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

  /// en: 'Couldn't use the new settings'
  String get useConfig => 'Couldn\'t use the new settings';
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

  /// en: 'Auto-resume is on — the engine re-checks the queue every {seconds}s and resumes once it's empty.'
  String autoResumeEvery({required Object seconds}) =>
      'Auto-resume is on — the engine re-checks the queue every ${seconds}s and resumes once it\'s empty.';

  /// en: 'Starting the fleet… (controls disabled)'
  String get starting => 'Starting the fleet… (controls disabled)';

  /// en: 'Stopping the fleet… (controls disabled)'
  String get stopping => 'Stopping the fleet… (controls disabled)';

  /// en: 'This build of kinhin can't install the background daemon. Run `kinhin daemon` in Terminal to start it.'
  String get startDaemon =>
      'This build of kinhin can\'t install the background daemon. Run `kinhin daemon` in Terminal to start it.';

  /// en: 'This build of kinhin can't install the background daemon. Run `kinhin daemon` in a terminal to start it.'
  String get startDaemonMachine =>
      'This build of kinhin can\'t install the background daemon. Run `kinhin daemon` in a terminal to start it.';

  /// en: 'Your config change was saved but couldn't be applied: {reason}. The fleet is still using the previous config.'
  String configProblem({required Object reason}) =>
      'Your config change was saved but couldn\'t be applied: ${reason}. The fleet is still using the previous config.';

  /// en: 'Run `kinhin daemon install` in Terminal to run this app's version.'
  String get updateDaemon => 'Run `kinhin daemon install` in Terminal to run this app\'s version.';

  /// en: 'Run `kinhin daemon install` in a terminal to run this app's version.'
  String get updateDaemonMachine => 'Run `kinhin daemon install` in a terminal to run this app\'s version.';

  /// en: 'kinhin tries to start again by itself at {time}. You don't need to do anything.'
  String retry({required Object time}) =>
      'kinhin tries to start again by itself at ${time}. You don\'t need to do anything.';

  /// en: 'config.yaml was changed outside the app and is not in use yet. The fleet still uses the previous settings.'
  String get configChanged =>
      'config.yaml was changed outside the app and is not in use yet. The fleet still uses the previous settings.';

  /// en: 'Use the new settings'
  String get useConfig => 'Use the new settings';
}

// Path: fleet.reloadConfig
class Translations$fleet$reloadConfig$en {
  Translations$fleet$reloadConfig$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Use the new settings now?'
  String get title => 'Use the new settings now?';

  /// en: 'The fleet is running. Its jobs and instances go on; none is stopped.'
  String get message => 'The fleet is running. Its jobs and instances go on; none is stopped.';

  /// en: 'Use now'
  String get confirm => 'Use now';
}

// Path: fleet.stopFleet
class Translations$fleet$stopFleet$en {
  Translations$fleet$stopFleet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Stop the fleet?'
  String get title => 'Stop the fleet?';

  /// en: 'This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet instead.'
  String get message =>
      'This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet instead.';

  /// en: 'Stop Fleet'
  String get confirm => 'Stop Fleet';
}

// Path: fleet.pauseFleet
class Translations$fleet$pauseFleet$en {
  Translations$fleet$pauseFleet$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Pause the fleet?'
  String get title => 'Pause the fleet?';

  /// en: 'Running jobs finish, but no new ones start until you resume.'
  String get message => 'Running jobs finish, but no new ones start until you resume.';

  /// en: 'Pause Fleet'
  String get confirm => 'Pause Fleet';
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

  /// en: 'This stops the instance and removes it. Any job running on it is cancelled.'
  String get messageMachine => 'This stops the instance and removes it. Any job running on it is cancelled.';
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

  /// en: 'checking every {seconds}s ({reason})'
  String slowed({required Object seconds, required Object reason}) => 'checking every ${seconds}s (${reason})';

  /// en: 'API budget low'
  String get budgetLow => 'API budget low';

  /// en: 'The forge's API budget is running low; polling is slowed until it resets at {time}.'
  String rateLimit({required Object time}) =>
      'The forge\'s API budget is running low; polling is slowed until it resets at ${time}.';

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

  late final Translations$fleet$lane$isolation$en isolation = Translations$fleet$lane$isolation$en.internal(_root);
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

  /// en: 'No jobs waiting.'
  String get none => 'No jobs waiting.';

  /// en: 'Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.'
  String get pinnedNote =>
      'Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.';

  /// en: 'Pinned jobs get priority for the next free instance slot when their runtime can take one. The forge still picks which job a runner takes.'
  String get pinnedNoteMachine =>
      'Pinned jobs get priority for the next free instance slot when their runtime can take one. The forge still picks which job a runner takes.';

  /// en: 'Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes.'
  String get dragNote =>
      'Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes.';

  /// en: 'Drag pinned jobs to set which runtime gets priority for the next free instance. The forge still picks which job a runner takes.'
  String get dragNoteMachine =>
      'Drag pinned jobs to set which runtime gets priority for the next free instance. The forge still picks which job a runner takes.';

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

// Path: intents.status
class Translations$intents$status$en {
  Translations$intents$status$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'The fleet is stopped.'
  String get stopped => 'The fleet is stopped.';

  /// en: 'The fleet is paused.'
  String get paused => 'The fleet is paused.';

  /// en: 'The fleet is running.'
  String get running => 'The fleet is running.';

  /// en: 'Auto-resume is on — it will release the fleet when the queue is empty.'
  String get autoResume => 'Auto-resume is on — it will release the fleet when the queue is empty.';

  /// en: 'Auto-resume is on — it re-checks the queue every {seconds}s and resumes once it's empty.'
  String autoResumeCadence({required Object seconds}) =>
      'Auto-resume is on — it re-checks the queue every ${seconds}s and resumes once it\'s empty.';

  /// en: '{active} of {capacity} VMs active.'
  String active({required Object active, required Object capacity}) => '${active} of ${capacity} VMs active.';

  /// en: '(one) {{n} job queued.} (other) {{n} jobs queued.}'
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} job queued.',
    other: '${n} jobs queued.',
  );

  /// en: 'Last error: {error}'
  String lastError({required Object error}) => 'Last error: ${error}';
}

// Path: intents.pause
class Translations$intents$pause$en {
  Translations$intents$pause$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'The fleet isn't running, so there is nothing to pause.'
  String get notRunning => 'The fleet isn\'t running, so there is nothing to pause.';

  /// en: 'The fleet is already paused.'
  String get already => 'The fleet is already paused.';

  /// en: 'Paused. Running jobs finish, but no new VMs will start.'
  String get done => 'Paused. Running jobs finish, but no new VMs will start.';
}

// Path: intents.resume
class Translations$intents$resume$en {
  Translations$intents$resume$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'The fleet isn't running, so there is nothing to resume.'
  String get notRunning => 'The fleet isn\'t running, so there is nothing to resume.';

  /// en: 'The fleet isn't paused.'
  String get already => 'The fleet isn\'t paused.';

  /// en: 'Resumed.'
  String get done => 'Resumed.';
}

// Path: intents.start
class Translations$intents$start$en {
  Translations$intents$start$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'The fleet is already running.'
  String get already => 'The fleet is already running.';

  /// en: 'Started. Queued jobs can begin.'
  String get done => 'Started. Queued jobs can begin.';

  /// en: 'The start is in progress — check the fleet status in a moment.'
  String get uncertain => 'The start is in progress — check the fleet status in a moment.';
}

// Path: intents.stop
class Translations$intents$stop$en {
  Translations$intents$stop$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'The fleet is already stopped.'
  String get already => 'The fleet is already stopped.';

  /// en: 'Stopped. No new VMs will start.'
  String get done => 'Stopped. No new VMs will start.';

  /// en: 'The stop is in progress — check the fleet status in a moment.'
  String get uncertain => 'The stop is in progress — check the fleet status in a moment.';
}

// Path: intents.vm
class Translations$intents$vm$en {
  Translations$intents$vm$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'No VM was chosen.'
  String get notChosen => 'No VM was chosen.';

  /// en: 'No VM named {id} is in the fleet.'
  String unknown({required Object id}) => 'No VM named ${id} is in the fleet.';

  /// en: 'Deleted VM {id}.'
  String deleted({required Object id}) => 'Deleted VM ${id}.';

  /// en: 'Deleted VM {id}. The fleet is paused; auto-resume will release it when the queue is empty.'
  String deletedAutoResume({required Object id}) =>
      'Deleted VM ${id}. The fleet is paused; auto-resume will release it when the queue is empty.';

  /// en: 'Deleted VM {id}. The fleet is paused, so it won't be recreated until you resume.'
  String deletedPaused({required Object id}) =>
      'Deleted VM ${id}. The fleet is paused, so it won\'t be recreated until you resume.';

  /// en: 'Deleting {id} is in progress — check the fleet status in a moment.'
  String deleting({required Object id}) => 'Deleting ${id} is in progress — check the fleet status in a moment.';

  /// en: 'The fleet is still paused, so resume it when you want new jobs to run.'
  String get stillPaused => 'The fleet is still paused, so resume it when you want new jobs to run.';
}

// Path: intents.diagnosis
class Translations$intents$diagnosis$en {
  Translations$intents$diagnosis$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'VM {id} is still cloning.'
  String cloning({required Object id}) => 'VM ${id} is still cloning.';

  /// en: 'VM {id} is booting.'
  String booting({required Object id}) => 'VM ${id} is booting.';

  /// en: 'VM {id} is registering.'
  String registering({required Object id}) => 'VM ${id} is registering.';

  /// en: 'VM {id} is warm and waiting to be claimed for a job.'
  String warm({required Object id}) => 'VM ${id} is warm and waiting to be claimed for a job.';

  /// en: 'VM {id} is ready and waiting for a job.'
  String ready({required Object id}) => 'VM ${id} is ready and waiting for a job.';

  /// en: 'VM {id} is running a job.'
  String busy({required Object id}) => 'VM ${id} is running a job.';

  /// en: 'VM {id} is being deleted.'
  String deleting({required Object id}) => 'VM ${id} is being deleted.';

  /// en: 'VM {id} failed.'
  String failed({required Object id}) => 'VM ${id} failed.';

  /// en: 'VM {id}: {phase}.'
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}.';

  /// en: 'It is working on job {job}.'
  String job({required Object job}) => 'It is working on job ${job}.';

  /// en: 'Its last job was {job}.'
  String lastJob({required Object job}) => 'Its last job was ${job}.';

  /// en: 'Last error: {error}.'
  String lastError({required Object error}) => 'Last error: ${error}.';
}

// Path: intents.autoResume
class Translations$intents$autoResume$en {
  Translations$intents$autoResume$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Auto-resume is already on.'
  String get alreadyOn => 'Auto-resume is already on.';

  /// en: 'Auto-resume is already off.'
  String get alreadyOff => 'Auto-resume is already off.';

  /// en: 'Auto-resume is on. A paused fleet releases itself once the queue is empty.'
  String get on => 'Auto-resume is on. A paused fleet releases itself once the queue is empty.';

  /// en: 'Auto-resume is off. A pause holds until you resume the fleet.'
  String get off => 'Auto-resume is off. A pause holds until you resume the fleet.';
}

// Path: intents.doctor
class Translations$intents$doctor$en {
  Translations$intents$doctor$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Everything looks good.'
  String get ready => 'Everything looks good.';

  /// en: 'Everything that was checked looks good. Open Diagnostics to see what this daemon does not check.'
  String get readyInPart =>
      'Everything that was checked looks good. Open Diagnostics to see what this daemon does not check.';

  /// en: 'kinhin isn't fully ready. Open Diagnostics for details.'
  String get notReady => 'kinhin isn\'t fully ready. Open Diagnostics for details.';

  /// en: '{title}: {detail}'
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';

  /// en: '{title}: {detail} (and {more} more)'
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (and ${more} more)';
}

// Path: intents.failed
class Translations$intents$failed$en {
  Translations$intents$failed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'kinhin isn't set up yet. Open kinhin to finish setup.'
  String get notSetUp => 'kinhin isn\'t set up yet. Open kinhin to finish setup.';

  /// en: 'The fleet is already starting or stopping. Try again in a moment.'
  String get busy => 'The fleet is already starting or stopping. Try again in a moment.';

  /// en: 'This action needs a newer daemon. Update the daemon to use it.'
  String get tooOld => 'This action needs a newer daemon. Update the daemon to use it.';
}

// Path: isolation.banner
class Translations$isolation$banner$en {
  Translations$isolation$banner$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs, and the xcode profile also reaches launchd and your temp folder.'
  String get ownUserAllowed =>
      'Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs, and the xcode profile also reaches launchd and your temp folder.';

  /// en: 'Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.'
  String get ownUserOff =>
      'Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.';

  /// en: 'On Linux the sandbox held against hostile tasks in a cloud container. No physical Linux machine was tried yet. A sandboxed task runs as your own user and shares the machine's kernel, so give it only code you trust.'
  String get linux =>
      'On Linux the sandbox held against hostile tasks in a cloud container. No physical Linux machine was tried yet. A sandboxed task runs as your own user and shares the machine\'s kernel, so give it only code you trust.';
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

  /// en: 'The rest of the system, such as /etc and /opt, where your user can read it. Home folders, /tmp, /run and other disks are hidden, apart from the task's own folder, its tools and what `allow_read:` names.'
  String get ownUserTextLinux =>
      'The rest of the system, such as /etc and /opt, where your user can read it. Home folders, /tmp, /run and other disks are hidden, apart from the task\'s own folder, its tools and what `allow_read:` names.';

  /// en: 'Kernel'
  String get kernel => 'Kernel';

  /// en: 'It shares the machine's kernel, like a Docker task, so a kernel exploit gets out.'
  String get kernelText => 'It shares the machine\'s kernel, like a Docker task, so a kernel exploit gets out.';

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

  /// en: 'It sees only its own processes, shared memory and network, and cannot open Unix sockets, Docker's included.'
  String get closedTextLinux =>
      'It sees only its own processes, shared memory and network, and cannot open Unix sockets, Docker\'s included.';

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

  /// en: 'Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.'
  String get gvisorMissing => 'Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.';

  /// en: 'Unavailable: no runsc runtime was found on this machine. Install gVisor to turn this on.'
  String get gvisorMissingMachine =>
      'Unavailable: no runsc runtime was found on this machine. Install gVisor to turn this on.';

  /// en: 'runsc was found. `docker.runtime_sandbox: gvisor` in config.yaml turns this on.'
  String get gvisorOff => 'runsc was found. `docker.runtime_sandbox: gvisor` in config.yaml turns this on.';

  /// en: 'Not checked: the daemon does not say whether there is a runsc runtime. `docker.runtime_sandbox: gvisor` in config.yaml turns this on.'
  String get gvisorNotChecked =>
      'Not checked: the daemon does not say whether there is a runsc runtime. `docker.runtime_sandbox: gvisor` in config.yaml turns this on.';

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

  /// en: '{host} is on this machine or a private network, which a strict runner cannot reach, so it could never register.'
  String unreachable({required Object host}) =>
      '${host} is on this machine or a private network, which a strict runner cannot reach, so it could never register.';

  /// en: 'A project or route in config.yaml asks for strict, so another level for this account would change nothing.'
  String get overridden =>
      'A project or route in config.yaml asks for strict, so another level for this account would change nothing.';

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

  /// en: 'Sandboxed tasks can't start until everything below is ready.'
  String get notReady => 'Sandboxed tasks can\'t start until everything below is ready.';

  /// en: 'Install'
  String get install => 'Install';

  /// en: 'Couldn't start the install'
  String get installFailed => 'Couldn\'t start the install';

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

  /// en: 'Waiting for an administrator: macOS asks for a name and password. You can keep using kinhin meanwhile.'
  String get waiting =>
      'Waiting for an administrator: macOS asks for a name and password. You can keep using kinhin meanwhile.';

  /// en: 'This daemon can't change this setting yet.'
  String get fixed => 'This daemon can\'t change this setting yet.';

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

  /// en: 'The app does not install or remove them. To remove them and their home directories, run this in Terminal:'
  String get removeHint =>
      'The app does not install or remove them. To remove them and their home directories, run this in Terminal:';

  /// en: 'The app does not install them. Run these commands yourself.'
  String get installHint => 'The app does not install them. Run these commands yourself.';

  /// en: 'The sandbox users are installed.'
  String get ready => 'The sandbox users are installed.';

  /// en: 'Checking the sandbox users…'
  String get checking => 'Checking the sandbox users…';

  /// en: 'Not checked: the daemon does not say whether the sandbox users are installed. Strict sandboxed tasks are refused until they are.'
  String get unknown =>
      'Not checked: the daemon does not say whether the sandbox users are installed. Strict sandboxed tasks are refused until they are.';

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

  /// en: 'reading ~/.ssh and other credentials of the user'
  String get blocksKeysMachine => 'reading ~/.ssh and other credentials of the user';

  /// en: 'using Docker'
  String get blocksDocker => 'using Docker';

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

// Path: menu.app
class Translations$menu$app$en {
  Translations$menu$app$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'About Kinhin'
  String get about => 'About Kinhin';

  /// en: 'Hide Kinhin'
  String get hide => 'Hide Kinhin';

  /// en: 'Hide Others'
  String get hideOthers => 'Hide Others';

  /// en: 'Show All'
  String get showAll => 'Show All';

  /// en: 'Quit Kinhin'
  String get quit => 'Quit Kinhin';
}

// Path: menu.edit
class Translations$menu$edit$en {
  Translations$menu$edit$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Edit'
  String get title => 'Edit';

  /// en: 'Undo'
  String get undo => 'Undo';

  /// en: 'Redo'
  String get redo => 'Redo';

  /// en: 'Cut'
  String get cut => 'Cut';

  /// en: 'Copy'
  String get copy => 'Copy';

  /// en: 'Paste'
  String get paste => 'Paste';

  /// en: 'Select All'
  String get selectAll => 'Select All';
}

// Path: menu.window
class Translations$menu$window$en {
  Translations$menu$window$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Window'
  String get title => 'Window';

  /// en: 'Minimize'
  String get minimize => 'Minimize';

  /// en: 'Close'
  String get close => 'Close';
}

// Path: menu.help
class Translations$menu$help$en {
  Translations$menu$help$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Help'
  String get title => 'Help';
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

  /// en: 'Most instances at once'
  String get maxRunnersMachine => 'Most instances at once';

  /// en: 'Fewest kept ready'
  String get minRunners => 'Fewest kept ready';

  /// en: 'Jobs per VM'
  String get runnersPerVm => 'Jobs per VM';

  /// en: 'Jobs per instance'
  String get runnersPerVmMachine => 'Jobs per instance';

  /// en: 'Look for jobs every (s)'
  String get pollInterval => 'Look for jobs every (s)';

  /// en: 'Resume on its own once the queue is empty'
  String get autoResume => 'Resume on its own once the queue is empty';

  /// en: 'Fresh VM for every job (recommended)'
  String get ephemeral => 'Fresh VM for every job (recommended)';

  /// en: 'Fresh instance for every job (recommended)'
  String get ephemeralMachine => 'Fresh instance for every job (recommended)';

  /// en: 'Each VM'
  String get eachVm => 'Each VM';

  /// en: 'Each instance'
  String get eachVmMachine => 'Each instance';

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

  /// en: 'Held at 1: {names} can't share a strict instance, so every container takes one job.'
  String heldByAccountsMachine({required Object names}) =>
      'Held at 1: ${names} can\'t share a strict instance, so every container takes one job.';

  /// en: 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.'
  String get noMacOsVm => 'Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.';

  /// en: 'Held at 1: under strict, every container takes one job.'
  String get noMacOsVmMachine => 'Held at 1: under strict, every container takes one job.';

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

  /// en: 'Exceeds most instances at once ({n})'
  String exceedsFleetMachine({required Object n}) => 'Exceeds most instances at once (${n})';

  /// en: 'Keep idle adds up to {total}, more than most VMs at once ({n})'
  String totalExceedsFleet({required Object total, required Object n}) =>
      'Keep idle adds up to ${total}, more than most VMs at once (${n})';

  /// en: 'Keep idle adds up to {total}, more than most instances at once ({n})'
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      'Keep idle adds up to ${total}, more than most instances at once (${n})';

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

  /// en: 'Lock {name}'s share so other sliders leave it alone'
  String lockHint({required Object name}) => 'Lock ${name}\'s share so other sliders leave it alone';

  /// en: 'Unlock {name}'
  String unlockHint({required Object name}) => 'Unlock ${name}';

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

  /// en: 'The app can't build images on this system yet. This command builds the image in a terminal.'
  String get byHand => 'The app can\'t build images on this system yet. This command builds the image in a terminal.';

  /// en: 'The runner image isn't there yet, so jobs can't start. This command builds it in a terminal; the app sees it when it is done.'
  String get missingByHand =>
      'The runner image isn\'t there yet, so jobs can\'t start. This command builds it in a terminal; the app sees it when it is done.';

  /// en: 'Couldn't build the image'
  String get startFailed => 'Couldn\'t build the image';

  /// en: '20 to 60 minutes'
  String get costTime => '20 to 60 minutes';

  /// en: 'This version of kinhin can't make Tart images. It can use one that is already on this Mac: write its name into config.yaml. This command lists them.'
  String get noTartImages =>
      'This version of kinhin can\'t make Tart images. It can use one that is already on this Mac: write its name into config.yaml. This command lists them.';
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

  /// en: 'amd64 (native)'
  String get nativeAmd64 => 'amd64 (native)';

  /// en: 'arm64 (emulated)'
  String get emulatedArm64 => 'arm64 (emulated)';

  /// en: 'Platform'
  String get platform => 'Platform';

  /// en: 'Windows (amd64)'
  String get windows => 'Windows (amd64)';

  /// en: 'Each job gets a Windows container in a small VM of its own (Hyper-V isolation). Switch Docker Desktop to Windows containers first: it runs either Linux or Windows ones. kinhin has no firewall for them yet, so isolation: strict refuses them; set it to shared. Changing between Linux and Windows resets the image and its base image.'
  String get windowsNotice =>
      'Each job gets a Windows container in a small VM of its own (Hyper-V isolation). Switch Docker Desktop to Windows containers first: it runs either Linux or Windows ones. kinhin has no firewall for them yet, so isolation: strict refuses them; set it to shared. Changing between Linux and Windows resets the image and its base image.';

  /// en: 'Most at once'
  String get mostAtOnce => 'Most at once';

  /// en: 'linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/arm64 unless a job needs x86_64. Emulation is provided by your Docker provider; kinhin does not configure it.'
  String get emulationNotice =>
      'linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/arm64 unless a job needs x86_64. Emulation is provided by your Docker provider; kinhin does not configure it.';

  /// en: 'linux/{other} runs under emulation (QEMU) on this machine. Expect jobs that are several times slower, and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/{native} unless a job needs {other}.'
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} runs under emulation (QEMU) on this machine. Expect jobs that are several times slower, and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/${native} unless a job needs ${other}.';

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

  /// en: 'Not built yet, so its jobs wait. This version of kinhin can't build it; the Swift one for Mac can: kinhin image prepare --container --pool {name}'
  String buildIt({required Object name}) =>
      'Not built yet, so its jobs wait. This version of kinhin can\'t build it; the Swift one for Mac can: kinhin image prepare --container --pool ${name}';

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

  /// en: 'Leave a field blank to use the container: section's value. Run flags take one argument per line. The pool's runners also carry the label kinhin-container-<name>. This version of kinhin can't build a pool's image; the Swift one for Mac can: kinhin image prepare --container --pool <name>.'
  String get help =>
      'Leave a field blank to use the container: section\'s value. Run flags take one argument per line. The pool\'s runners also carry the label kinhin-container-<name>. This version of kinhin can\'t build a pool\'s image; the Swift one for Mac can: kinhin image prepare --container --pool <name>.';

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

  /// en: 'Such a job can read kinhin's tokens, and use Docker if your user can.'
  String get rights => 'Such a job can read kinhin\'s tokens, and use Docker if your user can.';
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

  /// en: '(workflow)'
  String get workflow => '(workflow)';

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

  /// en: 'Host only: run this repo's code directly on this machine, unisolated. Such a job can read kinhin's tokens, and use Docker if your user can.'
  String get consentOther =>
      'Host only: run this repo\'s code directly on this machine, unisolated. Such a job can read kinhin\'s tokens, and use Docker if your user can.';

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

  /// en: 'Not saved: config.yaml changed since you opened it. Save again to replace that change with this text, or cancel and open it again to see it.'
  String get changed =>
      'Not saved: config.yaml changed since you opened it. Save again to replace that change with this text, or cancel and open it again to see it.';

  /// en: '{mask} stands for a hidden value. Leave it as it is to keep that value, or type a new one.'
  String masked({required Object mask}) =>
      '${mask} stands for a hidden value. Leave it as it is to keep that value, or type a new one.';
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

  /// en: 'kinhin can't install {tool} from the app on this system yet. Install it yourself: the app sees it as soon as it is there.'
  String byHand({required Object tool}) =>
      'kinhin can\'t install ${tool} from the app on this system yet. Install it yourself: the app sees it as soon as it is there.';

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

// Path: settings.language
class Translations$settings$language$en {
  Translations$settings$language$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Language'
  String get title => 'Language';

  /// en: 'Same as the system'
  String get system => 'Same as the system';

  /// en: 'This holds until you quit kinhin, but it could not be saved: {reason}'
  String notKept({required Object reason}) => 'This holds until you quit kinhin, but it could not be saved: ${reason}';
}

// Path: settings.launch
class Translations$settings$launch$en {
  Translations$settings$launch$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Launch'
  String get title => 'Launch';

  /// en: 'Show at launch'
  String get show => 'Show at launch';

  /// en: 'What kinhin shows at launch'
  String get shows => 'What kinhin shows at launch';

  late final Translations$settings$launch$modes$en modes = Translations$settings$launch$modes$en.internal(_root);
  late final Translations$settings$launch$effects$en effects = Translations$settings$launch$effects$en.internal(_root);

  /// en: 'This desktop shows no menu bar items. On GNOME, the AppIndicator extension adds them.'
  String get noMenuBar => 'This desktop shows no menu bar items. On GNOME, the AppIndicator extension adds them.';

  /// en: 'This desktop shows no system tray icons. On GNOME, the AppIndicator extension adds them.'
  String get noMenuBarMachine =>
      'This desktop shows no system tray icons. On GNOME, the AppIndicator extension adds them.';

  /// en: 'Launch kinhin at login'
  String get atLogin => 'Launch kinhin at login';

  /// en: 'Applies to the installed kinhin.app.'
  String get notInstalled => 'Applies to the installed kinhin.app.';

  /// en: 'Applies to the installed app.'
  String get notInstalledMachine => 'Applies to the installed app.';

  /// en: 'Start the fleet at login'
  String get startFleet => 'Start the fleet at login';

  late final Translations$settings$launch$loginFailed$en loginFailed =
      Translations$settings$launch$loginFailed$en.internal(_root);
}

// Path: settings.updates
class Translations$settings$updates$en {
  Translations$settings$updates$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Updates'
  String get title => 'Updates';

  /// en: 'kinhin {current}'
  String version({required Object current}) => 'kinhin ${current}';

  /// en: 'development build'
  String get unversioned => 'development build';

  /// en: 'kinhin {current} — last checked {when}'
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — last checked ${when}';

  /// en: 'kinhin {current} — checking…'
  String checking({required Object current}) => 'kinhin ${current} — checking…';

  /// en: 'kinhin {current} is up to date'
  String upToDate({required Object current}) => 'kinhin ${current} is up to date';

  /// en: 'kinhin {current} is up to date — last checked {when}'
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} is up to date — last checked ${when}';

  /// en: 'Update available — kinhin {version} (you have {current}).'
  String available({required Object version, required Object current}) =>
      'Update available — kinhin ${version} (you have ${current}).';

  /// en: 'Update check failed: {reason}'
  String failed({required Object reason}) => 'Update check failed: ${reason}';

  /// en: 'This copy does not update itself. Update it the way you installed it.'
  String get elsewhere => 'This copy does not update itself. Update it the way you installed it.';

  /// en: 'Check for Updates…'
  String get check => 'Check for Updates…';

  /// en: 'Install Update…'
  String get install => 'Install Update…';

  /// en: 'Update available'
  String get badge => 'Update available';

  /// en: 'Update available — kinhin {version}'
  String badgeHint({required Object version}) => 'Update available — kinhin ${version}';

  /// en: 'Check for updates automatically'
  String get automatic => 'Check for updates automatically';

  /// en: 'Download the package from the release page. Then run this in a terminal, in the folder with the download.'
  String get byPackage =>
      'Download the package from the release page. Then run this in a terminal, in the folder with the download.';

  /// en: 'Run this in a terminal to install it.'
  String get byCommand => 'Run this in a terminal to install it.';

  /// en: 'Release page'
  String get releasePage => 'Release page';

  /// en: 'Downloading kinhin {version}…'
  String downloading({required Object version}) => 'Downloading kinhin ${version}…';

  /// en: 'Installing kinhin {version}…'
  String installing({required Object version}) => 'Installing kinhin ${version}…';

  /// en: 'This can't be stopped any more. The system may ask for your permission.'
  String get cannotStop => 'This can\'t be stopped any more. The system may ask for your permission.';

  /// en: 'kinhin {version} is installed. Restart kinhin to use it.'
  String installed({required Object version}) => 'kinhin ${version} is installed. Restart kinhin to use it.';

  /// en: 'The daemon is still the old version, because it was not restarted: {reason}'
  String daemonOld({required Object reason}) =>
      'The daemon is still the old version, because it was not restarted: ${reason}';

  /// en: 'The update was not installed: {reason}'
  String notInstalled({required Object reason}) => 'The update was not installed: ${reason}';

  /// en: 'The update was cancelled. Nothing was changed.'
  String get cancelled => 'The update was cancelled. Nothing was changed.';

  /// en: 'Install kinhin {version}?'
  String confirmTitle({required Object version}) => 'Install kinhin ${version}?';

  /// en: 'The daemon restarts with the new version. Jobs of the fleet go on.'
  String get confirmMessage => 'The daemon restarts with the new version. Jobs of the fleet go on.';

  /// en: '(one) {{n} task run is going. The daemon waits for it to end before it restarts.} (other) {{n} task runs are going. The daemon waits for them to end before it restarts.}'
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: '${n} task run is going. The daemon waits for it to end before it restarts.',
    other: '${n} task runs are going. The daemon waits for them to end before it restarts.',
  );

  /// en: 'Restart kinhin'
  String get restart => 'Restart kinhin';

  /// en: 'Restart kinhin?'
  String get restartTitle => 'Restart kinhin?';

  /// en: 'Work that the app does itself is still going, such as installing a tool. It would stop.'
  String get restartMessage =>
      'Work that the app does itself is still going, such as installing a tool. It would stop.';

  /// en: 'Couldn't restart kinhin'
  String get restartFailed => 'Couldn\'t restart kinhin';

  /// en: 'Quit kinhin and open it again. {reason}'
  String restartByHand({required Object reason}) => 'Quit kinhin and open it again. ${reason}';
}

// Path: settings.commandLine
class Translations$settings$commandLine$en {
  Translations$settings$commandLine$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Command line tool'
  String get title => 'Command line tool';

  /// en: 'Use `kinhin` in Terminal.'
  String get subtitle => 'Use `kinhin` in Terminal.';

  /// en: 'Use `kinhin` in a terminal.'
  String get subtitleMachine => 'Use `kinhin` in a terminal.';

  /// en: 'Installed'
  String get installed => 'Installed';

  /// en: 'Points to another copy of kinhin'
  String get otherCopy => 'Points to another copy of kinhin';

  /// en: 'Another kinhin is already installed'
  String get foreign => 'Another kinhin is already installed';

  /// en: 'Not installed'
  String get notInstalled => 'Not installed';

  /// en: '{path} ({source}). kinhin leaves it as it is.'
  String foreignFrom({required Object path, required Object source}) =>
      '${path} (${source}). kinhin leaves it as it is.';

  /// en: '{path}. kinhin leaves it as it is.'
  String foreignAt({required Object path}) => '${path}. kinhin leaves it as it is.';

  /// en: 'Links the command into {folder}.'
  String linksInto({required Object folder}) => 'Links the command into ${folder}.';

  /// en: 'No writable folder: /opt/homebrew/bin, /usr/local/bin or ~/.local/bin.'
  String get noFolder => 'No writable folder: /opt/homebrew/bin, /usr/local/bin or ~/.local/bin.';

  /// en: 'No writable folder: /usr/local/bin or ~/.local/bin.'
  String get noFolderMachine => 'No writable folder: /usr/local/bin or ~/.local/bin.';

  /// en: 'Available in the installed kinhin.app.'
  String get notBundled => 'Available in the installed kinhin.app.';

  /// en: 'Available in the installed app.'
  String get notBundledMachine => 'Available in the installed app.';

  /// en: 'Move kinhin to your Applications folder first.'
  String get needsMove => 'Move kinhin to your Applications folder first.';

  /// en: 'Install command line tool'
  String get install => 'Install command line tool';

  /// en: 'Use this copy'
  String get useThisCopy => 'Use this copy';

  /// en: 'Add ~/.local/bin to your PATH if Terminal can't find kinhin.'
  String get pathHint => 'Add ~/.local/bin to your PATH if Terminal can\'t find kinhin.';

  /// en: 'Add ~/.local/bin to your PATH if your terminal can't find kinhin.'
  String get pathHintMachine => 'Add ~/.local/bin to your PATH if your terminal can\'t find kinhin.';

  /// en: 'Couldn't create the link'
  String get failed => 'Couldn\'t create the link';
}

// Path: settings.files
class Translations$settings$files$en {
  Translations$settings$files$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Files'
  String get title => 'Files';

  /// en: 'Everything here is saved in config.yaml — open it for settings that have no control.'
  String get subtitle => 'Everything here is saved in config.yaml — open it for settings that have no control.';

  /// en: 'Logs'
  String get logs => 'Logs';

  /// en: 'Open config file'
  String get openConfig => 'Open config file';

  /// en: 'Open logs folder'
  String get openLogs => 'Open logs folder';
}

// Path: settings.telemetry
class Translations$settings$telemetry$en {
  Translations$settings$telemetry$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Telemetry'
  String get title => 'Telemetry';

  /// en: 'Send metrics and traces to your own collector'
  String get subtitle => 'Send metrics and traces to your own collector';

  /// en: 'Send telemetry'
  String get send => 'Send telemetry';

  /// en: 'Telemetry is on, exporting {signals}.'
  String on({required Object signals}) => 'Telemetry is on, exporting ${signals}.';

  /// en: 'Telemetry is turned on in config.yaml but is not running. OTEL_SDK_DISABLED may be set, or the exporters could not start; see the logs.'
  String get notRunning =>
      'Telemetry is turned on in config.yaml but is not running. OTEL_SDK_DISABLED may be set, or the exporters could not start; see the logs.';

  /// en: 'Telemetry is turned on in config.yaml and starts with the fleet.'
  String get waiting => 'Telemetry is turned on in config.yaml and starts with the fleet.';

  /// en: 'Telemetry is off.'
  String get off => 'Telemetry is off.';

  /// en: 'Couldn't read the daemon's telemetry status: {reason}'
  String unreachable({required Object reason}) => 'Couldn\'t read the daemon\'s telemetry status: ${reason}';

  /// en: 'Exported by the daemon.'
  String get exportedBy => 'Exported by the daemon.';

  /// en: 'Prometheus URL'
  String get prometheusUrl => 'Prometheus URL';

  /// en: 'Prometheus address'
  String get prometheusAddress => 'Prometheus address';

  /// en: 'No export problems reported.'
  String get noProblems => 'No export problems reported.';

  /// en: 'Export problem {when} ({count} so far): {message}'
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'Export problem ${when} (${count} so far): ${message}';

  /// en: 'Last export problem {when} ({count} so far): {message}'
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'Last export problem ${when} (${count} so far): ${message}';

  /// en: '{time} ago'
  String ago({required Object time}) => '${time} ago';

  /// en: 'Telemetry turned on in config.yaml.'
  String get turnedOn => 'Telemetry turned on in config.yaml.';

  /// en: 'Telemetry turned off in config.yaml.'
  String get turnedOff => 'Telemetry turned off in config.yaml.';

  /// en: 'Prometheus address saved in config.yaml.'
  String get addressSaved => 'Prometheus address saved in config.yaml.';

  /// en: 'Prometheus endpoint removed from config.yaml.'
  String get addressRemoved => 'Prometheus endpoint removed from config.yaml.';

  /// en: 'The collector address, signals and the rest are set in config.yaml. Put collector credentials in the OTEL_EXPORTER_OTLP_HEADERS environment variable, never in the file.'
  String get hint =>
      'The collector address, signals and the rest are set in config.yaml. Put collector credentials in the OTEL_EXPORTER_OTLP_HEADERS environment variable, never in the file.';
}

// Path: settings.alerts
class Translations$settings$alerts$en {
  Translations$settings$alerts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Alerts'
  String get title => 'Alerts';

  /// en: 'Webhooks for failures and healing events'
  String get subtitle => 'Webhooks for failures and healing events';

  /// en: 'Send alerts'
  String get send => 'Send alerts';

  /// en: 'all events'
  String get allEvents => 'all events';

  /// en: 'Test'
  String get test => 'Test';

  /// en: 'No webhooks yet. Add one to start receiving alerts.'
  String get none => 'No webhooks yet. Add one to start receiving alerts.';

  /// en: 'Add webhook…'
  String get add => 'Add webhook…';

  /// en: 'Alerts turned on in config.yaml.'
  String get turnedOn => 'Alerts turned on in config.yaml.';

  /// en: 'Alerts turned off in config.yaml.'
  String get turnedOff => 'Alerts turned off in config.yaml.';

  /// en: 'Webhook {name} removed.'
  String removed({required Object name}) => 'Webhook ${name} removed.';

  /// en: 'Webhook {name} saved.'
  String saved({required Object name}) => 'Webhook ${name} saved.';

  /// en: 'Test alert sent to {name}.'
  String tested({required Object name}) => 'Test alert sent to ${name}.';

  /// en: 'Test to {name} failed — {reason}'
  String testFailed({required Object name, required Object reason}) => 'Test to ${name} failed — ${reason}';

  /// en: 'Webhook URLs are kept in config.yaml and shown here without their path. Tokens go in the Keychain, never in the file.'
  String get hintMac =>
      'Webhook URLs are kept in config.yaml and shown here without their path. Tokens go in the Keychain, never in the file.';

  /// en: 'Webhook URLs are kept in config.yaml and shown here without their path. Tokens go in the system's credential store, never in the file.'
  String get hint =>
      'Webhook URLs are kept in config.yaml and shown here without their path. Tokens go in the system\'s credential store, never in the file.';
}

// Path: settings.webhook
class Translations$settings$webhook$en {
  Translations$settings$webhook$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Add webhook'
  String get addTitle => 'Add webhook';

  /// en: 'Edit webhook'
  String get editTitle => 'Edit webhook';

  /// en: 'Name'
  String get name => 'Name';

  /// en: 'Format'
  String get format => 'Format';

  /// en: 'URL'
  String get url => 'URL';

  /// en: 'https://hooks.example.com/…'
  String get urlHint => 'https://hooks.example.com/…';

  /// en: 'Leave empty to keep the stored URL'
  String get urlKept => 'Leave empty to keep the stored URL';

  /// en: 'Token'
  String get token => 'Token';

  /// en: 'Optional bearer token, stored in the Keychain'
  String get tokenHintMac => 'Optional bearer token, stored in the Keychain';

  /// en: 'Optional bearer token, stored outside config.yaml'
  String get tokenHint => 'Optional bearer token, stored outside config.yaml';

  /// en: 'Minimum severity'
  String get minSeverity => 'Minimum severity';

  /// en: 'Default'
  String get defaultSeverity => 'Default';

  /// en: 'Events'
  String get events => 'Events';

  /// en: 'All event types'
  String get allEvents => 'All event types';

  /// en: 'Pick at least one event type, or choose all of them.'
  String get noEvents => 'Pick at least one event type, or choose all of them.';

  /// en: 'Webhook saved, but the token could not be stored — {reason}'
  String tokenNotStored({required Object reason}) => 'Webhook saved, but the token could not be stored — ${reason}';
}

// Path: settings.daemon
class Translations$settings$daemon$en {
  Translations$settings$daemon$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Daemon mode'
  String get title => 'Daemon mode';

  /// en: 'The fleet runs in a background LaunchAgent that keeps running after you quit kinhin.'
  String get subtitleMac => 'The fleet runs in a background LaunchAgent that keeps running after you quit kinhin.';

  /// en: 'The fleet runs in a background service that keeps running after you quit kinhin.'
  String get subtitle => 'The fleet runs in a background service that keeps running after you quit kinhin.';

  /// en: 'Installed'
  String get installed => 'Installed';

  /// en: 'Yes'
  String get yes => 'Yes';

  /// en: 'No'
  String get no => 'No';

  /// en: 'Running'
  String get running => 'Running';

  /// en: 'Serving the fleet'
  String get serving => 'Serving the fleet';

  /// en: 'Not serving'
  String get notServing => 'Not serving';

  /// en: 'Restart daemon'
  String get restart => 'Restart daemon';

  /// en: 'Install daemon…'
  String get install => 'Install daemon…';

  /// en: 'Uninstall daemon…'
  String get uninstall => 'Uninstall daemon…';

  /// en: 'Restarting the daemon…'
  String get restarting => 'Restarting the daemon…';

  /// en: 'Installing the daemon…'
  String get installing => 'Installing the daemon…';

  /// en: 'Uninstalling the daemon…'
  String get uninstalling => 'Uninstalling the daemon…';

  /// en: 'Couldn't restart the daemon'
  String get restartFailed => 'Couldn\'t restart the daemon';

  /// en: 'Couldn't install the daemon'
  String get installFailed => 'Couldn\'t install the daemon';

  /// en: 'Couldn't uninstall the daemon'
  String get uninstallFailed => 'Couldn\'t uninstall the daemon';

  /// en: 'Uninstalling stops the fleet. kinhin installs the daemon again the next time it opens.'
  String get uninstallHint => 'Uninstalling stops the fleet. kinhin installs the daemon again the next time it opens.';

  /// en: 'Uninstall the daemon?'
  String get confirmTitle => 'Uninstall the daemon?';

  /// en: 'The fleet stops, its VMs are deleted and running jobs are cancelled. kinhin installs the daemon again the next time it opens.'
  String get confirmMessage =>
      'The fleet stops, its VMs are deleted and running jobs are cancelled. kinhin installs the daemon again the next time it opens.';

  /// en: 'The fleet stops, its instances are deleted and running jobs are cancelled. kinhin installs the daemon again the next time it opens.'
  String get confirmMessageMachine =>
      'The fleet stops, its instances are deleted and running jobs are cancelled. kinhin installs the daemon again the next time it opens.';

  /// en: 'Uninstall'
  String get confirm => 'Uninstall';

  /// en: 'the daemon LaunchAgent is installed but its binary is missing — run `kinhin daemon uninstall` to remove it'
  String get binaryMissing =>
      'the daemon LaunchAgent is installed but its binary is missing — run `kinhin daemon uninstall` to remove it';

  /// en: 'the background daemon is installed but its binary is missing — run `kinhin daemon uninstall` to remove it'
  String get binaryMissingMachine =>
      'the background daemon is installed but its binary is missing — run `kinhin daemon uninstall` to remove it';

  /// en: 'The background daemon runs {daemon}, this app is {app}.'
  String mismatch({required Object daemon, required Object app}) =>
      'The background daemon runs ${daemon}, this app is ${app}.';

  /// en: 'The background daemon runs an older build than this app ({app}).'
  String olderBuild({required Object app}) => 'The background daemon runs an older build than this app (${app}).';

  /// en: 'Use this app’s copy'
  String get useThisCopy => 'Use this app’s copy';
}

// Path: settings.sandbox
class Translations$settings$sandbox$en {
  Translations$settings$sandbox$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Sandbox'
  String get title => 'Sandbox';

  /// en: 'Sandbox users'
  String get users => 'Sandbox users';

  /// en: 'Installed'
  String get ready => 'Installed';

  /// en: 'Not installed'
  String get notInstalled => 'Not installed';

  /// en: 'Needs attention'
  String get needsAttention => 'Needs attention';

  /// en: 'Not checked'
  String get notChecked => 'Not checked';

  /// en: 'This version cannot look at the sandbox users, so they may still be on this Mac.'
  String get unknown => 'This version cannot look at the sandbox users, so they may still be on this Mac.';

  /// en: 'The sandbox users aren't installed. Strict sandboxed tasks are refused until they are.'
  String get missing => 'The sandbox users aren\'t installed. Strict sandboxed tasks are refused until they are.';

  /// en: 'The sandbox users aren't ready. Strict sandboxed tasks may be refused.'
  String get broken => 'The sandbox users aren\'t ready. Strict sandboxed tasks may be refused.';

  /// en: 'Install the sandbox users and their tools in Terminal (one command):'
  String get installWith => 'Install the sandbox users and their tools in Terminal (one command):';

  /// en: 'Repair them in Terminal (one command):'
  String get repairWith => 'Repair them in Terminal (one command):';

  /// en: 'Copy command'
  String get copyCommand => 'Copy command';

  /// en: 'the command that removes the sandbox users'
  String get removal => 'the command that removes the sandbox users';

  /// en: 'To remove the sandbox users (_kinhinsb*) and their home directories, run this in Terminal. It asks for your administrator password and cannot be undone. Strict sandboxed tasks need these users until `kinhin sandbox setup` runs again.'
  String get removeWith =>
      'To remove the sandbox users (_kinhinsb*) and their home directories, run this in Terminal. It asks for your administrator password and cannot be undone. Strict sandboxed tasks need these users until `kinhin sandbox setup` runs again.';
}

// Path: settings.reset
class Translations$settings$reset$en {
  Translations$settings$reset$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Reset'
  String get title => 'Reset';

  /// en: 'Reset kinhin…'
  String get action => 'Reset kinhin…';

  /// en: 'Erase credentials, the daemon, or everything. Three confirmations.'
  String get detail => 'Erase credentials, the daemon, or everything. Three confirmations.';

  /// en: 'Preparing the reset…'
  String get preparing => 'Preparing the reset…';

  /// en: 'Couldn't reset kinhin'
  String get failed => 'Couldn\'t reset kinhin';

  /// en: 'Reset kinhin'
  String get scopeTitle => 'Reset kinhin';

  /// en: 'Pick what to erase. The next screen lists exactly what will be deleted — this cannot be undone.'
  String get scopeMessage =>
      'Pick what to erase. The next screen lists exactly what will be deleted — this cannot be undone.';

  /// en: 'Continue'
  String get next => 'Continue';

  /// en: 'Reset kinhin — {scope}?'
  String planTitle({required Object scope}) => 'Reset kinhin — ${scope}?';

  /// en: 'This will be erased. It cannot be undone.'
  String get planMessage => 'This will be erased. It cannot be undone.';

  /// en: 'Type reset to confirm'
  String get wordTitle => 'Type reset to confirm';

  /// en: 'kinhin will permanently delete everything listed above. There is no undo and nothing is kept.'
  String get wordMessage =>
      'kinhin will permanently delete everything listed above. There is no undo and nothing is kept.';

  /// en: 'type {word}'
  String wordHint({required Object word}) => 'type ${word}';

  /// en: 'Erase'
  String get erase => 'Erase';

  late final Translations$settings$reset$sandboxToo$en sandboxToo = Translations$settings$reset$sandboxToo$en.internal(
    _root,
  );

  /// en: 'Only an administrator can remove the sandbox users. If they are left behind, run this in Terminal:'
  String get sandboxByHand =>
      'Only an administrator can remove the sandbox users. If they are left behind, run this in Terminal:';

  late final Translations$settings$reset$scopes$en scopes = Translations$settings$reset$scopes$en.internal(_root);
  late final Translations$settings$reset$summaries$en summaries = Translations$settings$reset$summaries$en.internal(
    _root,
  );
}

// Path: settings.feedback
class Translations$settings$feedback$en {
  Translations$settings$feedback$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Feedback'
  String get title => 'Feedback';

  /// en: 'Report an issue'
  String get report => 'Report an issue';

  /// en: 'Opens a GitHub issue in your browser.'
  String get hint => 'Opens a GitHub issue in your browser.';

  /// en: 'Feedback and support'
  String get withSupport => 'Feedback and support';
}

// Path: settings.support
class Translations$settings$support$en {
  Translations$settings$support$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Support kinhin'
  String get title => 'Support kinhin';

  /// en: 'kinhin is free and built by one developer.'
  String get subtitle => 'kinhin is free and built by one developer.';

  /// en: 'Support kinhin…'
  String get open => 'Support kinhin…';

  /// en: 'Opens the same sheet as the sidebar star.'
  String get hint => 'Opens the same sheet as the sidebar star.';

  /// en: 'kinhin is free and built by one developer. Donations and sponsors keep it going.'
  String get message => 'kinhin is free and built by one developer. Donations and sponsors keep it going.';

  /// en: 'Monthly or one-time sponsorship, with tiers'
  String get gitHub => 'Monthly or one-time sponsorship, with tiers';

  /// en: 'One-time donation'
  String get payPal => 'One-time donation';

  /// en: 'One-time or $1/month'
  String get coffee => 'One-time or \$1/month';

  /// en: 'Want your logo here?'
  String get wantLogo => 'Want your logo here?';

  /// en: 'Become a sponsor'
  String get becomeSponsor => 'Become a sponsor';
}

// Path: setup.steps
class Translations$setup$steps$en {
  Translations$setup$steps$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Connect your code'
  String get connect => 'Connect your code';

  late final Translations$setup$steps$machine$en machine = Translations$setup$steps$machine$en.internal(_root);

  /// en: 'Review & Start'
  String get review => 'Review & Start';
}

// Path: setup.subtitles
class Translations$setup$subtitles$en {
  Translations$setup$subtitles$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations
  late final Translations$setup$subtitles$connect$en connect = Translations$setup$subtitles$connect$en.internal(_root);

  /// en: 'Install what you need to run jobs. You can add more later in Runtimes.'
  String get machine => 'Install what you need to run jobs. You can add more later in Runtimes.';

  /// en: 'Check the summary, then start. Change any of it later in Accounts and Runtimes.'
  String get review => 'Check the summary, then start. Change any of it later in Accounts and Runtimes.';
}

// Path: setup.buttons
class Translations$setup$buttons$en {
  Translations$setup$buttons$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Skip for now'
  String get skip => 'Skip for now';

  /// en: 'Open config.yaml'
  String get openConfig => 'Open config.yaml';

  /// en: 'Continue'
  String get next => 'Continue';

  /// en: 'Start fleet'
  String get start => 'Start fleet';
}

// Path: setup.blockers
class Translations$setup$blockers$en {
  Translations$setup$blockers$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Connect {forges} and choose a repository, project or group (step 1).'
  String connect({required Object forges}) => 'Connect ${forges} and choose a repository, project or group (step 1).';

  /// en: 'Set up something to run jobs on (step 2): a Linux runtime (Docker or Apple container), or tart for macOS jobs.'
  String get runtime =>
      'Set up something to run jobs on (step 2): a Linux runtime (Docker or Apple container), or tart for macOS jobs.';

  /// en: 'Set up something to run jobs on (step 2): Docker.'
  String get runtimeDocker => 'Set up something to run jobs on (step 2): Docker.';

  /// en: 'Cannot continue yet: {reasons}'
  String label({required Object reasons}) => 'Cannot continue yet: ${reasons}';

  /// en: 'Ready to start.'
  String get none => 'Ready to start.';
}

// Path: setup.mac
class Translations$setup$mac$en {
  Translations$setup$mac$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS jobs (optional)'
  String get title => 'macOS jobs (optional)';

  /// en: 'Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.'
  String get subtitle =>
      'Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.';

  /// en: 'tart'
  String get tart => 'tart';

  /// en: 'Base image'
  String get baseImage => 'Base image';

  /// en: 'Prepare image'
  String get prepare => 'Prepare image';

  /// en: 'Rebuild image…'
  String get rebuild => 'Rebuild image…';

  /// en: 'needs tart first'
  String get needsTart => 'needs tart first';

  /// en: '{image} ready ✓'
  String imageReady({required Object image}) => '${image} ready ✓';

  /// en: '{image} not prepared yet — takes a while, once'
  String imageMissing({required Object image}) => '${image} not prepared yet — takes a while, once';

  /// en: 'Preparing the runner image — this takes a while…'
  String get imageBuilding => 'Preparing the runner image — this takes a while…';

  /// en: 'Preparing the macOS image downloads and stores about {gb} GB and takes roughly {time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.'
  String cost({required Object gb, required Object time}) =>
      'Preparing the macOS image downloads and stores about ${gb} GB and takes roughly ${time}, once. You can start the fleet while it runs: it continues in the background and macOS jobs begin when it finishes. Linux runtimes are much smaller.';

  /// en: 'Extra prepared images, such as one on an Xcode base or a Linux base. Each has its own base and is rebuilt separately. A Linux-named image strips the fleet's `macos` label automatically.'
  String get imagesHint =>
      'Extra prepared images, such as one on an Xcode base or a Linux base. Each has its own base and is rebuilt separately. A Linux-named image strips the fleet\'s `macos` label automatically.';

  /// en: 'tart is serving Linux jobs — its base image is chosen under Linux jobs below. Add a macOS image under More images so macOS jobs still have somewhere to run.'
  String get servesLinux =>
      'tart is serving Linux jobs — its base image is chosen under Linux jobs below. Add a macOS image under More images so macOS jobs still have somewhere to run.';

  /// en: '20 to 60 minutes'
  String get costTime => '20 to 60 minutes';

  /// en: 'Rebuild the runner image?'
  String get rebuildTitle => 'Rebuild the runner image?';

  /// en: 'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.'
  String get rebuildMessage =>
      'This replaces the existing image with a fresh bake from the selected base image and takes a while. Running VMs keep working; new ones use the rebuilt image.';

  /// en: 'Rebuild'
  String get rebuildConfirm => 'Rebuild';
}

// Path: setup.linux
class Translations$setup$linux$en {
  Translations$setup$linux$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Linux jobs (optional)'
  String get title => 'Linux jobs (optional)';

  late final Translations$setup$linux$subtitle$en subtitle = Translations$setup$linux$subtitle$en.internal(_root);

  /// en: 'Set up Linux jobs…'
  String get setUp => 'Set up Linux jobs…';

  /// en: 'No Linux runtime is active.'
  String get none => 'No Linux runtime is active.';

  /// en: 'Apple container'
  String get appleContainer => 'Apple container';

  /// en: 'Docker'
  String get docker => 'Docker';

  /// en: 'Tart (Linux VM)'
  String get tart => 'Tart (Linux VM)';

  /// en: 'Build image…'
  String get buildImage => 'Build image…';

  /// en: 'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).'
  String get macosLabel =>
      'Your fleet labels include “macos”, so macOS jobs would be sent to this Linux VM. In config.yaml, remove “macos” from labels (add “linux” if jobs ask for it).';

  /// en: 'Base image saved. Rebuild the image for it to take effect.'
  String get tartImage => 'Base image saved. Rebuild the image for it to take effect.';

  late final Translations$setup$linux$switchedOn$en switchedOn = Translations$setup$linux$switchedOn$en.internal(_root);

  /// en: 'Choose a Linux runtime'
  String get chooseTitle => 'Choose a Linux runtime';

  /// en: 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.'
  String get chooseHint => 'Pick how this Mac runs Linux jobs. You can change this later in Runtimes.';

  late final Translations$setup$linux$summaries$en summaries = Translations$setup$linux$summaries$en.internal(_root);
  late final Translations$setup$linux$needs$en needs = Translations$setup$linux$needs$en.internal(_root);

  /// en: 'Use it'
  String get use => 'Use it';

  /// en: 'Install & use it'
  String get installAndUse => 'Install & use it';

  /// en: 'Start service & use it'
  String get startAndUse => 'Start service & use it';

  /// en: 'needs tart first'
  String get unavailable => 'needs tart first';
}

// Path: setup.tools
class Translations$setup$tools$en {
  Translations$setup$tools$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'installed ✓'
  String get installed => 'installed ✓';

  /// en: 'not installed'
  String get missing => 'not installed';

  /// en: 'not installed — {reason}'
  String missingBecause({required Object reason}) => 'not installed — ${reason}';

  /// en: 'installed, but its service isn't running'
  String get stopped => 'installed, but its service isn\'t running';

  /// en: 'installed, but it doesn't work — {reason}'
  String stoppedBecause({required Object reason}) => 'installed, but it doesn\'t work — ${reason}';

  /// en: 'not supported — {reason}'
  String unsupported({required Object reason}) => 'not supported — ${reason}';

  /// en: 'Install…'
  String get install => 'Install…';

  /// en: 'Start service'
  String get startService => 'Start service';
}

// Path: setup.install
class Translations$setup$install$en {
  Translations$setup$install$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Install {tool}?'
  String title({required Object tool}) => 'Install ${tool}?';

  /// en: 'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.'
  String get hint =>
      'kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.';

  /// en: 'Install'
  String get confirm => 'Install';

  /// en: 'Copy Command'
  String get copy => 'Copy Command';

  /// en: 'Copied'
  String get copied => 'Copied';

  /// en: 'Download {tool}'
  String download({required Object tool}) => 'Download ${tool}';

  /// en: 'Couldn't start the install'
  String get failed => 'Couldn\'t start the install';

  /// en: 'Homebrew isn't installed'
  String get brewTitle => 'Homebrew isn\'t installed';

  /// en: 'kinhin installs {tool} with Homebrew. Install Homebrew first, or download {tool} yourself.'
  String brewHint({required Object tool}) =>
      'kinhin installs ${tool} with Homebrew. Install Homebrew first, or download ${tool} yourself.';

  /// en: 'Get Homebrew'
  String get getBrew => 'Get Homebrew';
}

// Path: setup.review
class Translations$setup$review$en {
  Translations$setup$review$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Review'
  String get title => 'Review';

  /// en: 'Serving:'
  String get serving => 'Serving:';

  /// en: 'Serving: — not chosen yet'
  String get servingNothing => 'Serving:  — not chosen yet';

  /// en: '• {target} — {forge}, account {name}'
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, account ${name}';

  /// en: 'Runs on: {runtimes}'
  String runsOn({required Object runtimes}) => 'Runs on:  ${runtimes}';

  /// en: 'Image: still being prepared (about {gb} GB). It keeps going in the background; macOS jobs start once it finishes.'
  String image({required Object gb}) =>
      'Image:  still being prepared (about ${gb} GB). It keeps going in the background; macOS jobs start once it finishes.';

  /// en: 'Capacity: {shares}'
  String capacity({required Object shares}) => 'Capacity:  ${shares}';

  /// en: 'Still needed:'
  String get needed => 'Still needed:';

  /// en: '• {what}'
  String item({required Object what}) => '•  ${what}';

  /// en: 'Start the fleet automatically at login'
  String get autostart => 'Start the fleet automatically at login';

  late final Translations$setup$review$labels$en labels = Translations$setup$review$labels$en.internal(_root);

  /// en: 'not chosen yet'
  String get nothingChosen => 'not chosen yet';

  /// en: 'still being prepared (about {gb} GB)'
  String imageShort({required Object gb}) => 'still being prepared (about ${gb} GB)';

  /// en: '{target} — {forge}, account {name}'
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, account ${name}';
}

// Path: setup.runsOn
class Translations$setup$runsOn$en {
  Translations$setup$runsOn$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'macOS jobs (tart)'
  String get mac => 'macOS jobs (tart)';

  /// en: 'macOS jobs (tart) and Linux jobs ({linux})'
  String both({required Object linux}) => 'macOS jobs (tart) and Linux jobs (${linux})';

  /// en: 'Linux jobs only ({linux}) — macOS jobs need tart, which isn't set up'
  String linux({required Object linux}) => 'Linux jobs only (${linux}) — macOS jobs need tart, which isn\'t set up';

  /// en: 'Linux jobs ({linux})'
  String linuxHost({required Object linux}) => 'Linux jobs (${linux})';

  /// en: 'nothing yet'
  String get nothing => 'nothing yet';
}

// Path: setup.tune
class Translations$setup$tune$en {
  Translations$setup$tune$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Tune it (optional)'
  String get title => 'Tune it (optional)';

  /// en: 'Split your capacity and see how toolchains work.'
  String get subtitle => 'Split your capacity and see how toolchains work.';

  late final Translations$setup$tune$single$en single = Translations$setup$tune$single$en.internal(_root);

  /// en: 'Shares always total 100%. {runtime} gets what the others leave: {percent}%.'
  String shares({required Object runtime, required Object percent}) =>
      'Shares always total 100%. ${runtime} gets what the others leave: ${percent}%.';

  /// en: '{runtime}, share in %'
  String share({required Object runtime}) => '${runtime}, share in %';

  /// en: 'Toolchains'
  String get toolchains => 'Toolchains';

  /// en: 'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo's .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.'
  String get intro =>
      'Every repo needs its own toolchains, and nothing is chosen in this app. Declare them in the repo\'s .kinhin/config.yml (or the older .kinhin.yml; enabled by a projects: entry with repo_file: true in config.yaml), or list them directly under projects[].toolchains in config.yaml.';

  /// en: 'In the repo: .kinhin/config.yml'
  String get repoTitle => 'In the repo: .kinhin/config.yml';

  /// en: 'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.'
  String get repoNote =>
      'Commit this as .kinhin/config.yml in the repo, then enable it in config.yaml with the second snippet.';

  /// en: 'In config.yaml: honor the repo file'
  String get honorTitle => 'In config.yaml: honor the repo file';

  late final Translations$setup$tune$honorNote$en honorNote = Translations$setup$tune$honorNote$en.internal(_root);

  /// en: 'In config.yaml: toolchains listed directly'
  String get directTitle => 'In config.yaml: toolchains listed directly';

  /// en: 'No repo file needed. These versions apply to every matching repo.'
  String get directNote => 'No repo file needed. These versions apply to every matching repo.';

  /// en: 'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.'
  String get none =>
      'Repos with neither get the plain base image, with no toolchains baked in. Their jobs can still run `kinhin-toolchain install` per job.';

  /// en: 'Read the docs: per-project toolchains'
  String get docs => 'Read the docs: per-project toolchains';
}

// Path: system.failure
class Translations$system$failure$en {
  Translations$system$failure$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'kinhin hit a problem'
  String get title => 'kinhin hit a problem';

  /// en: 'kinhin crashed unexpectedly: {reason} Logs: ~/Library/Application Support/Kinhin/logs/'
  String message({required Object reason}) =>
      'kinhin crashed unexpectedly:\n\n${reason}\n\nLogs: ~/Library/Application Support/Kinhin/logs/';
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

  /// en: 'Schedule a script or command. Each run gets a fresh container or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.'
  String get textMachine =>
      'Schedule a script or command. Each run gets a fresh container or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.';
}

// Path: tasks.gallery
class Translations$tasks$gallery$en {
  Translations$tasks$gallery$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Gallery…'
  String get button => 'Gallery…';

  /// en: '‹ Tasks'
  String get back => '‹ Tasks';

  /// en: 'Task gallery'
  String get title => 'Task gallery';

  /// en: 'Ready-made tasks. Customize one, then add it to your setup. Add the same one again with a new name.'
  String get subtitle =>
      'Ready-made tasks. Customize one, then add it to your setup. Add the same one again with a new name.';

  /// en: 'Customize…'
  String get customize => 'Customize…';

  /// en: 'From the gallery · {name}'
  String from({required Object name}) => 'From the gallery · ${name}';

  late final Translations$tasks$gallery$dependencyAudit$en dependencyAudit =
      Translations$tasks$gallery$dependencyAudit$en.internal(_root);
  late final Translations$tasks$gallery$staleBranches$en staleBranches =
      Translations$tasks$gallery$staleBranches$en.internal(_root);
  late final Translations$tasks$gallery$outdatedDependencies$en outdatedDependencies =
      Translations$tasks$gallery$outdatedDependencies$en.internal(_root);
  late final Translations$tasks$gallery$endpointUptime$en endpointUptime =
      Translations$tasks$gallery$endpointUptime$en.internal(_root);
  late final Translations$tasks$gallery$certificateExpiry$en certificateExpiry =
      Translations$tasks$gallery$certificateExpiry$en.internal(_root);
  late final Translations$tasks$gallery$apiReport$en apiReport = Translations$tasks$gallery$apiReport$en.internal(
    _root,
  );
  late final Translations$tasks$gallery$repositoryMirror$en repositoryMirror =
      Translations$tasks$gallery$repositoryMirror$en.internal(_root);
  late final Translations$tasks$gallery$aiReview$en aiReview = Translations$tasks$gallery$aiReview$en.internal(_root);
  late final Translations$tasks$gallery$fields$en fields = Translations$tasks$gallery$fields$en.internal(_root);
  late final Translations$tasks$gallery$levels$en levels = Translations$tasks$gallery$levels$en.internal(_root);
  late final Translations$tasks$gallery$problems$en problems = Translations$tasks$gallery$problems$en.internal(_root);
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

  /// en: '{sandboxed} sandboxed · {unisolated} unisolated'
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} sandboxed · ${unisolated} unisolated';

  /// en: '{n} in Docker'
  String docker({required Object n}) => '${n} in Docker';

  /// en: '{n} waiting'
  String waiting({required Object n}) => '${n} waiting';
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

  /// en: '{name} can't run on this machine with its isolation and runtime. Change them in config.yaml.'
  String cannotRun({required Object name}) =>
      '${name} can\'t run on this machine with its isolation and runtime. Change them in config.yaml.';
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

  /// en: 'Waiting for a free slot · since {time}'
  String waiting({required Object time}) => 'Waiting for a free slot · since ${time}';

  /// en: 'The run starts by itself as soon as a slot is free: {reason}'
  String slot({required Object reason}) => 'The run starts by itself as soon as a slot is free: ${reason}';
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

  /// en: 'waiting'
  String get waiting => 'waiting';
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

  /// en: 'The daemon doesn't say how the check is going, and it may still run: {reason}'
  String silent({required Object reason}) =>
      'The daemon doesn\'t say how the check is going, and it may still run: ${reason}';

  /// en: 'Cancel check'
  String get cancel => 'Cancel check';

  late final Translations$tasks$check$close$en close = Translations$tasks$check$close$en.internal(_root);

  /// en: 'Checked {time}'
  String checked({required Object time}) => 'Checked ${time}';

  /// en: 'Not checked yet. A check starts the task's VM, container or sandbox once and runs the command as written.'
  String get never =>
      'Not checked yet. A check starts the task\'s VM, container or sandbox once and runs the command as written.';

  /// en: 'Not checked yet. A check starts the task's container or sandbox once and runs the command as written.'
  String get neverMachine =>
      'Not checked yet. A check starts the task\'s container or sandbox once and runs the command as written.';

  /// en: 'Checking a task needs a newer daemon.'
  String get needsNewer => 'Checking a task needs a newer daemon.';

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

  /// en: 'Something here looked like a credential, so the daemon hides it.'
  String get masked => 'Something here looked like a credential, so the daemon hides it.';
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

  /// en: 'What looks like a credential is hidden here as [REDACTED]. What you leave as it is keeps its value.'
  String get masked =>
      'What looks like a credential is hidden here as [REDACTED]. What you leave as it is keeps its value.';

  /// en: 'It can be saved, but not run on this machine: {reason}'
  String cannotRunHere({required Object reason}) => 'It can be saved, but not run on this machine: ${reason}';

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

  /// en: 'A fresh, locked-down Docker container per run, deleted afterwards. It shares one Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools the check lists. Leave the image empty to use the one your Docker runners use.'
  String get dockerHelpMachine =>
      'A fresh, locked-down Docker container per run, deleted afterwards. It shares one Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools the check lists. Leave the image empty to use the one your Docker runners use.';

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

  /// en: 'Runs once in a sandbox: in an empty folder, without network or your files. Nothing is scheduled.'
  String get subtitle =>
      'Runs once in a sandbox: in an empty folder, without network or your files. Nothing is scheduled.';

  /// en: 'Command'
  String get command => 'Command';

  /// en: 'Timeout'
  String get timeout => 'Timeout';

  /// en: 'Run'
  String get run => 'Run';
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

  /// en: 'No job here runs in a Tart VM, so no image is made for single repos. Their jobs use the base image.'
  String get noProjectImages =>
      'No job here runs in a Tart VM, so no image is made for single repos. Their jobs use the base image.';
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

  /// en: 'being built'
  String get building => 'being built';

  /// en: 'made before the first job that needs it'
  String get missing => 'made before the first job that needs it';

  /// en: 'could not be built: {reason}'
  String failed({required Object reason}) => 'could not be built: ${reason}';

  /// en: 'not known: {reason}'
  String unclear({required Object reason}) => 'not known: ${reason}';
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

  /// en: 'kinhin does not know: {names}'
  String unmatched({required Object names}) => 'kinhin does not know: ${names}';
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

  /// en: 'The jobs run in Linux containers with a copy of {folder}, including .git and files such as .env. Their steps can read all of it and reach the internet, so test only files you trust.'
  String reach({required Object folder}) =>
      'The jobs run in Linux containers with a copy of ${folder}, including .git and files such as .env. Their steps can read all of it and reach the internet, so test only files you trust.';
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

  /// en: 'The build runs in a container that sees all of {folder}, also .git and files such as .env. It runs the project’s own scripts and can reach the internet, so build only videos you trust.'
  String reach({required Object folder}) =>
      'The build runs in a container that sees all of ${folder}, also .git and files such as .env. It runs the project’s own scripts and can reach the internet, so build only videos you trust.';

  /// en: 'Make Video'
  String get make => 'Make Video';

  /// en: 'Music'
  String get music => 'Music';

  /// en: 'Search free music (CC0 and public domain)'
  String get searchHint => 'Search free music (CC0 and public domain)';

  /// en: 'Your search words go to Openverse.'
  String get searchNote => 'Your search words go to Openverse.';

  /// en: 'Search'
  String get search => 'Search';

  /// en: 'Add to video'
  String get addToVideo => 'Add to video';

  /// en: 'built in'
  String get builtIn => 'built in';

  /// en: 'Music in this video: {track}'
  String current({required Object track}) => 'Music in this video: ${track}';

  /// en: 'Added “{title}” to {video}.'
  String added({required Object title, required Object video}) => 'Added “${title}” to ${video}.';

  /// en: 'Saved “{title}”. Add this to the video's config: {lines}'
  String saved({required Object title, required Object lines}) =>
      'Saved “${title}”. Add this to the video\'s config:\n${lines}';

  /// en: 'Name this track with the video: {credit}'
  String credit({required Object credit}) => 'Name this track with the video: ${credit}';

  /// en: 'Licenses are as declared by the source. You are responsible for how you use a track.'
  String get license => 'Licenses are as declared by the source. You are responsible for how you use a track.';
}

// Path: tray.label
class Translations$tray$label$en {
  Translations$tray$label$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'kinhin, not running'
  String get notRunning => 'kinhin, not running';

  /// en: 'kinhin, starting'
  String get starting => 'kinhin, starting';

  /// en: 'kinhin, stopping'
  String get stopping => 'kinhin, stopping';

  /// en: '(one) {kinhin, {n} runner} (other) {kinhin, {n} runners}'
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'kinhin, ${n} runner',
    other: 'kinhin, ${n} runners',
  );

  /// en: '(one) {kinhin, {n} runner, paused} (other) {kinhin, {n} runners, paused}'
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(
    n,
    one: 'kinhin, ${n} runner, paused',
    other: 'kinhin, ${n} runners, paused',
  );

  /// en: 'kinhin, updating the queue'
  String get updatingQueue => 'kinhin, updating the queue';
}

// Path: tray.status
class Translations$tray$status$en {
  Translations$tray$status$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{state} — queue {queue} · desired {desired} · cap {cap}'
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — queue ${queue} · desired ${desired} · cap ${cap}';

  /// en: 'auto-resume: releases when the queue is empty'
  String get autoResume => 'auto-resume: releases when the queue is empty';

  /// en: 'queue age: {n}s old'
  String queueAge({required Object n}) => 'queue age: ${n}s old';

  /// en: 'queue age: {n}s old (stale — a forge poll failed or the engine is stopped)'
  String queueAgeStale({required Object n}) =>
      'queue age: ${n}s old (stale — a forge poll failed or the engine is stopped)';

  /// en: 'checking every {seconds}s ({reason})'
  String slowed({required Object seconds, required Object reason}) => 'checking every ${seconds}s (${reason})';

  /// en: 'forge API budget is running low; polling is slowed until it resets at {time}'
  String apiBudget({required Object time}) =>
      'forge API budget is running low; polling is slowed until it resets at ${time}';

  /// en: 'tries again by itself at {time}'
  String retry({required Object time}) => 'tries again by itself at ${time}';
}

// Path: accounts.status.stored
class Translations$accounts$status$stored$en {
  Translations$accounts$status$stored$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Token stored in your Keychain ✓ — paste a new one only to replace it.'
  String get mac => 'Token stored in your Keychain ✓ — paste a new one only to replace it.';

  /// en: 'Token stored on this machine ✓ — paste a new one only to replace it.'
  String get computer => 'Token stored on this machine ✓ — paste a new one only to replace it.';
}

// Path: accounts.status.locked
class Translations$accounts$status$locked$en {
  Translations$accounts$status$locked$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Keychain error — {reason}'
  String mac({required Object reason}) => 'Keychain error — ${reason}';

  /// en: 'Credential store error — {reason}'
  String computer({required Object reason}) => 'Credential store error — ${reason}';
}

// Path: accounts.status.probe
class Translations$accounts$status$probe$en {
  Translations$accounts$status$probe$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: '{forge} can't be reached at this address, so the token was not checked. Check the server address and this machine's connection.'
  String unreachable({required Object forge}) =>
      '${forge} can\'t be reached at this address, so the token was not checked. Check the server address and this machine\'s connection.';

  /// en: '{forge} answers, but refuses this token. Create a new one and paste it.'
  String tokenRefused({required Object forge}) =>
      '${forge} answers, but refuses this token. Create a new one and paste it.';

  /// en: '{forge} knows this token, but it lacks a permission. Add the permission, or create a new one.'
  String missingPermission({required Object forge}) =>
      '${forge} knows this token, but it lacks a permission. Add the permission, or create a new one.';

  /// en: '{forge} finds nothing by this name that the token may see. Check the name, or the token's access to it.'
  String notFound({required Object forge}) =>
      '${forge} finds nothing by this name that the token may see. Check the name, or the token\'s access to it.';

  /// en: '{forge} allows no more requests for now. Wait a while and try again; the token may be fine.'
  String rateLimited({required Object forge}) =>
      '${forge} allows no more requests for now. Wait a while and try again; the token may be fine.';

  /// en: '{forge} has a problem of its own at the moment. Try again later; the token may be fine.'
  String serverError({required Object forge}) =>
      '${forge} has a problem of its own at the moment. Try again later; the token may be fine.';

  /// en: 'The token was not sent, because this address is not encrypted. Use one that begins with https://.'
  String get insecureAddress =>
      'The token was not sent, because this address is not encrypted. Use one that begins with https://.';
}

// Path: accounts.card.gitHubHint
class Translations$accounts$card$gitHubHint$en {
  Translations$accounts$card$gitHubHint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in your Keychain, never in a file. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).'
  String get mac =>
      'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in your Keychain, never in a file. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).';

  /// en: 'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in this machine's credential store, never in config.yaml. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).'
  String get computer =>
      'Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in this machine\'s credential store, never in config.yaml. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class Translations$accounts$card$hint$en {
  Translations$accounts$card$hint$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in your Keychain, never in a file.'
  String get mac =>
      'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in your Keychain, never in a file.';

  /// en: 'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in this machine's credential store, never in config.yaml.'
  String get computer =>
      'Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in this machine\'s credential store, never in config.yaml.';
}

// Path: accounts.needs.kinds
class Translations$accounts$needs$kinds$en {
  Translations$accounts$needs$kinds$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Fine-grained token'
  String get fineGrained => 'Fine-grained token';

  /// en: 'Classic token'
  String get classic => 'Classic token';

  /// en: '{kind}, one repository'
  String oneRepository({required Object kind}) => '${kind}, one repository';

  /// en: '{kind}, whole organization'
  String organization({required Object kind}) => '${kind}, whole organization';

  /// en: 'Access token'
  String get access => 'Access token';

  /// en: 'Personal access token'
  String get personal => 'Personal access token';

  /// en: 'Project or group access token'
  String get projectOrGroup => 'Project or group access token';

  /// en: 'API access token'
  String get api => 'API access token';

  /// en: 'Repository access token'
  String get repository => 'Repository access token';

  /// en: 'Workspace access token'
  String get workspace => 'Workspace access token';
}

// Path: accounts.needs.github
class Translations$accounts$needs$github$en {
  Translations$accounts$needs$github$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository access: only '{scope}''
  String onlyRepository({required Object scope}) => 'Repository access: only \'${scope}\'';

  /// en: 'Repository permissions → Administration: Read and write (register and remove runners)'
  String get administration => 'Repository permissions → Administration: Read and write (register and remove runners)';

  /// en: 'Repository permissions → Actions: Read-only (see queued and running jobs)'
  String get actions => 'Repository permissions → Actions: Read-only (see queued and running jobs)';

  /// en: 'Repository permissions → Metadata: Read-only (added automatically)'
  String get metadata => 'Repository permissions → Metadata: Read-only (added automatically)';

  /// en: 'Resource owner: the organization '{scope}''
  String owner({required Object scope}) => 'Resource owner: the organization \'${scope}\'';

  /// en: 'Repository access: All repositories'
  String get allRepositories => 'Repository access: All repositories';

  /// en: 'Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only fine-grained permission org endpoints accept)'
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only fine-grained permission org endpoints accept)';

  /// en: 'Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs access; GitHub has no organization-level runs permission for tokens)'
  String get orgActions =>
      'Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs access; GitHub has no organization-level runs permission for tokens)';

  /// en: 'Scope: repo'
  String get classicRepository => 'Scope: repo';

  /// en: 'Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners'
  String get classicOrganization =>
      'Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners';

  /// en: 'Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no org-level runs endpoint) — kinhin reads each repository's runs separately.'
  String get note =>
      'Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no org-level runs endpoint) — kinhin reads each repository\'s runs separately.';
}

// Path: accounts.needs.gitea
class Translations$accounts$needs$gitea$en {
  Translations$accounts$needs$gitea$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scope: write:repository (register and remove runners, read queued jobs, list repositories)'
  String get repository => 'Scope: write:repository (register and remove runners, read queued jobs, list repositories)';

  /// en: 'Scope: write:organization (register and remove the organization's runners)'
  String get organization => 'Scope: write:organization (register and remove the organization\'s runners)';

  /// en: 'Scope: read:repository (list repositories, read queued jobs)'
  String get read => 'Scope: read:repository (list repositories, read queued jobs)';

  /// en: 'Organization scope only — {scope}'
  String onlyOrganization({required Object scope}) => 'Organization scope only — ${scope}';

  /// en: 'The token's user must own the repository (or be an administrator); scopes alone aren't enough.'
  String get repositoryNote =>
      'The token\'s user must own the repository (or be an administrator); scopes alone aren\'t enough.';

  /// en: 'The token's user must own the organization (or be an administrator); scopes alone aren't enough.'
  String get organizationNote =>
      'The token\'s user must own the organization (or be an administrator); scopes alone aren\'t enough.';
}

// Path: accounts.needs.gitlab
class Translations$accounts$needs$gitlab$en {
  Translations$accounts$needs$gitlab$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scopes: create_runner, manage_runner, read_api (or api)'
  String get scopes => 'Scopes: create_runner, manage_runner, read_api (or api)';

  /// en: 'Role: Maintainer (project) or Owner (group)'
  String get role => 'Role: Maintainer (project) or Owner (group)';

  /// en: 'Creating runners needs Maintainer on a project or Owner on a group, and GitLab 16.0 or later.'
  String get note => 'Creating runners needs Maintainer on a project or Owner on a group, and GitLab 16.0 or later.';
}

// Path: accounts.needs.buildkite
class Translations$accounts$needs$buildkite$en {
  Translations$accounts$needs$buildkite$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Organization access: {name}'
  String organization({required Object name}) => 'Organization access: ${name}';

  /// en: 'Organization access: the organization to serve'
  String get anyOrganization => 'Organization access: the organization to serve';

  /// en: 'REST API scopes: {scopes}'
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';

  /// en: 'kinhin creates a cluster agent token ("kinhin: <account>") for its agents and replaces it on each start.'
  String get note =>
      'kinhin creates a cluster agent token ("kinhin: <account>") for its agents and replaces it on each start.';
}

// Path: accounts.needs.azuredevops
class Translations$accounts$needs$azuredevops$en {
  Translations$accounts$needs$azuredevops$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scope: Agent Pools (Read & manage) — nothing else'
  String get scope => 'Scope: Agent Pools (Read & manage) — nothing else';

  /// en: 'Role: Administrator on the agent pool'
  String get role => 'Role: Administrator on the agent pool';

  /// en: 'Agents register with this token, so it is copied into every runner instance: use a dedicated token with only this scope.'
  String get note =>
      'Agents register with this token, so it is copied into every runner instance: use a dedicated token with only this scope.';
}

// Path: accounts.needs.bitbucket
class Translations$accounts$needs$bitbucket$en {
  Translations$accounts$needs$bitbucket$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Scopes: runner:write, runner:read, pipeline:read (repository tokens)'
  String get repository => 'Scopes: runner:write, runner:read, pipeline:read (repository tokens)';

  /// en: 'Scopes: runner (or runner:write + runner:read), pipeline (or pipeline:read)'
  String get workspace => 'Scopes: runner (or runner:write + runner:read), pipeline (or pipeline:read)';

  /// en: 'App passwords do not cover runners — use a workspace or repository access token. kinhin creates one runner per instance and captures its OAuth secret at creation.'
  String get note =>
      'App passwords do not cover runners — use a workspace or repository access token. kinhin creates one runner per instance and captures its OAuth secret at creation.';
}

// Path: diagnostics.checks.parts
class Translations$diagnostics$checks$parts$en {
  Translations$diagnostics$checks$parts$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Alerts'
  String get alerts => 'Alerts';

  /// en: 'Jobs on the machine itself'
  String get hostRuntime => 'Jobs on the machine itself';

  /// en: 'Installation'
  String get install => 'Installation';

  /// en: 'Sandbox users'
  String get sandboxUsers => 'Sandbox users';

  /// en: 'Storage'
  String get storage => 'Storage';
}

// Path: diagnostics.logs.find
class Translations$diagnostics$logs$find$en {
  Translations$diagnostics$logs$find$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Find in the log'
  String get field => 'Find in the log';

  /// en: '{n} of {total}'
  String count({required Object n, required Object total}) => '${n} of ${total}';

  /// en: 'No matches'
  String get none => 'No matches';

  /// en: 'Previous match'
  String get previous => 'Previous match';

  /// en: 'Next match'
  String get next => 'Next match';

  /// en: 'Close the find bar'
  String get close => 'Close the find bar';
}

// Path: fleet.lane.isolation
class Translations$fleet$lane$isolation$en {
  Translations$fleet$lane$isolation$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'VM'
  String get vm => 'VM';

  /// en: 'Container'
  String get container => 'Container';

  /// en: 'Unisolated'
  String get none => 'Unisolated';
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

// Path: settings.launch.modes
class Translations$settings$launch$modes$en {
  Translations$settings$launch$modes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Window + menu bar'
  String get windowAndMenuBar => 'Window + menu bar';

  /// en: 'Window + system tray'
  String get windowAndMenuBarMachine => 'Window + system tray';

  /// en: 'Window only'
  String get windowOnly => 'Window only';

  /// en: 'Menu bar only'
  String get menuBarOnly => 'Menu bar only';

  /// en: 'System tray only'
  String get menuBarOnlyMachine => 'System tray only';
}

// Path: settings.launch.effects
class Translations$settings$launch$effects$en {
  Translations$settings$launch$effects$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Opens a fleet window and keeps the ○ in the menu bar.'
  String get windowAndMenuBar => 'Opens a fleet window and keeps the ○ in the menu bar.';

  /// en: 'Opens a fleet window and keeps the ○ in the system tray.'
  String get windowAndMenuBarMachine => 'Opens a fleet window and keeps the ○ in the system tray.';

  /// en: 'A normal app — no menu bar item; closing the window quits kinhin.'
  String get windowOnly => 'A normal app — no menu bar item; closing the window quits kinhin.';

  /// en: 'A normal app — no system tray icon; closing the window quits kinhin.'
  String get windowOnlyMachine => 'A normal app — no system tray icon; closing the window quits kinhin.';

  /// en: 'The classic tray app — open the window any time from the menu.'
  String get menuBarOnly => 'The classic tray app — open the window any time from the menu.';
}

// Path: settings.launch.loginFailed
class Translations$settings$launch$loginFailed$en {
  Translations$settings$launch$loginFailed$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Launch at login'
  String get title => 'Launch at login';

  /// en: 'kinhin needs your approval to open at login. Approve it in System Settings → General → Login Items.'
  String get needsApproval =>
      'kinhin needs your approval to open at login. Approve it in System Settings → General → Login Items.';

  /// en: 'kinhin could not be added to your login items: {reason}'
  String notAdded({required Object reason}) => 'kinhin could not be added to your login items: ${reason}';

  /// en: 'kinhin could not be set to open at login: {reason}'
  String notAddedMachine({required Object reason}) => 'kinhin could not be set to open at login: ${reason}';

  /// en: 'kinhin could not be removed from your login items: {reason}'
  String notRemoved({required Object reason}) => 'kinhin could not be removed from your login items: ${reason}';

  /// en: 'kinhin still opens at login: {reason}'
  String notRemovedMachine({required Object reason}) => 'kinhin still opens at login: ${reason}';
}

// Path: settings.reset.sandboxToo
class Translations$settings$reset$sandboxToo$en {
  Translations$settings$reset$sandboxToo$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Remove sandbox users too?'
  String get title => 'Remove sandbox users too?';

  /// en: 'The "Everything" scope also removes the kinhin sandbox users (_kinhinsb*) and their home directories. This cannot be undone.'
  String get message =>
      'The "Everything" scope also removes the kinhin sandbox users (_kinhinsb*) and their home directories. This cannot be undone.';

  /// en: 'Remove them'
  String get confirm => 'Remove them';
}

// Path: settings.reset.scopes
class Translations$settings$reset$scopes$en {
  Translations$settings$reset$scopes$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Config & credentials'
  String get config => 'Config & credentials';

  /// en: 'Daemon'
  String get daemon => 'Daemon';

  /// en: 'Sandbox users'
  String get sandbox => 'Sandbox users';

  /// en: 'Everything'
  String get all => 'Everything';
}

// Path: settings.reset.summaries
class Translations$settings$reset$summaries$en {
  Translations$settings$reset$summaries$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Delete the config file, every stored token, logs and local state. VMs, images, the toolchain cache and the daemon are kept.'
  String get config =>
      'Delete the config file, every stored token, logs and local state. VMs, images, the toolchain cache and the daemon are kept.';

  /// en: 'Delete the config file, every stored token, logs and local state. Containers, images, the toolchain cache and the daemon are kept.'
  String get configMachine =>
      'Delete the config file, every stored token, logs and local state. Containers, images, the toolchain cache and the daemon are kept.';

  /// en: 'Stop the fleet and remove the background daemon. Everything else is kept; `kinhin daemon install` reinstalls it.'
  String get daemon =>
      'Stop the fleet and remove the background daemon. Everything else is kept; `kinhin daemon install` reinstalls it.';

  /// en: 'Remove the kinhin sandbox users (_kinhinsb*) and their home directories under /private/var/kinhin-sandbox. Everything else is kept; `kinhin sandbox setup` recreates them.'
  String get sandbox =>
      'Remove the kinhin sandbox users (_kinhinsb*) and their home directories under /private/var/kinhin-sandbox. Everything else is kept; `kinhin sandbox setup` recreates them.';

  /// en: 'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, the toolchain cache, and the kinhin sandbox users.'
  String get allMac =>
      'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, the toolchain cache, and the kinhin sandbox users.';

  /// en: 'A factory reset: config, tokens, logs, state, the daemon and the toolchain cache.'
  String get all => 'A factory reset: config, tokens, logs, state, the daemon and the toolchain cache.';
}

// Path: setup.steps.machine
class Translations$setup$steps$machine$en {
  Translations$setup$steps$machine$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Get this Mac ready'
  String get mac => 'Get this Mac ready';

  /// en: 'Get this machine ready'
  String get computer => 'Get this machine ready';
}

// Path: setup.subtitles.connect
class Translations$setup$subtitles$connect$en {
  Translations$setup$subtitles$connect$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Pick every forge kinhin should serve and paste a token. It stays in your Keychain.'
  String get mac => 'Pick every forge kinhin should serve and paste a token. It stays in your Keychain.';

  /// en: 'Pick every forge kinhin should serve and paste a token. It stays in this machine's credential store.'
  String get computer =>
      'Pick every forge kinhin should serve and paste a token. It stays in this machine\'s credential store.';
}

// Path: setup.linux.subtitle
class Translations$setup$linux$subtitle$en {
  Translations$setup$linux$subtitle$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Turn one on to run Linux workflows. Without tart, this is all you need.'
  String get mac => 'Turn one on to run Linux workflows. Without tart, this is all you need.';

  /// en: 'Turn it on to run Linux workflows.'
  String get computer => 'Turn it on to run Linux workflows.';
}

// Path: setup.linux.switchedOn
class Translations$setup$linux$switchedOn$en {
  Translations$setup$linux$switchedOn$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'tart isn't installed, so {runtime} is on for Linux jobs. Change it below any time.'
  String mac({required Object runtime}) =>
      'tart isn\'t installed, so ${runtime} is on for Linux jobs. Change it below any time.';

  /// en: '{runtime} is installed, so it is on for Linux jobs. Change it any time.'
  String computer({required Object runtime}) =>
      '${runtime} is installed, so it is on for Linux jobs. Change it any time.';
}

// Path: setup.linux.summaries
class Translations$setup$linux$summaries$en {
  Translations$setup$linux$summaries$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.'
  String get appleContainer =>
      'VM-grade isolation, no daemon, high density, 8 GB/instance — Debian/Ubuntu-based image only, no amd64, beta.';

  /// en: 'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.'
  String get docker =>
      'Highest density if a Docker provider already runs; amd64 via emulation with JIT/Go/Java/.NET caveats; shared kernel.';

  /// en: 'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.'
  String get tart =>
      'Full control: your distro, kernel modules, long sudo; lowest density, 50 GB/instance, needs an ISO or published image.';
}

// Path: setup.linux.needs
class Translations$setup$linux$needs$en {
  Translations$setup$linux$needs$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Apple container CLI (brew install container)'
  String get appleContainer => 'Apple container CLI (brew install container)';

  /// en: 'Docker Desktop, OrbStack or colima'
  String get docker => 'Docker Desktop, OrbStack or colima';

  /// en: 'tart (for macOS VMs too)'
  String get tart => 'tart (for macOS VMs too)';
}

// Path: setup.review.labels
class Translations$setup$review$labels$en {
  Translations$setup$review$labels$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Serving'
  String get serving => 'Serving';

  /// en: 'Runs on'
  String get runsOn => 'Runs on';

  /// en: 'Image'
  String get image => 'Image';

  /// en: 'Capacity'
  String get capacity => 'Capacity';

  /// en: 'Still needed'
  String get needed => 'Still needed';
}

// Path: setup.tune.single
class Translations$setup$tune$single$en {
  Translations$setup$tune$single$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Only one runtime is enabled, so there's nothing to split. Enable another on the previous step (Docker, Apple container or tart) to divide this Mac's capacity.'
  String get mac =>
      'Only one runtime is enabled, so there\'s nothing to split. Enable another on the previous step (Docker, Apple container or tart) to divide this Mac\'s capacity.';

  /// en: 'Only one runtime is enabled, so there's nothing to split.'
  String get computer => 'Only one runtime is enabled, so there\'s nothing to split.';
}

// Path: setup.tune.honorNote
class Translations$setup$tune$honorNote$en {
  Translations$setup$tune$honorNote$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Off by default: a repo file chooses what is installed on this Mac.'
  String get mac => 'Off by default: a repo file chooses what is installed on this Mac.';

  /// en: 'Off by default: a repo file chooses what is installed on this machine.'
  String get computer => 'Off by default: a repo file chooses what is installed on this machine.';
}

// Path: tasks.gallery.dependencyAudit
class Translations$tasks$gallery$dependencyAudit$en {
  Translations$tasks$gallery$dependencyAudit$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Nightly dependency audit'
  String get name => 'Nightly dependency audit';

  /// en: 'Clones the repository, runs npm audit, and saves audit.json as an artifact. The run fails when an advisory at or above the level is found, which raises an alert.'
  String get purpose =>
      'Clones the repository, runs npm audit, and saves audit.json as an artifact. The run fails when an advisory at or above the level is found, which raises an alert.';
}

// Path: tasks.gallery.staleBranches
class Translations$tasks$gallery$staleBranches$en {
  Translations$tasks$gallery$staleBranches$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Stale branches'
  String get name => 'Stale branches';

  /// en: 'Lists the branches of a repository with no commit in the given number of days, as stale-branches.txt. It only reports, and deletes nothing.'
  String get purpose =>
      'Lists the branches of a repository with no commit in the given number of days, as stale-branches.txt. It only reports, and deletes nothing.';
}

// Path: tasks.gallery.outdatedDependencies
class Translations$tasks$gallery$outdatedDependencies$en {
  Translations$tasks$gallery$outdatedDependencies$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Outdated dependencies'
  String get name => 'Outdated dependencies';

  /// en: 'Installs a repository's npm dependencies and saves what is outdated as outdated.json. It never fails for outdated packages, only when the check itself breaks.'
  String get purpose =>
      'Installs a repository\'s npm dependencies and saves what is outdated as outdated.json. It never fails for outdated packages, only when the check itself breaks.';
}

// Path: tasks.gallery.endpointUptime
class Translations$tasks$gallery$endpointUptime$en {
  Translations$tasks$gallery$endpointUptime$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Endpoint uptime'
  String get name => 'Endpoint uptime';

  /// en: 'Requests a URL every 15 minutes and fails, which raises an alert, when the status is not the expected one or the request times out.'
  String get purpose =>
      'Requests a URL every 15 minutes and fails, which raises an alert, when the status is not the expected one or the request times out.';
}

// Path: tasks.gallery.certificateExpiry
class Translations$tasks$gallery$certificateExpiry$en {
  Translations$tasks$gallery$certificateExpiry$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Certificate expiry'
  String get name => 'Certificate expiry';

  /// en: 'Warn before a host's TLS certificate expires.'
  String get purpose => 'Warn before a host\'s TLS certificate expires.';
}

// Path: tasks.gallery.apiReport
class Translations$tasks$gallery$apiReport$en {
  Translations$tasks$gallery$apiReport$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'API report'
  String get name => 'API report';

  /// en: 'Fetch a report from an API with a token kept in the Keychain.'
  String get purpose => 'Fetch a report from an API with a token kept in the Keychain.';

  /// en: 'Fetch a report from an API with a token that the daemon keeps.'
  String get purposeOther => 'Fetch a report from an API with a token that the daemon keeps.';
}

// Path: tasks.gallery.repositoryMirror
class Translations$tasks$gallery$repositoryMirror$en {
  Translations$tasks$gallery$repositoryMirror$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository mirror'
  String get name => 'Repository mirror';

  /// en: 'Keep a weekly git bundle of a repository, copied out as an artifact.'
  String get purpose => 'Keep a weekly git bundle of a repository, copied out as an artifact.';
}

// Path: tasks.gallery.aiReview
class Translations$tasks$gallery$aiReview$en {
  Translations$tasks$gallery$aiReview$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'AI review'
  String get name => 'AI review';

  /// en: 'Builds the ai-review program from a repository, asks a local Ollama model for a verdict on the latest commit of another repository (decision.json), and writes a written review (review.md). Run it by hand.'
  String get purpose =>
      'Builds the ai-review program from a repository, asks a local Ollama model for a verdict on the latest commit of another repository (decision.json), and writes a written review (review.md). Run it by hand.';
}

// Path: tasks.gallery.fields
class Translations$tasks$gallery$fields$en {
  Translations$tasks$gallery$fields$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Repository (HTTPS)'
  String get repository => 'Repository (HTTPS)';

  /// en: 'Fail on'
  String get level => 'Fail on';

  /// en: 'Stale after (days)'
  String get staleDays => 'Stale after (days)';

  /// en: 'URL (HTTPS)'
  String get url => 'URL (HTTPS)';

  /// en: 'Expected status'
  String get status => 'Expected status';

  /// en: 'Host'
  String get host => 'Host';

  /// en: 'Warn within (days)'
  String get warnDays => 'Warn within (days)';

  /// en: 'Report URL (HTTPS)'
  String get reportUrl => 'Report URL (HTTPS)';

  /// en: 'Keychain item for the token'
  String get tokenItem => 'Keychain item for the token';

  /// en: 'Secret name of the token'
  String get tokenItemOther => 'Secret name of the token';

  /// en: 'Program repository (HTTPS)'
  String get program => 'Program repository (HTTPS)';

  /// en: 'Program branch or tag'
  String get programRef => 'Program branch or tag';

  /// en: 'Ollama address (loopback)'
  String get ollama => 'Ollama address (loopback)';

  /// en: 'Decision model'
  String get decisionModel => 'Decision model';

  /// en: 'Review model'
  String get reviewModel => 'Review model';
}

// Path: tasks.gallery.levels
class Translations$tasks$gallery$levels$en {
  Translations$tasks$gallery$levels$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Moderate'
  String get moderate => 'Moderate';

  /// en: 'High'
  String get high => 'High';

  /// en: 'Critical'
  String get critical => 'Critical';
}

// Path: tasks.gallery.problems
class Translations$tasks$gallery$problems$en {
  Translations$tasks$gallery$problems$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Enter an https:// repository URL, for example https://github.com/acme/web.git.'
  String get repository => 'Enter an https:// repository URL, for example https://github.com/acme/web.git.';

  /// en: 'Enter an https:// URL without spaces or shell syntax.'
  String get url => 'Enter an https:// URL without spaces or shell syntax.';

  /// en: 'Enter a whole number of days, 1 to {max}.'
  String days({required Object max}) => 'Enter a whole number of days, 1 to ${max}.';

  /// en: 'Enter an HTTP status code, for example 200.'
  String get status => 'Enter an HTTP status code, for example 200.';

  /// en: 'Enter a host name, for example example.com.'
  String get host => 'Enter a host name, for example example.com.';

  /// en: 'Use letters, digits, . _ + : and - only.'
  String get item => 'Use letters, digits, . _ + : and - only.';

  /// en: 'Enter a name without spaces that does not start with a dash.'
  String get ref => 'Enter a name without spaces that does not start with a dash.';

  /// en: 'Enter 127.0.0.1 or localhost with a port, such as 127.0.0.1:11434.'
  String get ollama => 'Enter 127.0.0.1 or localhost with a port, such as 127.0.0.1:11434.';

  /// en: 'Use letters, digits, . _ + : and - only.'
  String get model => 'Use letters, digits, . _ + : and - only.';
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

// Path: tasks.check.close
class Translations$tasks$check$close$en {
  Translations$tasks$check$close$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'Stop the check?'
  String get title => 'Stop the check?';

  /// en: 'Closing the form stops the check. It is a real run, so what it has done until now stays done.'
  String get message => 'Closing the form stops the check. It is a real run, so what it has done until now stays done.';

  /// en: 'Stop and Close'
  String get confirm => 'Stop and Close';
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

  /// en: 'Reading a file or folder needs a newer daemon. Fill in the task yourself.'
  String get needsNewer => 'Reading a file or folder needs a newer daemon. Fill in the task yourself.';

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

  /// en: 'The source replaced what you had set: {fields}.'
  String replaced({required Object fields}) => 'The source replaced what you had set: ${fields}.';

  /// en: 'Put mine back'
  String get putBack => 'Put mine back';

  late final Translations$tasks$form$source$warnings$en warnings = Translations$tasks$form$source$warnings$en.internal(
    _root,
  );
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

  /// en: 'Enter a number and a unit, such as 30m or 6h.'
  String get noInterval => 'Enter a number and a unit, such as 30m or 6h.';

  /// en: 'Each environment variable needs a name.'
  String get envWithoutName => 'Each environment variable needs a name.';

  /// en: 'Each secret needs a name.'
  String get secretWithoutName => 'Each secret needs a name.';

  /// en: 'Confirm that this task is not isolated.'
  String get noConsent => 'Confirm that this task is not isolated.';

  /// en: 'This task changed in config.yaml while the form was open. Save again to replace it with what is here, or cancel to keep it.'
  String get changed =>
      'This task changed in config.yaml while the form was open. Save again to replace it with what is here, or cancel to keep it.';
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

// Path: tasks.form.source.warnings
class Translations$tasks$form$source$warnings$en {
  Translations$tasks$form$source$warnings$en.internal(this._root);

  final Translations _root; // ignore: unused_field

  // Translations

  /// en: 'No build or test command was found in the folder; edit run before adding the task.'
  String get noCommand => 'No build or test command was found in the folder; edit run before adding the task.';

  /// en: 'Not in the catalog, so no task can install them: {names}'
  String unknownTools({required Object names}) => 'Not in the catalog, so no task can install them: ${names}';

  /// en: 'A runner VM cannot see a folder on this Mac, so this task runs here with no isolation. Give the folder a git remote to run it in a runner VM.'
  String get noRemote =>
      'A runner VM cannot see a folder on this Mac, so this task runs here with no isolation. Give the folder a git remote to run it in a runner VM.';

  /// en: 'A Docker container cannot see a folder on this machine, so this task runs here with no isolation. Give the folder a git remote to run it in a Docker container.'
  String get noRemoteOther =>
      'A Docker container cannot see a folder on this machine, so this task runs here with no isolation. Give the folder a git remote to run it in a Docker container.';

  /// en: 'No language or tool was detected in the file; edit run before adding the task.'
  String get nothingDetected => 'No language or tool was detected in the file; edit run before adding the task.';

  /// en: 'The file is {language}, but a task is read by a shell; edit run so that it calls the program for {language}.'
  String notAShellScript({required Object language}) =>
      'The file is ${language}, but a task is read by a shell; edit run so that it calls the program for ${language}.';

  /// en: 'kinhin could not read config.yaml, so it does not know what the image bakes. The check shows which tools are missing.'
  String get configUnreadable =>
      'kinhin could not read config.yaml, so it does not know what the image bakes. The check shows which tools are missing.';

  /// en: 'The run references environment variables ({names}). A runner VM does not inherit this Mac's environment: put non-sensitive values in env: and secrets in secrets:, read as $KINHIN_SECRETS_DIR/NAME or, with env: true, as $NAME.'
  String environmentVariables({required Object names}) =>
      'The run references environment variables (${names}). A runner VM does not inherit this Mac\'s environment: put non-sensitive values in env: and secrets in secrets:, read as \$KINHIN_SECRETS_DIR/NAME or, with env: true, as \$NAME.';

  /// en: 'The run references environment variables ({names}). A Docker container does not inherit this machine's environment: put non-sensitive values in env: and secrets in secrets:, read as $KINHIN_SECRETS_DIR/NAME or, with env: true, as $NAME.'
  String environmentVariablesOther({required Object names}) =>
      'The run references environment variables (${names}). A Docker container does not inherit this machine\'s environment: put non-sensitive values in env: and secrets in secrets:, read as \$KINHIN_SECRETS_DIR/NAME or, with env: true, as \$NAME.';

  /// en: 'This needs full Xcode: prepare the image from a base that includes it, such as {image}.'
  String xcodeImage({required Object image}) =>
      'This needs full Xcode: prepare the image from a base that includes it, such as ${image}.';

  /// en: 'Full Xcode is needed and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as {image}'
  String xcodeBaseImage({required Object image}) =>
      'Full Xcode is needed and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as ${image}';

  /// en: 'Full Xcode is needed (pins Xcode {version}) and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as {image}'
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'Full Xcode is needed (pins Xcode ${version}) and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as ${image}';

  /// en: 'This needs Xcode, which runs only on a Mac, so the task cannot work on this machine.'
  String get xcodeNeedsMac => 'This needs Xcode, which runs only on a Mac, so the task cannot work on this machine.';

  /// en: 'The script has what looks like a credential, which is hidden here. Store it as a secret of the task and put its name in run instead.'
  String get hiddenCredential =>
      'The script has what looks like a credential, which is hidden here. Store it as a secret of the task and put its name in run instead.';
}
