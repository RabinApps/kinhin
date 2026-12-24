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
  late final _Translations$pipeline$de pipeline = _Translations$pipeline$de._(_root);
  @override
  late final _Translations$tools$de tools = _Translations$tools$de._(_root);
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
  @override
  String get daemonBadge => 'Hintergrund-Daemon';
  @override
  late final _Translations$fleet$eta$de eta = _Translations$fleet$eta$de._(_root);
}

// Path: pipeline
class _Translations$pipeline$de extends Translations$pipeline$en {
  _Translations$pipeline$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  late final _Translations$pipeline$states$de states = _Translations$pipeline$states$de._(_root);
  @override
  String get thisVm => 'diese VM';
  @override
  String get loading => 'Wird geladen…';
  @override
  String get none => 'Auf dieser VM läuft kein Job.';
  @override
  String get ended => 'Dieser Job ist beendet; es wird sein letzter bekannter Zustand angezeigt.';
  @override
  String jobsOnly({required Object forge}) => '${forge} meldet Jobs, keine einzelnen Schritte.';
  @override
  String get wholeJob => 'Ausgabe des gesamten Jobs';
  @override
  String get loadingOutput => 'Ausgabe wird geladen…';
  @override
  String get notStarted => 'Noch nicht gestartet.';
  @override
  String noJobOutput({required Object forge}) => '${forge} hat (noch) keine Ausgabe für diesen Job.';
  @override
  String noStepOutput({required Object forge}) => '${forge} hat (noch) keine Ausgabe für diesen Schritt.';
  @override
  String get noOutput => 'Noch keine Ausgabe.';
  @override
  String get truncated => 'Es wird nur die neueste Ausgabe angezeigt.';
  @override
  String get allJobs => 'Alle Jobs';
  @override
  String get openInBrowser => 'Im Browser öffnen';
}

// Path: tools
class _Translations$tools$de extends Translations$tools$en {
  _Translations$tools$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$de workflow = _Translations$tools$workflow$de._(_root);
  @override
  late final _Translations$tools$video$de video = _Translations$tools$video$de._(_root);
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
  @override
  String get pipeline => 'Pipeline';
  @override
  String get viewJob => 'Job ansehen';
  @override
  String get requeue => 'Neu einreihen';
  @override
  String get skip => 'Überspringen';
  @override
  String get moveUp => 'Nach oben';
  @override
  String get moveDown => 'Nach unten';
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
  @override
  String get requeue => 'Wartende Jobs konnten nicht erneut eingereiht werden';
  @override
  String get skip => 'Wartende Jobs konnten nicht übersprungen werden';
}

// Path: fleet.notes
class _Translations$fleet$notes$de extends Translations$fleet$notes$en {
  _Translations$fleet$notes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Flotte wird geprüft…';
  @override
  String get autoResume => 'Auto-Resume ist an – die Flotte gibt sich selbst frei, sobald die Warteschlange leer ist.';
  @override
  String get startDaemon =>
      'Diese Version von kinhin kann den Hintergrund-Daemon nicht installieren. Starte ihn mit `kinhin daemon` im Terminal.';
  @override
  String configProblem({required Object reason}) =>
      'Deine Konfigurationsänderung wurde gespeichert, konnte aber nicht angewendet werden: ${reason}. Die Flotte verwendet weiterhin die vorherige Konfiguration.';
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'Der Hintergrunddienst läuft mit ${daemon}, diese App ist ${app}.';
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
  @override
  String get noForges => 'Keine Forges verbunden – die Warteschlange bleibt immer leer.';
  @override
  String get pinnedNote =>
      'Vorgemerkte Jobs haben Vorrang beim nächsten freien VM-Platz, wenn ihre Runtime einen aufnehmen kann. Welchen Job ein Runner nimmt, entscheidet weiterhin das Forge.';
  @override
  String get dragNote =>
      'Vorgemerkte Jobs ziehen, um festzulegen, welche Runtime Vorrang beim nächsten freien VM-Platz hat. Welchen Job ein Runner nimmt, entscheidet weiterhin das Forge.';
}

// Path: fleet.eta
class _Translations$fleet$eta$de extends Translations$fleet$eta$en {
  _Translations$fleet$eta$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'Aus';
}

// Path: pipeline.states
class _Translations$pipeline$states$de extends Translations$pipeline$states$en {
  _Translations$pipeline$states$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'Läuft';
  @override
  String get cancelled => 'Abgebrochen';
}

// Path: tools.workflow
class _Translations$tools$workflow$de extends Translations$tools$workflow$en {
  _Translations$tools$workflow$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'Workflow-Datei wählen…';
  @override
  String get job => 'Job';
  @override
  String get jobLabel => 'Workflow-Job';
  @override
  String get allJobs => 'Alle Jobs';
  @override
  String get noJobs => 'Keine Jobs zum Ausführen';
  @override
  String get run => 'Workflow ausführen';
  @override
  String get runAgain => 'Erneut ausführen';
  @override
  String get done => 'Fertig';
  @override
  String get running => 'läuft';
  @override
  String partial({required Object n}) => 'teilweise – ${n} als nicht unterstützt übersprungen';
  @override
  String failedJobs({required Object n}) => '${n} fehlgeschlagen';
}

// Path: tools.video
class _Translations$tools$video$de extends Translations$tools$video$en {
  _Translations$tools$video$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Repository wählen…';
  @override
  String get changeRepository => 'Repository ändern…';
  @override
  String get repositoryHint => 'Wähle das Repository, dessen Ordner .kinhin/videos/ deine Videos enthält.';
  @override
  String get video => 'Video';
  @override
  String get none => 'Noch keine Videos hier. Erstelle unten eines.';
  @override
  String get newName => 'Name des neuen Videos (Standard: launch)';
  @override
  String get create => 'Neues Video';
  @override
  String get fast => 'Schnellvorschau';
  @override
  String get build => 'Bauen';
  @override
  String get imageNote =>
      'Builds laufen in einem Container (Apple-Container oder Docker); der erste Build lädt das Video-Image herunter.';
  @override
  String get searchHint => 'Freie Musik suchen (CC0 und gemeinfrei)';
  @override
  String get search => 'Suchen';
  @override
  String get addToVideo => 'Zum Video hinzufügen';
  @override
  String added({required Object title, required Object video}) => '„${title}“ zu ${video} hinzugefügt.';
  @override
  String saved({required Object title, required Object lines}) =>
      '„${title}“ gesichert. Füge dies zur Konfiguration des Videos hinzu:\n${lines}';
  @override
  String get license =>
      'Lizenzen entsprechen den Angaben der Quelle. Du bist selbst dafür verantwortlich, wie du einen Titel verwendest.';
}
