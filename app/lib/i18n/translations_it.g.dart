///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:slang/generated.dart';

import 'translations.g.dart';

// Path: <root>
class TranslationsIt extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsIt({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.it,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <it>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsIt _root = this; // ignore: unused_field

  @override
  TranslationsIt $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsIt(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$it sections = _Translations$sections$it._(_root);
  @override
  late final _Translations$shell$it shell = _Translations$shell$it._(_root);
  @override
  late final _Translations$common$it common = _Translations$common$it._(_root);
  @override
  late final _Translations$runtimes$it runtimes = _Translations$runtimes$it._(_root);
  @override
  late final _Translations$phases$it phases = _Translations$phases$it._(_root);
  @override
  late final _Translations$daemonStart$it daemonStart = _Translations$daemonStart$it._(_root);
  @override
  late final _Translations$jobs$it jobs = _Translations$jobs$it._(_root);
  @override
  late final _Translations$accounts$it accounts = _Translations$accounts$it._(_root);
  @override
  late final _Translations$diagnostics$it diagnostics = _Translations$diagnostics$it._(_root);
  @override
  late final _Translations$fleet$it fleet = _Translations$fleet$it._(_root);
  @override
  late final _Translations$intents$it intents = _Translations$intents$it._(_root);
  @override
  late final _Translations$isolation$it isolation = _Translations$isolation$it._(_root);
  @override
  late final _Translations$menu$it menu = _Translations$menu$it._(_root);
  @override
  late final _Translations$pipeline$it pipeline = _Translations$pipeline$it._(_root);
  @override
  late final _Translations$runtimesPage$it runtimesPage = _Translations$runtimesPage$it._(_root);
  @override
  late final _Translations$settings$it settings = _Translations$settings$it._(_root);
  @override
  late final _Translations$setup$it setup = _Translations$setup$it._(_root);
  @override
  late final _Translations$system$it system = _Translations$system$it._(_root);
  @override
  late final _Translations$tasks$it tasks = _Translations$tasks$it._(_root);
  @override
  late final _Translations$toolchains$it toolchains = _Translations$toolchains$it._(_root);
  @override
  late final _Translations$tools$it tools = _Translations$tools$it._(_root);
  @override
  late final _Translations$tray$it tray = _Translations$tray$it._(_root);
}

// Path: sections
class _Translations$sections$it extends Translations$sections$en {
  _Translations$sections$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'Flotta';
  @override
  String get tasks => 'Attività';
  @override
  String get runtimes => 'Runtime';
  @override
  String get accounts => 'Account';
  @override
  String get toolchains => 'Toolchain';
  @override
  String get isolation => 'Isolamento';
  @override
  String get settings => 'Impostazioni';
}

// Path: shell
class _Translations$shell$it extends Translations$shell$en {
  _Translations$shell$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get showSidebar => 'Mostra barra laterale';
  @override
  String get hideSidebar => 'Nascondi barra laterale';
  @override
  String get sidebarNeedsRoom => 'Allarga la finestra per mostrare la barra laterale';
  @override
  String notResponding({required Object reason}) => 'La flotta non risponde — ${reason}';
}

// Path: common
class _Translations$common$it extends Translations$common$en {
  _Translations$common$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'Annulla';
  @override
  String get ok => 'OK';
  @override
  String get dismiss => 'Ignora';
  @override
  String get delete => 'Elimina';
  @override
  String get save => 'Salva';
  @override
  String get back => 'Indietro';
  @override
  String get close => 'Chiudi';
  @override
  String get copy => 'Copia';
  @override
  String get copied => 'Copiato';
  @override
  String copyNamed({required Object name}) => 'Copia ${name}';
  @override
  String deleteNamed({required Object name}) => 'Elimina ${name}';
  @override
  String get working => 'In corso';
  @override
  String get add => 'Aggiungi';
  @override
  String get remove => 'Rimuovi';
  @override
  String get edit => 'Modifica';
  @override
  String get retry => 'Riprova';
  @override
  String get refresh => 'Aggiorna';
  @override
  String get apply => 'Applica';
  @override
  String get revert => 'Ripristina';
  @override
  String get showValue => 'Mostra valore';
  @override
  String get hideValue => 'Nascondi valore';
}

// Path: runtimes
class _Translations$runtimes$it extends Translations$runtimes$en {
  _Translations$runtimes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'Host';
}

// Path: phases
class _Translations$phases$it extends Translations$phases$en {
  _Translations$phases$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get failed => 'non riuscito';
}

// Path: daemonStart
class _Translations$daemonStart$it extends Translations$daemonStart$en {
  _Translations$daemonStart$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get stillStarting => 'Il daemon in background si sta ancora avviando. Riaprire kinhin tra un minuto.';
  @override
  String failed({required Object reason}) => 'kinhin non ha potuto avviare il daemon in background: ${reason}';
  @override
  String get noAnswer => 'non risponde';
  @override
  String get needsMove =>
      'kinhin non ha potuto avviare il daemon in background: sposta kinhin nella cartella Applicazioni, poi riaprilo.';
}

// Path: jobs
class _Translations$jobs$it extends Translations$jobs$en {
  _Translations$jobs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Fatto.';
  @override
  String byHand({required Object command}) => '\nÈ possibile eseguirlo anche nel Terminale: ${command}';
  @override
  String get cancelled => 'Annullato.';
}

// Path: accounts
class _Translations$accounts$it extends Translations$accounts$en {
  _Translations$accounts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$it picker = _Translations$accounts$picker$it._(_root);
  @override
  late final _Translations$accounts$status$it status = _Translations$accounts$status$it._(_root);
  @override
  late final _Translations$accounts$card$it card = _Translations$accounts$card$it._(_root);
  @override
  late final _Translations$accounts$scopeLabel$it scopeLabel = _Translations$accounts$scopeLabel$it._(_root);
  @override
  late final _Translations$accounts$scopeHint$it scopeHint = _Translations$accounts$scopeHint$it._(_root);
  @override
  late final _Translations$accounts$serverHint$it serverHint = _Translations$accounts$serverHint$it._(_root);
  @override
  late final _Translations$accounts$removal$it removal = _Translations$accounts$removal$it._(_root);
  @override
  late final _Translations$accounts$more$it more = _Translations$accounts$more$it._(_root);
  @override
  late final _Translations$accounts$needs$it needs = _Translations$accounts$needs$it._(_root);
}

// Path: diagnostics
class _Translations$diagnostics$it extends Translations$diagnostics$en {
  _Translations$diagnostics$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$panes$it panes = _Translations$diagnostics$panes$it._(_root);
  @override
  late final _Translations$diagnostics$health$it health = _Translations$diagnostics$health$it._(_root);
  @override
  late final _Translations$diagnostics$checks$it checks = _Translations$diagnostics$checks$it._(_root);
  @override
  late final _Translations$diagnostics$posture$it posture = _Translations$diagnostics$posture$it._(_root);
  @override
  late final _Translations$diagnostics$healing$it healing = _Translations$diagnostics$healing$it._(_root);
  @override
  late final _Translations$diagnostics$outcomes$it outcomes = _Translations$diagnostics$outcomes$it._(_root);
  @override
  late final _Translations$diagnostics$keychain$it keychain = _Translations$diagnostics$keychain$it._(_root);
  @override
  late final _Translations$diagnostics$logs$it logs = _Translations$diagnostics$logs$it._(_root);
  @override
  late final _Translations$diagnostics$suites$it suites = _Translations$diagnostics$suites$it._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$it benchmarks = _Translations$diagnostics$benchmarks$it._(_root);
  @override
  late final _Translations$diagnostics$containers$it containers = _Translations$diagnostics$containers$it._(_root);
  @override
  late final _Translations$diagnostics$tools$it tools = _Translations$diagnostics$tools$it._(_root);
}

// Path: fleet
class _Translations$fleet$it extends Translations$fleet$en {
  _Translations$fleet$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$it state = _Translations$fleet$state$it._(_root);
  @override
  late final _Translations$fleet$actions$it actions = _Translations$fleet$actions$it._(_root);
  @override
  late final _Translations$fleet$actionNamed$it actionNamed = _Translations$fleet$actionNamed$it._(_root);
  @override
  late final _Translations$fleet$actionFailed$it actionFailed = _Translations$fleet$actionFailed$it._(_root);
  @override
  late final _Translations$fleet$notes$it notes = _Translations$fleet$notes$it._(_root);
  @override
  late final _Translations$fleet$deleteInstance$it deleteInstance = _Translations$fleet$deleteInstance$it._(_root);
  @override
  late final _Translations$fleet$summary$it summary = _Translations$fleet$summary$it._(_root);
  @override
  late final _Translations$fleet$lane$it lane = _Translations$fleet$lane$it._(_root);
  @override
  late final _Translations$fleet$jobs$it jobs = _Translations$fleet$jobs$it._(_root);
  @override
  late final _Translations$fleet$queue$it queue = _Translations$fleet$queue$it._(_root);
  @override
  String get daemonBadge => 'daemon in background';
  @override
  late final _Translations$fleet$eta$it eta = _Translations$fleet$eta$it._(_root);
}

// Path: intents
class _Translations$intents$it extends Translations$intents$en {
  _Translations$intents$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$it status = _Translations$intents$status$it._(_root);
  @override
  late final _Translations$intents$pause$it pause = _Translations$intents$pause$it._(_root);
  @override
  late final _Translations$intents$resume$it resume = _Translations$intents$resume$it._(_root);
  @override
  late final _Translations$intents$start$it start = _Translations$intents$start$it._(_root);
  @override
  late final _Translations$intents$stop$it stop = _Translations$intents$stop$it._(_root);
  @override
  late final _Translations$intents$vm$it vm = _Translations$intents$vm$it._(_root);
  @override
  late final _Translations$intents$diagnosis$it diagnosis = _Translations$intents$diagnosis$it._(_root);
  @override
  late final _Translations$intents$autoResume$it autoResume = _Translations$intents$autoResume$it._(_root);
  @override
  late final _Translations$intents$doctor$it doctor = _Translations$intents$doctor$it._(_root);
}

// Path: isolation
class _Translations$isolation$it extends Translations$isolation$en {
  _Translations$isolation$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'Apri config.yaml';
  @override
  late final _Translations$isolation$banner$it banner = _Translations$isolation$banner$it._(_root);
  @override
  late final _Translations$isolation$reach$it reach = _Translations$isolation$reach$it._(_root);
  @override
  late final _Translations$isolation$levels$it levels = _Translations$isolation$levels$it._(_root);
  @override
  late final _Translations$isolation$jobs$it jobs = _Translations$isolation$jobs$it._(_root);
  @override
  late final _Translations$isolation$accounts$it accounts = _Translations$isolation$accounts$it._(_root);
  @override
  late final _Translations$isolation$runners$it runners = _Translations$isolation$runners$it._(_root);
  @override
  late final _Translations$isolation$profile$it profile = _Translations$isolation$profile$it._(_root);
  @override
  late final _Translations$isolation$cache$it cache = _Translations$isolation$cache$it._(_root);
  @override
  late final _Translations$isolation$engine$it engine = _Translations$isolation$engine$it._(_root);
  @override
  late final _Translations$isolation$ownUser$it ownUser = _Translations$isolation$ownUser$it._(_root);
  @override
  late final _Translations$isolation$users$it users = _Translations$isolation$users$it._(_root);
  @override
  late final _Translations$isolation$host$it host = _Translations$isolation$host$it._(_root);
}

// Path: menu
class _Translations$menu$it extends Translations$menu$en {
  _Translations$menu$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$it app = _Translations$menu$app$it._(_root);
  @override
  late final _Translations$menu$edit$it edit = _Translations$menu$edit$it._(_root);
  @override
  late final _Translations$menu$window$it window = _Translations$menu$window$it._(_root);
  @override
  late final _Translations$menu$help$it help = _Translations$menu$help$it._(_root);
}

// Path: pipeline
class _Translations$pipeline$it extends Translations$pipeline$en {
  _Translations$pipeline$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  late final _Translations$pipeline$states$it states = _Translations$pipeline$states$it._(_root);
  @override
  String get thisVm => 'questa VM';
  @override
  String get loading => 'Caricamento…';
  @override
  String get none => 'Nessun job è in esecuzione su questa VM.';
  @override
  String get ended => 'Questo job è terminato; viene mostrato l\'ultimo stato noto.';
  @override
  String jobsOnly({required Object forge}) => '${forge} riporta i job, non i singoli passaggi.';
  @override
  String get wholeJob => 'Output dell\'intero job';
  @override
  String get loadingOutput => 'Caricamento output…';
  @override
  String get notStarted => 'Non ancora avviato.';
  @override
  String noJobOutput({required Object forge}) => '${forge} non ha ancora output per questo job.';
  @override
  String noStepOutput({required Object forge}) => '${forge} non ha ancora output per questo passaggio.';
  @override
  String get noOutput => 'Ancora nessun output.';
  @override
  String get truncated => 'Viene mostrato solo l\'output più recente.';
  @override
  String get allJobs => 'Tutti i job';
  @override
  String get openInBrowser => 'Apri nel browser';
}

// Path: runtimesPage
class _Translations$runtimesPage$it extends Translations$runtimesPage$en {
  _Translations$runtimesPage$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$runtimesPage$configProblem$it configProblem = _Translations$runtimesPage$configProblem$it._(
    _root,
  );
  @override
  String get editYaml => 'Modifica YAML…';
  @override
  String get updateFailed => 'Impossibile aggiornare la configurazione di instradamento';
  @override
  String labels({required Object labels}) => 'etichette: ${labels}';
  @override
  String get thisMac => 'Host (questo Mac)';
  @override
  String get appleContainer => 'Container Apple';
  @override
  late final _Translations$runtimesPage$capacity$it capacity = _Translations$runtimesPage$capacity$it._(_root);
  @override
  late final _Translations$runtimesPage$idle$it idle = _Translations$runtimesPage$idle$it._(_root);
  @override
  late final _Translations$runtimesPage$apply$it apply = _Translations$runtimesPage$apply$it._(_root);
  @override
  late final _Translations$runtimesPage$split$it split = _Translations$runtimesPage$split$it._(_root);
  @override
  late final _Translations$runtimesPage$card$it card = _Translations$runtimesPage$card$it._(_root);
  @override
  late final _Translations$runtimesPage$tool$it tool = _Translations$runtimesPage$tool$it._(_root);
  @override
  late final _Translations$runtimesPage$image$it image = _Translations$runtimesPage$image$it._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$it rebuild = _Translations$runtimesPage$rebuild$it._(_root);
  @override
  late final _Translations$runtimesPage$images$it images = _Translations$runtimesPage$images$it._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$it tartLinux = _Translations$runtimesPage$tartLinux$it._(_root);
  @override
  late final _Translations$runtimesPage$docker$it docker = _Translations$runtimesPage$docker$it._(_root);
  @override
  late final _Translations$runtimesPage$pools$it pools = _Translations$runtimesPage$pools$it._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$it poolSheet = _Translations$runtimesPage$poolSheet$it._(_root);
  @override
  late final _Translations$runtimesPage$routes$it routes = _Translations$runtimesPage$routes$it._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$it addRoute = _Translations$runtimesPage$addRoute$it._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$it editConfig = _Translations$runtimesPage$editConfig$it._(_root);
  @override
  late final _Translations$runtimesPage$install$it install = _Translations$runtimesPage$install$it._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$it homebrew = _Translations$runtimesPage$homebrew$it._(_root);
  @override
  late final _Translations$runtimesPage$linux$it linux = _Translations$runtimesPage$linux$it._(_root);
}

// Path: settings
class _Translations$settings$it extends Translations$settings$en {
  _Translations$settings$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'Non salvato — ${reason}';
  @override
  String get notApplied => 'Modifica non applicata';
  @override
  late final _Translations$settings$language$it language = _Translations$settings$language$it._(_root);
  @override
  late final _Translations$settings$launch$it launch = _Translations$settings$launch$it._(_root);
  @override
  late final _Translations$settings$updates$it updates = _Translations$settings$updates$it._(_root);
  @override
  late final _Translations$settings$commandLine$it commandLine = _Translations$settings$commandLine$it._(_root);
  @override
  late final _Translations$settings$files$it files = _Translations$settings$files$it._(_root);
  @override
  late final _Translations$settings$telemetry$it telemetry = _Translations$settings$telemetry$it._(_root);
  @override
  late final _Translations$settings$webhook$it webhook = _Translations$settings$webhook$it._(_root);
  @override
  late final _Translations$settings$daemon$it daemon = _Translations$settings$daemon$it._(_root);
  @override
  late final _Translations$settings$sandbox$it sandbox = _Translations$settings$sandbox$it._(_root);
  @override
  late final _Translations$settings$reset$it reset = _Translations$settings$reset$it._(_root);
  @override
  late final _Translations$settings$feedback$it feedback = _Translations$settings$feedback$it._(_root);
  @override
  late final _Translations$settings$support$it support = _Translations$settings$support$it._(_root);
}

// Path: setup
class _Translations$setup$it extends Translations$setup$en {
  _Translations$setup$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'Passaggio ${n} di ${total} — ${title}';
  @override
  late final _Translations$setup$steps$it steps = _Translations$setup$steps$it._(_root);
  @override
  late final _Translations$setup$buttons$it buttons = _Translations$setup$buttons$it._(_root);
  @override
  String get startFailed => 'Impossibile avviare la flotta';
  @override
  late final _Translations$setup$blockers$it blockers = _Translations$setup$blockers$it._(_root);
  @override
  late final _Translations$setup$mac$it mac = _Translations$setup$mac$it._(_root);
  @override
  late final _Translations$setup$linux$it linux = _Translations$setup$linux$it._(_root);
  @override
  late final _Translations$setup$tools$it tools = _Translations$setup$tools$it._(_root);
  @override
  late final _Translations$setup$install$it install = _Translations$setup$install$it._(_root);
  @override
  String notSaved({required Object reason}) => 'Non salvato — ${reason}';
  @override
  late final _Translations$setup$review$it review = _Translations$setup$review$it._(_root);
  @override
  late final _Translations$setup$runsOn$it runsOn = _Translations$setup$runsOn$it._(_root);
  @override
  late final _Translations$setup$tune$it tune = _Translations$setup$tune$it._(_root);
}

// Path: system
class _Translations$system$it extends Translations$system$en {
  _Translations$system$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin richiede attenzione';
  @override
  String get notResponding => 'La flotta di kinhin non risponde';
  @override
  String get fixedProblem => 'kinhin ha risolto un problema';
  @override
  String get servingJobs => 'kinhin sta eseguendo job CI';
  @override
  late final _Translations$system$failure$it failure = _Translations$system$failure$it._(_root);
}

// Path: tasks
class _Translations$tasks$it extends Translations$tasks$en {
  _Translations$tasks$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Job Cron e attività una tantum, ciascuno viene eseguito per conto proprio.';
  @override
  String get newTask => 'Nuova attività…';
  @override
  String get stopped =>
      'Il daemon di kinhin non è in esecuzione, quindi nessuna attività pianificata partirà. Le esecuzioni perse seguono l’impostazione di esecuzione persa di ogni attività al ritorno.';
  @override
  String get openDaemonSettings => 'Apri impostazioni del daemon';
  @override
  String get readOnly => 'Le attività sono di sola lettura finché il daemon non torna.';
  @override
  String get openConfig => 'Apri config.yaml';
  @override
  late final _Translations$tasks$empty$it empty = _Translations$tasks$empty$it._(_root);
  @override
  String caughtUp({required Object name}) =>
      'Un’esecuzione pianificata è andata persa. ${name} è stata eseguita una volta per recuperare.';
  @override
  String missedRun({required Object name}) =>
      '${name} ha perso un’esecuzione pianificata mentre kinhin non era in esecuzione.';
  @override
  String get seeRun => 'Vedi esecuzione';
  @override
  late final _Translations$tasks$gallery$it gallery = _Translations$tasks$gallery$it._(_root);
  @override
  late final _Translations$tasks$tiles$it tiles = _Translations$tasks$tiles$it._(_root);
  @override
  late final _Translations$tasks$list$it list = _Translations$tasks$list$it._(_root);
  @override
  String get back => '‹ Tutte le attività';
  @override
  String get runNow => 'Esegui ora';
  @override
  String runNamed({required Object name}) => 'Esegui ${name} ora';
  @override
  String get edit => 'Modifica…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · prossima esecuzione ${time}';
  @override
  late final _Translations$tasks$places$it places = _Translations$tasks$places$it._(_root);
  @override
  late final _Translations$tasks$states$it states = _Translations$tasks$states$it._(_root);
  @override
  late final _Translations$tasks$triggers$it triggers = _Translations$tasks$triggers$it._(_root);
  @override
  late final _Translations$tasks$reasons$it reasons = _Translations$tasks$reasons$it._(_root);
  @override
  late final _Translations$tasks$schedule$it schedule = _Translations$tasks$schedule$it._(_root);
  @override
  late final _Translations$tasks$overlap$it overlap = _Translations$tasks$overlap$it._(_root);
  @override
  late final _Translations$tasks$whenMissed$it whenMissed = _Translations$tasks$whenMissed$it._(_root);
  @override
  late final _Translations$tasks$check$it check = _Translations$tasks$check$it._(_root);
  @override
  late final _Translations$tasks$history$it history = _Translations$tasks$history$it._(_root);
  @override
  late final _Translations$tasks$log$it log = _Translations$tasks$log$it._(_root);
  @override
  late final _Translations$tasks$artifacts$it artifacts = _Translations$tasks$artifacts$it._(_root);
  @override
  late final _Translations$tasks$settings$it settings = _Translations$tasks$settings$it._(_root);
  @override
  late final _Translations$tasks$isolationDetail$it isolationDetail = _Translations$tasks$isolationDetail$it._(_root);
  @override
  late final _Translations$tasks$form$it form = _Translations$tasks$form$it._(_root);
  @override
  late final _Translations$tasks$command$it command = _Translations$tasks$command$it._(_root);
}

// Path: toolchains
class _Translations$toolchains$it extends Translations$toolchains$en {
  _Translations$toolchains$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$it guide = _Translations$toolchains$guide$it._(_root);
  @override
  late final _Translations$toolchains$repos$it repos = _Translations$toolchains$repos$it._(_root);
  @override
  late final _Translations$toolchains$images$it images = _Translations$toolchains$images$it._(_root);
  @override
  late final _Translations$toolchains$inspect$it inspect = _Translations$toolchains$inspect$it._(_root);
  @override
  late final _Translations$toolchains$base$it base = _Translations$toolchains$base$it._(_root);
  @override
  late final _Translations$toolchains$catalog$it catalog = _Translations$toolchains$catalog$it._(_root);
}

// Path: tools
class _Translations$tools$it extends Translations$tools$en {
  _Translations$tools$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$it workflow = _Translations$tools$workflow$it._(_root);
  @override
  late final _Translations$tools$video$it video = _Translations$tools$video$it._(_root);
}

// Path: tray
class _Translations$tray$it extends Translations$tray$en {
  _Translations$tray$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$it label = _Translations$tray$label$it._(_root);
  @override
  String get instances => 'VM';
  @override
  String get noInstances => '  (nessuna VM)';
  @override
  String taskRunning({required Object name, required Object place}) => '  In esecuzione: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  Prossima: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  Ultimo errore: ${name} · ${time}';
  @override
  String get notScheduled => '  Non pianificata: il daemon non è in esecuzione';
  @override
  String get runTask => 'Esegui attività';
  @override
  String get runFailed => 'Impossibile richiedere l’esecuzione';
  @override
  String get openTasks => 'Apri attività…';
  @override
  String get open => 'Apri kinhin';
  @override
  String get setup => 'Configurazione…';
  @override
  String get settings => 'Impostazioni…';
  @override
  String get start => 'Avvia flotta';
  @override
  String get stop => 'Arresta flotta';
  @override
  String get pause => 'Pausa flotta';
  @override
  String get resume => 'Riprendi flotta';
  @override
  String update({required Object version}) => 'Aggiornamento disponibile — kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (aggiornato)';
  @override
  String get logs => 'Apri log';
  @override
  String get support => 'Sostieni kinhin…';
  @override
  String get quit => 'Esci';
}

// Path: accounts.picker
class _Translations$accounts$picker$it extends Translations$accounts$picker$en {
  _Translations$accounts$picker$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dove si trova il codice?';
  @override
  String get hint => 'Selezionare ogni forge che kinhin deve servire; ognuno ha la propria scheda qui sotto.';
  @override
  String get experimental => 'Sperimentale';
}

// Path: accounts.status
class _Translations$accounts$status$it extends Translations$accounts$status$en {
  _Translations$accounts$status$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'Non ancora connesso.';
  @override
  String get noToken => 'Ancora nessun token — incollarne uno per connettersi.';
  @override
  late final _Translations$accounts$status$stored$it stored = _Translations$accounts$status$stored$it._(_root);
  @override
  late final _Translations$accounts$status$locked$it locked = _Translations$accounts$status$locked$it._(_root);
  @override
  String needsServer({required Object forge}) => 'Inserire prima l\'indirizzo del server ${forge}.';
  @override
  String get needsToken => 'Incollare prima un token.';
  @override
  String get checking => 'Verifica del token…';
  @override
  String refused({required Object reason, required Object needs}) =>
      'Il token non ha funzionato — ${reason}\nServe — ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: 'Connesso ✓ — ${n} repository visibili. Sceglierne uno qui sotto.',
    one: 'Connesso ✓ — ${n} repository visibile. Sceglierne uno qui sotto.',
    other: 'Connesso ✓ — ${n} repository visibili. Sceglierne uno qui sotto.',
  );
  @override
  String serving({required Object scope}) => 'Ora in servizio: ${scope} ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => 'Ora in servizio: ${scope} su ${forge} ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'Impossibile salvare il token — ${reason}';
  @override
  String notSaved({required Object reason}) => 'Non salvato — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossibile rimuovere — ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$it extends Translations$accounts$card$en {
  _Translations$accounts$card$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => 'Indirizzo server ${forge}';
  @override
  String tokenOf({required Object name}) => 'Token di accesso ${name}';
  @override
  String pasteToken({required Object forge}) => 'Incolla un token di accesso ${forge}';
  @override
  String get connect => 'Connetti';
  @override
  String get replace => 'Sostituisci';
  @override
  String get connectFirst => 'Connettersi prima per scegliere un repository';
  @override
  String scopeOf({required Object forge}) => 'Repository o organizzazione ${forge} da servire';
  @override
  late final _Translations$accounts$card$gitHubHint$it gitHubHint = _Translations$accounts$card$gitHubHint$it._(_root);
  @override
  late final _Translations$accounts$card$hint$it hint = _Translations$accounts$card$hint$it._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$it extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Repository o organizzazione';
  @override
  String get gitlab => 'Gruppo o progetto';
  @override
  String get buildkite => 'Organizzazione e cluster';
  @override
  String get azuredevops => 'Pool di agenti';
  @override
  String get bitbucket => 'Workspace o workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$it extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name, o il nome di un\'organizzazione';
  @override
  String get gitlab => 'group/subgroup o group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'nome del pool di agenti';
  @override
  String get bitbucket => 'workspace, o workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$it extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'es. https://github.example.com o https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (facoltativo)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$it extends Translations$accounts$removal$en {
  _Translations$accounts$removal$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => 'Smettere di servire ${name}?';
  @override
  String get message => 'Verranno rimossi il suo account e il token.';
  @override
  String get confirm => 'Rimuovi account e token';
}

// Path: accounts.more
class _Translations$accounts$more$it extends Translations$accounts$more$en {
  _Translations$accounts$more$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Altri account…';
  @override
  String get subtitle =>
      'Servire account aggiuntivi (un\'altra organizzazione, un secondo server, un gruppo GitLab) con token propri.';
  @override
  String get add => 'Aggiungi un account';
  @override
  String get name => 'Nome';
  @override
  String get nameHint => 'nome, es. lavoro';
  @override
  String get addButton => 'Aggiungi account';
  @override
  String added({required Object name}) => 'Aggiunto \'${name}\': incollare qui sotto il suo token.';
  @override
  String removed({required Object name}) => 'Rimosso \'${name}\'.';
  @override
  String notAdded({required Object reason}) => 'Non aggiunto — ${reason}';
  @override
  String needsServer({required Object forge}) => 'Non aggiunto — inserire l\'indirizzo del server ${forge}.';
}

// Path: accounts.needs
class _Translations$accounts$needs$it extends Translations$accounts$needs$en {
  _Translations$accounts$needs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Autorizzazioni del token necessarie';
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$it extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get benchmarks => 'Benchmark';
  @override
  String get containers => 'Container';
  @override
  String get tools => 'Strumenti';
  @override
  String get isolation => 'Isolamento';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$it extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get probingMac => 'Analisi di questo Mac…';
  @override
  String checked({required Object time}) => 'Controllato alle ${time}';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$it extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} core · ${memory} GB di RAM · ${disk} GB liberi · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} core · ${memory} GB di RAM · ${disk} GB liberi · Intel';
  @override
  String get clt => 'Command Line Tools';
  @override
  String get tart => 'Tart (VM macOS)';
  @override
  String get healthy => 'integro';
  @override
  String fix({required Object command}) => 'Correzione: ${command}';
  @override
  String get baseImage => 'Immagine di base (VM macOS)';
  @override
  String get container => 'Container Apple (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'pronto — immagine ${image}';
  @override
  String containerImageMissing({required Object image}) =>
      'immagine ${image} non ancora creata (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) =>
      'immagine ${image} non ancora creata (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'non supportato su questo Mac — ${reason}';
  @override
  String get images => 'Spazio su disco delle immagini';
  @override
  String get unusedImages => 'Immagini inutilizzate';
  @override
  String get capacity => 'Capacità';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VM · ${slots} slot per job — ${limit}';
  @override
  String get diskPressure => 'Pressione sul disco';
  @override
  String get isolation => 'Isolamento e trasporto';
  @override
  String softnetMissing({required Object fix}) =>
      'Softnet è necessario ma non è installato — ${fix}. Le VM dei runner non si avvieranno.';
  @override
  String get softnetOn => 'Softnet attivo — le VM runner sono isolate tra loro e dalla LAN';
  @override
  String get softnetStrict => 'Softnet attivo solo per le VM strict — le altre VM dei runner condividono una rete';
  @override
  String get softnetOff => 'Softnet disattivato — le VM runner condividono una rete';
  @override
  String get toolchainCache => 'Cache dei toolchain';
  @override
  String cached({required Object size}) => '${size} in cache';
  @override
  String cachedEmpty({required Object size}) =>
      '${size} in cache — condivisa con i runner ma vuota (eseguire image prepare)';
  @override
  String get projectImages => 'Immagini dei progetti';
  @override
  late final _Translations$diagnostics$checks$parts$it parts = _Translations$diagnostics$checks$parts$it._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$it extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'necessario ma non installato — le VM non si avvieranno';
  @override
  String get softnetStrict => 'attivo solo per le VM strict — le altre VM dei runner condividono una rete';
  @override
  String get runnerSandbox => 'Sandbox dei runner';
  @override
  String get runnerSandboxOn => 'attivo — ogni runner di un guest Linux non strict è in una sandbox';
  @override
  String get off => 'disattivato';
  @override
  String get hostileSuiteDetail =>
      'eseguita — un’attività nella sandbox eseguita come te può leggere le variabili degli altri tuoi programmi (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$it extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Riparazione automatica';
  @override
  String get off => 'Disattivato — kinhin non corregge i problemi da solo (healing.enabled è false).';
  @override
  String get automatic => 'Le correzioni sicure vengono eseguite automaticamente; le altre attendono approvazione.';
  @override
  String get approvalOnly => 'Solo con approvazione: ogni correzione attende un consenso.';
  @override
  String advisor({required Object name}) => 'Consulente: ${name}';
  @override
  String get noAdvisor => 'Solo regole — nessun consulente disponibile.';
  @override
  String get waiting => 'In attesa di approvazione';
  @override
  String get needsYou => 'Serve l\'utente';
  @override
  String get fixing => 'Correzione in corso';
  @override
  String get recent => 'Recenti';
  @override
  String get quiet => 'Niente da correggere finora.';
  @override
  String get approve => 'Approva';
  @override
  String reasoning({required Object text}) => 'Motivazione del consulente: ${text}';
  @override
  String approveFailed({required Object id}) => 'Impossibile approvare la correzione ${id}';
  @override
  String dismissFailed({required Object id}) => 'Impossibile ignorare ${id}';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$it extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'Richiede approvazione';
  @override
  String get running => 'In esecuzione';
  @override
  String get succeeded => 'Corretto';
  @override
  String get failed => 'Correzione non riuscita';
  @override
  String get surfaced => 'Serve l\'utente';
  @override
  String get dismissed => 'Ignorato';
  @override
  String get resolved => 'Scomparso';
  @override
  String get expired => 'Scaduto';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$it extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Accesso al Portachiavi';
  @override
  String get subtitle =>
      'Ripristina l’accesso di questa build ai token salvati da una build precedente. Fai clic su “Consenti sempre” in ogni richiesta.';
  @override
  String get restore => 'Ripristina l’accesso al Portachiavi';
  @override
  String get restoring => 'Ripristino…';
  @override
  String get environment => 'Modalità ambiente: nessun accesso al Portachiavi da riparare.';
  @override
  String get empty => 'Nessun elemento trovato nel Portachiavi.';
  @override
  String restored({required Object count, required Object total}) =>
      'Accesso ripristinato per ${count} di ${total} elementi. Verificato in un nuovo processo.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      'Ripristinati ${count} di ${total}; ancora bloccati: ${names}. Fai clic su “Consenti sempre” in ogni richiesta e riprova.';
  @override
  String unverified({required Object count, required Object total}) =>
      'Letti ${count} di ${total} elementi tramite la richiesta. Impossibile verificare in un nuovo processo.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      'Letti ${count} di ${total} elementi; richiesta non riuscita per: ${names}. Impossibile verificare in un nuovo processo. Fai clic su “Consenti sempre” in ogni richiesta e riprova.';
  @override
  String gone({required Object names}) => 'Non più nel Portachiavi: ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$it extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get search => 'Cerca nei log (messaggio, componente, livello)';
  @override
  String get searchShort => 'Cerca nei log';
  @override
  String get level => 'Filtra per livello di log';
  @override
  String get all => 'Tutti';
  @override
  String get info => 'Info+';
  @override
  String get warnings => 'Avvisi+';
  @override
  String get errors => 'Errori';
  @override
  String get follow => 'Segui';
  @override
  String lines({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} righe',
    one: '${n} riga',
    other: '${n} righe',
  );
  @override
  String get empty => 'Ancora nessuna riga di log.';
  @override
  String get noMatch => 'Nessuna riga corrisponde.';
  @override
  String get output => 'Output del log';
  @override
  String get openFolder => 'Apri cartella log';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$it extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'Avvio';
  @override
  String get bootDetail => 'Tempo di avvio di ogni runtime';
  @override
  String get casual => 'Casual';
  @override
  String get casualDetail => 'I/O su file, git e una build Swift in un solo guest';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'Build xcodebuild pulite e incrementali';
  @override
  String get large => 'Grande';
  @override
  String get largeDetail => 'Throughput di disco multi-gigabyte e CPU multi-core';
  @override
  String get toolchains => 'Toolchain';
  @override
  String get toolchainsDetail => 'Installa, verifica e crea con ogni toolchain del catalogo';
  @override
  String get video => 'Video';
  @override
  String get videoDetail => 'Pull dell\'immagine e build video pulite e in cache in un container';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$it extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitleMac =>
      'Misura la velocità di avvio dei runtime, di esecuzione dei carichi e di installazione dei toolchain su questo Mac. VM e container temporanei vengono rimossi al termine.';
  @override
  String lastRun({required Object when, required Object chip}) => 'Ultima esecuzione ${when} su ${chip}';
  @override
  String get quick => 'Rapido';
  @override
  String get thorough => 'Approfondito';
  @override
  String get run => 'Esegui…';
  @override
  String get toolchainsWarning =>
      'Un\'esecuzione completa dei toolchain installa ogni strumento del catalogo su un guest nuovo e richiede da 15 a 30 minuti o più.';
  @override
  String get confirmTitle => 'Eseguire il benchmark?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many:
        'La flotta ha ${n} VM attive. Viene messa in pausa durante il benchmark e ripresa al termine; le VM occupate terminano prima i loro job.',
    one:
        'La flotta ha ${n} VM attiva. Viene messa in pausa durante il benchmark e ripresa al termine; le VM occupate terminano prima i loro job.',
    other:
        'La flotta ha ${n} VM attive. Viene messa in pausa durante il benchmark e ripresa al termine; le VM occupate terminano prima i loro job.',
  );
  @override
  String get confirmIdle => 'Il benchmark crea VM e container temporanei e li rimuove al termine.';
  @override
  String get confirm => 'Esegui';
  @override
  String get finished => 'Benchmark completato.';
  @override
  String get cancelled => 'Benchmark annullato.';
  @override
  String get running => 'In esecuzione';
  @override
  String skipped({required Object reason}) => 'Saltato — ${reason}';
  @override
  String failed({required Object reason}) => 'Non riuscito — ${reason}';
  @override
  String get stepSkipped => 'saltato';
  @override
  String get tool => 'Strumento';
  @override
  String get install => 'Installa';
  @override
  String get verify => 'Verifica';
  @override
  String get workload => 'Carico di lavoro';
  @override
  String sortBy({required Object column}) => 'Ordina per ${column}';
  @override
  String get history => 'Cronologia';
  @override
  String get historyHint => 'Vengono conservati i report più recenti; fare clic su uno per vederlo.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$it extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'Strumento';
  @override
  String get title => 'Container';
  @override
  String get volumes => 'Volumi';
  @override
  String get appleContainer => 'Container Apple';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'Nessun container.';
  @override
  String get noVolumes => 'Nessun volume.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} non è installato su questo Mac. Installare Docker Desktop, OrbStack o colima, oppure la CLI container di Apple.';
  @override
  String get start => 'Avvia';
  @override
  String get stop => 'Arresta';
  @override
  String get restart => 'Riavvia';
  @override
  String get delete => 'Elimina…';
  @override
  String startNamed({required Object name}) => 'Avvia container ${name}';
  @override
  String stopNamed({required Object name}) => 'Arresta container ${name}';
  @override
  String restartNamed({required Object name}) => 'Riavvia container ${name}';
  @override
  String deleteNamed({required Object name}) => 'Elimina container ${name}';
  @override
  String deleteVolumeNamed({required Object name}) => 'Elimina volume ${name}';
  @override
  String stopTitle({required Object name}) => 'Arrestare il container “${name}”?';
  @override
  String get stopMessage => 'Sembra un runner CI di kinhin: arrestarlo annulla qualsiasi job in esecuzione.';
  @override
  String restartTitle({required Object name}) => 'Riavviare il container “${name}”?';
  @override
  String get restartMessage => 'Sembra un runner CI di kinhin: riavviarlo annulla qualsiasi job in esecuzione.';
  @override
  String deleteTitle({required Object name}) => 'Eliminare il container “${name}”?';
  @override
  String deleteMessage({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. Questa azione non può essere annullata.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. È in esecuzione e verrà prima arrestato. Questa azione non può essere annullata.';
  @override
  String deleteRunner({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. Sembra un runner CI di kinhin: eliminarlo annulla qualsiasi job in esecuzione. Questa azione non può essere annullata.';
  @override
  String deleteRunningRunner({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. È in esecuzione e verrà prima arrestato. Sembra un runner CI di kinhin: eliminarlo annulla qualsiasi job in esecuzione. Questa azione non può essere annullata.';
  @override
  String deleted({required Object name}) => 'Container “${name}” eliminato.';
  @override
  String deleteVolumeTitle({required Object name}) => 'Eliminare il volume “${name}”?';
  @override
  String get deleteVolumeMessage =>
      'Il volume e tutti i dati al suo interno verranno eliminati definitivamente. Questa azione non può essere annullata.';
  @override
  String deletedVolume({required Object name}) => 'Volume “${name}” eliminato.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$it extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'Scegli file workflow…';
  @override
  String get makeVideo => 'Crea un video…';
}

// Path: fleet.state
class _Translations$fleet$state$it extends Translations$fleet$state$en {
  _Translations$fleet$state$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Verifica…';
  @override
  String get running => 'In esecuzione';
  @override
  String get starting => 'Avvio…';
  @override
  String get stopping => 'Arresto…';
}

// Path: fleet.actions
class _Translations$fleet$actions$it extends Translations$fleet$actions$en {
  _Translations$fleet$actions$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Avvia';
  @override
  String get stop => 'Arresta';
  @override
  String get pause => 'Pausa';
  @override
  String get resume => 'Riprendi';
  @override
  String get runNext => 'Esegui prossimo';
  @override
  String get clearNext => 'Rimuovi';
  @override
  String get pipeline => 'Pipeline';
  @override
  String get viewJob => 'Mostra job';
  @override
  String get requeue => 'Riaccoda';
  @override
  String get skip => 'Salta';
  @override
  String get moveUp => 'Sposta su';
  @override
  String get moveDown => 'Sposta giù';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$it extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Avvia la flotta';
  @override
  String get starting => 'Avvio della flotta';
  @override
  String get stop => 'Arresta la flotta';
  @override
  String get stopping => 'Arresto della flotta';
  @override
  String runNext({required Object name}) => 'Esegui ${name} per prossimo';
  @override
  String clearNext({required Object name}) => 'Rimuovi «Esegui prossimo» da ${name}';
  @override
  String pipeline({required Object id}) => 'Mostra pipeline di ${id}';
  @override
  String viewJob({required Object name}) => 'Mostra job ${name}';
  @override
  String requeue({required Object account}) => 'Riaccoda i job in coda su ${account}';
  @override
  String skip({required Object account}) => 'Salta i job in coda su ${account}';
  @override
  String get dismissDisk => 'Ignora l\'avviso di pressione sul disco';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$it extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Impossibile avviare la flotta';
  @override
  String get stop => 'Impossibile arrestare la flotta';
  @override
  String get pause => 'Impossibile mettere in pausa la flotta';
  @override
  String get resume => 'Impossibile riprendere la flotta';
  @override
  String deleteInstance({required Object id}) => 'Impossibile eliminare ${id}';
  @override
  String get requeue => 'Impossibile riaccodare i job in coda';
  @override
  String get skip => 'Impossibile saltare i job in coda';
}

// Path: fleet.notes
class _Translations$fleet$notes$it extends Translations$fleet$notes$en {
  _Translations$fleet$notes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Verifica della flotta…';
  @override
  String get autoResume => 'La ripresa automatica è attiva: la flotta si rilascia da sola quando la coda è vuota.';
  @override
  String get startDaemon =>
      'Questa build di kinhin non può installare il daemon in background. Esegui `kinhin daemon` nel Terminale per avviarlo.';
  @override
  String configProblem({required Object reason}) =>
      'La modifica alla configurazione è stata salvata ma non applicata: ${reason}. La flotta usa ancora la configurazione precedente.';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$it extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => 'Eliminare ${id}?';
  @override
  String get message => 'Questo arresta la VM e la rimuove. Qualsiasi job in esecuzione su di essa viene annullato.';
}

// Path: fleet.summary
class _Translations$fleet$summary$it extends Translations$fleet$summary$en {
  _Translations$fleet$summary$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
}

// Path: fleet.lane
class _Translations$fleet$lane$it extends Translations$fleet$lane$en {
  _Translations$fleet$lane$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'inattivo';
  @override
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} istanze',
    one: '${n} istanza',
    other: '${n} istanze',
  );
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
        n,
        many: '${n} istanze · limite ${cap}',
        one: '${n} istanza · limite ${cap}',
        other: '${n} istanze · limite ${cap}',
      );
  @override
  String pool({required Object name}) => 'pool ${name}';
  @override
  late final _Translations$fleet$lane$isolation$it isolation = _Translations$fleet$lane$isolation$it._(_root);
}

// Path: fleet.jobs
class _Translations$fleet$jobs$it extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Job correnti';
  @override
  String get none => 'Nessun job in esecuzione.';
}

// Path: fleet.queue
class _Translations$fleet$queue$it extends Translations$fleet$queue$en {
  _Translations$fleet$queue$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lavoro in coda';
  @override
  String get empty => 'Prima i più vecchi';
  @override
  String total({required Object total}) => 'Prima i più vecchi · ${total} in coda';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'Prima i più vecchi · ${pinned} fissati · ${total} in coda';
  @override
  String get next => 'Prossimo';
  @override
  String get noForges => 'Nessun forge collegato — la coda sarà sempre vuota.';
  @override
  String get pinnedNote =>
      'I job fissati hanno la priorità sul prossimo slot VM libero quando il loro runtime può accoglierlo. È sempre la forge a scegliere quale job prende un runner.';
  @override
  String get dragNote =>
      'Trascina i job fissati per scegliere quale runtime ha la priorità sul prossimo slot VM libero. È sempre la forge a scegliere quale job prende un runner.';
}

// Path: fleet.eta
class _Translations$fleet$eta$it extends Translations$fleet$eta$en {
  _Translations$fleet$eta$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'Disattivato';
}

// Path: intents.status
class _Translations$intents$status$it extends Translations$intents$status$en {
  _Translations$intents$status$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'La flotta è arrestata.';
  @override
  String get paused => 'La flotta è in pausa.';
  @override
  String get running => 'La flotta è in esecuzione.';
  @override
  String get autoResume => 'La ripresa automatica è attiva: rilascerà la flotta quando la coda sarà vuota.';
  @override
  String active({required Object active, required Object capacity}) => '${active} di ${capacity} VM attive.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} job in coda.',
    one: '${n} job in coda.',
    other: '${n} job in coda.',
  );
  @override
  String lastError({required Object error}) => 'Ultimo errore: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$it extends Translations$intents$pause$en {
  _Translations$intents$pause$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flotta non è in esecuzione, quindi non c\'è nulla da mettere in pausa.';
  @override
  String get already => 'La flotta è già in pausa.';
  @override
  String get done => 'In pausa. I job in esecuzione terminano, ma non verranno avviate nuove VM.';
}

// Path: intents.resume
class _Translations$intents$resume$it extends Translations$intents$resume$en {
  _Translations$intents$resume$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flotta non è in esecuzione, quindi non c\'è nulla da riprendere.';
  @override
  String get already => 'La flotta non è in pausa.';
  @override
  String get done => 'Ripresa.';
}

// Path: intents.start
class _Translations$intents$start$it extends Translations$intents$start$en {
  _Translations$intents$start$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flotta è già in esecuzione.';
  @override
  String get done => 'Avviata. I job in coda possono iniziare.';
  @override
  String get uncertain => 'L\'avvio è in corso — controllare lo stato della flotta tra poco.';
}

// Path: intents.stop
class _Translations$intents$stop$it extends Translations$intents$stop$en {
  _Translations$intents$stop$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flotta è già arrestata.';
  @override
  String get done => 'Arrestata. Non verranno avviate nuove VM.';
  @override
  String get uncertain => 'L\'arresto è in corso — controllare lo stato della flotta tra poco.';
}

// Path: intents.vm
class _Translations$intents$vm$it extends Translations$intents$vm$en {
  _Translations$intents$vm$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'Nessuna VM scelta.';
  @override
  String unknown({required Object id}) => 'Nessuna VM di nome ${id} è nella flotta.';
  @override
  String deleted({required Object id}) => 'VM ${id} eliminata.';
  @override
  String deletedAutoResume({required Object id}) =>
      'VM ${id} eliminata. La flotta è in pausa; la ripresa automatica la rilascerà quando la coda sarà vuota.';
  @override
  String deletedPaused({required Object id}) =>
      'VM ${id} eliminata. La flotta è in pausa, quindi non verrà ricreata finché non viene ripresa.';
  @override
  String deleting({required Object id}) =>
      'Eliminazione di ${id} in corso: controllare lo stato della flotta tra poco.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$it extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'La VM ${id} è ancora in clonazione.';
  @override
  String booting({required Object id}) => 'La VM ${id} è in avvio.';
  @override
  String registering({required Object id}) => 'La VM ${id} è in registrazione.';
  @override
  String warm({required Object id}) => 'La VM ${id} è pronta (warm) e in attesa di essere assegnata a un job.';
  @override
  String ready({required Object id}) => 'La VM ${id} è pronta e in attesa di un job.';
  @override
  String busy({required Object id}) => 'La VM ${id} sta eseguendo un job.';
  @override
  String deleting({required Object id}) => 'La VM ${id} è in eliminazione.';
  @override
  String failed({required Object id}) => 'VM ${id} non riuscita.';
  @override
  String job({required Object job}) => 'Sta lavorando al job ${job}.';
  @override
  String lastJob({required Object job}) => 'Il suo ultimo job era ${job}.';
  @override
  String lastError({required Object error}) => 'Ultimo errore: ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$it extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'La ripresa automatica è già attiva.';
  @override
  String get alreadyOff => 'La ripresa automatica è già disattivata.';
  @override
  String get on => 'La ripresa automatica è attiva. Una flotta in pausa si rilascia da sola quando la coda è vuota.';
  @override
  String get off => 'La ripresa automatica è disattivata. Una pausa resta attiva finché non si riprende la flotta.';
}

// Path: intents.doctor
class _Translations$intents$doctor$it extends Translations$intents$doctor$en {
  _Translations$intents$doctor$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'Tutto a posto.';
  @override
  String get notReady => 'kinhin non è del tutto pronto. Aprire Diagnostica per i dettagli.';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (e altri ${more})';
}

// Path: isolation.banner
class _Translations$isolation$banner$it extends Translations$isolation$banner$en {
  _Translations$isolation$banner$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'Testato dal vivo contro job ostili. Un’attività nella sandbox eseguita come il tuo utente può leggere le variabili degli altri tuoi programmi, e il profilo xcode raggiunge anche launchd e la tua cartella temporanea.';
  @override
  String get ownUserOff =>
      'Testato dal vivo contro job ostili. Le attività nella sandbox come il tuo utente sono disattivate, quindi un’attività nella sandbox viene eseguita come utente separato e legge solo ciò che ogni utente di questo Mac può leggere.';
}

// Path: isolation.reach
class _Translations$isolation$reach$it extends Translations$isolation$reach$en {
  _Translations$isolation$reach$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cosa può ancora raggiungere un’attività nella sandbox';
  @override
  String get ownUser => 'Come il tuo utente (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Le variabili e gli argomenti degli altri tuoi programmi, e i file fuori dalla tua cartella Inizio, come /Applications, /opt e /usr/local.';
  @override
  String get xcode => 'Con il profilo xcode, come il tuo utente';
  @override
  String get xcodeText =>
      'Anche la tua cartella temporanea e launchd: può leggere le variabili impostate in launchd e avviare, disattivare o rimuovere i job caricati. kinhin ripristina ciò che può.';
  @override
  String get sandboxUser => 'Come utente della sandbox (`isolation: strict`)';
  @override
  String get sandboxUserText =>
      'Solo ciò che ogni utente di questo Mac può leggere. I test ostili non hanno trovato altro.';
  @override
  String get network => 'Rete';
  @override
  String get networkText =>
      'Solo gli host in `network:`. A un host consentito si possono chiedere altri siti che serve, a meno che l’attività non imposti `inspect_tls: true`.';
  @override
  String get closed => 'Chiuso';
  @override
  String get closedText =>
      'La memoria condivisa viene rifiutata, e un hook git piazzato da un’attività resta nella sua esecuzione.';
  @override
  String get guide => 'Leggi la guida all’isolamento';
}

// Path: isolation.levels
class _Translations$isolation$levels$it extends Translations$isolation$levels$en {
  _Translations$isolation$levels$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$it vm = _Translations$isolation$levels$vm$it._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$it sandboxed = _Translations$isolation$levels$sandboxed$it._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$it none = _Translations$isolation$levels$none$it._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$it extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get unset => 'non impostato (strict)';
  @override
  String project({required Object pattern}) => 'Progetto ${pattern}';
  @override
  String route({required Object pattern}) => 'Instradamento ${pattern}';
  @override
  String get runnerSandbox =>
      'Isola in sandbox ogni runner di un guest Linux non strict. Condividono il kernel del guest.';
  @override
  String get runnerSandboxIdle => 'Nessun effetto: qui tutti i runner sono strict.';
  @override
  String get on => 'On';
  @override
  String get off => 'Disattivato';
  @override
  String get unsetMeans =>
      'Se non impostato vale strict: ogni runner esegue un solo job, qualunque sia la sua origine. Per un account con molti repository, solo il suo `isolation:` o quello al livello principale può allentarlo.';
  @override
  String get olderServers =>
      'I runner di Gitea o Forgejo su server meno recenti possono accettare un secondo job prima di essere eliminati.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$it extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Account';
  @override
  String get subtitle =>
      'Un account può scegliere un proprio livello per i suoi runner. Se non impostato, segue la flotta.';
  @override
  String level({required Object name}) => 'Livello di isolamento di ${name}';
  @override
  String followsFleet({required Object mode}) => 'Flotta (${mode})';
  @override
  String get refused => 'Strict non avvia alcun runner per questo account, quindi i suoi job restano in attesa.';
  @override
  String get trust => '`shared` o `none` significa che ti fidi di tutto ciò che quell\'account esegue.';
}

// Path: isolation.runners
class _Translations$isolation$runners$it extends Translations$isolation$runners$en {
  _Translations$isolation$runners$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'I job condividono ogni VM macOS strict come utenti guest separati senza sudo, senza un confine di VM tra loro. Ogni VM Linux e ogni container esegue un solo job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitato a 1: ${names} non può condividere una VM strict, quindi ogni VM e ogni container esegue un solo job.';
  @override
  String get heldWithoutMacVm =>
      'Limitato a 1: strict condivide solo le VM macOS. Ogni VM Linux e ogni container esegue un solo job.';
}

// Path: isolation.profile
class _Translations$isolation$profile$it extends Translations$isolation$profile$en {
  _Translations$isolation$profile$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle =>
      'Un’attività ne sceglie uno con `profile:` e aggiunge host con `network:` e percorsi con `allow_read:`.';
  @override
  String get stillReadable =>
      'Restano leggibili la cartella dell’esecuzione, i suoi strumenti e ciò che è indicato in `allow_read:`.';
  @override
  String get sharedTemp =>
      'Questo profilo apre la cartella temporanea condivisa dalle tue app: usalo per codice di cui ti fidi.';
}

// Path: isolation.cache
class _Translations$isolation$cache$it extends Translations$isolation$cache$en {
  _Translations$isolation$cache$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get text =>
      'Solo per i progetti che attivano `share_cache`. Le istanze strict non la montano; quelle shared ricevono una copia privata creata da una base in sola lettura.';
}

// Path: isolation.engine
class _Translations$isolation$engine$it extends Translations$isolation$engine$en {
  _Translations$isolation$engine$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'Copia comando';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$it extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sandbox come il tuo utente';
  @override
  String get allow => 'Consenti attività nella sandbox come te';
  @override
  String get keys => '`isolation: shared` con `runtime: sandboxed`';
  @override
  String get text =>
      'Disattivato finché un amministratore non lo attiva, perché un’attività del genere può leggere le variabili degli altri tuoi programmi. Per cambiarlo servono nome e password di un amministratore. Finché è disattivato queste attività vengono rifiutate, e `isolation: strict` le esegue come utente della sandbox.';
}

// Path: isolation.users
class _Translations$isolation$users$it extends Translations$isolation$users$en {
  _Translations$isolation$users$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Utenti sandbox';
  @override
  String get text =>
      'Le attività con `isolation: strict` e `runtime: sandboxed` vengono eseguite come uno di questi utenti macOS, non come te, quindi non possono leggere i tuoi processi.';
  @override
  String get status => 'Stato';
  @override
  String get installed => 'Installato';
  @override
  String get notInstalled => 'Non installato';
  @override
  String get needsAttention => 'Richiede attenzione';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'Occupato';
  @override
  String get idle => 'Libero';
  @override
  String get ready => 'Gli utenti sandbox sono installati.';
  @override
  String get checking => 'Controllo degli utenti sandbox…';
  @override
  String get missingBanner =>
      'Gli utenti sandbox non sono installati. Fino ad allora le attività strict in sandbox vengono rifiutate.';
  @override
  String get brokenBanner =>
      'Gli utenti sandbox non sono pronti. Le attività strict in sandbox potrebbero essere rifiutate.';
  @override
  String get installCommand => 'Installa gli utenti sandbox e i loro strumenti in Terminale (un comando):';
  @override
  String get repairCommand => 'Riparali in Terminale (un comando):';
}

// Path: isolation.host
class _Translations$isolation$host$it extends Translations$isolation$host$en {
  _Translations$isolation$host$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Host (questo Mac)';
  @override
  String get unisolated => 'Non isolato';
  @override
  String get blocksSimulator => 'il simulatore iOS';
}

// Path: menu.app
class _Translations$menu$app$it extends Translations$menu$app$en {
  _Translations$menu$app$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'Informazioni su kinhin';
  @override
  String get hide => 'Nascondi kinhin';
  @override
  String get hideOthers => 'Nascondi altre';
  @override
  String get showAll => 'Mostra tutto';
  @override
  String get quit => 'Esci da kinhin';
}

// Path: menu.edit
class _Translations$menu$edit$it extends Translations$menu$edit$en {
  _Translations$menu$edit$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Modifica';
  @override
  String get undo => 'Annulla';
  @override
  String get redo => 'Ripeti';
  @override
  String get cut => 'Taglia';
  @override
  String get copy => 'Copia';
  @override
  String get paste => 'Incolla';
  @override
  String get selectAll => 'Seleziona tutto';
}

// Path: menu.window
class _Translations$menu$window$it extends Translations$menu$window$en {
  _Translations$menu$window$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Finestra';
  @override
  String get minimize => 'Riduci a icona';
  @override
  String get close => 'Chiudi';
}

// Path: menu.help
class _Translations$menu$help$it extends Translations$menu$help$en {
  _Translations$menu$help$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aiuto';
}

// Path: pipeline.states
class _Translations$pipeline$states$it extends Translations$pipeline$states$en {
  _Translations$pipeline$states$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'In esecuzione';
  @override
  String get cancelled => 'Annullato';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$it extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'config.yaml ha un problema — ${reason}. Correggerlo con Modifica YAML…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$it extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'Massimo di VM contemporanee';
  @override
  String get minRunners => 'Meno pronti mantenuti';
  @override
  String get runnersPerVm => 'Job per VM';
  @override
  String get autoResume => 'Riprendi da sola quando la coda è vuota';
  @override
  String get ephemeral => 'VM nuova per ogni job (consigliato)';
  @override
  String get cpuCores => 'Core CPU';
  @override
  String get memory => 'Memoria (GB)';
  @override
  String get sharesMacOs =>
      'I job condividono ogni VM macOS strict come utenti guest separati senza sudo, senza un confine di VM tra loro. Ogni VM Linux e ogni container esegue un solo job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitato a 1: ${names} non può condividere una VM strict, quindi ogni VM e ogni container esegue un solo job.';
  @override
  String get noMacOsVm =>
      'Limitato a 1: strict condivide solo le VM macOS. Ogni VM Linux e ogni container esegue un solo job.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$it extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'VM tenute pronte';
  @override
  String get defaultPoolHint => 'Usato dal pool predefinito';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$it extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} modifiche non applicate — Applica riavvia la flotta se necessario.',
    one: '${n} modifica non applicata — Applica riavvia la flotta se necessario.',
    other: '${n} modifiche non applicate — Applica riavvia la flotta se necessario.',
  );
  @override
  String get applied => 'Applicato ✓';
  @override
  String notApplied({required Object reason}) => 'Non applicato — ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$it extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Suddivisione tra runtime';
  @override
  String lockHint({required Object name}) =>
      'Blocca la quota di ${name} affinché gli altri cursori la lascino invariata';
  @override
  String unlockHint({required Object name}) => 'Sblocca ${name}';
  @override
  String lockShare({required Object name}) => 'Blocca quota ${name}';
  @override
  String unlockShare({required Object name}) => 'Sblocca quota ${name}';
  @override
  String share({required Object name}) => 'Quota budget ${name}';
  @override
  String percent({required Object name}) => 'Percentuale budget ${name}';
  @override
  String summary({required Object parts}) => 'Ripartizione capacità: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Limite impostato a ${limit} — bloccato: ${name}.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Limite impostato a ${limit} — bloccati: ${names}.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$it extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'predefinito';
  @override
  String enable({required Object name}) => 'Attiva il pool ${name}';
  @override
  String get staysOn => 'Il runtime predefinito, o un runtime usato da una route, resta attivo.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$it extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installato ✓';
  @override
  String get serviceStopped => 'installato, ma il suo servizio non è in esecuzione';
  @override
  String get notInstalled => 'non installato';
  @override
  String missingPath({required Object path}) => 'non installato — tart_path: ${path} non esiste';
  @override
  String unsupported({required Object reason}) => 'non supportato — ${reason}';
  @override
  String get install => 'Installa…';
  @override
  String get startService => 'Avvia servizio';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$it extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'Immagine di base';
  @override
  String get needsTart => 'richiede prima tart';
  @override
  String get ready => 'pronto ✓';
  @override
  String get notPrepared => 'non ancora preparata';
  @override
  String get prepare => 'Prepara immagine';
  @override
  String get rebuild => 'Ricostruisci immagine…';
  @override
  String get build => 'Crea immagine…';
  @override
  String cost({required Object gb, required Object time}) =>
      'La preparazione dell\'immagine macOS scarica e occupa circa ${gb} GB e richiede circa ${time}, una sola volta. La flotta può essere avviata nel frattempo: continua in background e i job macOS iniziano al termine. I runtime Linux sono molto più piccoli.';
  @override
  String get other => 'Altro…';
  @override
  String usual({required Object title}) => '${title} (predefinita)';
  @override
  String get custom => 'Immagine di base personalizzata';
  @override
  String get customHint => 'es. debian:12 o ghcr.io/org/image:tag';
  @override
  String get pin => 'Fissa…';
  @override
  String get resolving => 'Risoluzione…';
  @override
  String get pinHelp =>
      'Chiede al registry quale digest serve e salva il riferimento fissato, così ogni build usa gli stessi identici bit';
  @override
  String get saved => 'Immagine di base salvata. Per applicarla, ricostruire l\'immagine.';
  @override
  String savedNamed({required Object name}) => 'Immagine di base salvata. Per applicarla, ricostruire \'${name}\'.';
  @override
  String get costTime => 'Da 20 a 60 minuti';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$it extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'Ricostruire l\'immagine runner?';
  @override
  String get tartMessage =>
      'Questo sostituisce l\'immagine esistente con una nuova creata dall\'immagine di base selezionata e richiede tempo. Le VM in esecuzione continuano a funzionare; quelle nuove usano l\'immagine ricostruita.';
  @override
  String namedTitle({required Object name}) => 'Ricostruire l\'immagine “${name}”?';
  @override
  String get namedMessage =>
      'Questo sostituisce l\'immagine esistente con una nuova creata dalla sua immagine di base e richiede tempo.';
  @override
  String get confirm => 'Ricostruisci';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$it extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Altre immagini';
  @override
  String get labels => 'Esegui job con etichette';
  @override
  String get labelsHint => 'es. xcode';
  @override
  String get prepare => 'Prepara';
  @override
  String get rebuild => 'Ricostruisci…';
  @override
  String get newName => 'Nome della nuova immagine';
  @override
  String get add => 'Aggiungi immagine';
  @override
  String removed({required Object name}) =>
      'Rimosso \'${name}\' dalla configurazione. La sua VM preparata è ancora su disco (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$it extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get labelWarning =>
      'Le etichette della flotta includono “macos”, quindi i job macOS verrebbero inviati a questa VM Linux. In config.yaml, rimuovere “macos” dalle etichette (aggiungere “linux” se i job lo richiedono).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$it extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'Architettura';
  @override
  String get native => 'arm64 (nativo)';
  @override
  String get emulated => 'amd64 (emulato)';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$it extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pool';
  @override
  String get none =>
      'Nessun pool con nome: ogni job di container viene eseguito nell\'unico pool descritto da container:.';
  @override
  String get add => 'Aggiungi pool di container…';
  @override
  String get edit => 'Modifica…';
  @override
  String editNamed({required Object name}) => 'Modifica il pool di container ${name}';
  @override
  String removeNamed({required Object name}) => 'Rimuovi il pool di container ${name}';
  @override
  String get off => 'Disattivato';
  @override
  String get kDefault => 'Predefinito';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
  @override
  String max({required Object n}) => 'al massimo ${n} alla volta';
  @override
  String minIdle({required Object n}) => 'min. inattivi ${n}';
  @override
  String get dockerOn => 'Docker attivo';
  @override
  String get dockerOff => 'Docker disattivato';
  @override
  String get takesUnmatched => 'riceve i job senza corrispondenza';
  @override
  String get takesUnmatchedFewest => 'riceve i job senza corrispondenza (meno label)';
  @override
  String image({required Object name}) => 'immagine: ${name}';
  @override
  String get takesNone => 'non prende job e i suoi runner si esauriscono.';
  @override
  String get takesNoneMarked => 'non prende job e il contrassegno Predefinito si riapplica quando torna attivo.';
  @override
  String buildIt({required Object name}) =>
      'Non ancora creata, quindi i suoi job aspettano. Creala: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'Rimuovere il pool di container “${name}”?';
  @override
  String get removeMessage =>
      'kinhin smette di avviare runner per questo pool e i job che chiedono le sue etichette aspettano. La sua immagine resta sul disco.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$it extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Aggiungi pool di container';
  @override
  String get editTitle => 'Modifica pool di container';
  @override
  String get firstPool =>
      'I pool con nome sostituiscono il singolo pool di container: le chiavi sotto container: diventano i valori predefiniti di ciascun pool e un job che nessun pool rivendica con le sue label va al pool predefinito — quello contrassegnato Predefinito che è attivo e può eseguire il job (architettura, x64 o arm64, e label degli strumenti richieste corrispondono) — altrimenti al pool attivo con meno label in grado di eseguirlo.';
  @override
  String get name => 'Nome';
  @override
  String get nameHint => 'es. big';
  @override
  String get labelsHint => 'es. linux, big';
  @override
  String inherits({required Object value}) => 'eredita ${value}';
  @override
  String get noLimit => 'nessun limite';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'Predefinito (on)';
  @override
  String get dockerDefaultOff => 'Predefinito (off)';
  @override
  String get on => 'On';
  @override
  String get off => 'Disattivato';
  @override
  String get takesUnclaimed => 'Prende i job che nessun pool rivendica con le sue label';
  @override
  String get defaultHelp =>
      'Un pool è quello predefinito: prende i job di container che nessun pool rivendica con le sue label e che può eseguire — architettura del job (x64 o arm64) e label degli strumenti richieste corrispondono — e le istanze il cui pool è sconosciuto. Contrassegnare questo pool cancella il contrassegno di un altro pool. Se il pool contrassegnato è disattivato o non può eseguire un job, lo prende il pool attivo con meno label in grado di eseguirlo; senza contrassegno, quel pool è il predefinito.';
  @override
  String get image => 'Immagine';
  @override
  String get baseImage => 'Immagine di base';
  @override
  String get help =>
      'Lascia un campo vuoto per usare il valore della sezione container:. I flag di esecuzione vogliono un argomento per riga. I runner del pool portano anche l\'etichetta kinhin-container-<name>; crea la sua immagine con kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$it problem =
      _Translations$runtimesPage$poolSheet$problem$it._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$it extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Regole';
  @override
  String get add => 'Aggiungi regola…';
  @override
  String get none => 'Nessuna route: ogni job usa il pool predefinito.';
  @override
  String removeNamed({required Object pattern}) => 'Rimuovi regola ${pattern}';
  @override
  String get defaultHelp => 'Il pool predefinito mantiene anche la quota che gli altri lasciano.';
  @override
  String unmatched({required Object name}) => 'Job senza corrispondenza → ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$it extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  o  acme/api@Workflow Name';
  @override
  String get runtime => 'Runtime';
  @override
  String get consentMac => 'Solo host: esegue il codice di questo repo direttamente sul mio Mac, senza isolamento';
  @override
  late final _Translations$runtimesPage$addRoute$problem$it problem = _Translations$runtimesPage$addRoute$problem$it._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$it extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Modifica config.yaml';
  @override
  String get openFailed => 'Impossibile aprire config.yaml';
  @override
  String get editor => 'Editor di config.yaml';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$it extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'Installare ${tool}?';
  @override
  String get withHomebrew =>
      'kinhin lo eseguirà con Homebrew. Possono volerci diversi minuti e alcuni installer richiedono la password o un primo avvio successivo.';
  @override
  String get copyCommand => 'Copia comando';
  @override
  String get copied => 'Copiato';
  @override
  String get install => 'Installa';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$it extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew non è installato';
  @override
  String message({required Object tool}) =>
      'kinhin installa ${tool} con Homebrew. Installare prima Homebrew, oppure scaricare ${tool} manualmente.';
  @override
  String download({required Object tool}) => 'Scarica ${tool}';
  @override
  String get get => 'Installa Homebrew';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$it extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'Configura job Linux…';
  @override
  String get title => 'Scegli un runtime Linux';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get containerSummary =>
      'Isolamento a livello di VM, nessun daemon, alta densità, 8 GB/istanza — solo immagini basate su Debian/Ubuntu, nessun amd64, beta.';
  @override
  String get dockerSummary =>
      'Densità massima se è già in esecuzione un provider Docker; amd64 tramite emulazione con limitazioni per JIT/Go/Java/.NET; kernel condiviso.';
  @override
  String get tartSummary =>
      'Pieno controllo: distro, moduli del kernel, sudo prolungato; densità minima, 50 GB/istanza, richiede una ISO o un\'immagine pubblicata.';
  @override
  String get containerNeeds => 'CLI container Apple (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack o colima';
  @override
  String get tartNeeds => 'tart (anche per VM macOS)';
  @override
  String get useIt => 'Usalo';
}

// Path: settings.language
class _Translations$settings$language$it extends Translations$settings$language$en {
  _Translations$settings$language$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Linguaggio';
}

// Path: settings.launch
class _Translations$settings$launch$it extends Translations$settings$launch$en {
  _Translations$settings$launch$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Avvio';
  @override
  String get show => 'Mostra all\'avvio';
  @override
  String get shows => 'Cosa mostra kinhin all\'avvio';
  @override
  late final _Translations$settings$launch$modes$it modes = _Translations$settings$launch$modes$it._(_root);
  @override
  late final _Translations$settings$launch$effects$it effects = _Translations$settings$launch$effects$it._(_root);
  @override
  String get noMenuBar =>
      'Questo desktop non mostra elementi nella barra dei menu. Su GNOME li aggiunge l\'estensione AppIndicator.';
  @override
  String get atLogin => 'Avvia kinhin all’accesso';
  @override
  String get notInstalled => 'Si applica all\'app kinhin.app installata.';
  @override
  String get startFleet => 'Avvia la flotta all’accesso';
  @override
  late final _Translations$settings$launch$loginFailed$it loginFailed = _Translations$settings$launch$loginFailed$it._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$it extends Translations$settings$updates$en {
  _Translations$settings$updates$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aggiornamenti';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — ultima verifica ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — verifica in corso…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} è aggiornato';
  @override
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} è aggiornato — ultima verifica ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'Aggiornamento disponibile — kinhin ${version} (versione attuale ${current}).';
  @override
  String failed({required Object reason}) => 'Verifica aggiornamenti non riuscita: ${reason}';
  @override
  String get check => 'Verifica aggiornamenti…';
  @override
  String get install => 'Installa aggiornamento…';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$it extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Strumento da riga di comando';
  @override
  String get subtitle => 'Usa `kinhin` nel Terminale.';
  @override
  String get installed => 'Installato';
  @override
  String get otherCopy => 'Punta a un\'altra copia di kinhin';
  @override
  String get foreign => 'È già installato un altro kinhin';
  @override
  String get notInstalled => 'Non installato';
  @override
  String foreignFrom({required Object path, required Object source}) => '${path} (${source}). kinhin non lo modifica.';
  @override
  String foreignAt({required Object path}) => '${path}. kinhin non lo modifica.';
  @override
  String linksInto({required Object folder}) => 'Collega il comando in ${folder}.';
  @override
  String get noFolder => 'Nessuna cartella scrivibile: /opt/homebrew/bin, /usr/local/bin o ~/.local/bin.';
  @override
  String get notBundled => 'Disponibile nell\'app kinhin.app installata.';
  @override
  String get needsMove => 'Sposta prima kinhin nella cartella Applicazioni.';
  @override
  String get install => 'Installa strumento da riga di comando';
  @override
  String get useThisCopy => 'Usa questa copia';
  @override
  String get pathHint => 'Se Terminale non trova kinhin, aggiungi ~/.local/bin al tuo PATH.';
}

// Path: settings.files
class _Translations$settings$files$it extends Translations$settings$files$en {
  _Translations$settings$files$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'File';
  @override
  String get openConfig => 'Apri file di configurazione';
  @override
  String get openLogs => 'Apri cartella log';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$it extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Telemetria';
  @override
  String get send => 'Invia telemetria';
  @override
  String on({required Object signals}) => 'La telemetria è attiva ed esporta ${signals}.';
  @override
  String get notRunning =>
      'La telemetria è attivata in config.yaml ma non è in esecuzione. Forse OTEL_SDK_DISABLED è impostata, oppure gli exporter non sono riusciti ad avviarsi; controlla i log.';
  @override
  String get waiting => 'La telemetria è attivata in config.yaml e parte insieme alla flotta.';
  @override
  String get off => 'La telemetria è disattivata.';
  @override
  String unreachable({required Object reason}) => 'Impossibile leggere lo stato della telemetria del daemon: ${reason}';
  @override
  String get exportedBy => 'Esportato dal daemon.';
  @override
  String get prometheusAddress => 'Indirizzo Prometheus';
  @override
  String get noProblems => 'Nessun problema di esportazione segnalato.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'Problema di esportazione ${when} (${count} finora): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'Ultimo problema di esportazione ${when} (${count} finora): ${message}';
  @override
  String get turnedOn => 'Telemetria attivata in config.yaml.';
  @override
  String get turnedOff => 'Telemetria disattivata in config.yaml.';
  @override
  String get addressSaved => 'Indirizzo Prometheus salvato in config.yaml.';
  @override
  String get addressRemoved => 'Endpoint Prometheus rimosso da config.yaml.';
  @override
  String get hint =>
      'L’indirizzo del collector, i segnali e il resto si impostano in config.yaml. Metti le credenziali del collector nella variabile d’ambiente OTEL_EXPORTER_OTLP_HEADERS, mai nel file.';
}

// Path: settings.webhook
class _Translations$settings$webhook$it extends Translations$settings$webhook$en {
  _Translations$settings$webhook$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Nome';
  @override
  String get defaultSeverity => 'Predefinito';
}

// Path: settings.daemon
class _Translations$settings$daemon$it extends Translations$settings$daemon$en {
  _Translations$settings$daemon$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Modalità daemon';
  @override
  String get subtitleMac =>
      'La flotta gira in un LaunchAgent in background che continua anche dopo l’uscita da kinhin.';
  @override
  String get installed => 'Installato';
  @override
  String get running => 'In esecuzione';
  @override
  String get serving => 'Flotta in servizio';
  @override
  String get notServing => 'Non in servizio';
  @override
  String get restart => 'Riavvia daemon';
  @override
  String get install => 'Installa daemon…';
  @override
  String get uninstall => 'Disinstalla daemon…';
  @override
  String get restarting => 'Riavvio del daemon…';
  @override
  String get installing => 'Installazione del daemon…';
  @override
  String get uninstalling => 'Disinstallazione del daemon…';
  @override
  String get uninstallHint =>
      'La disinstallazione ferma la flotta. kinhin reinstallerà il daemon alla prossima apertura.';
  @override
  String get confirmTitle => 'Disinstallare il daemon?';
  @override
  String get confirmMessage =>
      'La flotta si ferma, le VM vengono eliminate e i job in corso annullati. kinhin reinstallerà il daemon alla prossima apertura.';
  @override
  String get confirm => 'Disinstalla';
  @override
  String get binaryMissing =>
      'il LaunchAgent del daemon è installato ma il suo eseguibile manca — eseguire `kinhin daemon uninstall` per rimuoverlo';
  @override
  String mismatch({required Object daemon, required Object app}) =>
      'Il daemon in background esegue la versione ${daemon}, questa app è la ${app}.';
  @override
  String olderBuild({required Object app}) =>
      'Il daemon in background esegue una versione precedente a questa app (${app}).';
  @override
  String get useThisCopy => 'Usa la copia di questa app';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$it extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get users => 'Utenti sandbox';
  @override
  String get ready => 'Installato';
  @override
  String get notInstalled => 'Non installato';
  @override
  String get needsAttention => 'Richiede attenzione';
  @override
  String get missing =>
      'Gli utenti sandbox non sono installati. Fino ad allora le attività strict in sandbox vengono rifiutate.';
  @override
  String get broken => 'Gli utenti sandbox non sono pronti. Le attività strict in sandbox potrebbero essere rifiutate.';
  @override
  String get installWith => 'Installa gli utenti sandbox e i loro strumenti in Terminale (un comando):';
  @override
  String get repairWith => 'Riparali in Terminale (un comando):';
  @override
  String get copyCommand => 'Copia comando';
}

// Path: settings.reset
class _Translations$settings$reset$it extends Translations$settings$reset$en {
  _Translations$settings$reset$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Reset';
  @override
  String get action => 'Reset di kinhin…';
  @override
  String get preparing => 'Preparazione del reset…';
  @override
  String get scopeTitle => 'Reset di kinhin';
  @override
  String get scopeMessage =>
      'Scegliere cosa cancellare. La schermata successiva elenca esattamente cosa verrà eliminato — l\'azione non può essere annullata.';
  @override
  String get next => 'Continua';
  @override
  String planTitle({required Object scope}) => 'Reset di kinhin — ${scope}?';
  @override
  String get wordTitle => 'Digitare reset per confermare';
  @override
  String get wordMessage =>
      'kinhin eliminerà definitivamente tutto quanto elencato sopra. Non è possibile annullare e nulla viene conservato.';
  @override
  String wordHint({required Object word}) => 'digitare ${word}';
  @override
  String get erase => 'Cancella';
  @override
  late final _Translations$settings$reset$scopes$it scopes = _Translations$settings$reset$scopes$it._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$it extends Translations$settings$feedback$en {
  _Translations$settings$feedback$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Feedback';
}

// Path: settings.support
class _Translations$settings$support$it extends Translations$settings$support$en {
  _Translations$settings$support$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sostieni kinhin';
  @override
  String get open => 'Sostieni kinhin…';
  @override
  String get message => 'kinhin è gratuito e sviluppato da una sola persona. Donazioni e sponsor lo mantengono vivo.';
  @override
  String get wantLogo => 'Vuoi il tuo logo qui?';
  @override
  String get becomeSponsor => 'Diventa sponsor';
}

// Path: setup.steps
class _Translations$setup$steps$it extends Translations$setup$steps$en {
  _Translations$setup$steps$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'Connessione del codice';
  @override
  late final _Translations$setup$steps$machine$it machine = _Translations$setup$steps$machine$it._(_root);
  @override
  String get review => 'Verifica e avvio';
}

// Path: setup.buttons
class _Translations$setup$buttons$it extends Translations$setup$buttons$en {
  _Translations$setup$buttons$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Salta per ora';
  @override
  String get openConfig => 'Apri config.yaml';
  @override
  String get next => 'Continua';
  @override
  String get start => 'Avvia flotta';
}

// Path: setup.blockers
class _Translations$setup$blockers$it extends Translations$setup$blockers$en {
  _Translations$setup$blockers$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) =>
      'Connettere ${forges} e scegliere un repository, progetto o gruppo (passaggio 1).';
  @override
  String get runtime =>
      'Configurare qualcosa su cui eseguire i job (passaggio 2): un runtime Linux (Docker o container Apple), oppure tart per i job macOS.';
  @override
  String label({required Object reasons}) => 'Impossibile continuare: ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$it extends Translations$setup$mac$en {
  _Translations$setup$mac$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Job macOS (facoltativo)';
  @override
  String get subtitle =>
      'Esegui workflow macOS in macchine virtuali usa e getta basate su tart. Saltare se servono solo job Linux.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'Immagine di base';
  @override
  String get prepare => 'Prepara immagine';
  @override
  String get rebuild => 'Ricostruisci immagine…';
  @override
  String get needsTart => 'richiede prima tart';
  @override
  String imageReady({required Object image}) => '${image} pronta ✓';
  @override
  String imageMissing({required Object image}) => '${image} non ancora preparata — richiede tempo, una sola volta';
  @override
  String get imageBuilding => 'Preparazione dell\'immagine runner: richiede tempo…';
  @override
  String cost({required Object gb, required Object time}) =>
      'La preparazione dell\'immagine macOS scarica e occupa circa ${gb} GB e richiede circa ${time}, una sola volta. La flotta può essere avviata nel frattempo: continua in background e i job macOS iniziano al termine. I runtime Linux sono molto più piccoli.';
  @override
  String get imagesHint =>
      'Immagini extra, ad esempio una su base Xcode o su base Linux. Ognuna ha la propria base e viene ricostruita separatamente. Un\'immagine con nome Linux rimuove automaticamente l\'etichetta `macos` della flotta.';
  @override
  String get servesLinux =>
      'tart sta servendo job Linux — la sua immagine di base si sceglie sotto Job Linux. Aggiungere un\'immagine macOS in Altre immagini così i job macOS hanno ancora dove girare.';
  @override
  String get costTime => 'Da 20 a 60 minuti';
  @override
  String get rebuildTitle => 'Ricostruire l\'immagine runner?';
  @override
  String get rebuildMessage =>
      'Questo sostituisce l\'immagine esistente con una nuova creata dall\'immagine di base selezionata e richiede tempo. Le VM in esecuzione continuano a funzionare; quelle nuove usano l\'immagine ricostruita.';
  @override
  String get rebuildConfirm => 'Ricostruisci';
}

// Path: setup.linux
class _Translations$setup$linux$it extends Translations$setup$linux$en {
  _Translations$setup$linux$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Job Linux (facoltativo)';
  @override
  late final _Translations$setup$linux$subtitle$it subtitle = _Translations$setup$linux$subtitle$it._(_root);
  @override
  String get setUp => 'Configura job Linux…';
  @override
  String get appleContainer => 'Container Apple';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get buildImage => 'Crea immagine…';
  @override
  String get macosLabel =>
      'Le etichette della flotta includono “macos”, quindi i job macOS verrebbero inviati a questa VM Linux. In config.yaml, rimuovere “macos” dalle etichette (aggiungere “linux” se i job lo richiedono).';
  @override
  String get tartImage => 'Immagine di base salvata. Per applicarla, ricostruire l\'immagine.';
  @override
  late final _Translations$setup$linux$switchedOn$it switchedOn = _Translations$setup$linux$switchedOn$it._(_root);
  @override
  String get chooseTitle => 'Scegli un runtime Linux';
  @override
  late final _Translations$setup$linux$summaries$it summaries = _Translations$setup$linux$summaries$it._(_root);
  @override
  late final _Translations$setup$linux$needs$it needs = _Translations$setup$linux$needs$it._(_root);
  @override
  String get use => 'Usalo';
  @override
  String get installAndUse => 'Installa e usa';
  @override
  String get startAndUse => 'Avvia servizio e usa';
  @override
  String get unavailable => 'richiede prima tart';
}

// Path: setup.tools
class _Translations$setup$tools$it extends Translations$setup$tools$en {
  _Translations$setup$tools$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installato ✓';
  @override
  String get missing => 'non installato';
  @override
  String get stopped => 'installato, ma il suo servizio non è in esecuzione';
  @override
  String unsupported({required Object reason}) => 'non supportato — ${reason}';
  @override
  String get install => 'Installa…';
  @override
  String get startService => 'Avvia servizio';
}

// Path: setup.install
class _Translations$setup$install$it extends Translations$setup$install$en {
  _Translations$setup$install$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'Installare ${tool}?';
  @override
  String get hint =>
      'kinhin lo eseguirà con Homebrew. Possono volerci diversi minuti e alcuni installer richiedono la password o un primo avvio successivo.';
  @override
  String get confirm => 'Installa';
  @override
  String get copy => 'Copia comando';
  @override
  String get copied => 'Copiato';
  @override
  String download({required Object tool}) => 'Scarica ${tool}';
  @override
  String get brewTitle => 'Homebrew non è installato';
  @override
  String brewHint({required Object tool}) =>
      'kinhin installa ${tool} con Homebrew. Installare prima Homebrew, oppure scaricare ${tool} manualmente.';
  @override
  String get getBrew => 'Installa Homebrew';
}

// Path: setup.review
class _Translations$setup$review$it extends Translations$setup$review$en {
  _Translations$setup$review$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'In servizio:';
  @override
  String get servingNothing => 'In servizio:  — non ancora scelto';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, account ${name}';
  @override
  String runsOn({required Object runtimes}) => 'Eseguito su:  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'Immagine:  ancora in preparazione (circa ${gb} GB). Prosegue in background; i job macOS partono al termine.';
  @override
  String capacity({required Object shares}) => 'Capacità:  ${shares}';
  @override
  String get needed => 'Ancora necessario:';
  @override
  String get autostart => 'Avvia automaticamente la flotta all’accesso';
  @override
  late final _Translations$setup$review$labels$it labels = _Translations$setup$review$labels$it._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$it extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Job macOS (tart)';
  @override
  String both({required Object linux}) => 'Job macOS (tart) e job Linux (${linux})';
  @override
  String linux({required Object linux}) =>
      'Solo job Linux (${linux}) — i job macOS richiedono tart, che non è configurato';
  @override
  String get nothing => 'ancora niente';
}

// Path: setup.tune
class _Translations$setup$tune$it extends Translations$setup$tune$en {
  _Translations$setup$tune$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ottimizza (facoltativo)';
  @override
  late final _Translations$setup$tune$single$it single = _Translations$setup$tune$single$it._(_root);
  @override
  String get toolchains => 'Toolchain';
  @override
  String get intro =>
      'Ogni repo ha bisogno dei propri toolchain e in questa app non si sceglie nulla. Dichiararli nel .kinhin/config.yml del repo (o nel più vecchio .kinhin.yml; abilitato da una voce projects: con repo_file: true in config.yaml), oppure elencarli direttamente in projects[].toolchains in config.yaml.';
  @override
  String get repoTitle => 'Nel repo: .kinhin/config.yml';
  @override
  String get repoNote =>
      'Salvarlo come .kinhin/config.yml nel repo, poi abilitarlo in config.yaml con il secondo snippet.';
  @override
  String get honorTitle => 'In config.yaml: rispetta il file del repo';
  @override
  late final _Translations$setup$tune$honorNote$it honorNote = _Translations$setup$tune$honorNote$it._(_root);
  @override
  String get directTitle => 'In config.yaml: toolchain elencati direttamente';
  @override
  String get directNote => 'Nessun file del repo necessario. Queste versioni valgono per ogni repo corrispondente.';
  @override
  String get none =>
      'I repo senza nessuno dei due ricevono la semplice immagine di base, senza toolchain integrati. I loro job possono comunque eseguire `kinhin-toolchain install` per ogni job.';
  @override
  String get docs => 'Leggere la documentazione: toolchain per progetto';
}

// Path: system.failure
class _Translations$system$failure$it extends Translations$system$failure$en {
  _Translations$system$failure$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin ha riscontrato un problema';
  @override
  String message({required Object reason}) =>
      'kinhin si è chiuso in modo imprevisto:\n\n${reason}\n\nLog: ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$it extends Translations$tasks$empty$en {
  _Translations$tasks$empty$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Nessuna attività per ora';
  @override
  String get text =>
      'Pianifica uno script o un comando. Ogni esecuzione ottiene una VM nuova o una sandbox con una cartella propria, eliminata alla fine, tranne gli artefatti che conservi.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$it extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tasks$gallery$fields$it fields = _Translations$tasks$gallery$fields$it._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$it extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'Prossima esecuzione';
  @override
  String get lastDay => 'Ultime 24 ore';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} riuscite',
    one: '${n} riuscita',
    other: '${n} riuscite',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) => '${failed} non riuscite · ${missed} perse';
  @override
  String get runningNow => 'In esecuzione ora';
  @override
  String tasks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} attività',
    one: '${n} attività',
    other: '${n} attività',
  );
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} in sandbox · ${vm} in una VM · ${unisolated} senza isolamento';
  @override
  String docker({required Object n}) => '${n} in Docker';
}

// Path: tasks.list
class _Translations$tasks$list$it extends Translations$tasks$list$en {
  _Translations$tasks$list$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Tutte le attività';
  @override
  String get subtitle => 'I job CI restano su Fleet. Queste sono esecuzioni che kinhin avvia da solo.';
  @override
  String get task => 'Attività';
  @override
  String get isolation => 'Isolamento';
  @override
  String get nextRun => 'Prossima esecuzione';
  @override
  String get on => 'On';
  @override
  String schedule({required Object name}) => 'Pianifica ${name}';
  @override
  String unisolated({required Object name}) =>
      '${name} non è isolata: viene eseguita come il tuo utente senza sandbox.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} non può essere eseguita: su un Mac, isolation strict non consente Docker. Imposta runtime su tart, container o sandboxed, oppure isolation su shared, in config.yaml.';
}

// Path: tasks.places
class _Translations$tasks$places$it extends Translations$tasks$places$en {
  _Translations$tasks$places$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'In sandbox';
  @override
  String get sandboxUser => 'Utente separato';
  @override
  String get sandboxYou => 'Sandbox (tu)';
  @override
  String get unisolated => 'Non isolato';
  @override
  String get unavailable => 'Impossibile eseguire';
}

// Path: tasks.states
class _Translations$tasks$states$it extends Translations$tasks$states$en {
  _Translations$tasks$states$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'mai eseguita';
  @override
  String get running => 'in esecuzione';
  @override
  String get succeeded => 'riuscita';
  @override
  String get failed => 'non riuscito';
  @override
  String get timedOut => 'timeout';
  @override
  String get cancelled => 'annullata';
  @override
  String get skipped => 'saltato';
  @override
  String get missed => 'persa';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$it extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'pianificazione';
  @override
  String get manual => 'manuale';
  @override
  String get catchUp => 'persa → esegui una volta';
  @override
  String get check => 'verifica';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$it extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'terminato con codice ${code}';
  @override
  String timedOut({required Object limit}) => 'ha superato il timeout di ${limit} ed è stato fermato';
  @override
  String get interrupted => 'interrotto: il processo che lo eseguiva è terminato';
  @override
  String get overlapped => 'saltata: un\'esecuzione precedente è ancora in corso (concurrency: forbid)';
  @override
  String get queueFull => 'saltata: la coda delle esecuzioni in attesa è piena';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
        n,
        many: 'mancate ${n} esecuzioni pianificate da ${time} mentre kinhin non era in esecuzione',
        one: 'mancata ${n} esecuzione pianificata da ${time} mentre kinhin non era in esecuzione',
        other: 'mancate ${n} esecuzioni pianificate da ${time} mentre kinhin non era in esecuzione',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$it extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'Esegui a mano';
  @override
  String every({required Object time}) => 'Ogni ${time}';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$it extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Salta la nuova esecuzione';
  @override
  String get queue => 'Metti la nuova esecuzione in coda';
  @override
  String get both => 'Esegui entrambi';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$it extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Salta';
  @override
  String get runOnce => 'Esegui una volta al risveglio';
}

// Path: tasks.check
class _Translations$tasks$check$it extends Translations$tasks$check$en {
  _Translations$tasks$check$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Verifica';
  @override
  String get subtitle =>
      'Esegue l’attività una volta sul suo runner ed elenca gli strumenti trovati. È un’esecuzione reale, senza nuovi tentativi.';
  @override
  String get button => 'Verifica';
  @override
  String get running => 'Verifica sul runner…';
  @override
  String checked({required Object time}) => 'Controllato alle ${time}';
  @override
  String get never =>
      'Non ancora verificato. Una verifica avvia una volta la VM, il contenitore o la sandbox dell’attività ed esegue il comando così com’è scritto.';
  @override
  String get found => 'trovato';
  @override
  String get missing => 'mancante';
  @override
  String get unknown => 'sconosciuto';
  @override
  late final _Translations$tasks$check$summary$it summary = _Translations$tasks$check$summary$it._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$it extends Translations$tasks$history$en {
  _Translations$tasks$history$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cronologia esecuzioni';
  @override
  String get subtitle => 'Le ultime 50 esecuzioni, con i relativi log e artefatti.';
  @override
  String get none => 'Ancora nessuna esecuzione.';
}

// Path: tasks.log
class _Translations$tasks$log$it extends Translations$tasks$log$en {
  _Translations$tasks$log$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Log';
  @override
  String get finished => 'terminato';
  @override
  String get none => 'Nessun output.';
  @override
  String get newest => 'L’output mostra le 500 righe più recenti.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$it extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Artefatti';
  @override
  String get subtitle => 'Copiati prima che la cartella dell’esecuzione fosse eliminata.';
}

// Path: tasks.settings
class _Translations$tasks$settings$it extends Translations$tasks$settings$en {
  _Translations$tasks$settings$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Impostazioni';
  @override
  String get schedule => 'Pianificazione';
  @override
  String get command => 'Comando';
  @override
  String get isolation => 'Isolamento';
  @override
  String get overlap => 'Quando le esecuzioni si sovrappongono';
  @override
  String get missed => 'Quando un’esecuzione è saltata';
  @override
  String get timeout => 'Timeout';
  @override
  String get network => 'Rete';
  @override
  String get noNetwork => 'Nessuna rete';
  @override
  String get artifacts => 'Mantieni artefatti';
  @override
  String get environment => 'Ambiente';
  @override
  String get stored => 'salvato';
  @override
  String get missing => 'mancante';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$it extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'Una nuova VM Tart a ogni esecuzione, eliminata alla fine';
  @override
  String get container => 'Un nuovo container Apple a ogni esecuzione, eliminato alla fine';
  @override
  String get docker => 'Un nuovo container Docker a ogni esecuzione, eliminato alla fine · condivide il kernel';
  @override
  String sandboxUser({required Object profile}) => 'Profilo: ${profile} · eseguita come utente sandbox separato';
  @override
  String sandboxYou({required Object profile}) =>
      'Profilo: ${profile} · eseguita come te, quindi può leggere gli altri tuoi processi';
}

// Path: tasks.form
class _Translations$tasks$form$it extends Translations$tasks$form$en {
  _Translations$tasks$form$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nuova attività';
  @override
  String get add => 'Aggiungi attività';
  @override
  late final _Translations$tasks$form$source$it source = _Translations$tasks$form$source$it._(_root);
  @override
  String get task => 'Attività';
  @override
  String get name => 'Nome';
  @override
  String get command => 'Comando o script';
  @override
  String get schedule => 'Pianificazione';
  @override
  String get cronExpression => 'Espressione Cron';
  @override
  String get byHand => 'A mano';
  @override
  String get timeZone => 'Fuso orario';
  @override
  String get interval => 'Intervallo (ad esempio 30m o 6h)';
  @override
  String next({required Object times}) => 'Prossima: ${times}';
  @override
  String get overlap => 'Se l’esecuzione precedente è ancora in corso';
  @override
  String get overlapSkip => 'Salta';
  @override
  String get overlapQueue => 'Coda';
  @override
  String get overlapAllow => 'Consenti sovrapposizione';
  @override
  String get missedMac => 'Se il Mac era in stop in quel momento';
  @override
  String get timeout => 'Timeout (min)';
  @override
  String get retries => 'Nuovi tentativi';
  @override
  String get isolation => 'Isolamento';
  @override
  String get modeNone => 'Nessuno';
  @override
  String get noneWarning =>
      'Nessuno viene eseguito con il tuo utente e accesso completo. Scegli VM o In sandbox, a meno che l’attività non richieda il tuo portachiavi o i tuoi file.';
  @override
  String get consent => 'Capisco che questa attività non è isolata';
  @override
  String get runtime => 'Runtime';
  @override
  String get tart => 'VM Tart';
  @override
  String get container => 'Contenitore';
  @override
  String get image => 'Immagine (opzionale)';
  @override
  String get vmHelp =>
      'Una VM Tart nuova o un contenitore Apple per esecuzione, eliminati dopo. L’immagine deve essere una costruita con `kinhin image prepare` e avere già gli strumenti elencati dalla verifica.';
  @override
  String get dockerHelp =>
      'Un container Docker nuovo e blindato per esecuzione, eliminato dopo. Protegge meno di una VM: condivide un kernel Linux con gli altri tuoi container. Docker deve essere in esecuzione e l’immagine deve avere bash e gli strumenti elencati dalla verifica. Lascia vuota l’immagine per usare quella dei tuoi runner Docker.';
  @override
  String get profile => 'Profilo';
  @override
  String get generic => 'Generico';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'Host di rete (opzionale)';
  @override
  String get inspect => 'Ispeziona HTTPS';
  @override
  String get inspectHelp =>
      'La sandbox decifra HTTPS verso questi host e rifiuta una richiesta destinata a un altro sito. I programmi che fissano i certificati smettono di funzionare.';
  @override
  String get inspectNeedsHost => 'Ispeziona HTTPS richiede un host di rete.';
  @override
  String get sandboxUserHelp =>
      'Viene eseguita come utente sandbox separato, non come te, quindi non può leggere i tuoi processi. Niente simulatore iOS né firma con il portachiavi di login, e niente rete se config.yaml non elenca host. Per eseguirla come te, imposta `isolation: shared` in config.yaml.';
  @override
  String get environment => 'Ambiente';
  @override
  String get environmentHelp => 'Variabili semplici. I valori vengono salvati come testo in config.yaml.';
  @override
  String get value => 'Valore';
  @override
  String get addVariable => 'Aggiungi variabile';
  @override
  String get removeVariable => 'Rimuovi variabile';
  @override
  String get secrets => 'Segreti';
  @override
  String get item => 'Elemento del Portachiavi';
  @override
  String get addSecret => 'Aggiungi segreto';
  @override
  String get removeSecret => 'Rimuovi segreto';
  @override
  String get secretEnvDocker => 'Un’attività Docker riceve i segreti solo come file. Per Env, scegli VM o In sandbox.';
  @override
  String get checkSubtitle =>
      'Esegue l’attività una volta sul suo runner, con una sonda per ogni strumento necessario.';
  @override
  String get checkNever =>
      'Non ancora verificato. Una verifica è un’esecuzione reale, quindi può avere effetti collaterali.';
  @override
  late final _Translations$tasks$form$problems$it problems = _Translations$tasks$form$problems$it._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$it extends Translations$tasks$command$en {
  _Translations$tasks$command$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get command => 'Comando';
  @override
  String get isolation => 'Isolamento';
  @override
  String get timeout => 'Timeout';
  @override
  String get run => 'Esegui';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$it extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'Ogni repo ha bisogno dei propri toolchain e in questa app non si sceglie nulla. Dichiararli nel .kinhin/config.yml del repo (o nel più vecchio .kinhin.yml; abilitato da una voce projects: con repo_file: true in config.yaml), oppure elencarli direttamente in projects[].toolchains in config.yaml.';
  @override
  String get neither =>
      'I repo senza nessuno dei due ricevono la semplice immagine di base, senza toolchain integrati. I loro job possono comunque eseguire `kinhin-toolchain install` per ogni job.';
  @override
  String get docs => 'Leggere la documentazione: toolchain per progetto';
  @override
  late final _Translations$toolchains$guide$repoFile$it repoFile = _Translations$toolchains$guide$repoFile$it._(_root);
  @override
  late final _Translations$toolchains$guide$honor$it honor = _Translations$toolchains$guide$honor$it._(_root);
  @override
  late final _Translations$toolchains$guide$direct$it direct = _Translations$toolchains$guide$direct$it._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$it extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Repo';
  @override
  String baseImage({required Object name}) => 'Immagine di base: ${name}';
  @override
  late final _Translations$toolchains$repos$source$it source = _Translations$toolchains$repos$source$it._(_root);
  @override
  late final _Translations$toolchains$repos$detail$it detail = _Translations$toolchains$repos$detail$it._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$it extends Translations$toolchains$images$en {
  _Translations$toolchains$images$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'ultimo uso ${when}';
  @override
  String get repoFileTitle => 'Immagini da file .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Immagini derivate non coperte da alcun elenco fisso di toolchain. Le versioni provengono da file del repo al momento del job.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$it extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Immagine';
}

// Path: toolchains.base
class _Translations$toolchains$base$it extends Translations$toolchains$base$en {
  _Translations$toolchains$base$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Immagini di base';
  @override
  String get subtitle => 'L\'immagine da cui parte ogni job. Le immagini per repo con toolchain sono clonate da essa.';
  @override
  String get defaultImage => 'predefinito';
  @override
  String get macos => 'Immagine macOS (tart)';
  @override
  String get appleContainer => 'Immagine Linux (container Apple)';
  @override
  String get docker => 'Immagine Linux (Docker)';
  @override
  String get rebuild => 'Ricostruisci immagine di base…';
  @override
  String confirmTitle({required Object image}) => 'Ricostruire ${image}?';
  @override
  String get confirmMessage =>
      'Questo sostituisce l\'immagine di base con una nuova che contiene solo gli agenti runner. Può richiedere 10–30 minuti e scarica molti dati. Le immagini per repo con toolchain vengono create separatamente, quando un job ne ha bisogno.';
  @override
  String get confirm => 'Ricostruisci immagine';
  @override
  String running({required Object image}) => 'Ricostruzione di ${image}… può richiedere tempo.';
  @override
  String succeeded({required Object image}) => 'Ricostruzione completata: ${image} ✓';
  @override
  String get cancelled => 'Annullato: l\'immagine precedente è intatta';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$it extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get examples => 'Esempi';
  @override
  String get stacksNote => 'Ricette incluse: più strumenti installati insieme.';
  @override
  String get examplesNote => 'Copiare in .kinhin/config.yml in un repo (o in config.yaml).';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'Solo macOS';
  @override
  String get linuxOnly => 'Solo Linux';
  @override
  String get latest => 'ultima';
  @override
  String get noVersion => 'nessuna @version';
  @override
  String requires({required Object names}) => 'richiede ${names} nelle specifiche (mai installato implicitamente)';
  @override
  String get bakeTitle => 'Come vengono create le immagini';
  @override
  String get bake =>
      'I toolchain di ogni progetto vengono creati una sola volta in un\'immagine clonata dall\'immagine di base, così insiemi identici tra repo condividono un\'immagine. Un job in coda ricava il proprio insieme da .kinhin/config.yml (o .kinhin.yml) del repo sul branch o tag del job (solo se la voce del progetto ha repo_file: true), poi dai toolchains della voce del progetto. I repo senza nessuno dei due ricevono la semplice immagine di base e possono comunque eseguire kinhin-toolchain install per ogni job. Se l\'immagine non è ancora creata, la creazione parte in background e nel frattempo il job usa l\'immagine di base; i job successivi usano l\'immagine creata. Le pull request da fork non usano mai il file del repo. Le immagini derivate inutilizzate, o oltre il limite di immagini, vengono eliminate.';
  @override
  String get platforms =>
      'Le voci solo macOS (ad esempio react-native) vengono saltate nelle immagini Linux. Gli strumenti senza @version (php, dotnet, yamllint, composer) installano la versione corrente della piattaforma.';
  @override
  late final _Translations$toolchains$catalog$goNode$it goNode = _Translations$toolchains$catalog$goNode$it._(_root);
  @override
  late final _Translations$toolchains$catalog$web$it web = _Translations$toolchains$catalog$web$it._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$it flutter = _Translations$toolchains$catalog$flutter$it._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$it expo = _Translations$toolchains$catalog$expo$it._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$it jvm = _Translations$toolchains$catalog$jvm$it._(_root);
}

// Path: tools.workflow
class _Translations$tools$workflow$it extends Translations$tools$workflow$en {
  _Translations$tools$workflow$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'Scegli file workflow…';
  @override
  String get job => 'Job';
  @override
  String get jobLabel => 'Job del workflow';
  @override
  String get allJobs => 'Tutti i job';
  @override
  String get noJobs => 'Nessun job da eseguire';
  @override
  String get run => 'Esegui workflow';
  @override
  String get runAgain => 'Esegui di nuovo';
  @override
  String get done => 'Fine';
  @override
  String get running => 'in esecuzione';
  @override
  String partial({required Object n}) => 'parziale — ${n} saltati perché non supportati';
  @override
  String failedJobs({required Object n}) => '${n} non riusciti';
}

// Path: tools.video
class _Translations$tools$video$it extends Translations$tools$video$en {
  _Translations$tools$video$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Scegli repository…';
  @override
  String get changeRepository => 'Cambia repository…';
  @override
  String get repositoryHint => 'Scegliere il repository la cui cartella .kinhin/videos/ contiene i video.';
  @override
  String get video => 'Video';
  @override
  String get none => 'Ancora nessun video qui. Crearne uno qui sotto.';
  @override
  String get newName => 'Nome del nuovo video (predefinito: launch)';
  @override
  String get create => 'Nuovo video';
  @override
  String get fast => 'Anteprima rapida';
  @override
  String get build => 'Crea';
  @override
  late final _Translations$tools$video$show$it show = _Translations$tools$video$show$it._(_root);
  @override
  String get imageNote =>
      'Le build vengono eseguite in un container (container Apple o Docker); la prima build scarica l\'immagine video.';
  @override
  String get searchHint => 'Cerca musica gratuita (CC0 e pubblico dominio)';
  @override
  String get search => 'Cerca';
  @override
  String get addToVideo => 'Aggiungi al video';
  @override
  String added({required Object title, required Object video}) => 'Aggiunto “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'Salvato “${title}”. Aggiungere questo alla configurazione del video:\n${lines}';
  @override
  String get license =>
      'Le licenze sono quelle dichiarate dalla fonte. L\'uso di un brano è responsabilità dell\'utente.';
}

// Path: tray.label
class _Translations$tray$label$it extends Translations$tray$label$en {
  _Translations$tray$label$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin, non in esecuzione';
  @override
  String get starting => 'kinhin, in avvio';
  @override
  String get stopping => 'kinhin, in arresto';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: 'kinhin, ${n} runner',
    one: 'kinhin, ${n} runner',
    other: 'kinhin, ${n} runner',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: 'kinhin, ${n} runner, in pausa',
    one: 'kinhin, ${n} runner, in pausa',
    other: 'kinhin, ${n} runner, in pausa',
  );
  @override
  String get updatingQueue => 'kinhin, aggiornamento della coda';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$it extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Token salvato nel Portachiavi ✓ — incollarne uno nuovo solo per sostituirlo.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$it extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Errore del Portachiavi — ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$it extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usare owner/name per un repo, o solo il nome di un\'organizzazione per servire ogni repo al suo interno. Il token è conservato nel Portachiavi, mai in un file. GitHub è ospitato per impostazione predefinita su github.com. Aggiungere un host enterprise solo per GHES (https://github.example.com) o per la residenza dei dati GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$it extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usare un percorso per un repository (o progetto), oppure il nome di un gruppo/organizzazione per servire tutto ciò che contiene. Il token è conservato nel Portachiavi, mai in un file.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$it extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get sandboxUsers => 'Utenti sandbox';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$it extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'Contenitore';
  @override
  String get none => 'Non isolato';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$it extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Macchina virtuale';
  @override
  String get badge => 'Predefinito';
  @override
  String get summary => 'Una VM Tart o un container Apple nuovo. È l’impostazione predefinita, `isolation: strict`.';
  @override
  String get ownKernel => 'Kernel, disco e processi propri';
  @override
  String get oneRunner => 'Un runner per VM per impostazione predefinita';
  @override
  String get lan => 'I container Apple possono raggiungere la tua rete locale';
  @override
  String get twoVms => 'Solo due VM macOS alla volta';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$it extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'In sandbox';
  @override
  String get badge => 'Attività';
  @override
  String get home => 'Non può leggere la tua cartella Inizio né altri volumi';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$it extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Nessuno';
  @override
  String get badge => 'Non isolato';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$it extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Inserisci un nome per il pool.';
  @override
  String get badName =>
      'Un nome di pool è fatto di lettere minuscole, cifre e trattini interni, fino a 32 caratteri (diventa parte di un\'etichetta del runner).';
  @override
  String get badCpus => 'Le CPU devono essere un numero intero, 1 o più.';
  @override
  String get badMemory => 'La memoria deve essere un numero intero di GB, 1 o più.';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$it extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'Inserire prima un repository (owner/repo).';
  @override
  String exists({required Object pattern}) => 'Esiste già una regola per \'${pattern}\'.';
  @override
  String get consentMac =>
      'Le regole host eseguono il codice di questo repo direttamente sul Mac con i relativi privilegi. Selezionare la casella per confermare, oppure scegliere un altro runtime.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$it extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Finestra + barra dei menu';
  @override
  String get windowOnly => 'Solo finestra';
  @override
  String get menuBarOnly => 'Solo barra dei menu';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$it extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Apre una finestra della flotta e mantiene il ○ nella barra dei menu.';
  @override
  String get windowOnly =>
      'Un\'app normale: nessuna icona nella barra dei menu; chiudendo la finestra si esce da kinhin.';
  @override
  String get menuBarOnly => 'L\'app classica nella barra — aprire la finestra in qualsiasi momento dal menu.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$it extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Avvio al login';
  @override
  String get needsApproval =>
      'kinhin richiede l\'approvazione per aprirsi al login. Approvarla in Impostazioni di Sistema → Generali → Elementi login.';
  @override
  String notAdded({required Object reason}) => 'Impossibile aggiungere kinhin agli elementi di login: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossibile rimuovere kinhin dagli elementi di login: ${reason}';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$it extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Utenti sandbox';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$it extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Prepara questo Mac';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$it extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Attivarne uno per eseguire workflow Linux. Senza tart, basta questo.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$it extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart non è installato, quindi ${runtime} è attivo per i job Linux. Si può cambiare qui sotto in qualsiasi momento.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$it extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'Isolamento a livello di VM, nessun daemon, alta densità, 8 GB/istanza — solo immagini basate su Debian/Ubuntu, nessun amd64, beta.';
  @override
  String get docker =>
      'Densità massima se è già in esecuzione un provider Docker; amd64 tramite emulazione con limitazioni per JIT/Go/Java/.NET; kernel condiviso.';
  @override
  String get tart =>
      'Pieno controllo: distro, moduli del kernel, sudo prolungato; densità minima, 50 GB/istanza, richiede una ISO o un\'immagine pubblicata.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$it extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'CLI container Apple (brew install container)';
  @override
  String get docker => 'Docker Desktop, OrbStack o colima';
  @override
  String get tart => 'tart (anche per VM macOS)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$it extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Immagine';
  @override
  String get capacity => 'Capacità';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$it extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'È abilitato un solo runtime, quindi non c\'è nulla da dividere. Abilitarne un altro nel passaggio precedente (Docker, container Apple o tart) per suddividere la capacità di questo Mac.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$it extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Disattivato per impostazione predefinita: un file del repo sceglie cosa viene installato su questo Mac.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$it extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$it extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'manca: ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: '${n} strumenti non verificati',
    one: '${n} strumento non verificato',
    other: '${n} strumenti non verificati',
  );
  @override
  String get noTools => 'nessuno strumento indicato';
  @override
  String get oneFound => 'trovato 1 strumento';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many: 'trovati tutti i ${n} strumenti',
    one: 'trovato l\'unico strumento (${n})',
    other: 'trovati tutti i ${n} strumenti',
  );
  @override
  String get succeeded => 'l\'esecuzione è riuscita';
  @override
  String failed({required Object code}) => 'l\'esecuzione è fallita (uscita ${code})';
  @override
  String get timedOut => 'l\'esecuzione è scaduta';
  @override
  String get cancelled => 'l\'esecuzione è stata annullata';
  @override
  String get skipped => 'l\'esecuzione è stata saltata';
  @override
  String get running => 'l\'esecuzione è ancora in corso';
  @override
  String get missed => 'l\'esecuzione è stata mancata';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$it extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dall’origine';
  @override
  String get choose => 'Scegli un file o una cartella…';
  @override
  String get help =>
      'kinhin legge i manifest della cartella, oppure lo shebang e i comandi dello script, e compila l’attività. Una VM del runner non vede alcuna cartella di questo Mac, quindi lo script viene copiato nell’attività.';
  @override
  String get reading => 'Lettura dell’origine…';
  @override
  String get language => 'Linguaggio';
  @override
  String get detected => 'rilevato';
  @override
  String called({required Object command}) => 'lo script chiama ${command}';
  @override
  String get noTools => 'Nessuno strumento rilevato; il comando qui sotto è un punto di partenza.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$it extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'Ogni variabile d’ambiente deve avere un nome.';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$it extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Nel repo: .kinhin/config.yml';
  @override
  String get note => 'Salvarlo come .kinhin/config.yml nel repo, poi abilitarlo in config.yaml con il secondo snippet.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$it extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'In config.yaml: rispetta il file del repo';
  @override
  String get note =>
      'Disattivato per impostazione predefinita: un file del repo sceglie cosa viene installato su questo Mac.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$it extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'In config.yaml: toolchain elencati direttamente';
  @override
  String get note => 'Nessun file del repo necessario. Queste versioni valgono per ogni repo corrispondente.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$it extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml rispettato';
  @override
  String get project => 'Toolchain dei progetti';
  @override
  String get none => 'Nessun toolchain';
  @override
  String get others => 'Nessun toolchain creato';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$it extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'Le versioni provengono da .kinhin/config.yml (o dal più vecchio .kinhin.yml) nel repo, sul branch/tag di ogni job. Usati quando un repo non ha un file utilizzabile: i toolchain del progetto qui sotto.';
  @override
  String get repoFile =>
      'Le versioni provengono da .kinhin/config.yml (o dal più vecchio .kinhin.yml) nel repo, sul branch/tag di ogni job. Senza un file utilizzabile, i job usano l\'immagine di base.';
  @override
  String get project =>
      'Il .kinhin/config.yml del repo viene ignorato (repo_file è disattivato); si applicano queste versioni.';
  @override
  String get none =>
      'Nessun toolchain in questa voce di progetto e repo_file è disattivato: i job usano l\'immagine di base.';
  @override
  String get others =>
      'Nessun toolchain creato: i job usano l\'immagine di base (possono comunque eseguire `kinhin-toolchain install` per ogni job).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$it extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'Due linguaggi fissati. I repo che risolvono allo stesso insieme condividono un\'immagine.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$it extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'App web con pnpm e Playwright';
  @override
  String get note => 'pnpm e Playwright richiedono Node, quindi è elencato anche node.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$it extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Stack Flutter';
  @override
  String get note => 'macOS e Linux. La versione dopo @ è la versione dell\'SDK Flutter.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$it extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native con Node)';
  @override
  String get note => 'Lo stack expo richiede Node, quindi node è in specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$it extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM con Gradle';
  @override
  String get note => 'gradle richiede un JDK, quindi è elencato anche java.';
}

// Path: tools.video.show
class _Translations$tools$video$show$it extends Translations$tools$video$show$en {
  _Translations$tools$video$show$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Mostra nel Finder';
}
