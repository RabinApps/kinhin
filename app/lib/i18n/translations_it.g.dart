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
  late final _Translations$accounts$it accounts = _Translations$accounts$it._(_root);
  @override
  late final _Translations$fleet$it fleet = _Translations$fleet$it._(_root);
  @override
  late final _Translations$setup$it setup = _Translations$setup$it._(_root);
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
  String get pastePersonal => 'Incolla un token di accesso personale';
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
