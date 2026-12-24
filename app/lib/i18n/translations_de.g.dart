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
  late final _Translations$diagnostics$de diagnostics = _Translations$diagnostics$de._(_root);
  @override
  late final _Translations$fleet$de fleet = _Translations$fleet$de._(_root);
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

// Path: diagnostics
class _Translations$diagnostics$de extends Translations$diagnostics$en {
  _Translations$diagnostics$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$panes$de panes = _Translations$diagnostics$panes$de._(_root);
  @override
  late final _Translations$diagnostics$health$de health = _Translations$diagnostics$health$de._(_root);
  @override
  late final _Translations$diagnostics$checks$de checks = _Translations$diagnostics$checks$de._(_root);
  @override
  late final _Translations$diagnostics$posture$de posture = _Translations$diagnostics$posture$de._(_root);
  @override
  late final _Translations$diagnostics$healing$de healing = _Translations$diagnostics$healing$de._(_root);
  @override
  late final _Translations$diagnostics$outcomes$de outcomes = _Translations$diagnostics$outcomes$de._(_root);
  @override
  late final _Translations$diagnostics$keychain$de keychain = _Translations$diagnostics$keychain$de._(_root);
  @override
  late final _Translations$diagnostics$logs$de logs = _Translations$diagnostics$logs$de._(_root);
  @override
  late final _Translations$diagnostics$suites$de suites = _Translations$diagnostics$suites$de._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$de benchmarks = _Translations$diagnostics$benchmarks$de._(_root);
  @override
  late final _Translations$diagnostics$containers$de containers = _Translations$diagnostics$containers$de._(_root);
  @override
  late final _Translations$diagnostics$tools$de tools = _Translations$diagnostics$tools$de._(_root);
  @override
  late final _Translations$diagnostics$workflow$de workflow = _Translations$diagnostics$workflow$de._(_root);
  @override
  late final _Translations$diagnostics$video$de video = _Translations$diagnostics$video$de._(_root);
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

// Path: diagnostics.panes
class _Translations$diagnostics$panes$de extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get benchmarks => 'Benchmarks';
  @override
  String get containers => 'Container';
  @override
  String get tools => 'Tools';
  @override
  String get isolation => 'Isolation';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$de extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get probingMac => 'Dieser Mac wird untersucht…';
  @override
  String checked({required Object time}) => 'Geprüft ${time}';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$de extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} Kerne · ${memory} GB RAM · ${disk} GB frei · Apple Silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} Kerne · ${memory} GB RAM · ${disk} GB frei · Intel';
  @override
  String get clt => 'Command Line Tools';
  @override
  String get tart => 'Tart (macOS-VMs)';
  @override
  String get healthy => 'gesund';
  @override
  String fix({required Object command}) => 'Korrektur: ${command}';
  @override
  String get baseImage => 'Basis-Image (macOS-VMs)';
  @override
  String get container => 'Apple-Container (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'bereit – Image ${image}';
  @override
  String containerImageMissing({required Object image}) =>
      'Image ${image} noch nicht gebaut (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) =>
      'Image ${image} noch nicht gebaut (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'auf diesem Mac nicht unterstützt – ${reason}';
  @override
  String get images => 'Speicherbelegung der Images';
  @override
  String get unusedImages => 'Ungenutzte Images';
  @override
  String get capacity => 'Kapazität';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} Job-Slots — ${limit}';
  @override
  String get diskPressure => 'Speicherdruck';
  @override
  String get isolation => 'Isolation & Transport';
  @override
  String softnetMissing({required Object fix}) =>
      'Softnet ist erforderlich, aber nicht installiert — ${fix}. Runner-VMs starten nicht.';
  @override
  String get softnetOn => 'Softnet an – Runner-VMs sind voneinander und vom LAN isoliert';
  @override
  String get softnetStrict => 'Softnet nur für strict-VMs an — andere Runner-VMs teilen sich ein Netzwerk';
  @override
  String get softnetOff => 'Softnet aus – Runner-VMs teilen sich ein Netzwerk';
  @override
  String get toolchainCache => 'Toolchain-Cache';
  @override
  String cached({required Object size}) => '${size} im Cache';
  @override
  String cachedEmpty({required Object size}) =>
      '${size} im Cache – mit Runnern geteilt, aber leer (image prepare ausführen)';
  @override
  String get projectImages => 'Projekt-Images';
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$de extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'erforderlich, aber nicht installiert — VMs starten nicht';
  @override
  String get softnetStrict => 'nur für strict-VMs an — andere Runner-VMs teilen sich ein Netzwerk';
  @override
  String get runnerSandbox => 'Runner-Sandbox';
  @override
  String get runnerSandboxOn => 'an — jeder Runner eines Linux-Gasts ohne strict läuft in einer Sandbox';
  @override
  String get off => 'aus';
  @override
  String get hostileSuiteDetail =>
      'ausgeführt — eine Aufgabe, die als du in der Sandbox läuft, kann die Variablen deiner anderen Programme lesen (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$de extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Selbstheilung';
  @override
  String get off => 'Aus – kinhin behebt Probleme nicht selbstständig (healing.enabled ist false).';
  @override
  String get automatic => 'Sichere Korrekturen laufen automatisch; die übrigen warten auf deine Genehmigung.';
  @override
  String get approvalOnly => 'Nur mit Genehmigung: Jede Korrektur wartet auf dich.';
  @override
  String advisor({required Object name}) => 'Berater: ${name}';
  @override
  String get noAdvisor => 'Nur Regeln – kein Berater verfügbar.';
  @override
  String get waiting => 'Wartet auf deine Genehmigung';
  @override
  String get needsYou => 'Du bist gefragt';
  @override
  String get fixing => 'Wird gerade behoben';
  @override
  String get recent => 'Zuletzt';
  @override
  String get quiet => 'Bisher nichts zu beheben.';
  @override
  String get approve => 'Genehmigen';
  @override
  String reasoning({required Object text}) => 'Begründung des Beraters: ${text}';
  @override
  String approveFailed({required Object id}) => 'Korrektur ${id} konnte nicht genehmigt werden';
  @override
  String dismissFailed({required Object id}) => '${id} konnte nicht verworfen werden';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$de extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'Genehmigung nötig';
  @override
  String get running => 'Läuft';
  @override
  String get succeeded => 'Behoben';
  @override
  String get failed => 'Korrektur fehlgeschlagen';
  @override
  String get surfaced => 'Du bist gefragt';
  @override
  String get dismissed => 'Verworfen';
  @override
  String get resolved => 'Hat sich erledigt';
  @override
  String get expired => 'Abgelaufen';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$de extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Schlüsselbundzugriff';
  @override
  String get subtitle =>
      'Stelle den Zugriff dieses Builds auf Tokens wieder her, die ein früherer Build gespeichert hat. Klicke bei jeder Abfrage auf „Immer erlauben“.';
  @override
  String get restore => 'Schlüsselbundzugriff wiederherstellen';
  @override
  String get restoring => 'Wird wiederhergestellt …';
  @override
  String get environment => 'Umgebungsmodus: Es gibt keinen Schlüsselbundzugriff zu reparieren.';
  @override
  String get empty => 'Keine Schlüsselbundobjekte gefunden.';
  @override
  String restored({required Object count, required Object total}) =>
      'Zugriff auf ${count} von ${total} Objekten wiederhergestellt. In einem neuen Prozess überprüft.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      '${count} von ${total} wiederhergestellt; weiterhin blockiert: ${names}. Klicke bei jeder Abfrage auf „Immer erlauben“ und versuche es erneut.';
  @override
  String unverified({required Object count, required Object total}) =>
      '${count} von ${total} Objekten über die Abfrage gelesen. Überprüfung in einem neuen Prozess nicht möglich.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      '${count} von ${total} Objekten gelesen; Abfrage fehlgeschlagen für: ${names}. Überprüfung in einem neuen Prozess nicht möglich. Klicke bei jeder Abfrage auf „Immer erlauben“ und versuche es erneut.';
  @override
  String gone({required Object names}) => 'Nicht mehr im Schlüsselbund: ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$de extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get search => 'Logs durchsuchen (Meldung, Komponente, Level)';
  @override
  String get searchShort => 'Logs durchsuchen';
  @override
  String get level => 'Nach Log-Level filtern';
  @override
  String get all => 'Alle';
  @override
  String get info => 'Info+';
  @override
  String get warnings => 'Warnungen+';
  @override
  String get errors => 'Fehler';
  @override
  String get follow => 'Folgen';
  @override
  String lines({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(n, one: '${n} Zeile', other: '${n} Zeilen');
  @override
  String get empty => 'Noch keine Log-Zeilen.';
  @override
  String get noMatch => 'Keine passenden Zeilen.';
  @override
  String get output => 'Log-Ausgabe';
  @override
  String get openFolder => 'Logs-Ordner öffnen';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$de extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'Boot';
  @override
  String get bootDetail => 'Wie lange jede Runtime zum Booten braucht';
  @override
  String get casual => 'Gelegentlich';
  @override
  String get casualDetail => 'Datei-I/O, git und ein Swift-Build in einem Gast';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'Saubere und inkrementelle xcodebuild-Builds';
  @override
  String get large => 'Groß';
  @override
  String get largeDetail => 'Multi-Gigabyte-Festplatten- und Multi-Core-CPU-Durchsatz';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get toolchainsDetail => 'Installieren, prüfen und bauen mit jeder Katalog-Toolchain';
  @override
  String get video => 'Video';
  @override
  String get videoDetail => 'Image-Pull sowie saubere und zwischengespeicherte Video-Builds in einem Container';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$de extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitleMac =>
      'Misst, wie schnell Runtimes booten, Workloads laufen und Toolchains installiert werden. Temporäre VMs und Container werden anschließend entfernt.';
  @override
  String lastRun({required Object when, required Object chip}) => 'Letzter Lauf ${when} auf ${chip}';
  @override
  String get quick => 'Schnell';
  @override
  String get thorough => 'Gründlich';
  @override
  String get run => 'Ausführen…';
  @override
  String get toolchainsWarning =>
      'Ein gründlicher Toolchains-Lauf installiert jedes Tool des Katalogs auf einem frischen Gast und dauert 15 bis 30 Minuten oder länger.';
  @override
  String get confirmTitle => 'Benchmark ausführen?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one:
        'Die Flotte hat ${n} aktive VM. Sie wird während des Benchmarks pausiert und danach fortgesetzt; ausgelastete VMs beenden zuerst ihre Jobs.',
    other:
        'Die Flotte hat ${n} aktive VMs. Sie wird während des Benchmarks pausiert und danach fortgesetzt; ausgelastete VMs beenden zuerst ihre Jobs.',
  );
  @override
  String get confirmIdle => 'Der Benchmark erstellt temporäre VMs und Container und entfernt sie am Ende wieder.';
  @override
  String get confirm => 'Ausführen';
  @override
  String get finished => 'Benchmark abgeschlossen.';
  @override
  String get cancelled => 'Benchmark abgebrochen.';
  @override
  String get running => 'Läuft';
  @override
  String skipped({required Object reason}) => 'Übersprungen – ${reason}';
  @override
  String failed({required Object reason}) => 'Fehlgeschlagen – ${reason}';
  @override
  String get stepSkipped => 'übersprungen';
  @override
  String get tool => 'Tool';
  @override
  String get install => 'Installieren';
  @override
  String get verify => 'Prüfen';
  @override
  String get workload => 'Workload';
  @override
  String sortBy({required Object column}) => 'Nach ${column} sortieren';
  @override
  String get history => 'Verlauf';
  @override
  String get historyHint => 'Die neuesten Berichte bleiben erhalten; klicke auf einen, um ihn anzuzeigen.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$de extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'Tool';
  @override
  String get title => 'Container';
  @override
  String get volumes => 'Volumes';
  @override
  String get appleContainer => 'Apple-Container';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'Keine Container.';
  @override
  String get noVolumes => 'Keine Volumes.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} ist auf diesem Mac nicht installiert. Installiere Docker Desktop, OrbStack oder colima oder die Container-CLI von Apple.';
  @override
  String get start => 'Starten';
  @override
  String get stop => 'Stoppen';
  @override
  String get restart => 'Neu starten';
  @override
  String get delete => 'Löschen…';
  @override
  String stopTitle({required Object name}) => 'Container „${name}“ stoppen?';
  @override
  String get stopMessage =>
      'Das sieht nach einem kinhin-CI-Runner aus – beim Stoppen wird ein laufender Job abgebrochen.';
  @override
  String restartTitle({required Object name}) => 'Container „${name}“ neu starten?';
  @override
  String get restartMessage =>
      'Das sieht nach einem kinhin-CI-Runner aus – beim Neustart wird ein laufender Job abgebrochen.';
  @override
  String deleteTitle({required Object name}) => 'Container „${name}“ löschen?';
  @override
  String deleteMessage({required Object name}) =>
      '„${name}“ wird dauerhaft entfernt. Das kann nicht rückgängig gemacht werden.';
  @override
  String deleteRunning({required Object name}) =>
      '„${name}“ wird dauerhaft entfernt. Er läuft und wird zuerst gestoppt. Das kann nicht rückgängig gemacht werden.';
  @override
  String deleteRunner({required Object name}) =>
      '„${name}“ wird dauerhaft entfernt. Das sieht nach einem kinhin-CI-Runner aus – beim Löschen wird ein laufender Job abgebrochen. Das kann nicht rückgängig gemacht werden.';
  @override
  String deleteRunningRunner({required Object name}) =>
      '„${name}“ wird dauerhaft entfernt. Er läuft und wird zuerst gestoppt. Das sieht nach einem kinhin-CI-Runner aus – beim Löschen wird ein laufender Job abgebrochen. Das kann nicht rückgängig gemacht werden.';
  @override
  String deleted({required Object name}) => 'Container „${name}“ gelöscht.';
  @override
  String deleteVolumeTitle({required Object name}) => 'Volume „${name}“ löschen?';
  @override
  String get deleteVolumeMessage =>
      'Das Volume und alle darin gespeicherten Daten werden dauerhaft gelöscht. Das kann nicht rückgängig gemacht werden.';
  @override
  String deletedVolume({required Object name}) => 'Volume „${name}“ gelöscht.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$de extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'Workflow-Datei wählen…';
  @override
  String get makeVideo => 'Video erstellen…';
}

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$de extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'Job';
  @override
  String get allJobs => 'Alle Jobs';
  @override
  String get run => 'Workflow ausführen';
  @override
  String get runAgain => 'Erneut ausführen';
  @override
  String get done => 'Fertig';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$de extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Repository wählen…';
  @override
  String get changeRepository => 'Repository ändern…';
  @override
  String get pick => 'Wähle das Repository, dessen Ordner .kinhin/videos/ deine Videos enthält.';
  @override
  String get videos => 'Videos';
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
  String get showMac => 'Im Finder zeigen';
  @override
  String get searchMusic => 'Freie Musik suchen (CC0 und gemeinfrei)';
  @override
  String get search => 'Suchen';
  @override
  String get add => 'Zum Video hinzufügen';
  @override
  String added({required Object title, required Object video}) => '„${title}“ zu ${video} hinzugefügt.';
  @override
  String saved({required Object title, required Object snippet}) =>
      '„${title}“ gesichert. Füge dies zur Konfiguration des Videos hinzu:\n${snippet}';
  @override
  String get licenses =>
      'Lizenzen entsprechen den Angaben der Quelle. Du bist selbst dafür verantwortlich, wie du einen Titel verwendest.';
  @override
  String get hint =>
      'Builds laufen in einem Container (Apple-Container oder Docker); der erste Build lädt das Video-Image herunter.';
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
