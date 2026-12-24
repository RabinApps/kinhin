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
  late final _Translations$runtimesPage$de runtimesPage = _Translations$runtimesPage$de._(_root);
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

// Path: runtimesPage
class _Translations$runtimesPage$de extends Translations$runtimesPage$en {
  _Translations$runtimesPage$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$runtimesPage$configProblem$de configProblem = _Translations$runtimesPage$configProblem$de._(
    _root,
  );
  @override
  String get editYaml => 'YAML bearbeiten…';
  @override
  String get updateFailed => 'Routing-Konfiguration konnte nicht aktualisiert werden';
  @override
  String labels({required Object labels}) => 'Labels: ${labels}';
  @override
  String get thisMac => 'Host (dieser Mac)';
  @override
  String get appleContainer => 'Apple-Container';
  @override
  late final _Translations$runtimesPage$capacity$de capacity = _Translations$runtimesPage$capacity$de._(_root);
  @override
  late final _Translations$runtimesPage$idle$de idle = _Translations$runtimesPage$idle$de._(_root);
  @override
  late final _Translations$runtimesPage$apply$de apply = _Translations$runtimesPage$apply$de._(_root);
  @override
  late final _Translations$runtimesPage$split$de split = _Translations$runtimesPage$split$de._(_root);
  @override
  late final _Translations$runtimesPage$card$de card = _Translations$runtimesPage$card$de._(_root);
  @override
  late final _Translations$runtimesPage$tool$de tool = _Translations$runtimesPage$tool$de._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$de rebuild = _Translations$runtimesPage$rebuild$de._(_root);
  @override
  late final _Translations$runtimesPage$images$de images = _Translations$runtimesPage$images$de._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$de tartLinux = _Translations$runtimesPage$tartLinux$de._(_root);
  @override
  late final _Translations$runtimesPage$docker$de docker = _Translations$runtimesPage$docker$de._(_root);
  @override
  late final _Translations$runtimesPage$pools$de pools = _Translations$runtimesPage$pools$de._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$de poolSheet = _Translations$runtimesPage$poolSheet$de._(_root);
  @override
  late final _Translations$runtimesPage$routes$de routes = _Translations$runtimesPage$routes$de._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$de addRoute = _Translations$runtimesPage$addRoute$de._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$de editConfig = _Translations$runtimesPage$editConfig$de._(_root);
  @override
  late final _Translations$runtimesPage$install$de install = _Translations$runtimesPage$install$de._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$de homebrew = _Translations$runtimesPage$homebrew$de._(_root);
  @override
  late final _Translations$runtimesPage$linux$de linux = _Translations$runtimesPage$linux$de._(_root);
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

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$de extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'config.yaml hat ein Problem – ${reason}. Behebe es mit YAML bearbeiten…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$de extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'Max. VMs gleichzeitig';
  @override
  String get minRunners => 'Wenigste bereitgehalten';
  @override
  String get runnersPerVm => 'Jobs pro VM';
  @override
  String get autoResume => 'Von selbst fortsetzen, sobald die Warteschlange leer ist';
  @override
  String get ephemeral => 'Frische VM für jeden Job (empfohlen)';
  @override
  String get cpuCores => 'CPU-Kerne';
  @override
  String get memory => 'Arbeitsspeicher (GB)';
  @override
  String get sharesMacOs =>
      'Jobs teilen sich jede strict-macOS-VM als getrennte Gastbenutzer ohne sudo; zwischen ihnen gibt es keine VM-Grenze. Linux-VMs und Container übernehmen je einen Job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Auf 1 begrenzt: ${names} kann keine strict-VM teilen, daher übernimmt jede VM und jeder Container einen Job.';
  @override
  String get noMacOsVm =>
      'Auf 1 begrenzt: strict teilt nur macOS-VMs. Linux-VMs und Container übernehmen je einen Job.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$de extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'Bereitgehaltene VMs';
  @override
  String get defaultPoolHint => 'Vom Standardpool verwendet';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$de extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: '${n} nicht angewendete Änderung — „Anwenden“ startet die Flotte bei Bedarf neu.',
    other: '${n} nicht angewendete Änderungen — „Anwenden“ startet die Flotte bei Bedarf neu.',
  );
  @override
  String get applied => 'Angewendet ✓';
  @override
  String notApplied({required Object reason}) => 'Nicht angewendet – ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$de extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Auf Runtimes aufteilen';
  @override
  String lockShare({required Object name}) => 'Anteil von ${name} sperren';
  @override
  String unlockShare({required Object name}) => 'Anteil von ${name} entsperren';
  @override
  String share({required Object name}) => '${name} Budgetanteil';
  @override
  String percent({required Object name}) => '${name} Budget in Prozent';
  @override
  String summary({required Object parts}) => 'Kapazitätsaufteilung: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Auf ${limit} begrenzt – ${name} ist gesperrt.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Auf ${limit} begrenzt – ${names} sind gesperrt.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$de extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'Standard';
  @override
  String enable({required Object name}) => 'Pool ${name} aktivieren';
  @override
  String get staysOn => 'Die Standard-Runtime oder eine Runtime, die eine Route verwendet, bleibt eingeschaltet.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$de extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installiert ✓';
  @override
  String get serviceStopped => 'installiert, aber der Dienst läuft nicht';
  @override
  String get notInstalled => 'nicht installiert';
  @override
  String missingPath({required Object path}) => 'nicht installiert – tart_path: ${path} existiert nicht';
  @override
  String unsupported({required Object reason}) => 'nicht unterstützt – ${reason}';
  @override
  String get install => 'Installieren…';
  @override
  String get startService => 'Dienst starten';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$de extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'Runner-Image neu bauen?';
  @override
  String get tartMessage =>
      'Dadurch wird das vorhandene Image durch ein frisch gebackenes aus dem gewählten Basis-Image ersetzt; das dauert eine Weile. Laufende VMs arbeiten weiter; neue verwenden das neu gebaute Image.';
  @override
  String namedTitle({required Object name}) => 'Image „${name}“ neu bauen?';
  @override
  String get namedMessage =>
      'Dadurch wird das vorhandene Image durch ein frisch gebackenes aus seinem Basis-Image ersetzt; das dauert eine Weile.';
  @override
  String get confirm => 'Neu bauen';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$de extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Weitere Images';
  @override
  String get labels => 'Jobs mit Labels ausführen';
  @override
  String get labelsHint => 'z. B. xcode';
  @override
  String get prepare => 'Vorbereiten';
  @override
  String get rebuild => 'Neu bauen…';
  @override
  String get newName => 'Name des neuen Images';
  @override
  String get add => 'Image hinzufügen';
  @override
  String removed({required Object name}) =>
      '„${name}“ aus der Konfiguration entfernt. Die vorbereitete VM liegt noch auf der Festplatte (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$de extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get labelWarning =>
      'Deine Flotten-Labels enthalten „macos“, daher würden macOS-Jobs an diese Linux-VM gesendet. Entferne in config.yaml „macos“ aus labels (füge „linux“ hinzu, falls Jobs es anfordern).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$de extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'Architektur';
  @override
  String get native => 'arm64 (nativ)';
  @override
  String get emulated => 'amd64 (emuliert)';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$de extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pools';
  @override
  String get none => 'Keine benannten Pools — jeder Container-Job läuft in dem einen Pool, den container: beschreibt.';
  @override
  String get add => 'Container-Pool hinzufügen …';
  @override
  String get edit => 'Bearbeiten …';
  @override
  String editNamed({required Object name}) => 'Container-Pool ${name} bearbeiten';
  @override
  String removeNamed({required Object name}) => 'Container-Pool ${name} entfernen';
  @override
  String get off => 'Aus';
  @override
  String get kDefault => 'Standard';
  @override
  String defaultNamed({required Object name}) => 'Standardpool ${name}';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
  @override
  String max({required Object n}) => 'höchstens ${n} gleichzeitig';
  @override
  String minIdle({required Object n}) => 'min. Leerlauf ${n}';
  @override
  String get dockerOn => 'Docker an';
  @override
  String get dockerOff => 'Docker aus';
  @override
  String get takesUnmatched => 'übernimmt nicht zugeordnete Jobs';
  @override
  String get takesUnmatchedFewest => 'übernimmt nicht zugeordnete Jobs (wenigste Labels)';
  @override
  String image({required Object name}) => 'Image: ${name}';
  @override
  String get takesNone => 'übernimmt keine Jobs, und seine Runner laufen aus.';
  @override
  String get takesNoneMarked => 'übernimmt keine Jobs, und die Standard-Markierung gilt wieder, wenn er zurück ist.';
  @override
  String buildIt({required Object name}) =>
      'Noch nicht gebaut, daher warten seine Jobs. Bauen: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'Container-Pool „${name}“ entfernen?';
  @override
  String get removeMessage =>
      'kinhin startet keine Runner mehr für diesen Pool, und Jobs, die seine Labels anfordern, warten. Sein Image bleibt auf der Festplatte.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$de extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Container-Pool hinzufügen';
  @override
  String get editTitle => 'Container-Pool bearbeiten';
  @override
  String get firstPool =>
      'Benannte Pools ersetzen den einzelnen Container-Pool: Die Schlüssel unter container: werden zu den Standardwerten jedes Pools, und ein Job, den kein Pool über seine Labels beansprucht, geht an den Standardpool — den als Standard markierten, der eingeschaltet ist und den Job ausführen kann (Architektur, x64 oder arm64, und angeforderte Tool-Labels stimmen überein) — sonst an den aktivierten Pool mit den wenigsten Labels, der ihn ausführen kann.';
  @override
  String get name => 'Name';
  @override
  String get nameHint => 'z. B. big';
  @override
  String get labelsHint => 'z. B. linux, big';
  @override
  String inherits({required Object value}) => 'erbt ${value}';
  @override
  String get noLimit => 'keine Grenze';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'Standard (an)';
  @override
  String get dockerDefaultOff => 'Standard (aus)';
  @override
  String get on => 'An';
  @override
  String get off => 'Aus';
  @override
  String get takesUnclaimed => 'Übernimmt die Jobs, die kein Pool über seine Labels beansprucht';
  @override
  String get defaultHelp =>
      'Ein Pool ist der Standard: Er übernimmt die Container-Jobs, die kein Pool über seine Labels beansprucht und die er ausführen kann — Architektur des Jobs (x64 oder arm64) und angeforderte Tool-Labels stimmen überein — sowie die Instanzen, deren Pool unbekannt ist. Diesen Pool zu markieren löscht die Markierung eines anderen Pools. Ist der markierte Pool aus oder kann einen Job nicht ausführen, übernimmt der aktivierte Pool mit den wenigsten Labels, der ihn ausführen kann, den Job; ohne Markierung ist dieser Pool der Standard.';
  @override
  String get image => 'Image';
  @override
  String get baseImage => 'Basis-Image';
  @override
  String get help =>
      'Lass ein Feld leer, um den Wert aus dem Abschnitt container: zu verwenden. Run-Flags nehmen ein Argument pro Zeile. Die Runner des Pools tragen zusätzlich das Label kinhin-container-<name>; baue sein Image mit kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$de problem =
      _Translations$runtimesPage$poolSheet$problem$de._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$de extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Routen';
  @override
  String get add => 'Route hinzufügen…';
  @override
  String get none => 'Keine Routen — jeder Job verwendet den Standardpool.';
  @override
  String removeNamed({required Object pattern}) => 'Route ${pattern} entfernen';
  @override
  String get defaultHelp => 'Der Standardpool behält außerdem den Anteil, den die anderen übrig lassen.';
  @override
  String unmatched({required Object name}) => 'Nicht zugeordnete Jobs → ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$de extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  oder  acme/api@Workflow Name';
  @override
  String get runtime => 'Runtime';
  @override
  String get consentMac => 'Nur Host: Code dieses Repos direkt auf meinem Mac ausführen, nicht isoliert';
  @override
  late final _Translations$runtimesPage$addRoute$problem$de problem = _Translations$runtimesPage$addRoute$problem$de._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$de extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'config.yaml bearbeiten';
  @override
  String get openFailed => 'config.yaml kann nicht geöffnet werden';
  @override
  String get editor => 'config.yaml-Editor';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$de extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '${tool} installieren?';
  @override
  String get withHomebrew =>
      'kinhin führt dies mit Homebrew aus. Das kann mehrere Minuten dauern, und manche Installer fragen nach deinem Passwort oder müssen danach einmal gestartet werden.';
  @override
  String get copyCommand => 'Befehl kopieren';
  @override
  String get copied => 'Kopiert';
  @override
  String get install => 'Installieren';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$de extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew ist nicht installiert';
  @override
  String message({required Object tool}) =>
      'kinhin installiert ${tool} mit Homebrew. Installiere zuerst Homebrew oder lade ${tool} selbst herunter.';
  @override
  String download({required Object tool}) => '${tool} laden';
  @override
  String get get => 'Homebrew laden';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$de extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'Linux-Jobs einrichten…';
  @override
  String get title => 'Linux-Runtime wählen';
  @override
  String get tart => 'Tart (Linux-VM)';
  @override
  String get containerSummary =>
      'VM-Isolation, kein Daemon, hohe Dichte, 8 GB/Instanz – nur Debian-/Ubuntu-basiertes Image, kein amd64, Beta.';
  @override
  String get dockerSummary =>
      'Höchste Dichte, wenn bereits ein Docker-Anbieter läuft; amd64 per Emulation mit Einschränkungen bei JIT/Go/Java/.NET; gemeinsamer Kernel.';
  @override
  String get tartSummary =>
      'Volle Kontrolle: deine Distribution, Kernelmodule, langes sudo; geringste Dichte, 50 GB/Instanz, braucht ein ISO oder veröffentlichtes Image.';
  @override
  String get containerNeeds => 'Apple-Container-CLI (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack oder colima';
  @override
  String get tartNeeds => 'tart (auch für macOS-VMs)';
  @override
  String get useIt => 'Verwenden';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$de extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Gib einen Pool-Namen ein.';
  @override
  String get badName =>
      'Ein Pool-Name besteht aus Kleinbuchstaben, Ziffern und inneren Bindestrichen, höchstens 32 Zeichen (er wird Teil eines Runner-Labels).';
  @override
  String get badCpus => 'CPUs müssen eine ganze Zahl sein, 1 oder mehr.';
  @override
  String get badMemory => 'Der Arbeitsspeicher muss eine ganze Zahl in GB sein, 1 oder mehr.';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$de extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'Gib zuerst ein Repository (owner/repo) ein.';
  @override
  String exists({required Object pattern}) => 'Eine Route für „${pattern}“ existiert bereits.';
  @override
  String get consentMac =>
      'Host-Routen führen den Code dieses Repos direkt auf deinem Mac mit deinen Rechten aus. Setze das Häkchen zur Bestätigung oder wähle eine andere Runtime.';
}
