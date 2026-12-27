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
  late final _Translations$time$it time = _Translations$time$it._(_root);
  @override
  late final _Translations$runtimes$it runtimes = _Translations$runtimes$it._(_root);
  @override
  late final _Translations$phases$it phases = _Translations$phases$it._(_root);
  @override
  late final _Translations$failures$it failures = _Translations$failures$it._(_root);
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
  String get diagnostics => 'Diagnostica';
  @override
  String get settings => 'Impostazioni';
}

// Path: shell
class _Translations$shell$it extends Translations$shell$en {
  _Translations$shell$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'Apri navigazione';
  @override
  String get showSidebar => 'Mostra barra laterale';
  @override
  String get hideSidebar => 'Nascondi barra laterale';
  @override
  String get sidebarNeedsRoom => 'Allarga la finestra per mostrare la barra laterale';
  @override
  String get updateDaemon => 'Questa pagina richiede un daemon più recente. Aggiorna il daemon per usarla.';
  @override
  String get connecting => 'Connessione…';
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
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => 'In corso';
  @override
  String get openFailed => 'Impossibile aprire';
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
  String less({required Object name}) => '${name}: meno';
  @override
  String more({required Object name}) => '${name}: più';
  @override
  String get showValue => 'Mostra valore';
  @override
  String get hideValue => 'Nascondi valore';
}

// Path: time
class _Translations$time$it extends Translations$time$en {
  _Translations$time$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} s';
  @override
  String minutes({required Object n}) => '${n} min';
  @override
  String hours({required Object h, required Object m}) => '${h} h ${m} min';
  @override
  String days({required Object d, required Object h}) => '${d} g ${h} h';
}

// Path: runtimes
class _Translations$runtimes$it extends Translations$runtimes$en {
  _Translations$runtimes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (container Apple)';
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
  String get cloning => 'clonazione';
  @override
  String get booting => 'avvio';
  @override
  String get registering => 'registrazione';
  @override
  String get warm => 'preriscaldata';
  @override
  String get ready => 'pronta';
  @override
  String get busy => 'occupata';
  @override
  String get deleting => 'eliminazione';
  @override
  String get failed => 'non riuscito';
}

// Path: failures
class _Translations$failures$it extends Translations$failures$en {
  _Translations$failures$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'il daemon non è in esecuzione';
  @override
  String pathTooLong({required Object path}) => 'il percorso del suo socket è troppo lungo: ${path}';
  @override
  String timedOut({required Object seconds}) => 'nessuna risposta entro ${seconds} s';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => 'la sua risposta non può essere letta (${detail})';
  @override
  String get tooOld => 'il daemon è più vecchio di questa app — aggiornalo';
  @override
  String get configChanged => 'config.yaml è cambiato nel frattempo. È stato riletto; controllalo e riprova';
  @override
  String get cliMissing => 'questa build di kinhin non contiene lo strumento da riga di comando';
  @override
  String get cliTooOld => 'lo strumento da riga di comando di questa app non può ancora farlo';
  @override
  String get stopped => 'è stato annullato';
}

// Path: daemonStart
class _Translations$daemonStart$it extends Translations$daemonStart$en {
  _Translations$daemonStart$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Avvia daemon';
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
  String get running => 'In corso…';
  @override
  String get succeeded => 'Fatto.';
  @override
  String failed({required Object reason}) => 'Non riuscito: ${reason}';
  @override
  String byHand({required Object command}) => '\nÈ possibile eseguirlo anche nel Terminale: ${command}';
  @override
  String byHandMachine({required Object command}) => '\nÈ possibile eseguirlo anche in un terminale: ${command}';
  @override
  String get cancelled => 'Annullato.';
  @override
  String lost({required Object reason}) => 'Nessuna notizia al momento: ${reason}';
  @override
  String get cancelFailed => 'Impossibile arrestare';
}

// Path: accounts
class _Translations$accounts$it extends Translations$accounts$en {
  _Translations$accounts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$it subtitle = _Translations$accounts$subtitle$it._(_root);
  @override
  String configProblem({required Object reason}) =>
      'config.yaml ha un problema — ${reason}. Correggilo in Runtime → Modifica YAML.';
  @override
  String get openConfig => 'Apri configurazione';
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
  String get subtitle => 'Stato, log, benchmark e strumenti in un unico posto.';
  @override
  String get sections => 'Sezioni della diagnostica';
  @override
  String ago({required Object time}) => '${time} fa';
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
  late final _Translations$fleet$reloadConfig$it reloadConfig = _Translations$fleet$reloadConfig$it._(_root);
  @override
  late final _Translations$fleet$stopFleet$it stopFleet = _Translations$fleet$stopFleet$it._(_root);
  @override
  late final _Translations$fleet$pauseFleet$it pauseFleet = _Translations$fleet$pauseFleet$it._(_root);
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
  @override
  late final _Translations$intents$failed$it failed = _Translations$intents$failed$it._(_root);
}

// Path: isolation
class _Translations$isolation$it extends Translations$isolation$en {
  _Translations$isolation$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Come job e attività sono tenuti separati dal tuo Mac e tra loro.';
  @override
  String get subtitleMachine => 'Come job e attività sono tenuti separati da questo computer e tra loro.';
  @override
  String get openConfig => 'Apri config.yaml';
  @override
  String get saveFailed => 'Impossibile salvare l’impostazione';
  @override
  String get unchecked =>
      'Il daemon non sa dire se le attività in sandbox possono essere eseguite qui, quindi nulla in questo elenco è considerato pronto.';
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
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job} — passaggi';
  @override
  String minutes({required Object m, required Object s}) => '${m} min ${s} s';
  @override
  String timeLeft({required Object time}) => 'ancora ≈ ${time}';
  @override
  late final _Translations$pipeline$states$it states = _Translations$pipeline$states$it._(_root);
  @override
  String get waiting => 'in attesa';
  @override
  String runningFor({required Object time}) => 'In esecuzione da ${time}';
  @override
  String get finishedNow => 'terminato proprio ora';
  @override
  String finishedAgo({required Object time}) => 'terminato ${time} fa';
  @override
  String get thisVm => 'questa VM';
  @override
  String get thisVmMachine => 'questa istanza';
  @override
  String runner({required Object name}) => 'Runner ${name}';
  @override
  String get loading => 'Caricamento…';
  @override
  String get none => 'Nessun job è in esecuzione su questa VM.';
  @override
  String get noneMachine => 'Nessun job è in esecuzione su questa istanza.';
  @override
  String get ended => 'Questo job è terminato; viene mostrato l\'ultimo stato noto.';
  @override
  String jobsOnly({required Object forge}) => '${forge} riporta i job, non i singoli passaggi.';
  @override
  String noSteps({required Object forge}) => '${forge} non espone i passaggi di questo job.';
  @override
  String get stepsNote => 'I passaggi vengono caricati dalla forge. Usa «Apri nel browser» per il log completo.';
  @override
  String get wholeJob => 'Output dell\'intero job';
  @override
  String get live => 'in diretta';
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
  String get steps => 'Passaggi';
  @override
  String get openInBrowser => 'Apri nel browser';
  @override
  String get openFailed => 'Impossibile aprire il browser';
}

// Path: runtimesPage
class _Translations$runtimesPage$it extends Translations$runtimesPage$en {
  _Translations$runtimesPage$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Dove vengono eseguiti i job, quanti e come vengono instradati.';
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
  String get thisMachine => 'Host (questo computer)';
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
  late final _Translations$runtimesPage$host$it host = _Translations$runtimesPage$host$it._(_root);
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
  String unreadableConfig({required Object reason}) =>
      'config.yaml ha un problema — ${reason}. Correggilo in Runtime → Modifica YAML.';
  @override
  String get stillSaving => 'Un’altra modifica è ancora in fase di salvataggio — riprova tra poco.';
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
  late final _Translations$settings$alerts$it alerts = _Translations$settings$alerts$it._(_root);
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
  String badge({required Object n, required Object total}) => 'Passaggio ${n} di ${total}';
  @override
  late final _Translations$setup$steps$it steps = _Translations$setup$steps$it._(_root);
  @override
  late final _Translations$setup$subtitles$it subtitles = _Translations$setup$subtitles$it._(_root);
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
  String get buildFailed => 'Impossibile avviare la build';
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
  String taskFailed({required Object name}) => 'L’attività ${name} non è riuscita';
  @override
  String taskMissed({required Object name}) => 'L’attività ${name} ha perso un’esecuzione';
  @override
  String get servingJobs => 'kinhin sta eseguendo job CI';
  @override
  late final _Translations$system$failure$it failure = _Translations$system$failure$it._(_root);
  @override
  String updateFound({required Object version}) => 'kinhin ${version} è disponibile';
  @override
  String get updateHint => 'Apri Impostazioni per installarlo.';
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
  String get runCommand => 'Esegui un comando…';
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
  String get needsNewer =>
      'Le attività vengono eseguite su questo daemon, ma per aggiungerne, modificarne e verificarne una nell’app ne serve uno più recente. Fino ad allora, scrivi le attività in config.yaml.';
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
  String get select => 'Seleziona un’attività';
  @override
  String get back => '‹ Tutte le attività';
  @override
  String get runNow => 'Esegui ora';
  @override
  String runNamed({required Object name}) => 'Esegui ${name} ora';
  @override
  String get edit => 'Modifica…';
  @override
  String get cancelRun => 'Annulla esecuzione';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · prossima esecuzione ${time}';
  @override
  late final _Translations$tasks$running$it running = _Translations$tasks$running$it._(_root);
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
  late final _Translations$tasks$time$it time = _Translations$tasks$time$it._(_root);
  @override
  late final _Translations$tasks$bytes$it bytes = _Translations$tasks$bytes$it._(_root);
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
  late final _Translations$tasks$failures$it failures = _Translations$tasks$failures$it._(_root);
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
  String get subtitle => 'Cosa è installato in ogni immagine runner.';
  @override
  String configProblem({required Object reason}) =>
      'config.yaml ha un problema — ${reason}. Correggilo in Runtime → Modifica YAML.';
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
  String get needsSetup => 'Da configurare — apri la scheda Configurazione';
  @override
  late final _Translations$tray$status$it status = _Translations$tray$status$it._(_root);
  @override
  String get instances => 'VM';
  @override
  String get instancesMachine => 'Istanze';
  @override
  String get noInstances => '  (nessuna VM)';
  @override
  String get noInstancesMachine => '  (nessuna istanza)';
  @override
  String get deleteHint => '(fai clic su una VM per eliminarla — prima chiede conferma)';
  @override
  String get deleteHintMachine => '(fai clic su un’istanza per eliminarla — prima chiede conferma)';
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
  String get open => 'Apri Kinhin';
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
  @override
  String taskWaiting({required Object name, required Object place}) => '  In attesa: ${name} · ${place}';
  @override
  String restart({required Object version}) => 'Riavvia kinhin per usare ${version}…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$it extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Da dove kinhin prende i job. I token stanno nel Portachiavi, mai in un file.';
  @override
  String get computer =>
      'Da dove kinhin prende i job. I token stanno nell’archivio credenziali di questo computer, mai in config.yaml.';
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
  String needsScope({required Object field}) =>
      'Compila prima “${field}” — kinhin può verificare questo token solo insieme a quel dato.';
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
  String notInUse({required Object reason}) => 'Token salvato ✓, ma la flotta non lo usa ancora — ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'Impossibile salvare il token — ${reason}';
  @override
  String notSaved({required Object reason}) => 'Non salvato — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossibile rimuovere — ${reason}';
  @override
  late final _Translations$accounts$status$probe$it probe = _Translations$accounts$status$probe$it._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$it extends Translations$accounts$card$en {
  _Translations$accounts$card$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'Indirizzo del server';
  @override
  String serverOf({required Object forge}) => 'Indirizzo server ${forge}';
  @override
  String get token => 'Token di accesso';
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
  String get showRepositories => 'Mostra i repository che il token può vedere';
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
  String get gitea => 'https://gitea.example.com';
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
  String get hidden => 'Il modulo per aggiungere è nascosto finché config.yaml non può essere caricato.';
  @override
  String get add => 'Aggiungi un account';
  @override
  String get forge => 'Forge';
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
  @override
  String nameTaken({required Object name}) => 'esiste già un account di nome “${name}”';
}

// Path: accounts.needs
class _Translations$accounts$needs$it extends Translations$accounts$needs$en {
  _Translations$accounts$needs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Autorizzazioni del token necessarie';
  @override
  String get create => 'Crea token…';
  @override
  String createFor({required Object kind}) => 'Crea token: ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$it kinds = _Translations$accounts$needs$kinds$it._(_root);
  @override
  late final _Translations$accounts$needs$github$it github = _Translations$accounts$needs$github$it._(_root);
  @override
  late final _Translations$accounts$needs$gitea$it gitea = _Translations$accounts$needs$gitea$it._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$it gitlab = _Translations$accounts$needs$gitlab$it._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$it buildkite = _Translations$accounts$needs$buildkite$it._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$it azuredevops = _Translations$accounts$needs$azuredevops$it._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$it bitbucket = _Translations$accounts$needs$bitbucket$it._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$it extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get health => 'Stato';
  @override
  String get logs => 'Log';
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
  String get title => 'Stato';
  @override
  String get posture => 'Situazione dell’isolamento';
  @override
  String get recheck => 'Ricontrolla';
  @override
  String get probingMac => 'Analisi di questo Mac…';
  @override
  String get probingMachine => 'Analisi di questo computer…';
  @override
  String checked({required Object time}) => 'Controllato alle ${time}';
  @override
  String get whenProbed => 'l’analisi avviene all’apertura di Diagnostica';
  @override
  String get none => 'nessuna';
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
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} core · ${memory} GB di RAM · ${disk} GB liberi';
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
  String containerImageMissing({required Object image}) => 'immagine ${image} non ancora creata';
  @override
  String dockerImageMissing({required Object image}) =>
      'immagine ${image} non ancora creata (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'non supportato su questo Mac — ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'non supportato su questo computer — ${reason}';
  @override
  String get dockerNotEnabled => 'installato — non attivo per i job Linux (attivalo in Runtime)';
  @override
  String get dockerNotInstalled => 'non installato — facoltativo, esegue job Linux (installalo da Runtime)';
  @override
  String get images => 'Spazio su disco delle immagini';
  @override
  String get unusedImages => 'Immagini inutilizzate';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count}, fino a ${size}';
  @override
  String get capacity => 'Capacità';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VM · ${slots} slot per job — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '${vms} istanze · ${slots} slot per job — ${limit}';
  @override
  String get diskPressure => 'Pressione sul disco';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) =>
      '${free} GB liberi; una nuova istanza ${runtime} richiede ${disk} GB + ${reserve} GB di riserva — la flotta trattiene gli avvii';
  @override
  String get isolation => 'Isolamento e trasporto';
  @override
  String get isolationFine => 'Non è stato trovato nulla che lo indebolisca';
  @override
  String isolationRefused({required Object names}) => 'Nessun runner si avvia per: ${names}';
  @override
  String get blockedTasks => 'Attività che non possono essere eseguite';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String storage({required Object key}) => 'Archiviazione · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · su ${mount} ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path} — non utilizzabile';
  @override
  String get hubCache => 'Cache di Docker Hub';
  @override
  String hubRunningAt({required Object address}) => 'in esecuzione su ${address} ✓';
  @override
  String get hubRunning => 'in esecuzione ✓';
  @override
  String hubProblem({required Object reason}) => 'non in esecuzione — ${reason}';
  @override
  String get hubIdle => 'non in esecuzione — si avvia con il primo runner Docker';
  @override
  String hubCached({required Object size, required Object folder}) => '${size} in cache in ${folder}';
  @override
  String hubEmpty({required Object folder}) => 'niente in cache in ${folder}';
  @override
  String get hubTtlOff => 'TTL disattivato — nulla scade';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) => 'config.yaml indica ${time}; vale dal prossimo avvio della cache';
  @override
  String hubBroken({required Object count}) =>
      'NON INTEGRA — voci danneggiate: ${count}. Il loro download fallisce con unexpected EOF; il prossimo runner Docker le elimina, così vengono scaricate di nuovo.';
  @override
  String hubExamples({required Object names}) => 'ad es. ${names}';
  @override
  String get hubIntact => 'voci intatte ✓';
  @override
  String get notChecked => 'Non controllato';
  @override
  String notCheckedDetail({required Object names}) => 'Questo daemon non controlla: ${names}';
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
  String get softnetOn => 'attivo — le VM runner non possono raggiungersi tra loro né raggiungere la tua rete locale';
  @override
  String get softnetStrict => 'attivo solo per le VM strict — le altre VM dei runner condividono una rete';
  @override
  String get softnetOff => 'disattivato — le VM runner possono raggiungersi tra loro e raggiungere la tua rete locale';
  @override
  String get notChecked => 'non controllato da questo daemon';
  @override
  String get engine => 'Motore della sandbox';
  @override
  String get engineUnused => 'non controllato — nulla nella configurazione usa la sandbox';
  @override
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} installato',
    many: '${n} installati',
    other: '${n} installati',
  );
  @override
  String get usersBroken => 'installati, con problemi';
  @override
  String get usersNeeded => 'non installati — un’attività ne ha bisogno';
  @override
  String get sharedGuests => 'Guest condivisi';
  @override
  String sharedGuestsDetail({required Object names}) =>
      'i runner possono leggere le credenziali gli uni degli altri: ${names}';
  @override
  String get unisolated => 'Regole e attività non isolate';
  @override
  String get sharedCache => 'Cache dei toolchain condivisa';
  @override
  String get sharedCacheWritable => 'scrivibile dai job con isolation: none';
  @override
  String get sharedCacheSafe => 'nessun job scrive direttamente nella cache condivisa';
  @override
  String get runnerSandbox => 'Sandbox dei runner';
  @override
  String get runnerSandboxOn => 'attivo — ogni runner di un guest Linux non strict è in una sandbox';
  @override
  String get off => 'disattivato';
  @override
  String get hostileSuite => 'Suite di test con job ostili';
  @override
  String get hostileSuiteDetail =>
      'eseguita — un’attività nella sandbox eseguita come te può leggere le variabili degli altri tuoi programmi (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun =>
      'ha retto su Linux in un container cloud, non ancora provata su una macchina fisica (docs/isolation.md)';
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
  String get failed => 'Impossibile ripristinare l’accesso al Portachiavi';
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
  late final _Translations$diagnostics$logs$find$it find = _Translations$diagnostics$logs$find$it._(_root);
  @override
  String get title => 'Log';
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
  String matching({required Object n, required Object total}) => 'Righe corrispondenti: ${n} di ${total}';
  @override
  String get empty => 'Ancora nessuna riga di log.';
  @override
  String get noMatch => 'Nessuna riga corrisponde.';
  @override
  String get output => 'Output del log';
  @override
  String get openFolder => 'Apri cartella log';
  @override
  String get openFailed => 'Impossibile aprire la cartella log';
  @override
  String notOpened({required Object path}) => 'Nessuna app ha aperto ${path}';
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
  String get title => 'Esegui un benchmark';
  @override
  String get subtitleMac =>
      'Misura la velocità di avvio dei runtime, di esecuzione dei carichi e di installazione dei toolchain su questo Mac. VM e container temporanei vengono rimossi al termine.';
  @override
  String get subtitleMachine =>
      'Misura la velocità di avvio dei runtime, di esecuzione dei carichi e di installazione dei toolchain su questo computer. I container temporanei vengono rimossi al termine.';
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
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    many:
        'La flotta ha ${n} istanze attive. Viene messa in pausa durante il benchmark e ripresa al termine; le istanze occupate terminano prima i loro job.',
    one:
        'La flotta ha ${n} istanza attiva. Viene messa in pausa durante il benchmark e ripresa al termine; le istanze occupate terminano prima i loro job.',
    other:
        'La flotta ha ${n} istanze attive. Viene messa in pausa durante il benchmark e ripresa al termine; le istanze occupate terminano prima i loro job.',
  );
  @override
  String get confirmIdle => 'Il benchmark crea VM e container temporanei e li rimuove al termine.';
  @override
  String get confirmIdleMachine => 'Il benchmark crea container temporanei e li rimuove al termine.';
  @override
  String get confirm => 'Esegui';
  @override
  String get startFailed => 'Impossibile avviare il benchmark';
  @override
  String get cancelFailed => 'Impossibile arrestare il benchmark';
  @override
  String get readFailed => 'Impossibile leggere quel report';
  @override
  String get finished => 'Benchmark completato.';
  @override
  String get cancelled => 'Benchmark annullato.';
  @override
  String get running => 'In esecuzione';
  @override
  String get comparison => 'Confronto degli avvii';
  @override
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: 'Mediana di ${n} esecuzione',
    many: 'Mediana di ${n} esecuzioni',
    other: 'Mediana di ${n} esecuzioni',
  );
  @override
  String get median => 'Mediana per fase';
  @override
  String skipped({required Object reason}) => 'Saltato — ${reason}';
  @override
  String failed({required Object reason}) => 'Non riuscito — ${reason}';
  @override
  String get stepSkipped => 'saltato';
  @override
  String throughput({required Object size}) => '${size}/s';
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
  String get managed => 'Creato da kinhin, quindi può solo essere eliminato.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} non è installato su questo Mac. Installare Docker Desktop, OrbStack o colima, oppure la CLI container di Apple.';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} non è installato su questo computer.';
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
  String deleteTitle({required Object name}) => 'Eliminare il container “${name}”?';
  @override
  String deleteMessage({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. Questa azione non può essere annullata.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” verrà rimosso definitivamente. È in esecuzione e verrà prima arrestato. Questa azione non può essere annullata.';
  @override
  String deleted({required Object name}) => 'Container “${name}” eliminato.';
  @override
  String deleteVolumeTitle({required Object name}) => 'Eliminare il volume “${name}”?';
  @override
  String get deleteVolumeMessage =>
      'Il volume e tutti i dati al suo interno verranno eliminati definitivamente. Questa azione non può essere annullata.';
  @override
  String deletedVolume({required Object name}) => 'Volume “${name}” eliminato.';
  @override
  String actionFailed({required Object name}) => 'Impossibile farlo con “${name}”';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$it extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'Prova un workflow';
  @override
  String get workflowSubtitle => 'Esegui un file workflow in locale prima del push';
  @override
  String get chooseWorkflow => 'Scegli file workflow…';
  @override
  String get videoTitle => 'Crea un video';
  @override
  String get videoSubtitle => 'Video di lancio creati in un container';
  @override
  String get makeVideo => 'Crea un video…';
  @override
  String get videoHint => 'La prima build scarica l’immagine video.';
  @override
  String get notInDaemon => 'Questo daemon non può ancora farlo.';
}

// Path: fleet.state
class _Translations$fleet$state$it extends Translations$fleet$state$en {
  _Translations$fleet$state$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Verifica…';
  @override
  String get unreachable => 'Non risponde';
  @override
  String get stopped => 'Arrestata';
  @override
  String get running => 'In esecuzione';
  @override
  String get paused => 'In pausa';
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
  @override
  String get stopTrying => 'Non riprovare';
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
  String get pause => 'Metti in pausa la flotta';
  @override
  String get resume => 'Riprendi la flotta';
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
  @override
  String get stopTrying => 'Non riprovare ad avviare la flotta';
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
  String pinJob({required Object name}) => 'Impossibile fissare ${name}';
  @override
  String unpinJob({required Object name}) => 'Impossibile rimuovere «Esegui prossimo» da ${name}';
  @override
  String get requeue => 'Impossibile riaccodare i job in coda';
  @override
  String get skip => 'Impossibile saltare i job in coda';
  @override
  String get useConfig => 'Impossibile usare le nuove impostazioni';
}

// Path: fleet.notes
class _Translations$fleet$notes$it extends Translations$fleet$notes$en {
  _Translations$fleet$notes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Verifica della flotta…';
  @override
  String get stopped => 'La flotta è arrestata. Avviala per prendere i job in coda.';
  @override
  String get autoResume => 'La ripresa automatica è attiva: la flotta si rilascia da sola quando la coda è vuota.';
  @override
  String autoResumeEvery({required Object seconds}) =>
      'La ripresa automatica è attiva: il motore ricontrolla la coda ogni ${seconds} s e riprende quando è vuota.';
  @override
  String get starting => 'Avvio della flotta… (controlli disattivati)';
  @override
  String get stopping => 'Arresto della flotta… (controlli disattivati)';
  @override
  String get startDaemon =>
      'Questa build di kinhin non può installare il daemon in background. Esegui `kinhin daemon` nel Terminale per avviarlo.';
  @override
  String get startDaemonMachine =>
      'Questa build di kinhin non può installare il daemon in background. Esegui `kinhin daemon` in un terminale per avviarlo.';
  @override
  String configProblem({required Object reason}) =>
      'La modifica alla configurazione è stata salvata ma non applicata: ${reason}. La flotta usa ancora la configurazione precedente.';
  @override
  String get updateDaemon => 'Esegui `kinhin daemon install` nel Terminale per usare la versione di questa app.';
  @override
  String get updateDaemonMachine =>
      'Esegui `kinhin daemon install` in un terminale per usare la versione di questa app.';
  @override
  String retry({required Object time}) => 'kinhin riproverà ad avviarsi da solo alle ${time}. Non devi fare nulla.';
  @override
  String get configChanged =>
      'config.yaml è stato modificato fuori dall’app e non è ancora in uso. La flotta usa ancora le impostazioni precedenti.';
  @override
  String get useConfig => 'Usa le nuove impostazioni';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$it extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Usare ora le nuove impostazioni?';
  @override
  String get message => 'La flotta è in esecuzione. I suoi job e le sue istanze continuano; nulla viene interrotto.';
  @override
  String get confirm => 'Usa ora';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$it extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Arrestare la flotta?';
  @override
  String get message =>
      'Questo rimuove tutti i runner e annulla qualsiasi job in esecuzione su di essi. Per lasciare terminare i job in esecuzione, mettere invece in pausa la flotta.';
  @override
  String get confirm => 'Arresta flotta';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$it extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Mettere in pausa la flotta?';
  @override
  String get message => 'I job in esecuzione terminano, ma non ne partono di nuovi finché non si riprende la flotta.';
  @override
  String get confirm => 'Pausa flotta';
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
  @override
  String get messageMachine =>
      'Questo arresta l’istanza e la rimuove. Qualsiasi job in esecuzione su di essa viene annullato.';
}

// Path: fleet.summary
class _Translations$fleet$summary$it extends Translations$fleet$summary$en {
  _Translations$fleet$summary$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'Coda ${queue} · Desiderati ${desired} · Limite ${cap}';
  @override
  String jobSlots({required Object n}) => '${n} slot per job';
  @override
  String queueAge({required Object age}) => 'Età della coda ${age}';
  @override
  String checkingEvery({required Object seconds}) => 'controllo ogni ${seconds} s';
  @override
  String slowed({required Object seconds, required Object reason}) => 'controllo ogni ${seconds} s (${reason})';
  @override
  String get budgetLow => 'Budget API basso';
  @override
  String rateLimit({required Object time}) =>
      'Il budget API della forge si sta esaurendo; le interrogazioni sono rallentate finché non si ripristina alle ${time}.';
  @override
  String get host => 'Host';
  @override
  String queued({required Object repos}) => 'in coda: ${repos}';
  @override
  String running({required Object repos}) => 'in esecuzione: ${repos}';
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
  String jobs({required Object n, required Object names}) => '${n} job: ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent}%';
  @override
  String memory({required Object used}) => 'RAM ${used} GB';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
  @override
  String unisolated({required Object summary}) => '${summary} · non isolato';
  @override
  late final _Translations$fleet$lane$isolation$it isolation = _Translations$fleet$lane$isolation$it._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$it hostWarning = _Translations$fleet$lane$hostWarning$it._(_root);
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
  @override
  String get unnamed => 'Esegue un job';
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
  String waiting({required Object time}) => 'in attesa da ${time}';
  @override
  String more({required Object n}) => 'altri ${n}';
  @override
  String get noForges => 'Nessun forge collegato — la coda sarà sempre vuota.';
  @override
  String get none => 'Nessun job in attesa.';
  @override
  String get pinnedNote =>
      'I job fissati hanno la priorità sul prossimo slot VM libero quando il loro runtime può accoglierlo. È sempre la forge a scegliere quale job prende un runner.';
  @override
  String get pinnedNoteMachine =>
      'I job fissati hanno la priorità sul prossimo slot di istanza libero quando il loro runtime può accoglierlo. È sempre la forge a scegliere quale job prende un runner.';
  @override
  String get dragNote =>
      'Trascina i job fissati per scegliere quale runtime ha la priorità sul prossimo slot VM libero. È sempre la forge a scegliere quale job prende un runner.';
  @override
  String get dragNoteMachine =>
      'Trascina i job fissati per scegliere quale runtime ha la priorità sul prossimo slot di istanza libero. È sempre la forge a scegliere quale job prende un runner.';
  @override
  String move({required Object name}) => 'Sposta ${name}';
}

// Path: fleet.eta
class _Translations$fleet$eta$it extends Translations$fleet$eta$en {
  _Translations$fleet$eta$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Tempo stimato della coda';
  @override
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: 'Da ${n} job terminato',
    many: 'Da ${n} job terminati',
    other: 'Da ${n} job terminati',
  );
  @override
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: 'ultimo ${n} giorno',
    many: 'ultimi ${n} giorni',
    other: 'ultimi ${n} giorni',
  );
  @override
  String get building => 'Raccolta dei campioni';
  @override
  String get empty => 'Ancora nessun dato';
  @override
  String get off => 'Disattivato';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
        n,
        one: '≈ ${time} per smaltire ${n} job in coda',
        many: '≈ ${time} per smaltire ${n} job in coda',
        other: '≈ ${time} per smaltire ${n} job in coda',
      );
  @override
  String get nothingToClear => 'La coda è vuota — niente da smaltire';
  @override
  String get blocked => 'Nessuna stima — un job in coda non ha dove essere eseguito';
  @override
  String typical({required Object mean, required Object median}) => 'Media ${mean} · mediana ${median}';
  @override
  String recorded({required Object n, required Object needed}) => '${n} di ${needed} job terminati registrati';
  @override
  String buildingHint({required Object needed}) => 'La stima compare quando sono registrati ${needed} job terminati.';
  @override
  String get emptyHint => 'Ancora nessun job terminato registrato. I tempi compaiono man mano che i job finiscono.';
  @override
  String get offHint => 'Imposta eta.enabled: true in config.yaml per registrare i tempi dei job terminati.';
  @override
  late final _Translations$fleet$eta$confidence$it confidence = _Translations$fleet$eta$confidence$it._(_root);
  @override
  late final _Translations$fleet$eta$help$it help = _Translations$fleet$eta$help$it._(_root);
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
  String autoResumeCadence({required Object seconds}) =>
      'La ripresa automatica è attiva: ricontrolla la coda ogni ${seconds} s e riprende quando è vuota.';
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
  @override
  String get stillPaused => 'La flotta è ancora in pausa; riprendila quando vuoi che vengano eseguiti nuovi job.';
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
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}.';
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
  String get readyInPart =>
      'Tutto ciò che è stato controllato è a posto. Apri Diagnostica per vedere cosa questo daemon non controlla.';
  @override
  String get notReady => 'kinhin non è del tutto pronto. Aprire Diagnostica per i dettagli.';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (e altri ${more})';
}

// Path: intents.failed
class _Translations$intents$failed$it extends Translations$intents$failed$en {
  _Translations$intents$failed$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'kinhin non è ancora configurato. Apri kinhin per completare la configurazione.';
  @override
  String get busy => 'La flotta si sta già avviando o arrestando. Riprova tra poco.';
  @override
  String get tooOld => 'Questa azione richiede un daemon più recente. Aggiorna il daemon per usarla.';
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
  @override
  String get linux =>
      'Su Linux la sandbox ha retto contro attività ostili in un container cloud. Nessuna macchina Linux fisica è stata ancora provata. Un’attività nella sandbox viene eseguita come il tuo stesso utente e condivide il kernel del computer, quindi affidale solo codice di cui ti fidi.';
}

// Path: isolation.reach
class _Translations$isolation$reach$it extends Translations$isolation$reach$en {
  _Translations$isolation$reach$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cosa può ancora raggiungere un’attività nella sandbox';
  @override
  String get details => 'Dettagli';
  @override
  String get ownUser => 'Come il tuo utente (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Le variabili e gli argomenti degli altri tuoi programmi, e i file fuori dalla tua cartella Inizio, come /Applications, /opt e /usr/local.';
  @override
  String get ownUserTextLinux =>
      'Il resto del sistema, come /etc e /opt, dove il tuo utente può leggerlo. Le cartelle Inizio, /tmp, /run e gli altri dischi sono nascosti, tranne la cartella propria dell’attività, i suoi strumenti e ciò che è indicato in `allow_read:`.';
  @override
  String get kernel => 'Kernel';
  @override
  String get kernelText =>
      'Condivide il kernel del computer, come un’attività Docker, quindi un exploit del kernel riesce a uscire.';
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
  String get closedTextLinux =>
      'Vede solo i propri processi, la propria memoria condivisa e la propria rete, e non può aprire socket Unix, compreso quello di Docker.';
  @override
  String get guide => 'Leggi la guida all’isolamento';
}

// Path: isolation.levels
class _Translations$isolation$levels$it extends Translations$isolation$levels$en {
  _Translations$isolation$levels$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Livello di isolamento';
  @override
  String get subtitle => 'Cosa può vedere e toccare un job o un’attività. Si imposta in config.yaml.';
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
  String get title => 'Job CI';
  @override
  String get fleet => '`isolation:` per tutta la flotta';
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
  String get gvisor => 'gVisor (runsc) per i container strict';
  @override
  String get gvisorDetail =>
      'Esegue ogni job di container strict sotto gVisor, un kernel in spazio utente. Più lento, con una superficie d’attacco del kernel più piccola.';
  @override
  String get gvisorMissing =>
      'Non disponibile: su questo Mac non è stato trovato alcun runtime runsc. Installa gVisor per attivarlo.';
  @override
  String get gvisorMissingMachine =>
      'Non disponibile: su questo computer non è stato trovato alcun runtime runsc. Installa gVisor per attivarlo.';
  @override
  String get gvisorOff => 'runsc è stato trovato. `docker.runtime_sandbox: gvisor` in config.yaml lo attiva.';
  @override
  String get gvisorNotChecked =>
      'Non controllato: il daemon non dice se esiste un runtime runsc. `docker.runtime_sandbox: gvisor` in config.yaml lo attiva.';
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
  String unreachable({required Object host}) =>
      '${host} è su questo computer o su una rete privata, che un runner strict non può raggiungere, quindi non potrebbe mai registrarsi.';
  @override
  String get overridden =>
      'Un progetto o un instradamento in config.yaml chiede strict, quindi un altro livello per questo account non cambierebbe nulla.';
  @override
  String get trust => '`shared` o `none` significa che ti fidi di tutto ciò che quell\'account esegue.';
}

// Path: isolation.runners
class _Translations$isolation$runners$it extends Translations$isolation$runners$en {
  _Translations$isolation$runners$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Runner per VM strict';
  @override
  String get subtitle => 'runners_per_vm in config.yaml. Disattivato per impostazione predefinita.';
  @override
  String get label => 'Runner per VM';
  @override
  String get help =>
      'Da 1 a 8. Con 1, ogni job ha una VM tutta per sé. Oltre 1, i runner condividono una VM Tart come utenti guest separati. Tra quei job non c’è un confine di VM.';
  @override
  String get held => 'Limitato a 1';
  @override
  String get shared => 'I runner condividono ogni VM. Quei job condividono rete, disco, memoria e kernel del guest.';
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
  String get title => 'Profilo della sandbox';
  @override
  String get subtitle =>
      'Un’attività ne sceglie uno con `profile:` e aggiunge host con `network:` e percorsi con `allow_read:`.';
  @override
  String get canWrite => 'Può scrivere';
  @override
  String get cannotRead => 'Non può leggere';
  @override
  String get otherRuns => 'Cartelle di altre attività';
  @override
  String get stillReadable =>
      'Restano leggibili la cartella dell’esecuzione, i suoi strumenti e ciò che è indicato in `allow_read:`.';
  @override
  String get sharedTemp =>
      'Questo profilo apre la cartella temporanea condivisa dalle tue app: usalo per codice di cui ti fidi.';
  @override
  String get hosts => 'Host di rete consentiti';
  @override
  String get noNetwork => 'Nessuna rete.';
  @override
  String get noSimulator => 'Il simulatore iOS e la firma del codice con il portachiavi di login non sono disponibili.';
}

// Path: isolation.cache
class _Translations$isolation$cache$it extends Translations$isolation$cache$en {
  _Translations$isolation$cache$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cache dei toolchain condivisa';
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
  String get title => 'Motore della sandbox';
  @override
  String get subtitle =>
      'kinhin usa sandbox-runtime (srt), un progetto open source di Anthropic in versione beta, per creare la sandbox.';
  @override
  String get missing => 'Le attività in sandbox non possono avviarsi finché non è installato tutto quanto segue.';
  @override
  String get notReady => 'Le attività in sandbox non possono avviarsi finché non è pronto tutto quanto segue.';
  @override
  String get install => 'Installa';
  @override
  String get installFailed => 'Impossibile avviare l\'installazione';
  @override
  String get copyCommand => 'Copia comando';
  @override
  String minimum({required Object version}) => 'Richiede ${version} o successivo';
  @override
  String get seatbelt => 'Le sandbox usano Seatbelt di Apple, che Apple ha deprecato ma continua a distribuire.';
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
  @override
  String get waiting =>
      'In attesa di un amministratore: macOS chiede nome e password. Nel frattempo puoi continuare a usare kinhin.';
  @override
  String get fixed => 'Questo daemon non può ancora modificare questa impostazione.';
  @override
  String get failed => 'L’impostazione non è stata modificata';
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
  String get perTask => 'Utenti effimeri per attività';
  @override
  String get perTaskYes => 'Doctor: ogni attività riceve un nuovo utente macOS, eliminato quando termina.';
  @override
  String get perTaskNo => 'Doctor: questo Mac non può creare utenti per attività.';
  @override
  String get perTaskUnknown => 'Doctor non lo ha ancora controllato. Esegui kinhin doctor per vederlo.';
  @override
  String get available => 'Disponibile';
  @override
  String get notAvailable => 'Non disponibile';
  @override
  String get notChecked => 'Non controllato';
  @override
  String get removeHint =>
      'L’app non li installa e non li rimuove. Per rimuoverli con le loro cartelle Inizio, esegui questo in Terminale:';
  @override
  String get installHint => 'L’app non li installa. Esegui tu questi comandi.';
  @override
  String get ready => 'Gli utenti sandbox sono installati.';
  @override
  String get checking => 'Controllo degli utenti sandbox…';
  @override
  String get unknown =>
      'Non controllato: il daemon non dice se gli utenti sandbox sono installati. Le attività strict in sandbox vengono rifiutate finché non lo sono.';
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
  String get titleMachine => 'Host (questo computer)';
  @override
  String get subtitle => 'Attività e regole eseguite direttamente sul tuo Mac.';
  @override
  String get subtitleMachine => 'Attività e regole eseguite direttamente su questo computer.';
  @override
  String get unisolated => 'Non isolato';
  @override
  String refused({required Object route}) =>
      'kinhin non può ancora mettere un runner CI in una sandbox, quindi non si avvia alcun runner host (${route} richiede l’isolamento).';
  @override
  String refusedRoute({required Object pattern}) => 'la regola host ${pattern}';
  @override
  String get warning =>
      'Le regole host vengono eseguite senza isolamento. Una prossima versione le metterà in una sandbox, il che bloccherebbe:';
  @override
  String get blocksHooks =>
      'l’installazione di hook git e la scrittura di .gitconfig o dei file di avvio della shell nella directory di lavoro del job';
  @override
  String get blocksKeys =>
      'la lettura di ~/.ssh e del portachiavi di login, quindi nessuna firma del codice con un’identità conservata lì';
  @override
  String get blocksKeysMachine => 'la lettura di ~/.ssh e di altre credenziali dell’utente';
  @override
  String get blocksDocker => 'l’uso di Docker';
  @override
  String get blocksSimulator => 'il simulatore iOS';
  @override
  String get blocksWrites => 'la scrittura fuori dalla directory del job';
  @override
  String get blocksNetwork => 'l’accesso di rete a host che non sono in un elenco di host consentiti';
  @override
  String get nothing => 'Nulla è configurato per essere eseguito senza isolamento su questo Mac.';
  @override
  String get nothingMachine => 'Nulla è configurato per essere eseguito senza isolamento su questo computer.';
}

// Path: menu.app
class _Translations$menu$app$it extends Translations$menu$app$en {
  _Translations$menu$app$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'Informazioni su Kinhin';
  @override
  String get hide => 'Nascondi Kinhin';
  @override
  String get hideOthers => 'Nascondi altre';
  @override
  String get showAll => 'Mostra tutto';
  @override
  String get quit => 'Esci da Kinhin';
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
  String get pending => 'In coda';
  @override
  String get running => 'In esecuzione';
  @override
  String get succeeded => 'Riuscito';
  @override
  String get failed => 'Non riuscito';
  @override
  String get skipped => 'Saltato';
  @override
  String get cancelled => 'Annullato';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$it extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Problema di configurazione';
  @override
  String banner({required Object reason}) => 'config.yaml ha un problema — ${reason}. Correggerlo con Modifica YAML…';
  @override
  String get readOnly => 'Capacità e instradamento sono in sola lettura finché config.yaml non può essere caricato.';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$it extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Capacità della flotta';
  @override
  String get subtitle => 'Vale per ogni runtime. Le modifiche restano in sospeso finché non premi Applica.';
  @override
  String get maxRunners => 'Massimo di VM contemporanee';
  @override
  String get maxRunnersMachine => 'Massimo di istanze contemporanee';
  @override
  String get minRunners => 'Meno pronti mantenuti';
  @override
  String get runnersPerVm => 'Job per VM';
  @override
  String get runnersPerVmMachine => 'Job per istanza';
  @override
  String get pollInterval => 'Cerca job ogni (s)';
  @override
  String get autoResume => 'Riprendi da sola quando la coda è vuota';
  @override
  String get ephemeral => 'VM nuova per ogni job (consigliato)';
  @override
  String get ephemeralMachine => 'Istanza nuova per ogni job (consigliato)';
  @override
  String get eachVm => 'Ogni VM';
  @override
  String get eachVmMachine => 'Ogni istanza';
  @override
  String get cpuCores => 'Core CPU';
  @override
  String get memory => 'Memoria (GB)';
  @override
  String get keepFreeMac => 'Da tenere liberi per il tuo Mac';
  @override
  String get keepFreeOther => 'Da tenere liberi per questo computer';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'Disco (GB)';
  @override
  String get sharesMacOs =>
      'I job condividono ogni VM macOS strict come utenti guest separati senza sudo, senza un confine di VM tra loro. Ogni VM Linux e ogni container esegue un solo job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitato a 1: ${names} non può condividere una VM strict, quindi ogni VM e ogni container esegue un solo job.';
  @override
  String heldByAccountsMachine({required Object names}) =>
      'Limitato a 1: ${names} non può condividere un’istanza strict, quindi ogni container esegue un solo job.';
  @override
  String get noMacOsVm =>
      'Limitato a 1: strict condivide solo le VM macOS. Ogni VM Linux e ogni container esegue un solo job.';
  @override
  String get noMacOsVmMachine => 'Limitato a 1: con strict ogni container esegue un solo job.';
  @override
  String get pollIntervalShort => 'Cerca ogni (s)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$it extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => 'Mantieni inattivi';
  @override
  String get warmVms => 'VM preriscaldate';
  @override
  String get warmHint => 'Avviate ma non registrate; ≤ massimo di VM contemporanee';
  @override
  String get vmsKeptReady => 'VM tenute pronte';
  @override
  String macOsLimit({required Object n}) => 'macOS consente ${n} VM per Mac tra tutte le immagini';
  @override
  String get defaultPoolHint => 'Usato dal pool predefinito';
  @override
  String get withoutRestart => 'Si applica senza riavvio';
  @override
  String exceedsMost({required Object n}) => 'Supera «Massimo contemporanei» (${n})';
  @override
  String exceedsFleet({required Object n}) => 'Supera «Massimo di VM contemporanee» (${n})';
  @override
  String exceedsFleetMachine({required Object n}) => 'Supera «Massimo di istanze contemporanee» (${n})';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      '«Mantieni inattivi» arriva in totale a ${total}, più di «Massimo di VM contemporanee» (${n})';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      '«Mantieni inattivi» arriva in totale a ${total}, più di «Massimo di istanze contemporanee» (${n})';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String get none => 'Nessuna modifica da applicare';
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
  String get subtitle =>
      'Le quote danno sempre 100% in totale. Trascina o digita un numero; blocca un pool per mantenere la sua quota.';
  @override
  String get single =>
      'È attivo un solo runtime, quindi non c’è nulla da suddividere. Attivane un altro per condividere la capacità.';
  @override
  String get afterApply => 'Il numero di istanze si aggiorna quando premi Applica';
  @override
  String get lock => 'Blocca';
  @override
  String get unlock => 'Sblocca';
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
  String cap({required Object n}) => 'limite ${n}';
  @override
  String get noCap => 'n/d';
  @override
  String summary({required Object parts}) => 'Ripartizione capacità: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Limite impostato a ${limit} — bloccato: ${name}.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Limite impostato a ${limit} — bloccati: ${names}.';
  @override
  String starved({
    required num n,
    required Object name,
  }) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${name} ha un limite di 0 con questa suddivisione — ${n} regola verso di esso non riceverà mai un runner',
    many: '${name} ha un limite di 0 con questa suddivisione — ${n} regole verso di esso non riceveranno mai un runner',
    other:
        '${name} ha un limite di 0 con questa suddivisione — ${n} regole verso di esso non riceveranno mai un runner',
  );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$it extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'pronto';
  @override
  String missing({required Object tool}) => 'manca ${tool}';
  @override
  String get needsAttention => 'richiede attenzione';
  @override
  String get kDefault => 'predefinito';
  @override
  String get unisolated => 'non isolato';
  @override
  String enable({required Object name}) => 'Attiva il pool ${name}';
  @override
  String get staysOn => 'Il runtime predefinito, o un runtime usato da una route, resta attivo.';
  @override
  String get installContainerFirst => 'Installa il container Apple per attivarlo.';
  @override
  String get dockerOptional => 'Docker non è installato — facoltativo.';
  @override
  String get openDocker => 'Apri Docker';
  @override
  String get openDockerFailed => 'Impossibile aprire Docker';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$it extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'Servizio container';
  @override
  String get installed => 'installato ✓';
  @override
  String get serviceRunning => 'servizio in esecuzione';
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
  @override
  String get startFailed => 'Impossibile avviare il servizio container';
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
  late final _Translations$runtimesPage$image$problem$it problem = _Translations$runtimesPage$image$problem$it._(_root);
  @override
  String get byHand =>
      'L’app non può ancora creare immagini su questo sistema. Questo comando crea l’immagine in un terminale.';
  @override
  String get missingByHand =>
      'L’immagine runner non esiste ancora, quindi i job non possono avviarsi. Questo comando la crea in un terminale; l’app la rileva quando è pronta.';
  @override
  String get startFailed => 'Impossibile creare l’immagine';
  @override
  String get costTime => 'Da 20 a 60 minuti';
  @override
  String get noTartImages =>
      'Questa versione di kinhin non può creare immagini Tart. Può usarne una già presente su questo Mac: scrivi il suo nome in config.yaml. Questo comando le elenca.';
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
  @override
  String get linuxTitle => 'Ricostruire l’immagine Linux?';
  @override
  String get linuxMessage => 'Richiede tempo e mette in pausa i nuovi job Linux.';
  @override
  String get linuxConfirm => 'Ricostruisci immagine Linux';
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
  String exists({required Object name}) => 'Esiste già un’immagine di nome “${name}”.';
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
  String get toggle => 'Servi anche i job Linux con tart (VM Linux)';
  @override
  String get hint => 'Tart Linux serve i job senza l’etichetta macos.';
  @override
  String get base => 'Immagine di base Linux';
  @override
  String get chosenBelow =>
      'tart sta servendo job Linux — la sua immagine di base si sceglie qui sotto. Aggiungi un’immagine macOS in Altre immagini così i job macOS hanno ancora dove girare.';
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
  @override
  String get nativeAmd64 => 'amd64 (nativo)';
  @override
  String get emulatedArm64 => 'arm64 (emulato)';
  @override
  String get platform => 'Piattaforma';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      'Ogni job riceve un container Windows in una piccola VM tutta sua (isolamento Hyper-V). Passa prima Docker Desktop ai container Windows: esegue quelli Linux oppure quelli Windows. kinhin non ha ancora un firewall per questi container, quindi isolation: strict li rifiuta; impostalo su shared. Passare da Linux a Windows o viceversa reimposta l’immagine e la sua immagine di base.';
  @override
  String get mostAtOnce => 'Massimo contemporanei';
  @override
  String get emulationNotice =>
      'linux/amd64 viene eseguito in emulazione su Apple Silicon (Rosetta se attivata in Docker Desktop, altrimenti QEMU). Aspettati job più lenti (QEMU può essere diverse volte più lento) e che parte del software non funzioni in emulazione: i JIT, alcune build Go/Java/.NET e tutto ciò che usa istruzioni CPU non supportate. Preferisci linux/arm64, a meno che un job non richieda x86_64. L’emulazione è fornita dal tuo provider Docker; kinhin non la configura.';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} viene eseguito in emulazione (QEMU) su questa macchina. Aspettati job diverse volte più lenti e che parte del software non funzioni in emulazione: i JIT, alcune build Go/Java/.NET e tutto ciò che usa istruzioni CPU non supportate. Preferisci linux/${native}, a meno che un job non richieda ${other}.';
  @override
  String get rebuildAfter => 'Ricostruisci l’immagine Docker dopo aver cambiato l’architettura.';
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
  String get built => 'creata';
  @override
  String get notBuilt => 'non creata';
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
      'Non ancora creata, quindi i suoi job aspettano. Questa versione di kinhin non può crearla; la versione Swift per Mac sì: kinhin image prepare --container --pool ${name}';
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
  String get labels => 'Etichette';
  @override
  String get labelsHint => 'es. linux, big';
  @override
  String get cpus => 'CPU';
  @override
  String get most => 'Massimo contemporanei';
  @override
  String get idleFloor => 'Minimo inattivi';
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
  String get flags => 'Flag di esecuzione (uno per riga)';
  @override
  String get help =>
      'Lascia un campo vuoto per usare il valore della sezione container:. I flag di esecuzione vogliono un argomento per riga. I runner del pool portano anche l\'etichetta kinhin-container-<name>. Questa versione di kinhin non può creare l\'immagine di un pool; la versione Swift per Mac sì: kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$it problem =
      _Translations$runtimesPage$poolSheet$problem$it._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$it extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac =>
      'Esegue i job direttamente sul tuo Mac, senza isolamento. Usato solo dalle regole che aggiungi.';
  @override
  String get detailOther =>
      'Esegue i job direttamente su questo computer, senza isolamento. Usato solo dalle regole che aggiungi.';
  @override
  String get noSwitch =>
      'Nessun interruttore per attivarlo — aggiungi una regola per un repo di cui ti fidi. Ogni regola host richiede un consenso esplicito.';
  @override
  String get rights => 'Un job del genere può leggere i token di kinhin e usare Docker se il tuo utente può farlo.';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$it extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Regole';
  @override
  String get subtitle => 'Invia un repository, o un solo workflow, a un runtime.';
  @override
  String get add => 'Aggiungi regola…';
  @override
  String get none => 'Nessuna route: ogni job usa il pool predefinito.';
  @override
  String removeNamed({required Object pattern}) => 'Rimuovi regola ${pattern}';
  @override
  String get workflow => '(workflow)';
  @override
  String get defaultRuntime => 'I job senza regola vengono eseguiti su';
  @override
  String get defaultHelp => 'Il pool predefinito mantiene anche la quota che gli altri lasciano.';
  @override
  String unmatched({required Object name}) => 'Job senza corrispondenza → ${name}';
  @override
  String get fleetLabels => 'Etichette di base della flotta (ogni runner)';
  @override
  String get containerLabels => 'Etichette aggiuntive dei container';
  @override
  String get labelsHelp => 'I job devono richiedere un sottoinsieme di queste tramite runs-on.';
  @override
  String get yamlHelp => 'Ogni impostazione senza un controllo si trova in config.yaml.';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$it extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aggiungi regola';
  @override
  String get subtitle =>
      'Invia un repository, o un solo workflow, a un runtime. Usa owner/repo oppure owner/repo@Workflow Name.';
  @override
  String get pattern => 'Pattern di repository o workflow';
  @override
  String get patternHint => 'acme/api  o  acme/api@Workflow Name';
  @override
  String get runtime => 'Runtime';
  @override
  String get consentMac => 'Solo host: esegue il codice di questo repo direttamente sul mio Mac, senza isolamento';
  @override
  String get consentOther =>
      'Solo host: esegue il codice di questo repo direttamente su questo computer, senza isolamento. Un job del genere può leggere i token di kinhin e usare Docker se il tuo utente può farlo.';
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
  @override
  String get help => 'Salvato solo se può essere caricato. La flotta si riavvia se necessario.';
  @override
  String get changed =>
      'Non salvato: config.yaml è cambiato da quando l’hai aperto. Salva di nuovo per sostituire quella modifica con questo testo, oppure annulla e riaprilo per vederla.';
  @override
  String masked({required Object mask}) =>
      '${mask} sta per un valore nascosto. Lascialo com’è per mantenere quel valore, o digitane uno nuovo.';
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
  String byHand({required Object tool}) =>
      'kinhin non può ancora installare ${tool} dall’app su questo sistema. Installalo tu: l’app lo rileva non appena è presente.';
  @override
  String get inTerminal => 'Questo richiede la tua password, quindi eseguilo tu in un terminale.';
  @override
  String get prepareImage => 'Scarica poi l’immagine di base';
  @override
  String get prepareImageCost => 'Circa 60 GB; richiede da 20 a 60 minuti.';
  @override
  String get copyCommand => 'Copia comando';
  @override
  String get copied => 'Copiato';
  @override
  String get openGuide => 'Apri guida';
  @override
  String get install => 'Installa';
  @override
  String get startFailed => 'Impossibile avviare l’installazione';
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
  String get subtitle => 'Scegli come questo Mac esegue i job Linux. Puoi cambiarlo più tardi in Runtime.';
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
  String get startInstall => 'Avvia installazione';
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
  @override
  String get system => 'Come il sistema';
  @override
  String notKept({required Object reason}) =>
      'Vale finché non esci da kinhin, ma non è stato possibile salvarlo: ${reason}';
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
  String get noMenuBarMachine =>
      'Questo desktop non mostra icone nell’area di notifica. Su GNOME le aggiunge l\'estensione AppIndicator.';
  @override
  String get atLogin => 'Avvia kinhin all’accesso';
  @override
  String get notInstalled => 'Si applica all\'app kinhin.app installata.';
  @override
  String get notInstalledMachine => 'Si applica all\'app installata.';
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
  String get unversioned => 'build di sviluppo';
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
  String get elsewhere => 'Questa copia non si aggiorna da sola. Aggiornala nel modo in cui l’hai installata.';
  @override
  String get check => 'Verifica aggiornamenti…';
  @override
  String get install => 'Installa aggiornamento…';
  @override
  String get badge => 'Aggiornamento disponibile';
  @override
  String badgeHint({required Object version}) => 'Aggiornamento disponibile — kinhin ${version}';
  @override
  String get automatic => 'Verifica automaticamente gli aggiornamenti';
  @override
  String get byPackage =>
      'Scarica il pacchetto dalla pagina della versione. Poi esegui questo in un terminale, nella cartella del download.';
  @override
  String get byCommand => 'Esegui questo in un terminale per installarlo.';
  @override
  String get releasePage => 'Pagina della versione';
  @override
  String downloading({required Object version}) => 'Download di kinhin ${version}…';
  @override
  String installing({required Object version}) => 'Installazione di kinhin ${version}…';
  @override
  String get cannotStop => 'Non è più possibile fermarlo. Il sistema potrebbe chiederti il permesso.';
  @override
  String installed({required Object version}) => 'kinhin ${version} è installato. Riavvia kinhin per usarlo.';
  @override
  String daemonOld({required Object reason}) =>
      'Il daemon è ancora alla versione precedente perché non è stato riavviato: ${reason}';
  @override
  String notInstalled({required Object reason}) => 'L’aggiornamento non è stato installato: ${reason}';
  @override
  String get cancelled => 'L’aggiornamento è stato annullato. Nulla è cambiato.';
  @override
  String confirmTitle({required Object version}) => 'Installare kinhin ${version}?';
  @override
  String get confirmMessage => 'Il daemon si riavvia con la nuova versione. I job della flotta continuano.';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} esecuzione di attività è in corso. Il daemon ne attende la fine prima di riavviarsi.',
    many: '${n} esecuzioni di attività sono in corso. Il daemon ne attende la fine prima di riavviarsi.',
    other: '${n} esecuzioni di attività sono in corso. Il daemon ne attende la fine prima di riavviarsi.',
  );
  @override
  String get restart => 'Riavvia kinhin';
  @override
  String get restartTitle => 'Riavviare kinhin?';
  @override
  String get restartMessage =>
      'È ancora in corso un lavoro che svolge l’app stessa, come l’installazione di uno strumento. Si fermerebbe.';
  @override
  String get restartFailed => 'Impossibile riavviare kinhin';
  @override
  String restartByHand({required Object reason}) => 'Esci da kinhin e riaprilo. ${reason}';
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
  String get subtitleMachine => 'Usa `kinhin` in un terminale.';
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
  String get noFolderMachine => 'Nessuna cartella scrivibile: /usr/local/bin o ~/.local/bin.';
  @override
  String get notBundled => 'Disponibile nell\'app kinhin.app installata.';
  @override
  String get notBundledMachine => 'Disponibile nell\'app installata.';
  @override
  String get needsMove => 'Sposta prima kinhin nella cartella Applicazioni.';
  @override
  String get install => 'Installa strumento da riga di comando';
  @override
  String get useThisCopy => 'Usa questa copia';
  @override
  String get pathHint => 'Se Terminale non trova kinhin, aggiungi ~/.local/bin al tuo PATH.';
  @override
  String get pathHintMachine => 'Se il terminale non trova kinhin, aggiungi ~/.local/bin al tuo PATH.';
  @override
  String get failed => 'Impossibile creare il collegamento';
}

// Path: settings.files
class _Translations$settings$files$it extends Translations$settings$files$en {
  _Translations$settings$files$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'File';
  @override
  String get subtitle =>
      'Tutto ciò che è qui viene salvato in config.yaml — aprilo per le impostazioni senza un controllo.';
  @override
  String get logs => 'Log';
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
  String get subtitle => 'Invia metriche e tracce al tuo collector';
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
  String get prometheusUrl => 'URL di Prometheus';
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
  String ago({required Object time}) => '${time} fa';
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

// Path: settings.alerts
class _Translations$settings$alerts$it extends Translations$settings$alerts$en {
  _Translations$settings$alerts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Avvisi';
  @override
  String get subtitle => 'Webhook per errori ed eventi di riparazione automatica';
  @override
  String get send => 'Invia avvisi';
  @override
  String get allEvents => 'tutti gli eventi';
  @override
  String get test => 'Prova';
  @override
  String get none => 'Ancora nessun webhook. Aggiungine uno per iniziare a ricevere avvisi.';
  @override
  String get add => 'Aggiungi webhook…';
  @override
  String get turnedOn => 'Avvisi attivati in config.yaml.';
  @override
  String get turnedOff => 'Avvisi disattivati in config.yaml.';
  @override
  String removed({required Object name}) => 'Webhook ${name} rimosso.';
  @override
  String saved({required Object name}) => 'Webhook ${name} salvato.';
  @override
  String tested({required Object name}) => 'Avviso di prova inviato a ${name}.';
  @override
  String testFailed({required Object name, required Object reason}) => 'Prova verso ${name} non riuscita — ${reason}';
  @override
  String get hintMac =>
      'Gli URL dei webhook sono conservati in config.yaml e mostrati qui senza il percorso. I token vanno nel Portachiavi, mai nel file.';
  @override
  String get hint =>
      'Gli URL dei webhook sono conservati in config.yaml e mostrati qui senza il percorso. I token vanno nell’archivio credenziali del sistema, mai nel file.';
}

// Path: settings.webhook
class _Translations$settings$webhook$it extends Translations$settings$webhook$en {
  _Translations$settings$webhook$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Aggiungi webhook';
  @override
  String get editTitle => 'Modifica webhook';
  @override
  String get name => 'Nome';
  @override
  String get format => 'Formato';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => 'Lascia vuoto per mantenere l’URL salvato';
  @override
  String get token => 'Token';
  @override
  String get tokenHintMac => 'Token bearer facoltativo, conservato nel Portachiavi';
  @override
  String get tokenHint => 'Token bearer facoltativo, conservato fuori da config.yaml';
  @override
  String get minSeverity => 'Gravità minima';
  @override
  String get defaultSeverity => 'Predefinito';
  @override
  String get events => 'Eventi';
  @override
  String get allEvents => 'Tutti i tipi di evento';
  @override
  String get noEvents => 'Scegli almeno un tipo di evento, oppure tutti.';
  @override
  String tokenNotStored({required Object reason}) =>
      'Webhook salvato, ma non è stato possibile conservare il token — ${reason}';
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
  String get subtitle => 'La flotta gira in un servizio in background che continua anche dopo l’uscita da kinhin.';
  @override
  String get installed => 'Installato';
  @override
  String get yes => 'Sì';
  @override
  String get no => 'No';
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
  String get restartFailed => 'Impossibile riavviare il daemon';
  @override
  String get installFailed => 'Impossibile installare il daemon';
  @override
  String get uninstallFailed => 'Impossibile disinstallare il daemon';
  @override
  String get uninstallHint =>
      'La disinstallazione ferma la flotta. kinhin reinstallerà il daemon alla prossima apertura.';
  @override
  String get confirmTitle => 'Disinstallare il daemon?';
  @override
  String get confirmMessage =>
      'La flotta si ferma, le VM vengono eliminate e i job in corso annullati. kinhin reinstallerà il daemon alla prossima apertura.';
  @override
  String get confirmMessageMachine =>
      'La flotta si ferma, le istanze vengono eliminate e i job in corso annullati. kinhin reinstallerà il daemon alla prossima apertura.';
  @override
  String get confirm => 'Disinstalla';
  @override
  String get binaryMissing =>
      'il LaunchAgent del daemon è installato ma il suo eseguibile manca — eseguire `kinhin daemon uninstall` per rimuoverlo';
  @override
  String get binaryMissingMachine =>
      'il daemon in background è installato ma il suo eseguibile manca — eseguire `kinhin daemon uninstall` per rimuoverlo';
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
  String get title => 'Sandbox';
  @override
  String get users => 'Utenti sandbox';
  @override
  String get ready => 'Installato';
  @override
  String get notInstalled => 'Non installato';
  @override
  String get needsAttention => 'Richiede attenzione';
  @override
  String get notChecked => 'Non controllato';
  @override
  String get unknown =>
      'Questa versione non può controllare gli utenti sandbox, quindi potrebbero essere ancora su questo Mac.';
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
  @override
  String get removal => 'il comando che rimuove gli utenti sandbox';
  @override
  String get removeWith =>
      'Per rimuovere gli utenti sandbox (_kinhinsb*) e le loro cartelle Inizio, esegui questo in Terminale. Chiede la password di amministratore e non può essere annullato. Le attività strict in sandbox hanno bisogno di questi utenti: non funzioneranno finché `kinhin sandbox setup` non viene eseguito di nuovo.';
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
  String get detail => 'Cancella le credenziali, il daemon o tutto. Tre conferme.';
  @override
  String get preparing => 'Preparazione del reset…';
  @override
  String get failed => 'Impossibile eseguire il reset di kinhin';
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
  String get planMessage => 'Questo verrà cancellato. Non può essere annullato.';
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
  late final _Translations$settings$reset$sandboxToo$it sandboxToo = _Translations$settings$reset$sandboxToo$it._(
    _root,
  );
  @override
  String get sandboxByHand =>
      'Solo un amministratore può rimuovere gli utenti sandbox. Se restano, esegui questo in Terminale:';
  @override
  late final _Translations$settings$reset$scopes$it scopes = _Translations$settings$reset$scopes$it._(_root);
  @override
  late final _Translations$settings$reset$summaries$it summaries = _Translations$settings$reset$summaries$it._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$it extends Translations$settings$feedback$en {
  _Translations$settings$feedback$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Feedback';
  @override
  String get report => 'Segnala un problema';
  @override
  String get hint => 'Apre una issue di GitHub nel browser.';
  @override
  String get withSupport => 'Feedback e sostegno';
}

// Path: settings.support
class _Translations$settings$support$it extends Translations$settings$support$en {
  _Translations$settings$support$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sostieni kinhin';
  @override
  String get subtitle => 'kinhin è gratuito e sviluppato da una sola persona.';
  @override
  String get open => 'Sostieni kinhin…';
  @override
  String get hint => 'Apre la stessa finestra della stella nella barra laterale.';
  @override
  String get message => 'kinhin è gratuito e sviluppato da una sola persona. Donazioni e sponsor lo mantengono vivo.';
  @override
  String get gitHub => 'Sponsorizzazione mensile o una tantum, con livelli';
  @override
  String get payPal => 'Donazione una tantum';
  @override
  String get coffee => 'Una tantum o 1 \$/mese';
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

// Path: setup.subtitles
class _Translations$setup$subtitles$it extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$it connect = _Translations$setup$subtitles$connect$it._(_root);
  @override
  String get machine => 'Installa ciò che serve per eseguire i job. Puoi aggiungere altro più tardi in Runtime.';
  @override
  String get review => 'Controlla il riepilogo, poi avvia. Puoi cambiare tutto più tardi in Account e Runtime.';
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
  String get runtimeDocker => 'Configura qualcosa su cui eseguire i job (passaggio 2): Docker.';
  @override
  String label({required Object reasons}) => 'Impossibile continuare: ${reasons}';
  @override
  String get none => 'Pronto per l’avvio.';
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
  String get none => 'Nessun runtime Linux è attivo.';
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
  String get chooseHint => 'Scegli come questo Mac esegue i job Linux. Puoi cambiarlo più tardi in Runtime.';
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
  String missingBecause({required Object reason}) => 'non installato — ${reason}';
  @override
  String get stopped => 'installato, ma il suo servizio non è in esecuzione';
  @override
  String stoppedBecause({required Object reason}) => 'installato, ma non funziona — ${reason}';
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
  String get failed => 'Impossibile avviare l’installazione';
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
  String get title => 'Verifica';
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
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'Avvia automaticamente la flotta all’accesso';
  @override
  late final _Translations$setup$review$labels$it labels = _Translations$setup$review$labels$it._(_root);
  @override
  String get nothingChosen => 'non ancora scelto';
  @override
  String imageShort({required Object gb}) => 'ancora in preparazione (circa ${gb} GB)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, account ${name}';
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
  String linuxHost({required Object linux}) => 'Job Linux (${linux})';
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
  String get subtitle => 'Suddividi la capacità e scopri come funzionano i toolchain.';
  @override
  late final _Translations$setup$tune$single$it single = _Translations$setup$tune$single$it._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      'Le quote danno sempre 100% in totale. ${runtime} riceve ciò che gli altri lasciano: ${percent}%.';
  @override
  String share({required Object runtime}) => '${runtime}, quota in %';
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
  @override
  String get textMachine =>
      'Pianifica uno script o un comando. Ogni esecuzione ottiene un container nuovo o una sandbox con una cartella propria, eliminata alla fine, tranne gli artefatti che conservi.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$it extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'Galleria…';
  @override
  String get back => '‹ Attività';
  @override
  String get title => 'Galleria delle attività';
  @override
  String get subtitle =>
      'Attività già pronte. Personalizzane una, poi aggiungila alla tua configurazione. Puoi aggiungere la stessa di nuovo con un altro nome.';
  @override
  String get customize => 'Personalizza…';
  @override
  String from({required Object name}) => 'Dalla galleria · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$it dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$it._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$it staleBranches =
      _Translations$tasks$gallery$staleBranches$it._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$it outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$it._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$it endpointUptime =
      _Translations$tasks$gallery$endpointUptime$it._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$it certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$it._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$it apiReport = _Translations$tasks$gallery$apiReport$it._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$it repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$it._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$it aiReview = _Translations$tasks$gallery$aiReview$it._(_root);
  @override
  late final _Translations$tasks$gallery$fields$it fields = _Translations$tasks$gallery$fields$it._(_root);
  @override
  late final _Translations$tasks$gallery$levels$it levels = _Translations$tasks$gallery$levels$it._(_root);
  @override
  late final _Translations$tasks$gallery$problems$it problems = _Translations$tasks$gallery$problems$it._(_root);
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
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} in sandbox · ${unisolated} senza isolamento';
  @override
  String docker({required Object n}) => '${n} in Docker';
  @override
  String waiting({required Object n}) => '${n} in attesa';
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
  String get lastRun => 'Ultima esecuzione';
  @override
  String get on => 'On';
  @override
  String get disabled => 'Disattivata';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · prossima ${next} · ultima ${last}';
  @override
  String schedule({required Object name}) => 'Pianifica ${name}';
  @override
  String unisolated({required Object name}) =>
      '${name} non è isolata: viene eseguita come il tuo utente senza sandbox.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} non può essere eseguita: su un Mac, isolation strict non consente Docker. Imposta runtime su tart, container o sandboxed, oppure isolation su shared, in config.yaml.';
  @override
  String cannotRun({required Object name}) =>
      '${name} non può essere eseguita su questo computer con il suo isolamento e il suo runtime. Modificali in config.yaml.';
}

// Path: tasks.running
class _Translations$tasks$running$it extends Translations$tasks$running$en {
  _Translations$tasks$running$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => 'In esecuzione · avviata ${time}';
  @override
  String retries({required Object used, required Object all}) => '${used} di ${all} nuovi tentativi usati';
  @override
  String get note =>
      'L’output mostra le 500 righe più recenti. Il log completo viene salvato al termine dell’esecuzione.';
  @override
  String waiting({required Object time}) => 'In attesa di uno slot libero · dalle ${time}';
  @override
  String slot({required Object reason}) => 'L’esecuzione parte da sola appena si libera uno slot: ${reason}';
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
  @override
  String get waiting => 'in attesa';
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
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => 'Ogni ora';
  @override
  String daily({required Object time}) => 'Ogni giorno alle ${time}';
  @override
  String weekdays({required Object time}) => 'Dal lunedì al venerdì alle ${time}';
  @override
  String monthly({required Object time}) => 'Il primo del mese alle ${time}';
  @override
  late final _Translations$tasks$schedule$days$it days = _Translations$tasks$schedule$days$it._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$it extends Translations$tasks$time$en {
  _Translations$tasks$time$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get now => 'adesso';
  @override
  String inMinutes({required Object n}) => 'tra ${n} min';
  @override
  String inHours({required Object n}) => 'tra ${n} h';
  @override
  String inDays({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: 'tra ${n} giorno',
    many: 'tra ${n} giorni',
    other: 'tra ${n} giorni',
  );
  @override
  String today({required Object time}) => 'Oggi ${time}';
  @override
  String yesterday({required Object time}) => 'Ieri ${time}';
  @override
  String dayAt({required Object day, required Object time}) => '${day} ${time}';
  @override
  String seconds({required Object s}) => '${s} s';
  @override
  String minutes({required Object m}) => '${m} min';
  @override
  String minutesSeconds({required Object m, required Object s}) => '${m} min ${s} s';
  @override
  String hours({required Object h}) => '${h} h';
  @override
  String hoursMinutes({required Object h, required Object m}) => '${h} h ${m} min';
}

// Path: tasks.bytes
class _Translations$tasks$bytes$it extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String b({required Object n}) => '${n} B';
  @override
  String kb({required Object n}) => '${n} KB';
  @override
  String mb({required Object n}) => '${n} MB';
  @override
  String gb({required Object n}) => '${n} GB';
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
  String silent({required Object reason}) =>
      'Il daemon non dice come procede la verifica, che forse è ancora in corso: ${reason}';
  @override
  String get cancel => 'Annulla verifica';
  @override
  late final _Translations$tasks$check$close$it close = _Translations$tasks$check$close$it._(_root);
  @override
  String checked({required Object time}) => 'Controllato alle ${time}';
  @override
  String get never =>
      'Non ancora verificato. Una verifica avvia una volta la VM, il contenitore o la sandbox dell’attività ed esegue il comando così com’è scritto.';
  @override
  String get neverMachine =>
      'Non ancora verificato. Una verifica avvia una volta il contenitore o la sandbox dell’attività ed esegue il comando così com’è scritto.';
  @override
  String get needsNewer => 'Per verificare un’attività serve un daemon più recente.';
  @override
  String failed({required Object reason}) => 'La verifica non ha funzionato: ${reason}';
  @override
  String get found => 'trovato';
  @override
  String foundVersion({required Object version}) => 'trovato · ${version}';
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
  @override
  String get started => 'Inizio';
  @override
  String get trigger => 'Origine';
  @override
  String get duration => 'Durata';
  @override
  String get exit => 'Uscita';
  @override
  String get result => 'Risultato';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => 'codice ${code}';
  @override
  String get timeout => 'timeout';
}

// Path: tasks.log
class _Translations$tasks$log$it extends Translations$tasks$log$en {
  _Translations$tasks$log$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Log';
  @override
  String get live => 'in diretta';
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
  String get subtitle => 'Le modifiche valgono dalla prossima esecuzione.';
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
  String secret({required Object name}) => 'Segreto ${name}';
  @override
  String get alsoEnv => 'Anche come variabile d’ambiente';
  @override
  String get stored => 'salvato';
  @override
  String get missing => 'mancante';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => 'Qualcosa qui sembrava una credenziale, quindi il daemon lo nasconde.';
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

// Path: tasks.failures
class _Translations$tasks$failures$it extends Translations$tasks$failures$en {
  _Translations$tasks$failures$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => 'Impossibile eseguire ${name}';
  @override
  String get cancel => 'Impossibile annullare l’esecuzione';
  @override
  String enabled({required Object name}) => 'Impossibile modificare ${name}';
  @override
  String get command => 'Impossibile eseguire il comando';
}

// Path: tasks.form
class _Translations$tasks$form$it extends Translations$tasks$form$en {
  _Translations$tasks$form$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nuova attività';
  @override
  String editTitle({required Object name}) => 'Modifica ${name}';
  @override
  String get add => 'Aggiungi attività';
  @override
  late final _Translations$tasks$form$source$it source = _Translations$tasks$form$source$it._(_root);
  @override
  String get task => 'Attività';
  @override
  String get masked =>
      'Ciò che sembra una credenziale è nascosto qui come [REDACTED]. Ciò che lasci com’è mantiene il suo valore.';
  @override
  String cannotRunHere({required Object reason}) => 'Può essere salvata, ma non eseguita su questo computer: ${reason}';
  @override
  String get name => 'Nome';
  @override
  String get command => 'Comando o script';
  @override
  String get schedule => 'Pianificazione';
  @override
  String get everyInterval => 'Ogni…';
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
  String get missed => 'Se questo computer era in stop in quel momento';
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
  String get noneWarningOther =>
      'Nessuno viene eseguito con il tuo utente e accesso completo. Scegli un altro isolamento, a meno che l’attività non richieda i tuoi file.';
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
  String get dockerHelpMachine =>
      'Un container Docker nuovo e blindato per esecuzione, eliminato dopo. Condivide un kernel Linux con gli altri tuoi container. Docker deve essere in esecuzione e l’immagine deve avere bash e gli strumenti elencati dalla verifica. Lascia vuota l’immagine per usare quella dei tuoi runner Docker.';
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
  String get sandboxYouHelp =>
      'Viene eseguita nella sandbox come te, quindi può leggere gli altri tuoi processi. Non ha rete, a meno che qui non siano elencati degli host.';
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
  String get secretsHelp => 'I valori vanno nel Portachiavi, mai in un file.';
  @override
  String get secretsHelpOther => 'Il daemon conserva i valori nel proprio file dei segreti, mai in config.yaml.';
  @override
  String get item => 'Elemento del Portachiavi';
  @override
  String get itemOther => 'Nome del segreto';
  @override
  String get pasteValue => 'Incolla valore';
  @override
  String get addSecret => 'Aggiungi segreto';
  @override
  String get removeSecret => 'Rimuovi segreto';
  @override
  String get secretEnv => 'Imposta anche come variabile d’ambiente';
  @override
  String get secretEnvDocker => 'Un’attività Docker riceve i segreti solo come file. Per Env, scegli VM o In sandbox.';
  @override
  String get secretEnvNone =>
      'Env richiede l’isolamento VM o In sandbox (isolation strict). Con Nessuno, un altro job del tuo utente può leggere l’ambiente.';
  @override
  String get secretEnvOther =>
      'Solo isolation strict può impostare i segreti anche come variabili d’ambiente. Altrimenti un altro job del tuo utente potrebbe leggerli.';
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
  String get title => 'Esegui un comando';
  @override
  String get subtitle =>
      'Viene eseguito una volta in una sandbox: in una cartella vuota, senza rete né accesso ai tuoi file. Non viene pianificato nulla.';
  @override
  String get command => 'Comando';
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
  String get title => 'Come funzionano i toolchain';
  @override
  String get subtitle => 'In questa app non si sceglie nulla — i repo descrivono ciò di cui hanno bisogno.';
  @override
  String get collapse => 'Comprimi';
  @override
  String get expand => 'Espandi';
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
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} repo usa immagini derivate',
    many: '${n} repo usano immagini derivate',
    other: '${n} repo usano immagini derivate',
  );
  @override
  String get unreadable => 'Impossibile leggere config.yaml; vedi il messaggio sopra.';
  @override
  String get others => 'Altri repo';
  @override
  String tools({required Object names}) => 'Strumenti ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'Stack ${names}';
  @override
  String baseImage({required Object name}) => 'Immagine di base: ${name}';
  @override
  String derivedImage({required Object name}) => 'Immagine derivata: ${name}';
  @override
  late final _Translations$toolchains$repos$source$it source = _Translations$toolchains$repos$source$it._(_root);
  @override
  late final _Translations$toolchains$repos$detail$it detail = _Translations$toolchains$repos$detail$it._(_root);
  @override
  String get noProjectImages =>
      'Qui nessun job viene eseguito in una VM Tart, quindi non si creano immagini per singoli repo. I loro job usano l\'immagine di base.';
}

// Path: toolchains.images
class _Translations$toolchains$images$it extends Translations$toolchains$images$en {
  _Translations$toolchains$images$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '${n} GB';
  @override
  String lastUsed({required Object when}) => 'ultimo uso ${when}';
  @override
  String get justNow => 'proprio ora';
  @override
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} minuto fa',
    many: '${n} minuti fa',
    other: '${n} minuti fa',
  );
  @override
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} ora fa',
    many: '${n} ore fa',
    other: '${n} ore fa',
  );
  @override
  String daysAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} giorno fa',
    many: '${n} giorni fa',
    other: '${n} giorni fa',
  );
  @override
  String get repoFileTitle => 'Immagini da file .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Immagini derivate non coperte da alcun elenco fisso di toolchain. Le versioni provengono da file del repo al momento del job.';
  @override
  String get building => 'in creazione';
  @override
  String get missing => 'creata prima del primo job che ne ha bisogno';
  @override
  String failed({required Object reason}) => 'impossibile crearla: ${reason}';
  @override
  String unclear({required Object reason}) => 'non noto: ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$it extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ispeziona repo';
  @override
  String get subtitle => 'Cosa serve a ogni repo e se la sua configurazione lo dichiara già.';
  @override
  String get start => 'Ispeziona repo';
  @override
  String get again => 'Ispeziona di nuovo';
  @override
  String get failed => 'Impossibile ispezionare i repo';
  @override
  String get never => 'Non ancora ispezionati.';
  @override
  String get running => 'Lettura dei repo selezionati da config.yaml…';
  @override
  String get filter => 'Filtra repo';
  @override
  String get noneSelected => 'Nessun repo selezionato da config.yaml.';
  @override
  String get noneMatch => 'Nessun repo corrisponde al filtro.';
  @override
  String repos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} repo',
    many: '${n} repo',
    other: '${n} repo',
  );
  @override
  String owners({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('it'))(
    n,
    one: '${n} proprietario',
    many: '${n} proprietari',
    other: '${n} proprietari',
  );
  @override
  String withRepoFile({required Object n}) => '${n} con .kinhin/config.yml';
  @override
  String withRecommendations({required Object n}) => '${n} con consigli';
  @override
  String coveredCount({required Object n}) => '${n} coperti';
  @override
  String missingCount({required Object n}) => '${n} incompleti';
  @override
  String notInspectedCount({required Object n}) => '${n} non ispezionati';
  @override
  String get covered => 'Coperto';
  @override
  String get missing => 'Incompleto';
  @override
  String get noRecommendations => 'Nessun consiglio';
  @override
  String get notInspected => 'Non ispezionato';
  @override
  String get nothingFound => 'Nessun file di toolchain trovato · solo immagine di base';
  @override
  String allDeclared({required Object names}) => 'Consigliato: ${names} · tutto dichiarato';
  @override
  String someMissing({required Object names, required Object missing}) => 'Consigliato: ${names} · manca ${missing}';
  @override
  String get dependencies => 'Dipendenze';
  @override
  String get dependenciesNote => 'Cosa richiedono i file del repo, con il file da cui proviene ogni voce.';
  @override
  String get noDependencies => 'Nessun file di dipendenze trovato in questo repo.';
  @override
  String get recommended => 'Consigliato';
  @override
  String get recommendedNote => 'I toolchain che kinhin dichiarerebbe per questo repo.';
  @override
  String get nothingToRecommend =>
      'Niente da consigliare: i file del repo non nominano alcun toolchain che kinhin possa installare.';
  @override
  String get declared => 'Dichiarato';
  @override
  String get declaredInRepo => 'I toolchain che gli assegna il .kinhin/config.yml del repo.';
  @override
  String get declaredInConfig => 'I toolchain che config.yaml assegna a questo repo.';
  @override
  String get noneDeclared => 'Nessuno dichiarato.';
  @override
  String addMissing({required Object names}) =>
      'Manca: ${names}. Aggiungi quanto manca alla voce projects: di questo repo.';
  @override
  String get image => 'Immagine';
  @override
  String get imageNote => 'L’immagine derivata usata dai job di questo repo.';
  @override
  String get noImage => 'Ancora nessuna immagine derivata. Il primo job di questo repo ne crea una.';
  @override
  String unmatched({required Object names}) => 'kinhin non conosce: ${names}';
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
  String get none => 'Nessun runtime è ancora configurato. Configurane uno in Runtime.';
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
  String get failed => 'Impossibile avviare la ricostruzione';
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
  String get title => 'Catalogo';
  @override
  String get subtitle => 'Cosa puoi richiedere. Copia una riga nel .kinhin/config.yml di un repo.';
  @override
  String get group => 'Gruppo';
  @override
  String get languages => 'Linguaggi';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'Strumenti di build';
  @override
  String get cloud => 'Cloud';
  @override
  String get stacks => 'Stack';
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
  String get title => 'Prova un workflow';
  @override
  String get subtitle => 'Esegui un file workflow in locale prima del push';
  @override
  String get choose => 'Scegli file workflow…';
  @override
  String get name => 'Workflow';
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
  String get pending => 'in attesa';
  @override
  String get running => 'in esecuzione';
  @override
  String partial({required Object n}) => 'parziale — ${n} saltati perché non supportati';
  @override
  String failedJobs({required Object n}) => '${n} non riusciti';
  @override
  String reach({required Object folder}) =>
      'I job vengono eseguiti in container Linux con una copia di ${folder}, compresi .git e file come .env. I loro passaggi possono leggerla tutta e accedere a Internet: prova solo file di cui ti fidi.';
}

// Path: tools.video
class _Translations$tools$video$it extends Translations$tools$video$en {
  _Translations$tools$video$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Crea un video';
  @override
  String get subtitle => 'Video di lancio creati in un container';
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
  String get createFailed => 'Impossibile creare il video';
  @override
  String get openFailed => 'Impossibile leggere i video';
  @override
  String get buildFailed => 'Impossibile avviare la build';
  @override
  String get fast => 'Anteprima rapida';
  @override
  String get build => 'Crea';
  @override
  late final _Translations$tools$video$showWhenDone$it showWhenDone = _Translations$tools$video$showWhenDone$it._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$it show = _Translations$tools$video$show$it._(_root);
  @override
  String get showFailed => 'Impossibile aprire la cartella';
  @override
  String get imageNote =>
      'Le build vengono eseguite in un container (container Apple o Docker); la prima build scarica l\'immagine video.';
  @override
  String reach({required Object folder}) =>
      'La build viene eseguita in un container che vede tutto ${folder}, compresi .git e file come .env. Esegue gli script del progetto e può accedere a Internet: crea solo video di cui ti fidi.';
  @override
  String get make => 'Crea video';
  @override
  String get music => 'Musica';
  @override
  String get searchHint => 'Cerca musica gratuita (CC0 e pubblico dominio)';
  @override
  String get searchNote => 'Le parole cercate vengono inviate a Openverse.';
  @override
  String get search => 'Cerca';
  @override
  String get addToVideo => 'Aggiungi al video';
  @override
  String get builtIn => 'inclusa';
  @override
  String current({required Object track}) => 'Musica di questo video: ${track}';
  @override
  String added({required Object title, required Object video}) => 'Aggiunto “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'Salvato “${title}”. Aggiungere questo alla configurazione del video:\n${lines}';
  @override
  String credit({required Object credit}) => 'Cita questo brano insieme al video: ${credit}';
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

// Path: tray.status
class _Translations$tray$status$it extends Translations$tray$status$en {
  _Translations$tray$status$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — coda ${queue} · desiderati ${desired} · limite ${cap}';
  @override
  String get autoResume => 'ripresa automatica: rilascia la flotta quando la coda è vuota';
  @override
  String queueAge({required Object n}) => 'età della coda: ${n} s';
  @override
  String queueAgeStale({required Object n}) =>
      'età della coda: ${n} s (non aggiornata — un’interrogazione della forge non è riuscita o il motore è arrestato)';
  @override
  String slowed({required Object seconds, required Object reason}) => 'controllo ogni ${seconds} s (${reason})';
  @override
  String apiBudget({required Object time}) =>
      'il budget API della forge si sta esaurendo; le interrogazioni sono rallentate finché non si ripristina alle ${time}';
  @override
  String retry({required Object time}) => 'riproverà da solo alle ${time}';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$it extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Token salvato nel Portachiavi ✓ — incollarne uno nuovo solo per sostituirlo.';
  @override
  String get computer => 'Token salvato su questo computer ✓ — incollane uno nuovo solo per sostituirlo.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$it extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Errore del Portachiavi — ${reason}';
  @override
  String computer({required Object reason}) => 'Errore dell’archivio credenziali — ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$it extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) =>
      '${forge} non è raggiungibile a questo indirizzo, quindi il token non è stato verificato. Controlla l’indirizzo del server e la connessione di questa macchina.';
  @override
  String tokenRefused({required Object forge}) =>
      '${forge} risponde, ma rifiuta questo token. Creane uno nuovo e incollalo.';
  @override
  String missingPermission({required Object forge}) =>
      '${forge} riconosce questo token, ma gli manca un’autorizzazione. Aggiungi l’autorizzazione o creane uno nuovo.';
  @override
  String notFound({required Object forge}) =>
      '${forge} non trova nulla con questo nome che il token possa vedere. Controlla il nome o l’accesso del token.';
  @override
  String rateLimited({required Object forge}) =>
      '${forge} per ora non accetta altre richieste. Aspetta un po’ e riprova; il token potrebbe andare bene.';
  @override
  String serverError({required Object forge}) =>
      '${forge} ha un problema suo in questo momento. Riprova più tardi; il token potrebbe andare bene.';
  @override
  String get insecureAddress =>
      'Il token non è stato inviato perché questo indirizzo non è cifrato. Usane uno che inizi con https://.';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$it extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usare owner/name per un repo, o solo il nome di un\'organizzazione per servire ogni repo al suo interno. Il token è conservato nel Portachiavi, mai in un file. GitHub è ospitato per impostazione predefinita su github.com. Aggiungere un host enterprise solo per GHES (https://github.example.com) o per la residenza dei dati GHEC (https://acme.ghe.com).';
  @override
  String get computer =>
      'Usa owner/name per un repo, o solo il nome di un’organizzazione per servire ogni repo al suo interno. Il token è conservato nell’archivio credenziali di questo computer, mai in config.yaml. GitHub è ospitato per impostazione predefinita su github.com. Aggiungi un host enterprise solo per GHES (https://github.example.com) o per la residenza dei dati GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$it extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usare un percorso per un repository (o progetto), oppure il nome di un gruppo/organizzazione per servire tutto ciò che contiene. Il token è conservato nel Portachiavi, mai in un file.';
  @override
  String get computer =>
      'Usa un percorso per un repository (o progetto), oppure il nome di un gruppo/organizzazione per servire tutto ciò che contiene. Il token è conservato nell’archivio credenziali di questo computer, mai in config.yaml.';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$it extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'Token “Fine-grained”';
  @override
  String get classic => 'Token “Classic”';
  @override
  String oneRepository({required Object kind}) => '${kind}, un solo repository';
  @override
  String organization({required Object kind}) => '${kind}, tutta l’organizzazione';
  @override
  String get access => 'Token di accesso';
  @override
  String get personal => 'Token di accesso personale';
  @override
  String get projectOrGroup => 'Token di accesso di progetto o gruppo';
  @override
  String get api => 'Token di accesso API';
  @override
  String get repository => 'Token di accesso di repository';
  @override
  String get workspace => 'Token di accesso di workspace';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$it extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access: solo “${scope}”';
  @override
  String get administration =>
      'Repository permissions → Administration: Read and write (registrare e rimuovere runner)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (vedere i job in coda e in esecuzione)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (aggiunta automaticamente)';
  @override
  String owner({required Object scope}) => 'Resource owner: l’organizzazione “${scope}”';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (registrare e rimuovere runner; l’unica autorizzazione “Fine-grained” accettata dagli endpoint delle organizzazioni)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (vedere i job in coda e in esecuzione — l’unico accesso “Fine-grained” alle esecuzioni; GitHub non ha, per i token, un’autorizzazione sulle esecuzioni a livello di organizzazione)';
  @override
  String get classicRepository => 'Scope: repo';
  @override
  String get classicOrganization =>
      'Scope: admin:org, repo — repo copre runner e job di ogni repository; admin:org gestisce i runner';
  @override
  String get note =>
      'I token “Fine-grained” e “Classic” non possono leggere in una volta le esecuzioni di tutta l’organizzazione (GitHub non documenta alcun endpoint per le esecuzioni a livello di organizzazione) — kinhin legge separatamente quelle di ogni repository.';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$it extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository =>
      'Scope: write:repository (registrare e rimuovere runner, leggere i job in coda, elencare i repository)';
  @override
  String get organization => 'Scope: write:organization (registrare e rimuovere i runner dell’organizzazione)';
  @override
  String get read => 'Scope: read:repository (elencare i repository, leggere i job in coda)';
  @override
  String onlyOrganization({required Object scope}) => 'Solo per un’organizzazione — ${scope}';
  @override
  String get repositoryNote =>
      'L’utente del token deve essere proprietario del repository (o amministratore); gli scope da soli non bastano.';
  @override
  String get organizationNote =>
      'L’utente del token deve essere proprietario dell’organizzazione (o amministratore); gli scope da soli non bastano.';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$it extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'Scope: create_runner, manage_runner, read_api (o api)';
  @override
  String get role => 'Ruolo: Maintainer (progetto) o Owner (gruppo)';
  @override
  String get note =>
      'Per creare runner serve essere Maintainer di un progetto o Owner di un gruppo, e GitLab 16.0 o successivo.';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$it extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access: ${name}';
  @override
  String get anyOrganization => 'Organization access: l’organizzazione da servire';
  @override
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';
  @override
  String get note =>
      'kinhin crea un token agente del cluster (“kinhin: <account>”) per i suoi agenti e lo sostituisce a ogni avvio.';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$it extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'Scope: Agent Pools (Read & manage) — nient’altro';
  @override
  String get role => 'Ruolo: Administrator sul pool di agenti';
  @override
  String get note =>
      'Gli agenti si registrano con questo token, che viene quindi copiato in ogni istanza runner: usa un token dedicato che abbia solo questo scope.';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$it extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Scope: runner:write, runner:read, pipeline:read (token di repository)';
  @override
  String get workspace => 'Scope: runner (o runner:write + runner:read), pipeline (o pipeline:read)';
  @override
  String get note =>
      'Le password per le app non coprono i runner — usa un token di accesso di workspace o di repository. kinhin crea un runner per istanza e ne acquisisce il segreto OAuth alla creazione.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$it extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'Avvisi';
  @override
  String get hostRuntime => 'Job direttamente sul computer';
  @override
  String get install => 'Installazione';
  @override
  String get sandboxUsers => 'Utenti sandbox';
  @override
  String get storage => 'Archiviazione';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$it extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'Cerca nel log';
  @override
  String count({required Object n, required Object total}) => '${n} di ${total}';
  @override
  String get none => 'Nessuna corrispondenza';
  @override
  String get previous => 'Corrispondenza precedente';
  @override
  String get next => 'Corrispondenza successiva';
  @override
  String get close => 'Chiudi la barra di ricerca';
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

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$it extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Vengono eseguiti senza isolamento su questo Mac. Apri Isolamento per i dettagli.';
  @override
  String get other => 'Vengono eseguiti senza isolamento su questo computer. Apri Isolamento per i dettagli.';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$it extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get low => 'Affidabilità bassa';
  @override
  String get medium => 'Affidabilità media';
  @override
  String get high => 'Affidabilità alta';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$it extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Come viene stimato il tempo';
  @override
  String get recording => 'kinhin registra quanto durano i job terminati e i loro passaggi.';
  @override
  String get mean =>
      'Il tempo stimato usa la media dei campioni riusciti nel periodo considerato, raggruppati per runtime quando ce ne sono abbastanza, e sottrae il tempo già trascorso dai job in esecuzione.';
  @override
  String get slots =>
      'Ogni job in coda viene assegnato al prossimo slot per job libero del suo runtime. Ogni job e passaggio in esecuzione mostra il tempo rimanente rispetto alla sua durata abituale.';
  @override
  String get steps =>
      'Le stime dei passaggi si basano sui passaggi terminati con lo stesso nome, preferendo quelli del runtime del job.';
  @override
  String get excluded => 'I job non riusciti, annullati, saltati o andati in timeout non contano come campioni.';
  @override
  String get confidence => 'L’affidabilità riflette la dispersione e la freschezza dei campioni e i runtime coperti.';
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
  String get softnet => 'Le VM Tart si avviano dietro Softnet';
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
  String get summary =>
      'Un’attività viene eseguita su questo Mac in una sandbox con cartella Inizio e cartella temporanea proprie.';
  @override
  String get summaryMachine =>
      'Un’attività viene eseguita su questo computer in una sandbox con cartella Inizio e cartella temporanea proprie.';
  @override
  String get writes => 'La scrittura è limitata alle cartelle elencate';
  @override
  String get home => 'Non può leggere la tua cartella Inizio né altri volumi';
  @override
  String get network => 'Nessuna rete, a meno che non siano elencati degli host';
  @override
  String get kernel => 'Condivide il kernel del Mac: non è un confine di VM';
  @override
  String get kernelMachine => 'Condivide il kernel del computer: non è un confine di VM';
  @override
  String get simulator => 'Niente simulatore iOS né firma con il portachiavi di login';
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
  @override
  String get summary => 'Viene eseguita con il tuo utente e accesso completo.';
  @override
  String get xcode => 'Xcode, simulatori e Portachiavi funzionano come per te';
  @override
  String get files => 'Tutto ciò che esegue può leggere i tuoi file';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$it extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'L’immagine di base non deve essere vuota.';
  @override
  String get leadingDash => 'L’immagine di base non deve iniziare con “-”.';
  @override
  String get containsSpace => 'L’immagine di base non deve contenere spazi.';
  @override
  String get badDigest =>
      'L’immagine di base deve terminare con un digest sha256 di 64 caratteri esadecimali minuscoli (sha256:<hex>).';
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
  String takenName({required Object name}) => 'Esiste già un pool di nome “${name}”.';
  @override
  String get badCpus => 'Le CPU devono essere un numero intero, 1 o più.';
  @override
  String get badMemory => 'La memoria deve essere un numero intero di GB, 1 o più.';
  @override
  String get badMax => '«Massimo contemporanei» deve essere un numero intero, 1 o più.';
  @override
  String get badIdle => '«Minimo inattivi» deve essere un numero intero, 0 o più.';
  @override
  String idleOverMax({required Object n}) =>
      '«Minimo inattivi» deve essere al massimo pari a «Massimo contemporanei» (${n}).';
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
  @override
  String get consentOther =>
      'Le regole host eseguono il codice di questo repo direttamente su questo computer con i tuoi privilegi. Seleziona la casella per confermare, oppure scegli un altro runtime.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$it extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Finestra + barra dei menu';
  @override
  String get windowAndMenuBarMachine => 'Finestra + area di notifica';
  @override
  String get windowOnly => 'Solo finestra';
  @override
  String get menuBarOnly => 'Solo barra dei menu';
  @override
  String get menuBarOnlyMachine => 'Solo area di notifica';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$it extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Apre una finestra della flotta e mantiene il ○ nella barra dei menu.';
  @override
  String get windowAndMenuBarMachine => 'Apre una finestra della flotta e mantiene il ○ nell’area di notifica.';
  @override
  String get windowOnly =>
      'Un\'app normale: nessuna icona nella barra dei menu; chiudendo la finestra si esce da kinhin.';
  @override
  String get windowOnlyMachine =>
      'Un\'app normale: nessuna icona nell’area di notifica; chiudendo la finestra si esce da kinhin.';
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
  String notAddedMachine({required Object reason}) => 'Impossibile impostare l’apertura di kinhin al login: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossibile rimuovere kinhin dagli elementi di login: ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'kinhin si apre ancora al login: ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$it extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Rimuovere anche gli utenti sandbox?';
  @override
  String get message =>
      'L’ambito «Tutto» rimuove anche gli utenti sandbox di kinhin (_kinhinsb*) e le loro cartelle Inizio. Questa azione non può essere annullata.';
  @override
  String get confirm => 'Rimuovili';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$it extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get config => 'Configurazione e credenziali';
  @override
  String get daemon => 'Daemon';
  @override
  String get sandbox => 'Utenti sandbox';
  @override
  String get all => 'Tutto';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$it extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get config =>
      'Elimina il file di configurazione, tutti i token salvati, i log e lo stato locale. VM, immagini, cache dei toolchain e daemon vengono conservati.';
  @override
  String get configMachine =>
      'Elimina il file di configurazione, tutti i token salvati, i log e lo stato locale. Container, immagini, cache dei toolchain e daemon vengono conservati.';
  @override
  String get daemon =>
      'Arresta la flotta e rimuove il daemon in background. Tutto il resto viene conservato; `kinhin daemon install` lo reinstalla.';
  @override
  String get sandbox =>
      'Rimuove gli utenti sandbox di kinhin (_kinhinsb*) e le loro cartelle Inizio in /private/var/kinhin-sandbox. Tutto il resto viene conservato; `kinhin sandbox setup` li ricrea.';
  @override
  String get allMac =>
      'Un ripristino di fabbrica: configurazione, token, log, stato, il daemon, tutte le VM e le immagini, la cache dei toolchain e gli utenti sandbox di kinhin.';
  @override
  String get all => 'Un ripristino di fabbrica: configurazione, token, log, stato, il daemon e la cache dei toolchain.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$it extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Prepara questo Mac';
  @override
  String get computer => 'Prepara questo computer';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$it extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Scegli ogni forge che kinhin deve servire e incolla un token. Resta nel tuo Portachiavi.';
  @override
  String get computer =>
      'Scegli ogni forge che kinhin deve servire e incolla un token. Resta nell’archivio credenziali di questo computer.';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$it extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Attivarne uno per eseguire workflow Linux. Senza tart, basta questo.';
  @override
  String get computer => 'Attivalo per eseguire workflow Linux.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$it extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart non è installato, quindi ${runtime} è attivo per i job Linux. Si può cambiare qui sotto in qualsiasi momento.';
  @override
  String computer({required Object runtime}) =>
      '${runtime} è installato, quindi è attivo per i job Linux. Puoi cambiarlo in qualsiasi momento.';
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
  String get serving => 'Serve';
  @override
  String get runsOn => 'Eseguito su';
  @override
  String get image => 'Immagine';
  @override
  String get capacity => 'Capacità';
  @override
  String get needed => 'Ancora necessario';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$it extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'È abilitato un solo runtime, quindi non c\'è nulla da dividere. Abilitarne un altro nel passaggio precedente (Docker, container Apple o tart) per suddividere la capacità di questo Mac.';
  @override
  String get computer => 'È attivo un solo runtime, quindi non c’è nulla da suddividere.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$it extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Disattivato per impostazione predefinita: un file del repo sceglie cosa viene installato su questo Mac.';
  @override
  String get computer =>
      'Disattivato per impostazione predefinita: un file del repo sceglie cosa viene installato su questo computer.';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$it extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Controllo notturno delle dipendenze';
  @override
  String get purpose =>
      'Clona il repository, esegue npm audit e salva audit.json come artefatto. L’esecuzione non riesce se viene trovato un avviso di sicurezza del livello scelto o superiore, e questo genera un avviso.';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$it extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Branch inattivi';
  @override
  String get purpose =>
      'Elenca i branch di un repository senza commit nel numero di giorni indicato, in stale-branches.txt. Si limita a segnalare e non elimina nulla.';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$it extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Dipendenze obsolete';
  @override
  String get purpose =>
      'Installa le dipendenze npm di un repository e salva quelle obsolete in outdated.json. Non fallisce mai per pacchetti obsoleti, solo quando non funziona il controllo stesso.';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$it extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Disponibilità di un endpoint';
  @override
  String get purpose =>
      'Richiede un URL ogni 15 minuti e fallisce, generando un avviso, quando lo stato non è quello previsto o la richiesta va in timeout.';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$it extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Scadenza di un certificato';
  @override
  String get purpose => 'Avvisa prima che scada il certificato TLS di un host.';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$it extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Report da API';
  @override
  String get purpose => 'Recupera un report da un’API con un token conservato nel Portachiavi.';
  @override
  String get purposeOther => 'Recupera un report da un’API con un token conservato dal daemon.';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$it extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Mirror di un repository';
  @override
  String get purpose => 'Conserva ogni settimana un git bundle di un repository, copiato come artefatto.';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$it extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Revisione con IA';
  @override
  String get purpose =>
      'Compila il programma ai-review da un repository, chiede a un modello Ollama locale un verdetto sull’ultimo commit di un altro repository (decision.json) e scrive una revisione (review.md). Da eseguire a mano.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$it extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Repository (HTTPS)';
  @override
  String get level => 'Fallisci a partire da';
  @override
  String get staleDays => 'Inattivo dopo (giorni)';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => 'Stato previsto';
  @override
  String get host => 'Host';
  @override
  String get warnDays => 'Avvisa entro (giorni)';
  @override
  String get reportUrl => 'URL del report (HTTPS)';
  @override
  String get tokenItem => 'Elemento del Portachiavi per il token';
  @override
  String get tokenItemOther => 'Nome del segreto del token';
  @override
  String get program => 'Repository del programma (HTTPS)';
  @override
  String get programRef => 'Branch o tag del programma';
  @override
  String get ollama => 'Indirizzo di Ollama (loopback)';
  @override
  String get decisionModel => 'Modello per la decisione';
  @override
  String get reviewModel => 'Modello per la revisione';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$it extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => 'Moderato';
  @override
  String get high => 'Alto';
  @override
  String get critical => 'Critico';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$it extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Inserisci un URL di repository https://, ad esempio https://github.com/acme/web.git.';
  @override
  String get url => 'Inserisci un URL https:// senza spazi né sintassi di shell.';
  @override
  String days({required Object max}) => 'Inserisci un numero intero di giorni, da 1 a ${max}.';
  @override
  String get status => 'Inserisci un codice di stato HTTP, ad esempio 200.';
  @override
  String get host => 'Inserisci un nome host, ad esempio example.com.';
  @override
  String get item => 'Usa solo lettere, cifre, . _ + : e -.';
  @override
  String get ref => 'Inserisci un nome senza spazi che non inizi con un trattino.';
  @override
  String get ollama => 'Inserisci 127.0.0.1 o localhost con una porta, come 127.0.0.1:11434.';
  @override
  String get model => 'Usa solo lettere, cifre, . _ + : e -.';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$it extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => 'La domenica alle ${time}';
  @override
  String monday({required Object time}) => 'Il lunedì alle ${time}';
  @override
  String tuesday({required Object time}) => 'Il martedì alle ${time}';
  @override
  String wednesday({required Object time}) => 'Il mercoledì alle ${time}';
  @override
  String thursday({required Object time}) => 'Il giovedì alle ${time}';
  @override
  String friday({required Object time}) => 'Il venerdì alle ${time}';
  @override
  String saturday({required Object time}) => 'Il sabato alle ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$it extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Interrompere la verifica?';
  @override
  String get message =>
      'Chiudendo il modulo la verifica si interrompe. È un’esecuzione reale, quindi ciò che ha fatto finora resta fatto.';
  @override
  String get confirm => 'Interrompi e chiudi';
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
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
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
  String get file => 'Scegli un file…';
  @override
  String get folder => 'Scegli una cartella…';
  @override
  String get needsNewer => 'Per leggere un file o una cartella serve un daemon più recente. Compila tu l’attività.';
  @override
  String get help =>
      'kinhin legge i manifest della cartella, oppure lo shebang e i comandi dello script, e compila l’attività. Una VM del runner non vede alcuna cartella di questo Mac, quindi lo script viene copiato nell’attività.';
  @override
  String get helpOther =>
      'kinhin legge i manifest della cartella, oppure lo shebang e i comandi dello script, e compila l’attività. Un runner non vede alcuna cartella di questo computer, quindi lo script viene copiato nell’attività.';
  @override
  String get reading => 'Lettura dell’origine…';
  @override
  String get language => 'Linguaggio';
  @override
  String get detected => 'rilevato';
  @override
  String called({required Object command}) => 'lo script chiama ${command}';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'Nessuno strumento rilevato; il comando qui sotto è un punto di partenza.';
  @override
  String replaced({required Object fields}) => 'L’origine ha sostituito ciò che avevi impostato: ${fields}.';
  @override
  String get putBack => 'Ripristina i miei valori';
  @override
  late final _Translations$tasks$form$source$warnings$it warnings = _Translations$tasks$form$source$warnings$it._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$it extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Inserisci un nome.';
  @override
  String get noCommand => 'Inserisci un comando o uno script.';
  @override
  String get noInterval => 'Inserisci un numero e un’unità, come 30m o 6h.';
  @override
  String get envWithoutName => 'Ogni variabile d’ambiente deve avere un nome.';
  @override
  String get secretWithoutName => 'Ogni segreto deve avere un nome.';
  @override
  String get noConsent => 'Conferma che questa attività non è isolata.';
  @override
  String get changed =>
      'Questa attività è cambiata in config.yaml mentre il modulo era aperto. Salva di nuovo per sostituirla con ciò che c’è qui, o annulla per conservarla.';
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
  @override
  String get noteMachine =>
      'Disattivato per impostazione predefinita: un file del repo sceglie cosa viene installato su questo computer.';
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

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$it extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Mostra nel Finder al termine';
  @override
  String get other => 'Apri la cartella al termine';
}

// Path: tools.video.show
class _Translations$tools$video$show$it extends Translations$tools$video$show$en {
  _Translations$tools$video$show$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Mostra nel Finder';
  @override
  String get other => 'Apri cartella';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$it extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand =>
      'Nella cartella non è stato trovato alcun comando di build o di test; modifica il comando prima di aggiungere l’attività.';
  @override
  String unknownTools({required Object names}) =>
      'Non sono nel catalogo, quindi nessuna attività può installarli: ${names}';
  @override
  String get noRemote =>
      'Una VM del runner non vede alcuna cartella di questo Mac, quindi questa attività viene eseguita qui senza isolamento. Aggiungi un remote git alla cartella per eseguirla in una VM del runner.';
  @override
  String get noRemoteOther =>
      'Un container Docker non vede alcuna cartella di questo computer, quindi questa attività viene eseguita qui senza isolamento. Aggiungi un remote git alla cartella per eseguirla in un container Docker.';
  @override
  String get nothingDetected =>
      'Nel file non è stato rilevato alcun linguaggio o strumento; modifica il comando prima di aggiungere l’attività.';
  @override
  String notAShellScript({required Object language}) =>
      'Il file è in ${language}, ma un’attività viene letta da una shell; modifica il comando in modo che chiami il programma per ${language}.';
  @override
  String get configUnreadable =>
      'kinhin non è riuscito a leggere config.yaml, quindi non sa che cosa contiene l’immagine. La verifica mostra quali strumenti mancano.';
  @override
  String environmentVariables({required Object names}) =>
      'Il comando usa variabili d’ambiente (${names}). Una VM del runner non eredita l’ambiente di questo Mac: inserisci i valori non sensibili in env: e i segreti in secrets:, letti come \$KINHIN_SECRETS_DIR/NAME oppure, con env: true, come \$NAME.';
  @override
  String environmentVariablesOther({required Object names}) =>
      'Il comando usa variabili d’ambiente (${names}). Un container Docker non eredita l’ambiente di questo computer: inserisci i valori non sensibili in env: e i segreti in secrets:, letti come \$KINHIN_SECRETS_DIR/NAME oppure, con env: true, come \$NAME.';
  @override
  String xcodeImage({required Object image}) =>
      'Serve Xcode completo: prepara l’immagine da una base che lo include, come ${image}.';
  @override
  String xcodeBaseImage({required Object image}) =>
      'Serve Xcode completo, che non si può installare come toolchain: imposta base_image: (o `image prepare --source`) su un’immagine che lo include, come ${image}';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'Serve Xcode completo (versione fissata: Xcode ${version}), che non si può installare come toolchain: imposta base_image: (o `image prepare --source`) su un’immagine che lo include, come ${image}';
  @override
  String get xcodeNeedsMac =>
      'Serve Xcode, che funziona solo su un Mac, quindi l’attività non può funzionare su questo computer.';
  @override
  String get hiddenCredential =>
      'Lo script contiene qualcosa che sembra una credenziale, nascosta qui. Salvala come segreto dell’attività e metti il suo nome nel comando.';
}
