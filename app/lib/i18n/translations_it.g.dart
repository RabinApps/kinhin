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
  late final _Translations$isolation$it isolation = _Translations$isolation$it._(_root);
  @override
  late final _Translations$toolchains$it toolchains = _Translations$toolchains$it._(_root);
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
  String get copied => 'Copiato';
  @override
  String copyNamed({required Object name}) => 'Copia ${name}';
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
