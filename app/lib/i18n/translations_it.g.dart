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
  late final _Translations$tasks$it tasks = _Translations$tasks$it._(_root);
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
  late final _Translations$tasks$tiles$it tiles = _Translations$tasks$tiles$it._(_root);
  @override
  late final _Translations$tasks$list$it list = _Translations$tasks$list$it._(_root);
  @override
  String get back => '‹ Tutte le attività';
  @override
  String get runNow => 'Esegui ora';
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
