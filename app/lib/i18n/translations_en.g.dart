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
  late final Translations$settings$en settings = Translations$settings$en.internal(_root);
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

  /// en: 'Couldn't open {target}'
  String cannotOpen({required Object target}) => 'Couldn\'t open ${target}';

  late final Translations$settings$language$en language = Translations$settings$language$en.internal(_root);
  late final Translations$settings$launch$en launch = Translations$settings$launch$en.internal(_root);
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

  /// en: 'Start the fleet at login'
  String get startFleet => 'Start the fleet at login';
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

  /// en: 'Available in the installed kinhin.app.'
  String get notBundled => 'Available in the installed kinhin.app.';

  /// en: 'Move kinhin to your Applications folder first.'
  String get needsMove => 'Move kinhin to your Applications folder first.';

  /// en: 'Install command line tool'
  String get install => 'Install command line tool';

  /// en: 'Use this copy'
  String get useThisCopy => 'Use this copy';

  /// en: 'Add ~/.local/bin to your PATH if Terminal can't find kinhin.'
  String get pathHint => 'Add ~/.local/bin to your PATH if Terminal can\'t find kinhin.';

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

  /// en: 'Uninstall'
  String get confirm => 'Uninstall';

  /// en: 'the daemon LaunchAgent is installed but its binary is missing — run `kinhin daemon uninstall` to remove it'
  String get binaryMissing =>
      'the daemon LaunchAgent is installed but its binary is missing — run `kinhin daemon uninstall` to remove it';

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

  /// en: 'Uninstall sandbox'
  String get uninstall => 'Uninstall sandbox';

  /// en: 'Removes the kinhin sandbox users (_kinhinsb*) and their home directories. Asks for your administrator password.'
  String get uninstallHint =>
      'Removes the kinhin sandbox users (_kinhinsb*) and their home directories. Asks for your administrator password.';

  /// en: 'Couldn't uninstall the sandbox'
  String get uninstallFailed => 'Couldn\'t uninstall the sandbox';

  /// en: 'Remove the sandbox users?'
  String get confirmTitle => 'Remove the sandbox users?';

  /// en: 'This removes the kinhin sandbox users (_kinhinsb*), their home directories and their sudoers rule. Strict sandboxed tasks need them until `kinhin sandbox setup` runs again. This cannot be undone.'
  String get confirmMessage =>
      'This removes the kinhin sandbox users (_kinhinsb*), their home directories and their sudoers rule. Strict sandboxed tasks need them until `kinhin sandbox setup` runs again. This cannot be undone.';

  /// en: 'Remove them'
  String get confirm => 'Remove them';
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

  /// en: 'Stop the fleet and remove the background daemon. Everything else is kept; `kinhin daemon install` reinstalls it.'
  String get daemon =>
      'Stop the fleet and remove the background daemon. Everything else is kept; `kinhin daemon install` reinstalls it.';

  /// en: 'Remove the kinhin sandbox users (_kinhinsb*) and their home directories under /private/var/kinhin-sandbox. Everything else is kept; `kinhin sandbox setup` recreates them.'
  String get sandbox =>
      'Remove the kinhin sandbox users (_kinhinsb*) and their home directories under /private/var/kinhin-sandbox. Everything else is kept; `kinhin sandbox setup` recreates them.';

  /// en: 'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, the toolchain cache, and the kinhin sandbox users.'
  String get allMac =>
      'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, the toolchain cache, and the kinhin sandbox users.';

  /// en: 'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, and the toolchain cache.'
  String get all =>
      'A factory reset: config, tokens, logs, state, the daemon, all VMs and images, and the toolchain cache.';
}
