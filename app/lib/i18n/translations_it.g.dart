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
  late final _Translations$settings$it settings = _Translations$settings$it._(_root);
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
  String get startFleet => 'Avvia la flotta all’accesso';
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

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$it extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$it._(TranslationsIt root) : this._root = root, super.internal(root);

  final TranslationsIt _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Utenti sandbox';
}
