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
  late final _Translations$fleet$it fleet = _Translations$fleet$it._(_root);
  @override
  late final _Translations$runtimesPage$it runtimesPage = _Translations$runtimesPage$it._(_root);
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
  String defaultNamed({required Object name}) => 'Pool predefinito ${name}';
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
