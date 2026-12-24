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
class TranslationsDe extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsDe({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.de,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <de>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsDe _root = this; // ignore: unused_field

  @override
  TranslationsDe $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsDe(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$de sections = _Translations$sections$de._(_root);
  @override
  late final _Translations$shell$de shell = _Translations$shell$de._(_root);
  @override
  late final _Translations$common$de common = _Translations$common$de._(_root);
  @override
  late final _Translations$runtimes$de runtimes = _Translations$runtimes$de._(_root);
  @override
  late final _Translations$phases$de phases = _Translations$phases$de._(_root);
  @override
  late final _Translations$jobs$de jobs = _Translations$jobs$de._(_root);
  @override
  late final _Translations$fleet$de fleet = _Translations$fleet$de._(_root);
  @override
  late final _Translations$settings$de settings = _Translations$settings$de._(_root);
}

// Path: sections
class _Translations$sections$de extends Translations$sections$en {
  _Translations$sections$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'Flotte';
  @override
  String get tasks => 'Aufgaben';
  @override
  String get runtimes => 'Runtimes';
  @override
  String get accounts => 'Accounts';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get isolation => 'Isolation';
  @override
  String get settings => 'Einstellungen';
}

// Path: shell
class _Translations$shell$de extends Translations$shell$en {
  _Translations$shell$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String notResponding({required Object reason}) => 'Flotte antwortet nicht – ${reason}';
}

// Path: common
class _Translations$common$de extends Translations$common$en {
  _Translations$common$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'Abbrechen';
  @override
  String get ok => 'OK';
  @override
  String get dismiss => 'Verwerfen';
  @override
  String get delete => 'Löschen';
  @override
  String get save => 'Sichern';
  @override
  String get back => 'Zurück';
  @override
  String get close => 'Schließen';
  @override
  String get copy => 'Kopieren';
  @override
  String get add => 'Hinzufügen';
  @override
  String get remove => 'Entfernen';
  @override
  String get edit => 'Bearbeiten';
  @override
  String get retry => 'Erneut versuchen';
  @override
  String get refresh => 'Aktualisieren';
  @override
  String get apply => 'Anwenden';
  @override
  String get revert => 'Zurücksetzen';
  @override
  String get showValue => 'Wert einblenden';
  @override
  String get hideValue => 'Wert ausblenden';
}

// Path: runtimes
class _Translations$runtimes$de extends Translations$runtimes$en {
  _Translations$runtimes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'Host';
}

// Path: phases
class _Translations$phases$de extends Translations$phases$en {
  _Translations$phases$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get failed => 'fehlgeschlagen';
}

// Path: jobs
class _Translations$jobs$de extends Translations$jobs$en {
  _Translations$jobs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Fertig.';
  @override
  String get cancelled => 'Abgebrochen.';
}

// Path: fleet
class _Translations$fleet$de extends Translations$fleet$en {
  _Translations$fleet$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$de state = _Translations$fleet$state$de._(_root);
  @override
  late final _Translations$fleet$actions$de actions = _Translations$fleet$actions$de._(_root);
  @override
  late final _Translations$fleet$actionFailed$de actionFailed = _Translations$fleet$actionFailed$de._(_root);
  @override
  late final _Translations$fleet$notes$de notes = _Translations$fleet$notes$de._(_root);
  @override
  late final _Translations$fleet$deleteInstance$de deleteInstance = _Translations$fleet$deleteInstance$de._(_root);
  @override
  late final _Translations$fleet$summary$de summary = _Translations$fleet$summary$de._(_root);
  @override
  late final _Translations$fleet$lane$de lane = _Translations$fleet$lane$de._(_root);
  @override
  late final _Translations$fleet$jobs$de jobs = _Translations$fleet$jobs$de._(_root);
  @override
  late final _Translations$fleet$queue$de queue = _Translations$fleet$queue$de._(_root);
}

// Path: settings
class _Translations$settings$de extends Translations$settings$en {
  _Translations$settings$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'Nicht gespeichert – ${reason}';
  @override
  String get notApplied => 'Konfigurationsänderung nicht angewendet';
  @override
  late final _Translations$settings$language$de language = _Translations$settings$language$de._(_root);
  @override
  late final _Translations$settings$launch$de launch = _Translations$settings$launch$de._(_root);
  @override
  late final _Translations$settings$commandLine$de commandLine = _Translations$settings$commandLine$de._(_root);
  @override
  late final _Translations$settings$files$de files = _Translations$settings$files$de._(_root);
  @override
  late final _Translations$settings$telemetry$de telemetry = _Translations$settings$telemetry$de._(_root);
  @override
  late final _Translations$settings$webhook$de webhook = _Translations$settings$webhook$de._(_root);
  @override
  late final _Translations$settings$daemon$de daemon = _Translations$settings$daemon$de._(_root);
  @override
  late final _Translations$settings$sandbox$de sandbox = _Translations$settings$sandbox$de._(_root);
  @override
  late final _Translations$settings$reset$de reset = _Translations$settings$reset$de._(_root);
  @override
  late final _Translations$settings$feedback$de feedback = _Translations$settings$feedback$de._(_root);
  @override
  late final _Translations$settings$support$de support = _Translations$settings$support$de._(_root);
}

// Path: fleet.state
class _Translations$fleet$state$de extends Translations$fleet$state$en {
  _Translations$fleet$state$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Wird geprüft…';
  @override
  String get running => 'Läuft';
  @override
  String get starting => 'Wird gestartet…';
  @override
  String get stopping => 'Wird gestoppt…';
}

// Path: fleet.actions
class _Translations$fleet$actions$de extends Translations$fleet$actions$en {
  _Translations$fleet$actions$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Starten';
  @override
  String get stop => 'Stoppen';
  @override
  String get pause => 'Pause';
  @override
  String get resume => 'Fortsetzen';
  @override
  String get runNext => 'Als Nächstes';
  @override
  String get clearNext => 'Zurücksetzen';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$de extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Flotte konnte nicht gestartet werden';
  @override
  String get stop => 'Flotte konnte nicht gestoppt werden';
  @override
  String get pause => 'Flotte konnte nicht pausiert werden';
  @override
  String get resume => 'Flotte konnte nicht fortgesetzt werden';
  @override
  String deleteInstance({required Object id}) => '${id} konnte nicht gelöscht werden';
}

// Path: fleet.notes
class _Translations$fleet$notes$de extends Translations$fleet$notes$en {
  _Translations$fleet$notes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Flotte wird geprüft…';
  @override
  String unreachable({required Object reason}) => 'Flotte antwortet nicht – ${reason}';
  @override
  String get autoResume => 'Auto-Resume ist an – die Flotte gibt sich selbst frei, sobald die Warteschlange leer ist.';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$de extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => '${id} löschen?';
  @override
  String get message => 'Dadurch wird die VM gestoppt und entfernt. Jeder darauf laufende Job wird abgebrochen.';
}

// Path: fleet.summary
class _Translations$fleet$summary$de extends Translations$fleet$summary$en {
  _Translations$fleet$summary$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
}

// Path: fleet.lane
class _Translations$fleet$lane$de extends Translations$fleet$lane$en {
  _Translations$fleet$lane$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'inaktiv';
  @override
  String instances({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(n, one: '${n} Instanz', other: '${n} Instanzen');
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
        n,
        one: '${n} Instanz · Limit ${cap}',
        other: '${n} Instanzen · Limit ${cap}',
      );
  @override
  String pool({required Object name}) => 'Pool ${name}';
}

// Path: fleet.jobs
class _Translations$fleet$jobs$de extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aktuelle Jobs';
  @override
  String get none => 'Keine laufenden Jobs.';
}

// Path: fleet.queue
class _Translations$fleet$queue$de extends Translations$fleet$queue$en {
  _Translations$fleet$queue$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Wartende Arbeit';
  @override
  String get empty => 'Älteste zuerst';
  @override
  String total({required Object total}) => 'Älteste zuerst · ${total} wartend';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'Älteste zuerst · ${pinned} vorgemerkt · ${total} wartend';
  @override
  String get next => 'Als Nächstes';
}

// Path: settings.language
class _Translations$settings$language$de extends Translations$settings$language$en {
  _Translations$settings$language$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sprache';
}

// Path: settings.launch
class _Translations$settings$launch$de extends Translations$settings$launch$en {
  _Translations$settings$launch$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Start';
  @override
  String get startFleet => 'Flotte bei der Anmeldung starten';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$de extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Befehlszeilenwerkzeug';
  @override
  String get subtitle => '`kinhin` im Terminal verwenden.';
  @override
  String get installed => 'Installiert';
  @override
  String get otherCopy => 'Verweist auf eine andere Kopie von kinhin';
  @override
  String get foreign => 'Ein anderes kinhin ist bereits installiert';
  @override
  String get notInstalled => 'Nicht installiert';
  @override
  String foreignFrom({required Object path, required Object source}) =>
      '${path} (${source}). kinhin lässt es unverändert.';
  @override
  String foreignAt({required Object path}) => '${path}. kinhin lässt es unverändert.';
  @override
  String linksInto({required Object folder}) => 'Verknüpft den Befehl in ${folder}.';
  @override
  String get noFolder => 'Kein beschreibbarer Ordner: /opt/homebrew/bin, /usr/local/bin oder ~/.local/bin.';
  @override
  String get notBundled => 'In der installierten kinhin.app verfügbar.';
  @override
  String get needsMove => 'Bewege kinhin zuerst in den Ordner „Programme“.';
  @override
  String get install => 'Befehlszeilenwerkzeug installieren';
  @override
  String get useThisCopy => 'Diese Kopie verwenden';
  @override
  String get pathHint => 'Falls Terminal kinhin nicht findet, füge ~/.local/bin zu deinem PATH hinzu.';
}

// Path: settings.files
class _Translations$settings$files$de extends Translations$settings$files$en {
  _Translations$settings$files$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dateien';
  @override
  String get openConfig => 'Konfigurationsdatei öffnen';
  @override
  String get openLogs => 'Logs-Ordner öffnen';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$de extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Telemetrie';
  @override
  String get send => 'Telemetrie senden';
  @override
  String on({required Object signals}) => 'Die Telemetrie ist an und exportiert ${signals}.';
  @override
  String get notRunning =>
      'Die Telemetrie ist in config.yaml aktiviert, läuft aber nicht. Möglicherweise ist OTEL_SDK_DISABLED gesetzt oder die Exporter konnten nicht starten; siehe die Logs.';
  @override
  String get waiting => 'Die Telemetrie ist in config.yaml aktiviert und startet mit der Flotte.';
  @override
  String get off => 'Die Telemetrie ist aus.';
  @override
  String unreachable({required Object reason}) =>
      'Der Telemetriestatus des Daemons konnte nicht gelesen werden: ${reason}';
  @override
  String get exportedBy => 'Wird vom Daemon exportiert.';
  @override
  String get prometheusAddress => 'Prometheus-Adresse';
  @override
  String get noProblems => 'Keine Exportprobleme gemeldet.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'Exportproblem ${when} (bisher ${count}): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'Letztes Exportproblem ${when} (bisher ${count}): ${message}';
  @override
  String get turnedOn => 'Telemetrie in config.yaml eingeschaltet.';
  @override
  String get turnedOff => 'Telemetrie in config.yaml ausgeschaltet.';
  @override
  String get addressSaved => 'Prometheus-Adresse in config.yaml gespeichert.';
  @override
  String get addressRemoved => 'Prometheus-Endpunkt aus config.yaml entfernt.';
  @override
  String get hint =>
      'Collector-Adresse, Signale und alles Weitere werden in config.yaml festgelegt. Zugangsdaten für den Collector gehören in die Umgebungsvariable OTEL_EXPORTER_OTLP_HEADERS, nie in die Datei.';
}

// Path: settings.webhook
class _Translations$settings$webhook$de extends Translations$settings$webhook$en {
  _Translations$settings$webhook$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Name';
  @override
  String get defaultSeverity => 'Standard';
}

// Path: settings.daemon
class _Translations$settings$daemon$de extends Translations$settings$daemon$en {
  _Translations$settings$daemon$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Daemon-Modus';
  @override
  String get subtitleMac =>
      'Die Flotte läuft in einem LaunchAgent im Hintergrund, der nach dem Beenden von kinhin weiterläuft.';
  @override
  String get installed => 'Installiert';
  @override
  String get running => 'Läuft';
  @override
  String get serving => 'Bedient die Flotte';
  @override
  String get notServing => 'Wird nicht bedient';
  @override
  String get restart => 'Daemon neu starten';
  @override
  String get install => 'Daemon installieren…';
  @override
  String get uninstall => 'Daemon deinstallieren…';
  @override
  String get restarting => 'Daemon wird neu gestartet …';
  @override
  String get installing => 'Daemon wird installiert…';
  @override
  String get uninstalling => 'Daemon wird deinstalliert…';
  @override
  String get uninstallHint =>
      'Die Deinstallation hält die Flotte an. kinhin installiert den Daemon beim nächsten Öffnen erneut.';
  @override
  String get confirmTitle => 'Daemon deinstallieren?';
  @override
  String get confirmMessage =>
      'Die Flotte wird angehalten, ihre VMs werden gelöscht und laufende Jobs abgebrochen. kinhin installiert den Daemon beim nächsten Öffnen erneut.';
  @override
  String get confirm => 'Deinstallieren';
  @override
  String get binaryMissing =>
      'der Daemon-LaunchAgent ist installiert, aber seine Binärdatei fehlt – führe `kinhin daemon uninstall` aus, um ihn zu entfernen';
  @override
  String mismatch({required Object daemon, required Object app}) =>
      'Der Hintergrunddienst läuft mit ${daemon}, diese App ist ${app}.';
  @override
  String olderBuild({required Object app}) =>
      'Der Hintergrunddienst läuft mit einem älteren Build als diese App (${app}).';
  @override
  String get useThisCopy => 'Kopie dieser App verwenden';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$de extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get users => 'Sandbox-Benutzer';
  @override
  String get ready => 'Installiert';
  @override
  String get notInstalled => 'Nicht installiert';
  @override
  String get needsAttention => 'Erfordert Aufmerksamkeit';
  @override
  String get missing =>
      'Die Sandbox-Benutzer sind nicht installiert. Strikte Sandbox-Aufgaben werden bis dahin abgelehnt.';
  @override
  String get broken =>
      'Die Sandbox-Benutzer sind nicht bereit. Strikte Sandbox-Aufgaben werden möglicherweise abgelehnt.';
  @override
  String get installWith => 'Installiere die Sandbox-Benutzer und ihre Tools im Terminal (ein Befehl):';
  @override
  String get repairWith => 'Repariere sie im Terminal (ein Befehl):';
  @override
  String get copyCommand => 'Befehl kopieren';
}

// Path: settings.reset
class _Translations$settings$reset$de extends Translations$settings$reset$en {
  _Translations$settings$reset$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Zurücksetzen';
  @override
  String get action => 'kinhin zurücksetzen…';
  @override
  String get preparing => 'Zurücksetzen wird vorbereitet…';
  @override
  String get scopeTitle => 'kinhin zurücksetzen';
  @override
  String get scopeMessage =>
      'Wähle, was gelöscht werden soll. Der nächste Bildschirm listet genau auf, was gelöscht wird – das kann nicht rückgängig gemacht werden.';
  @override
  String get next => 'Fortfahren';
  @override
  String planTitle({required Object scope}) => 'kinhin zurücksetzen – ${scope}?';
  @override
  String get wordTitle => 'Zur Bestätigung „reset“ eingeben';
  @override
  String get wordMessage =>
      'kinhin löscht alles oben Aufgeführte dauerhaft. Es gibt kein Rückgängig, und nichts bleibt erhalten.';
  @override
  String wordHint({required Object word}) => '${word} eingeben';
  @override
  String get erase => 'Löschen';
  @override
  late final _Translations$settings$reset$scopes$de scopes = _Translations$settings$reset$scopes$de._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$de extends Translations$settings$feedback$en {
  _Translations$settings$feedback$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Feedback';
}

// Path: settings.support
class _Translations$settings$support$de extends Translations$settings$support$en {
  _Translations$settings$support$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin unterstützen';
  @override
  String get open => 'kinhin unterstützen…';
  @override
  String get message =>
      'kinhin ist kostenlos und wird von einem einzelnen Entwickler gebaut. Spenden und Sponsoren halten es am Laufen.';
  @override
  String get wantLogo => 'Dein Logo hier?';
  @override
  String get becomeSponsor => 'Sponsor werden';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$de extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Sandbox-Benutzer';
}
