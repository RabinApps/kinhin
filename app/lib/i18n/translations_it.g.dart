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
  late final _Translations$pipeline$it pipeline = _Translations$pipeline$it._(_root);
  @override
  late final _Translations$tools$it tools = _Translations$tools$it._(_root);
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
  @override
  String get daemonBadge => 'daemon in background';
  @override
  late final _Translations$fleet$eta$it eta = _Translations$fleet$eta$it._(_root);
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
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'Il daemon in background esegue la versione ${daemon}, questa app è la ${app}.';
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
