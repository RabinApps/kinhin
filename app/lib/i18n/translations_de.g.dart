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
  late final _Translations$tasks$de tasks = _Translations$tasks$de._(_root);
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

// Path: tasks
class _Translations$tasks$de extends Translations$tasks$en {
  _Translations$tasks$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Cron-Jobs und einmalige Aufgaben, jede läuft für sich.';
  @override
  String get newTask => 'Neue Aufgabe…';
  @override
  String get stopped =>
      'Der kinhin-Daemon läuft nicht, daher startet keine geplante Aufgabe. Verpasste Läufe folgen beim Zurückkehren der Einstellung „Verpasst“ jeder Aufgabe.';
  @override
  String get openDaemonSettings => 'Daemon-Einstellungen öffnen';
  @override
  String get readOnly => 'Aufgaben sind schreibgeschützt, bis der Daemon wieder läuft.';
  @override
  String get openConfig => 'config.yaml öffnen';
  @override
  late final _Translations$tasks$empty$de empty = _Translations$tasks$empty$de._(_root);
  @override
  String caughtUp({required Object name}) => 'Ein geplanter Lauf wurde verpasst. ${name} lief einmal, um aufzuholen.';
  @override
  String missedRun({required Object name}) => '${name} hat einen geplanten Lauf verpasst, während kinhin nicht lief.';
  @override
  String get seeRun => 'Lauf ansehen';
  @override
  late final _Translations$tasks$tiles$de tiles = _Translations$tasks$tiles$de._(_root);
  @override
  late final _Translations$tasks$list$de list = _Translations$tasks$list$de._(_root);
  @override
  String get back => '‹ Alle Aufgaben';
  @override
  String get runNow => 'Jetzt ausführen';
  @override
  String get edit => 'Bearbeiten …';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · nächster Lauf ${time}';
  @override
  late final _Translations$tasks$places$de places = _Translations$tasks$places$de._(_root);
  @override
  late final _Translations$tasks$states$de states = _Translations$tasks$states$de._(_root);
  @override
  late final _Translations$tasks$triggers$de triggers = _Translations$tasks$triggers$de._(_root);
  @override
  late final _Translations$tasks$reasons$de reasons = _Translations$tasks$reasons$de._(_root);
  @override
  late final _Translations$tasks$schedule$de schedule = _Translations$tasks$schedule$de._(_root);
  @override
  late final _Translations$tasks$overlap$de overlap = _Translations$tasks$overlap$de._(_root);
  @override
  late final _Translations$tasks$whenMissed$de whenMissed = _Translations$tasks$whenMissed$de._(_root);
  @override
  late final _Translations$tasks$check$de check = _Translations$tasks$check$de._(_root);
  @override
  late final _Translations$tasks$history$de history = _Translations$tasks$history$de._(_root);
  @override
  late final _Translations$tasks$log$de log = _Translations$tasks$log$de._(_root);
  @override
  late final _Translations$tasks$artifacts$de artifacts = _Translations$tasks$artifacts$de._(_root);
  @override
  late final _Translations$tasks$settings$de settings = _Translations$tasks$settings$de._(_root);
  @override
  late final _Translations$tasks$isolationDetail$de isolationDetail = _Translations$tasks$isolationDetail$de._(_root);
  @override
  late final _Translations$tasks$form$de form = _Translations$tasks$form$de._(_root);
  @override
  late final _Translations$tasks$command$de command = _Translations$tasks$command$de._(_root);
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

// Path: tasks.empty
class _Translations$tasks$empty$de extends Translations$tasks$empty$en {
  _Translations$tasks$empty$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Noch keine Aufgaben';
  @override
  String get text =>
      'Plane ein Skript oder einen Befehl. Jeder Lauf bekommt eine neue VM oder eine Sandbox mit eigenem Ordner, der danach gelöscht wird, außer den Artefakten, die du behältst.';
}

// Path: tasks.tiles
class _Translations$tasks$tiles$de extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'Nächster Lauf';
  @override
  String get lastDay => 'Letzte 24 Stunden';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: '${n} Lauf erfolgreich',
    other: '${n} Läufe erfolgreich',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) =>
      '${failed} fehlgeschlagen · ${missed} verpasst';
  @override
  String get runningNow => 'Läuft gerade';
  @override
  String tasks({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(n, one: '${n} Aufgabe', other: '${n} Aufgaben');
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} in der Sandbox · ${vm} in einer VM · ${unisolated} nicht isoliert';
  @override
  String docker({required Object n}) => '${n} in Docker';
}

// Path: tasks.list
class _Translations$tasks$list$de extends Translations$tasks$list$en {
  _Translations$tasks$list$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Alle Aufgaben';
  @override
  String get subtitle => 'CI-Jobs bleiben auf Fleet. Diese Läufe startet kinhin selbst.';
  @override
  String get task => 'Aufgabe';
  @override
  String get isolation => 'Isolation';
  @override
  String get nextRun => 'Nächster Lauf';
  @override
  String get on => 'An';
  @override
  String schedule({required Object name}) => 'Zeitplan für ${name}';
  @override
  String unisolated({required Object name}) => '${name} ist unisoliert: Läuft als dein Benutzer ohne Sandbox.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} kann nicht ausgeführt werden: Auf einem Mac erlaubt isolation strict kein Docker. Setze in config.yaml runtime auf tart, container oder sandboxed oder isolation auf shared.';
}

// Path: tasks.places
class _Translations$tasks$places$de extends Translations$tasks$places$en {
  _Translations$tasks$places$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'Sandbox';
  @override
  String get sandboxUser => 'Sandbox-Nutzer';
  @override
  String get sandboxYou => 'Sandbox (du)';
  @override
  String get unisolated => 'Unisoliert';
  @override
  String get unavailable => 'Kann nicht laufen';
}

// Path: tasks.states
class _Translations$tasks$states$de extends Translations$tasks$states$en {
  _Translations$tasks$states$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'noch nie gelaufen';
  @override
  String get running => 'läuft';
  @override
  String get succeeded => 'erfolgreich';
  @override
  String get failed => 'fehlgeschlagen';
  @override
  String get timedOut => 'Zeitlimit überschritten';
  @override
  String get cancelled => 'abgebrochen';
  @override
  String get skipped => 'übersprungen';
  @override
  String get missed => 'verpasst';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$de extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'Zeitplan';
  @override
  String get manual => 'manuell';
  @override
  String get catchUp => 'verpasst → einmal ausführen';
  @override
  String get check => 'Prüfung';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$de extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'beendet mit Code ${code}';
  @override
  String timedOut({required Object limit}) => 'hat das Zeitlimit von ${limit} überschritten und wurde gestoppt';
  @override
  String get interrupted => 'unterbrochen: Der Prozess, der es ausführte, wurde beendet';
  @override
  String get overlapped => 'übersprungen: Ein früherer Lauf läuft noch (concurrency: forbid)';
  @override
  String get queueFull => 'übersprungen: Die Warteschlange ist voll';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
        n,
        one: '${n} geplanter Lauf seit ${time} wurde verpasst, während kinhin nicht lief',
        other: '${n} geplante Läufe seit ${time} wurden verpasst, während kinhin nicht lief',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$de extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'Von Hand ausführen';
  @override
  String every({required Object time}) => 'Alle ${time}';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$de extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Neuen Lauf überspringen';
  @override
  String get queue => 'Neuen Lauf in die Warteschlange einreihen';
  @override
  String get both => 'Beide ausführen';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$de extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Überspringen';
  @override
  String get runOnce => 'Beim Aufwachen einmal ausführen';
}

// Path: tasks.check
class _Translations$tasks$check$de extends Translations$tasks$check$en {
  _Translations$tasks$check$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Prüfung';
  @override
  String get subtitle =>
      'Führt die Aufgabe einmal auf ihrem Runner aus und listet die gefundenen Tools auf. Es ist ein echter Lauf, ohne Wiederholungen.';
  @override
  String get button => 'Prüfung';
  @override
  String get running => 'Prüfung auf dem Runner …';
  @override
  String get never =>
      'Noch nicht geprüft. Eine Prüfung startet die VM, den Container oder die Sandbox der Aufgabe einmal und führt den Befehl wie geschrieben aus.';
  @override
  String get found => 'gefunden';
  @override
  String get missing => 'fehlt';
  @override
  String get unknown => 'unbekannt';
  @override
  late final _Translations$tasks$check$summary$de summary = _Translations$tasks$check$summary$de._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$de extends Translations$tasks$history$en {
  _Translations$tasks$history$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Laufverlauf';
  @override
  String get subtitle => 'Die letzten 50 Läufe mit ihren Protokollen und Artefakten.';
  @override
  String get none => 'Noch keine Läufe.';
}

// Path: tasks.log
class _Translations$tasks$log$de extends Translations$tasks$log$en {
  _Translations$tasks$log$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Protokoll';
  @override
  String get finished => 'beendet';
  @override
  String get none => 'Keine Ausgabe.';
  @override
  String get newest => 'Die Ausgabe zeigt die neuesten 500 Zeilen.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$de extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Artefakte';
  @override
  String get subtitle => 'Herauskopiert, bevor der Ordner des Laufs gelöscht wurde.';
}

// Path: tasks.settings
class _Translations$tasks$settings$de extends Translations$tasks$settings$en {
  _Translations$tasks$settings$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Einstellungen';
  @override
  String get schedule => 'Zeitplan';
  @override
  String get command => 'Befehl';
  @override
  String get isolation => 'Isolation';
  @override
  String get overlap => 'Wenn sich Läufe überschneiden';
  @override
  String get missed => 'Bei verpasstem Lauf';
  @override
  String get timeout => 'Zeitlimit';
  @override
  String get network => 'Netzwerk';
  @override
  String get noNetwork => 'Kein Netzwerk';
  @override
  String get artifacts => 'Artefakte behalten';
  @override
  String get environment => 'Umgebung';
  @override
  String get stored => 'gespeichert';
  @override
  String get missing => 'fehlt';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$de extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'Pro Lauf eine neue Tart-VM, danach gelöscht';
  @override
  String get container => 'Pro Lauf ein neuer Apple-Container, danach gelöscht';
  @override
  String get docker => 'Pro Lauf ein neuer Docker-Container, danach gelöscht · teilt sich den Kernel';
  @override
  String sandboxUser({required Object profile}) => 'Profil: ${profile} · läuft als eigener Sandbox-Benutzer';
  @override
  String sandboxYou({required Object profile}) =>
      'Profil: ${profile} · läuft als du und kann deine anderen Prozesse lesen';
}

// Path: tasks.form
class _Translations$tasks$form$de extends Translations$tasks$form$en {
  _Translations$tasks$form$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Neue Aufgabe';
  @override
  String get add => 'Aufgabe hinzufügen';
  @override
  late final _Translations$tasks$form$source$de source = _Translations$tasks$form$source$de._(_root);
  @override
  String get task => 'Aufgabe';
  @override
  String get name => 'Name';
  @override
  String get command => 'Befehl oder Skript';
  @override
  String get schedule => 'Zeitplan';
  @override
  String get cronExpression => 'Cron-Ausdruck';
  @override
  String get byHand => 'Von Hand';
  @override
  String get timeZone => 'Zeitzone';
  @override
  String get interval => 'Intervall (zum Beispiel 30m oder 6h)';
  @override
  String next({required Object times}) => 'Nächste: ${times}';
  @override
  String get overlap => 'Wenn der vorherige Lauf noch läuft';
  @override
  String get overlapSkip => 'Überspringen';
  @override
  String get overlapQueue => 'Warteschlange';
  @override
  String get overlapAllow => 'Überlappung zulassen';
  @override
  String get missedMac => 'Wenn der Mac zu dieser Zeit im Ruhezustand war';
  @override
  String get timeout => 'Zeitlimit (Min.)';
  @override
  String get retries => 'Wiederholungen';
  @override
  String get isolation => 'Isolation';
  @override
  String get modeNone => 'Keine';
  @override
  String get noneWarning =>
      '„Keine“ läuft als dein Benutzer mit vollem Zugriff. Wähle VM oder Sandbox, außer die Aufgabe braucht deinen Schlüsselbund oder deine Dateien.';
  @override
  String get consent => 'Mir ist klar, dass diese Aufgabe nicht isoliert ist';
  @override
  String get runtime => 'Runtime';
  @override
  String get tart => 'Tart-VM';
  @override
  String get container => 'Container';
  @override
  String get image => 'Image (optional)';
  @override
  String get vmHelp =>
      'Eine frische Tart-VM oder ein Apple-Container pro Lauf, die danach gelöscht werden. Das Image muss mit `kinhin image prepare` gebaut worden sein und bereits die Tools enthalten, die die Prüfung auflistet.';
  @override
  String get dockerHelp =>
      'Ein neuer, abgeschotteter Docker-Container pro Lauf, der danach gelöscht wird. Er schützt weniger als eine VM: Er teilt sich einen Linux-Kernel mit deinen anderen Containern. Docker muss laufen, und das Image braucht bash und die Tools, die die Prüfung auflistet. Ohne Angabe gilt das Image deiner Docker-Runner.';
  @override
  String get profile => 'Profil';
  @override
  String get generic => 'Allgemein';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'Netzwerk-Hosts (optional)';
  @override
  String get inspect => 'HTTPS prüfen';
  @override
  String get inspectHelp =>
      'Die Sandbox entschlüsselt HTTPS zu diesen Hosts und lehnt Anfragen ab, die für eine andere Website bestimmt sind. Programme, die Zertifikate fest vorgeben, funktionieren dann nicht mehr.';
  @override
  String get inspectNeedsHost => 'HTTPS prüfen braucht einen Netzwerk-Host.';
  @override
  String get sandboxUserHelp =>
      'Läuft als eigener Sandbox-Benutzer, nicht als du, und kann deine Prozesse nicht lesen. Kein iOS-Simulator, keine Signatur mit dem Anmeldeschlüsselbund und kein Netzwerk ohne Hosts in config.yaml. Um sie als du auszuführen, setze `isolation: shared` in config.yaml.';
  @override
  String get environment => 'Umgebung';
  @override
  String get environmentHelp => 'Einfache Variablen. Werte werden als Text in config.yaml gespeichert.';
  @override
  String get value => 'Wert';
  @override
  String get addVariable => 'Variable hinzufügen';
  @override
  String get removeVariable => 'Variable entfernen';
  @override
  String get secrets => 'Geheimnisse';
  @override
  String get item => 'Schlüsselbund-Eintrag';
  @override
  String get addSecret => 'Geheimnis hinzufügen';
  @override
  String get removeSecret => 'Geheimnis entfernen';
  @override
  String get secretEnvDocker =>
      'Eine Docker-Aufgabe erhält Geheimnisse nur als Dateien. Wähle für Env VM oder Sandbox.';
  @override
  String get checkSubtitle =>
      'Führt die Aufgabe einmal auf ihrem Runner aus, mit einer Prüfung für jedes benötigte Tool.';
  @override
  String get checkNever => 'Noch nicht geprüft. Eine Prüfung ist ein echter Lauf und kann daher Nebenwirkungen haben.';
  @override
  late final _Translations$tasks$form$problems$de problems = _Translations$tasks$form$problems$de._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$de extends Translations$tasks$command$en {
  _Translations$tasks$command$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get command => 'Befehl';
  @override
  String get isolation => 'Isolation';
  @override
  String get timeout => 'Zeitlimit';
  @override
  String get run => 'Ausführen';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$de extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'fehlt: ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: '${n} Werkzeug nicht geprüft',
    other: '${n} Werkzeuge nicht geprüft',
  );
  @override
  String get noTools => 'keine Werkzeuge genannt';
  @override
  String get oneFound => '1 Werkzeug gefunden';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: 'das ${n} Werkzeug gefunden',
    other: 'alle ${n} Werkzeuge gefunden',
  );
  @override
  String get succeeded => 'Der Lauf war erfolgreich';
  @override
  String failed({required Object code}) => 'Der Lauf ist fehlgeschlagen (Exit ${code})';
  @override
  String get timedOut => 'Der Lauf hat das Zeitlimit überschritten';
  @override
  String get cancelled => 'Der Lauf wurde abgebrochen';
  @override
  String get skipped => 'Der Lauf wurde übersprungen';
  @override
  String get running => 'Der Lauf läuft noch';
  @override
  String get missed => 'Der Lauf wurde verpasst';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$de extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aus der Quelle';
  @override
  String get choose => 'Datei oder Ordner wählen…';
  @override
  String get help =>
      'kinhin liest die Manifeste des Ordners oder Shebang und Befehle des Skripts und füllt die Aufgabe aus. Eine Runner-VM sieht keinen Ordner dieses Macs, daher wird ein Skript in die Aufgabe kopiert.';
  @override
  String get reading => 'Quelle wird gelesen…';
  @override
  String get language => 'Sprache';
  @override
  String get detected => 'erkannt';
  @override
  String called({required Object command}) => 'Das Skript ruft ${command} auf';
  @override
  String get noTools => 'Es wurde kein Tool erkannt; der Befehl unten ist ein Ausgangspunkt.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$de extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'Jede Umgebungsvariable braucht einen Namen.';
}
