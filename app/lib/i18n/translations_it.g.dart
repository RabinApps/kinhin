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
  late final _Translations$jobs$it jobs = _Translations$jobs$it._(_root);
  @override
  late final _Translations$diagnostics$it diagnostics = _Translations$diagnostics$it._(_root);
  @override
  late final _Translations$fleet$it fleet = _Translations$fleet$it._(_root);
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

// Path: jobs
class _Translations$jobs$it extends Translations$jobs$en {
  _Translations$jobs$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Fatto.';
  @override
  String get cancelled => 'Annullato.';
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
  @override
  late final _Translations$diagnostics$workflow$it workflow = _Translations$diagnostics$workflow$it._(_root);
  @override
  late final _Translations$diagnostics$video$it video = _Translations$diagnostics$video$it._(_root);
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

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$it extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'Job';
  @override
  String get allJobs => 'Tutti i job';
  @override
  String get run => 'Esegui workflow';
  @override
  String get runAgain => 'Esegui di nuovo';
  @override
  String get done => 'Fine';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$it extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Scegli repository…';
  @override
  String get changeRepository => 'Cambia repository…';
  @override
  String get pick => 'Scegliere il repository la cui cartella .kinhin/videos/ contiene i video.';
  @override
  String get videos => 'Video';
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
  String get showMac => 'Mostra nel Finder';
  @override
  String get searchMusic => 'Cerca musica gratuita (CC0 e pubblico dominio)';
  @override
  String get search => 'Cerca';
  @override
  String get add => 'Aggiungi al video';
  @override
  String added({required Object title, required Object video}) => 'Aggiunto “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object snippet}) =>
      'Salvato “${title}”. Aggiungere questo alla configurazione del video:\n${snippet}';
  @override
  String get licenses =>
      'Le licenze sono quelle dichiarate dalla fonte. L\'uso di un brano è responsabilità dell\'utente.';
  @override
  String get hint =>
      'Le build vengono eseguite in un container (container Apple o Docker); la prima build scarica l\'immagine video.';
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
}

// Path: fleet.notes
class _Translations$fleet$notes$it extends Translations$fleet$notes$en {
  _Translations$fleet$notes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Verifica della flotta…';
  @override
  String unreachable({required Object reason}) => 'La flotta non risponde — ${reason}';
  @override
  String get autoResume => 'La ripresa automatica è attiva: la flotta si rilascia da sola quando la coda è vuota.';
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
}
