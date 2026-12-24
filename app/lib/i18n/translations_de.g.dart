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
  late final _Translations$daemonStart$de daemonStart = _Translations$daemonStart$de._(_root);
  @override
  late final _Translations$jobs$de jobs = _Translations$jobs$de._(_root);
  @override
  late final _Translations$accounts$de accounts = _Translations$accounts$de._(_root);
  @override
  late final _Translations$diagnostics$de diagnostics = _Translations$diagnostics$de._(_root);
  @override
  late final _Translations$fleet$de fleet = _Translations$fleet$de._(_root);
  @override
  late final _Translations$intents$de intents = _Translations$intents$de._(_root);
  @override
  late final _Translations$isolation$de isolation = _Translations$isolation$de._(_root);
  @override
  late final _Translations$menu$de menu = _Translations$menu$de._(_root);
  @override
  late final _Translations$pipeline$de pipeline = _Translations$pipeline$de._(_root);
  @override
  late final _Translations$runtimesPage$de runtimesPage = _Translations$runtimesPage$de._(_root);
  @override
  late final _Translations$settings$de settings = _Translations$settings$de._(_root);
  @override
  late final _Translations$setup$de setup = _Translations$setup$de._(_root);
  @override
  late final _Translations$system$de system = _Translations$system$de._(_root);
  @override
  late final _Translations$tasks$de tasks = _Translations$tasks$de._(_root);
  @override
  late final _Translations$toolchains$de toolchains = _Translations$toolchains$de._(_root);
  @override
  late final _Translations$tools$de tools = _Translations$tools$de._(_root);
  @override
  late final _Translations$tray$de tray = _Translations$tray$de._(_root);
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
  String get showSidebar => 'Seitenleiste einblenden';
  @override
  String get hideSidebar => 'Seitenleiste ausblenden';
  @override
  String get sidebarNeedsRoom => 'Fenster verbreitern, um die Seitenleiste anzuzeigen';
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
  String get copied => 'Kopiert';
  @override
  String copyNamed({required Object name}) => '${name} kopieren';
  @override
  String deleteNamed({required Object name}) => '${name} löschen';
  @override
  String get working => 'In Arbeit';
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

// Path: daemonStart
class _Translations$daemonStart$de extends Translations$daemonStart$en {
  _Translations$daemonStart$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get stillStarting => 'Der Hintergrund-Daemon startet noch. Öffne kinhin in einer Minute erneut.';
  @override
  String failed({required Object reason}) => 'kinhin konnte den Hintergrund-Daemon nicht starten: ${reason}';
  @override
  String get noAnswer => 'er antwortet nicht';
  @override
  String get needsMove =>
      'kinhin konnte den Hintergrund-Daemon nicht starten: Verschiebe kinhin in den Ordner „Programme“ und öffne es erneut.';
}

// Path: jobs
class _Translations$jobs$de extends Translations$jobs$en {
  _Translations$jobs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Fertig.';
  @override
  String byHand({required Object command}) => '\nDu kannst dies auch im Terminal ausführen: ${command}';
  @override
  String get cancelled => 'Abgebrochen.';
}

// Path: accounts
class _Translations$accounts$de extends Translations$accounts$en {
  _Translations$accounts$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$de picker = _Translations$accounts$picker$de._(_root);
  @override
  late final _Translations$accounts$status$de status = _Translations$accounts$status$de._(_root);
  @override
  late final _Translations$accounts$card$de card = _Translations$accounts$card$de._(_root);
  @override
  late final _Translations$accounts$scopeLabel$de scopeLabel = _Translations$accounts$scopeLabel$de._(_root);
  @override
  late final _Translations$accounts$scopeHint$de scopeHint = _Translations$accounts$scopeHint$de._(_root);
  @override
  late final _Translations$accounts$serverHint$de serverHint = _Translations$accounts$serverHint$de._(_root);
  @override
  late final _Translations$accounts$removal$de removal = _Translations$accounts$removal$de._(_root);
  @override
  late final _Translations$accounts$more$de more = _Translations$accounts$more$de._(_root);
  @override
  late final _Translations$accounts$needs$de needs = _Translations$accounts$needs$de._(_root);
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
  late final _Translations$fleet$actionNamed$de actionNamed = _Translations$fleet$actionNamed$de._(_root);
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

// Path: intents
class _Translations$intents$de extends Translations$intents$en {
  _Translations$intents$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$de status = _Translations$intents$status$de._(_root);
  @override
  late final _Translations$intents$pause$de pause = _Translations$intents$pause$de._(_root);
  @override
  late final _Translations$intents$resume$de resume = _Translations$intents$resume$de._(_root);
  @override
  late final _Translations$intents$start$de start = _Translations$intents$start$de._(_root);
  @override
  late final _Translations$intents$stop$de stop = _Translations$intents$stop$de._(_root);
  @override
  late final _Translations$intents$vm$de vm = _Translations$intents$vm$de._(_root);
  @override
  late final _Translations$intents$diagnosis$de diagnosis = _Translations$intents$diagnosis$de._(_root);
  @override
  late final _Translations$intents$autoResume$de autoResume = _Translations$intents$autoResume$de._(_root);
  @override
  late final _Translations$intents$doctor$de doctor = _Translations$intents$doctor$de._(_root);
}

// Path: isolation
class _Translations$isolation$de extends Translations$isolation$en {
  _Translations$isolation$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'config.yaml öffnen';
  @override
  late final _Translations$isolation$banner$de banner = _Translations$isolation$banner$de._(_root);
  @override
  late final _Translations$isolation$reach$de reach = _Translations$isolation$reach$de._(_root);
  @override
  late final _Translations$isolation$levels$de levels = _Translations$isolation$levels$de._(_root);
  @override
  late final _Translations$isolation$jobs$de jobs = _Translations$isolation$jobs$de._(_root);
  @override
  late final _Translations$isolation$accounts$de accounts = _Translations$isolation$accounts$de._(_root);
  @override
  late final _Translations$isolation$runners$de runners = _Translations$isolation$runners$de._(_root);
  @override
  late final _Translations$isolation$profile$de profile = _Translations$isolation$profile$de._(_root);
  @override
  late final _Translations$isolation$cache$de cache = _Translations$isolation$cache$de._(_root);
  @override
  late final _Translations$isolation$engine$de engine = _Translations$isolation$engine$de._(_root);
  @override
  late final _Translations$isolation$ownUser$de ownUser = _Translations$isolation$ownUser$de._(_root);
  @override
  late final _Translations$isolation$users$de users = _Translations$isolation$users$de._(_root);
  @override
  late final _Translations$isolation$host$de host = _Translations$isolation$host$de._(_root);
}

// Path: menu
class _Translations$menu$de extends Translations$menu$en {
  _Translations$menu$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$de app = _Translations$menu$app$de._(_root);
  @override
  late final _Translations$menu$edit$de edit = _Translations$menu$edit$de._(_root);
  @override
  late final _Translations$menu$window$de window = _Translations$menu$window$de._(_root);
  @override
  late final _Translations$menu$help$de help = _Translations$menu$help$de._(_root);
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
  late final _Translations$runtimesPage$image$de image = _Translations$runtimesPage$image$de._(_root);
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
  late final _Translations$settings$updates$de updates = _Translations$settings$updates$de._(_root);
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

// Path: setup
class _Translations$setup$de extends Translations$setup$en {
  _Translations$setup$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'Schritt ${n} von ${total} — ${title}';
  @override
  late final _Translations$setup$steps$de steps = _Translations$setup$steps$de._(_root);
  @override
  late final _Translations$setup$buttons$de buttons = _Translations$setup$buttons$de._(_root);
  @override
  String get startFailed => 'Flotte konnte nicht gestartet werden';
  @override
  late final _Translations$setup$blockers$de blockers = _Translations$setup$blockers$de._(_root);
  @override
  late final _Translations$setup$mac$de mac = _Translations$setup$mac$de._(_root);
  @override
  late final _Translations$setup$linux$de linux = _Translations$setup$linux$de._(_root);
  @override
  late final _Translations$setup$tools$de tools = _Translations$setup$tools$de._(_root);
  @override
  late final _Translations$setup$install$de install = _Translations$setup$install$de._(_root);
  @override
  String notSaved({required Object reason}) => 'Nicht gespeichert – ${reason}';
  @override
  late final _Translations$setup$review$de review = _Translations$setup$review$de._(_root);
  @override
  late final _Translations$setup$runsOn$de runsOn = _Translations$setup$runsOn$de._(_root);
  @override
  late final _Translations$setup$tune$de tune = _Translations$setup$tune$de._(_root);
}

// Path: system
class _Translations$system$de extends Translations$system$en {
  _Translations$system$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin braucht Aufmerksamkeit';
  @override
  String get notResponding => 'kinhin-Flotte antwortet nicht';
  @override
  String get fixedProblem => 'kinhin hat ein Problem behoben';
  @override
  String get servingJobs => 'kinhin bearbeitet CI-Jobs';
  @override
  late final _Translations$system$failure$de failure = _Translations$system$failure$de._(_root);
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
  late final _Translations$tasks$gallery$de gallery = _Translations$tasks$gallery$de._(_root);
  @override
  late final _Translations$tasks$tiles$de tiles = _Translations$tasks$tiles$de._(_root);
  @override
  late final _Translations$tasks$list$de list = _Translations$tasks$list$de._(_root);
  @override
  String get back => '‹ Alle Aufgaben';
  @override
  String get runNow => 'Jetzt ausführen';
  @override
  String runNamed({required Object name}) => '${name} jetzt ausführen';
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

// Path: toolchains
class _Translations$toolchains$de extends Translations$toolchains$en {
  _Translations$toolchains$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$de guide = _Translations$toolchains$guide$de._(_root);
  @override
  late final _Translations$toolchains$repos$de repos = _Translations$toolchains$repos$de._(_root);
  @override
  late final _Translations$toolchains$images$de images = _Translations$toolchains$images$de._(_root);
  @override
  late final _Translations$toolchains$inspect$de inspect = _Translations$toolchains$inspect$de._(_root);
  @override
  late final _Translations$toolchains$base$de base = _Translations$toolchains$base$de._(_root);
  @override
  late final _Translations$toolchains$catalog$de catalog = _Translations$toolchains$catalog$de._(_root);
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

// Path: tray
class _Translations$tray$de extends Translations$tray$en {
  _Translations$tray$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$de label = _Translations$tray$label$de._(_root);
  @override
  String get instances => 'VMs';
  @override
  String get noInstances => '  (keine VMs)';
  @override
  String taskRunning({required Object name, required Object place}) => '  Läuft: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  Nächste: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  Zuletzt fehlgeschlagen: ${name} · ${time}';
  @override
  String get notScheduled => '  Nicht geplant – der Daemon läuft nicht';
  @override
  String get runTask => 'Aufgabe ausführen';
  @override
  String get runFailed => 'Lauf konnte nicht angefordert werden';
  @override
  String get openTasks => 'Aufgaben öffnen…';
  @override
  String get open => 'kinhin öffnen';
  @override
  String get setup => 'Setup…';
  @override
  String get settings => 'Einstellungen…';
  @override
  String get start => 'Flotte starten';
  @override
  String get stop => 'Flotte stoppen';
  @override
  String get pause => 'Flotte pausieren';
  @override
  String get resume => 'Flotte fortsetzen';
  @override
  String update({required Object version}) => 'Update verfügbar – kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (aktuell)';
  @override
  String get logs => 'Logs öffnen';
  @override
  String get support => 'kinhin unterstützen…';
  @override
  String get quit => 'Beenden';
}

// Path: accounts.picker
class _Translations$accounts$picker$de extends Translations$accounts$picker$en {
  _Translations$accounts$picker$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Wo liegt dein Code?';
  @override
  String get hint => 'Wähle jede Forge, die kinhin bedienen soll; jede erhält unten eine eigene Karte.';
  @override
  String get experimental => 'Experimentell';
}

// Path: accounts.status
class _Translations$accounts$status$de extends Translations$accounts$status$en {
  _Translations$accounts$status$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'Noch nicht verbunden.';
  @override
  String get noToken => 'Noch kein Token – füge eines ein, um zu verbinden.';
  @override
  late final _Translations$accounts$status$stored$de stored = _Translations$accounts$status$stored$de._(_root);
  @override
  late final _Translations$accounts$status$locked$de locked = _Translations$accounts$status$locked$de._(_root);
  @override
  String needsServer({required Object forge}) => 'Gib zuerst deine ${forge}-Serveradresse ein.';
  @override
  String get needsToken => 'Füge zuerst ein Token ein.';
  @override
  String get checking => 'Token wird geprüft…';
  @override
  String refused({required Object reason, required Object needs}) =>
      'Dieses Token hat nicht funktioniert – ${reason}\nEs benötigt – ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: 'Verbunden ✓ — ${n} Repository sichtbar. Wähle unten eines.',
    other: 'Verbunden ✓ — ${n} Repositories sichtbar. Wähle unten eines.',
  );
  @override
  String serving({required Object scope}) => '${scope} wird jetzt bedient ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => '${scope} auf ${forge} wird jetzt bedient ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'Token konnte nicht gespeichert werden – ${reason}';
  @override
  String notSaved({required Object reason}) => 'Nicht gespeichert – ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Entfernen nicht möglich – ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$de extends Translations$accounts$card$en {
  _Translations$accounts$card$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => '${forge}-Serveradresse';
  @override
  String tokenOf({required Object name}) => '${name}-Zugriffstoken';
  @override
  String pasteToken({required Object forge}) => '${forge}-Zugriffstoken einfügen';
  @override
  String get connect => 'Verbinden';
  @override
  String get replace => 'Ersetzen';
  @override
  String get connectFirst => 'Zuerst verbinden, um ein Repository zu wählen';
  @override
  String scopeOf({required Object forge}) => 'Zu bedienendes ${forge}-Repository oder -Organisation';
  @override
  late final _Translations$accounts$card$gitHubHint$de gitHubHint = _Translations$accounts$card$gitHubHint$de._(_root);
  @override
  late final _Translations$accounts$card$hint$de hint = _Translations$accounts$card$hint$de._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$de extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Repository oder Org';
  @override
  String get gitlab => 'Gruppe oder Projekt';
  @override
  String get buildkite => 'Organisation und Cluster';
  @override
  String get azuredevops => 'Agent-Pool';
  @override
  String get bitbucket => 'Workspace oder workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$de extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name oder ein Org-Name';
  @override
  String get gitlab => 'group/subgroup oder group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'Agent-Pool-Name';
  @override
  String get bitbucket => 'workspace oder workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$de extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'z. B. https://github.example.com oder https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (optional)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$de extends Translations$accounts$removal$en {
  _Translations$accounts$removal$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => '${name} nicht mehr bedienen?';
  @override
  String get message => 'Dadurch werden Account und Token entfernt.';
  @override
  String get confirm => 'Account und Token entfernen';
}

// Path: accounts.more
class _Translations$accounts$more$de extends Translations$accounts$more$en {
  _Translations$accounts$more$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Weitere Accounts…';
  @override
  String get subtitle => 'Weitere Accounts (andere Org, zweiter Server, GitLab-Gruppe) mit eigenen Tokens bedienen.';
  @override
  String get add => 'Account hinzufügen';
  @override
  String get name => 'Name';
  @override
  String get nameHint => 'Name, z. B. work';
  @override
  String get addButton => 'Account hinzufügen';
  @override
  String added({required Object name}) => '„${name}“ hinzugefügt – füge unten das Token ein.';
  @override
  String removed({required Object name}) => '„${name}“ entfernt.';
  @override
  String notAdded({required Object reason}) => 'Nicht hinzugefügt – ${reason}';
  @override
  String needsServer({required Object forge}) => 'Nicht hinzugefügt – gib die ${forge}-Serveradresse ein.';
}

// Path: accounts.needs
class _Translations$accounts$needs$de extends Translations$accounts$needs$en {
  _Translations$accounts$needs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Token-Berechtigungen erforderlich';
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
  @override
  late final _Translations$diagnostics$checks$parts$de parts = _Translations$diagnostics$checks$parts$de._(_root);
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
  String startNamed({required Object name}) => 'Container ${name} starten';
  @override
  String stopNamed({required Object name}) => 'Container ${name} stoppen';
  @override
  String restartNamed({required Object name}) => 'Container ${name} neu starten';
  @override
  String deleteNamed({required Object name}) => 'Container ${name} löschen';
  @override
  String deleteVolumeNamed({required Object name}) => 'Volume ${name} löschen';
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

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$de extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Flotte starten';
  @override
  String get starting => 'Flotte wird gestartet';
  @override
  String get stop => 'Flotte stoppen';
  @override
  String get stopping => 'Flotte wird gestoppt';
  @override
  String runNext({required Object name}) => '${name} als Nächstes ausführen';
  @override
  String clearNext({required Object name}) => '„Als Nächstes“ für ${name} aufheben';
  @override
  String pipeline({required Object id}) => 'Pipeline von ${id} anzeigen';
  @override
  String viewJob({required Object name}) => 'Job ${name} ansehen';
  @override
  String requeue({required Object account}) => 'Wartende Jobs auf ${account} neu einreihen';
  @override
  String skip({required Object account}) => 'Wartende Jobs auf ${account} überspringen';
  @override
  String get dismissDisk => 'Warnung zu Speicherdruck verwerfen';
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
  @override
  late final _Translations$fleet$lane$isolation$de isolation = _Translations$fleet$lane$isolation$de._(_root);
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

// Path: intents.status
class _Translations$intents$status$de extends Translations$intents$status$en {
  _Translations$intents$status$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'Die Flotte ist gestoppt.';
  @override
  String get paused => 'Die Flotte ist pausiert.';
  @override
  String get running => 'Die Flotte läuft.';
  @override
  String get autoResume => 'Auto-Resume ist an – es gibt die Flotte frei, sobald die Warteschlange leer ist.';
  @override
  String active({required Object active, required Object capacity}) => '${active} von ${capacity} VMs aktiv.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: '${n} Job in der Warteschlange.',
    other: '${n} Jobs in der Warteschlange.',
  );
  @override
  String lastError({required Object error}) => 'Letzter Fehler: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$de extends Translations$intents$pause$en {
  _Translations$intents$pause$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'Die Flotte läuft nicht, daher gibt es nichts zu pausieren.';
  @override
  String get already => 'Die Flotte ist bereits pausiert.';
  @override
  String get done => 'Pausiert. Laufende Jobs werden beendet, aber es starten keine neuen VMs.';
}

// Path: intents.resume
class _Translations$intents$resume$de extends Translations$intents$resume$en {
  _Translations$intents$resume$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'Die Flotte läuft nicht, daher gibt es nichts fortzusetzen.';
  @override
  String get already => 'Die Flotte ist nicht pausiert.';
  @override
  String get done => 'Fortgesetzt.';
}

// Path: intents.start
class _Translations$intents$start$de extends Translations$intents$start$en {
  _Translations$intents$start$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'Die Flotte läuft bereits.';
  @override
  String get done => 'Gestartet. Wartende Jobs können beginnen.';
  @override
  String get uncertain => 'Der Start läuft – prüfe gleich den Flottenstatus.';
}

// Path: intents.stop
class _Translations$intents$stop$de extends Translations$intents$stop$en {
  _Translations$intents$stop$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'Die Flotte ist bereits gestoppt.';
  @override
  String get done => 'Gestoppt. Es starten keine neuen VMs.';
  @override
  String get uncertain => 'Das Stoppen läuft – prüfe gleich den Flottenstatus.';
}

// Path: intents.vm
class _Translations$intents$vm$de extends Translations$intents$vm$en {
  _Translations$intents$vm$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'Es wurde keine VM gewählt.';
  @override
  String unknown({required Object id}) => 'In der Flotte gibt es keine VM namens ${id}.';
  @override
  String deleted({required Object id}) => 'VM ${id} gelöscht.';
  @override
  String deletedAutoResume({required Object id}) =>
      'VM ${id} gelöscht. Die Flotte ist pausiert; Auto-Resume gibt sie frei, sobald die Warteschlange leer ist.';
  @override
  String deletedPaused({required Object id}) =>
      'VM ${id} gelöscht. Die Flotte ist pausiert, daher wird sie erst nach dem Fortsetzen neu erstellt.';
  @override
  String deleting({required Object id}) => '${id} wird gerade gelöscht – prüfe gleich den Flottenstatus.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$de extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'VM ${id} wird noch geklont.';
  @override
  String booting({required Object id}) => 'VM ${id} bootet.';
  @override
  String registering({required Object id}) => 'VM ${id} registriert sich.';
  @override
  String warm({required Object id}) => 'VM ${id} ist vorgewärmt und wartet darauf, einem Job zugewiesen zu werden.';
  @override
  String ready({required Object id}) => 'VM ${id} ist bereit und wartet auf einen Job.';
  @override
  String busy({required Object id}) => 'VM ${id} führt einen Job aus.';
  @override
  String deleting({required Object id}) => 'VM ${id} wird gelöscht.';
  @override
  String failed({required Object id}) => 'VM ${id} ist fehlgeschlagen.';
  @override
  String job({required Object job}) => 'Sie arbeitet am Job ${job}.';
  @override
  String lastJob({required Object job}) => 'Ihr letzter Job war ${job}.';
  @override
  String lastError({required Object error}) => 'Letzter Fehler: ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$de extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'Auto-Resume ist bereits an.';
  @override
  String get alreadyOff => 'Auto-Resume ist bereits aus.';
  @override
  String get on =>
      'Auto-Resume ist an. Eine pausierte Flotte gibt sich selbst frei, sobald die Warteschlange leer ist.';
  @override
  String get off => 'Auto-Resume ist aus. Eine Pause bleibt bestehen, bis du die Flotte fortsetzt.';
}

// Path: intents.doctor
class _Translations$intents$doctor$de extends Translations$intents$doctor$en {
  _Translations$intents$doctor$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'Alles in Ordnung.';
  @override
  String get notReady => 'kinhin ist nicht vollständig bereit. Öffne die Diagnose für Details.';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (und ${more} weitere)';
}

// Path: isolation.banner
class _Translations$isolation$banner$de extends Translations$isolation$banner$en {
  _Translations$isolation$banner$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'Live gegen feindliche Jobs getestet. Eine Aufgabe, die als dein eigener Benutzer in der Sandbox läuft, kann die Variablen deiner anderen Programme lesen, und das Profil xcode erreicht außerdem launchd und deinen temporären Ordner.';
  @override
  String get ownUserOff =>
      'Live gegen feindliche Jobs getestet. Aufgaben in der Sandbox als dein eigener Benutzer sind aus; eine Aufgabe in der Sandbox läuft daher als eigener Benutzer und liest nur, was jeder Benutzer dieses Mac lesen kann.';
}

// Path: isolation.reach
class _Translations$isolation$reach$de extends Translations$isolation$reach$en {
  _Translations$isolation$reach$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Was eine Aufgabe in der Sandbox noch erreicht';
  @override
  String get ownUser => 'Als dein eigener Benutzer (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Die Variablen und Argumente deiner anderen Programme sowie Dateien außerhalb deines Benutzerordners, etwa /Applications, /opt und /usr/local.';
  @override
  String get xcode => 'Mit dem Profil xcode, als dein eigener Benutzer';
  @override
  String get xcodeText =>
      'Zusätzlich deinen temporären Ordner und launchd: Sie kann die in launchd gesetzten Variablen lesen und geladene Jobs starten, deaktivieren oder entfernen. kinhin stellt wieder her, was es kann.';
  @override
  String get sandboxUser => 'Als Sandbox-Benutzer (`isolation: strict`)';
  @override
  String get sandboxUserText =>
      'Nur, was jeder Benutzer dieses Mac lesen kann. Die Angriffstests haben nichts Weiteres gefunden.';
  @override
  String get network => 'Netzwerk';
  @override
  String get networkText =>
      'Nur die Hosts in `network:`. Ein erlaubter Host kann nach anderen Websites gefragt werden, die er ausliefert, außer die Aufgabe setzt `inspect_tls: true`.';
  @override
  String get closed => 'Geschlossen';
  @override
  String get closedText =>
      'Gemeinsamer Speicher wird abgelehnt, und ein von einer Aufgabe platzierter Git-Hook bleibt in ihrem Lauf.';
  @override
  String get guide => 'Den Leitfaden zur Isolation lesen';
}

// Path: isolation.levels
class _Translations$isolation$levels$de extends Translations$isolation$levels$en {
  _Translations$isolation$levels$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$de vm = _Translations$isolation$levels$vm$de._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$de sandboxed = _Translations$isolation$levels$sandboxed$de._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$de none = _Translations$isolation$levels$none$de._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$de extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get unset => 'nicht gesetzt (strict)';
  @override
  String project({required Object pattern}) => 'Projekt ${pattern}';
  @override
  String route({required Object pattern}) => 'Route ${pattern}';
  @override
  String get runnerSandbox =>
      'Isoliert jeden Runner eines Linux-Gasts ohne strict in einer Sandbox. Sie teilen sich den Kernel des Gasts.';
  @override
  String get runnerSandboxIdle => 'Ohne Wirkung: Alle Runner hier sind strict.';
  @override
  String get on => 'An';
  @override
  String get off => 'Aus';
  @override
  String get unsetMeans =>
      'Nicht gesetzt bedeutet strict: Jeder Runner bearbeitet einen Job, egal woher er kommt. Bei einem Konto mit vielen Repositorys kann nur sein eigenes `isolation:` oder das auf oberster Ebene das lockern.';
  @override
  String get olderServers =>
      'Runner von Gitea oder Forgejo auf älteren Servern können vor dem Löschen einen zweiten Job annehmen.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$de extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Accounts';
  @override
  String get subtitle => 'Ein Konto kann für seine Runner eine eigene Stufe wählen. Ohne Angabe gilt die der Flotte.';
  @override
  String level({required Object name}) => 'Isolationsstufe von ${name}';
  @override
  String followsFleet({required Object mode}) => 'Flotte (${mode})';
  @override
  String get refused => 'Strict startet für dieses Konto keinen Runner, seine Jobs warten.';
  @override
  String get trust => '`shared` oder `none` heißt: Du vertraust allem, was dieses Konto ausführt.';
}

// Path: isolation.runners
class _Translations$isolation$runners$de extends Translations$isolation$runners$en {
  _Translations$isolation$runners$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'Jobs teilen sich jede strict-macOS-VM als getrennte Gastbenutzer ohne sudo; zwischen ihnen gibt es keine VM-Grenze. Linux-VMs und Container übernehmen je einen Job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Auf 1 begrenzt: ${names} kann keine strict-VM teilen, daher übernimmt jede VM und jeder Container einen Job.';
  @override
  String get heldWithoutMacVm =>
      'Auf 1 begrenzt: strict teilt nur macOS-VMs. Linux-VMs und Container übernehmen je einen Job.';
}

// Path: isolation.profile
class _Translations$isolation$profile$de extends Translations$isolation$profile$en {
  _Translations$isolation$profile$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle =>
      'Eine Aufgabe wählt eines mit `profile:` und ergänzt Hosts mit `network:` und Pfade mit `allow_read:`.';
  @override
  String get stillReadable =>
      'Der eigene Ordner des Laufs, seine Werkzeuge und das in `allow_read:` Genannte bleiben lesbar.';
  @override
  String get sharedTemp =>
      'Dieses Profil öffnet den temporären Ordner, den deine Apps gemeinsam nutzen: nur für Code verwenden, dem du vertraust.';
}

// Path: isolation.cache
class _Translations$isolation$cache$de extends Translations$isolation$cache$en {
  _Translations$isolation$cache$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get text =>
      'Nur für Projekte mit aktiviertem `share_cache`. strict-Instanzen binden ihn nicht ein; shared-Instanzen erhalten eine private Kopie aus einer schreibgeschützten Vorlage.';
}

// Path: isolation.engine
class _Translations$isolation$engine$de extends Translations$isolation$engine$en {
  _Translations$isolation$engine$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'Befehl kopieren';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$de extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sandbox als dein eigener Benutzer';
  @override
  String get allow => 'Aufgaben in der Sandbox als du erlauben';
  @override
  String get keys => '`isolation: shared` mit `runtime: sandboxed`';
  @override
  String get text =>
      'Aus, bis ein Administrator es einschaltet, weil eine solche Aufgabe die Variablen deiner anderen Programme lesen kann. Zum Ändern werden Name und Passwort eines Administrators verlangt. Solange es aus ist, werden diese Aufgaben abgelehnt, und `isolation: strict` führt sie als Sandbox-Benutzer aus.';
}

// Path: isolation.users
class _Translations$isolation$users$de extends Translations$isolation$users$en {
  _Translations$isolation$users$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sandbox-Benutzer';
  @override
  String get text =>
      'Aufgaben mit `isolation: strict` und `runtime: sandboxed` laufen als einer dieser macOS-Benutzer, nicht als du, und können deine Prozesse nicht lesen.';
  @override
  String get status => 'Status';
  @override
  String get installed => 'Installiert';
  @override
  String get notInstalled => 'Nicht installiert';
  @override
  String get needsAttention => 'Erfordert Aufmerksamkeit';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'Belegt';
  @override
  String get idle => 'Frei';
  @override
  String get ready => 'Die Sandbox-Benutzer sind installiert.';
  @override
  String get checking => 'Sandbox-Benutzer werden geprüft…';
  @override
  String get missingBanner =>
      'Die Sandbox-Benutzer sind nicht installiert. Strikte Sandbox-Aufgaben werden bis dahin abgelehnt.';
  @override
  String get brokenBanner =>
      'Die Sandbox-Benutzer sind nicht bereit. Strikte Sandbox-Aufgaben werden möglicherweise abgelehnt.';
  @override
  String get installCommand => 'Installiere die Sandbox-Benutzer und ihre Tools im Terminal (ein Befehl):';
  @override
  String get repairCommand => 'Repariere sie im Terminal (ein Befehl):';
}

// Path: isolation.host
class _Translations$isolation$host$de extends Translations$isolation$host$en {
  _Translations$isolation$host$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Host (dieser Mac)';
  @override
  String get unisolated => 'Unisoliert';
  @override
  String get blocksSimulator => 'der iOS-Simulator';
}

// Path: menu.app
class _Translations$menu$app$de extends Translations$menu$app$en {
  _Translations$menu$app$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'Über kinhin';
  @override
  String get hide => 'kinhin ausblenden';
  @override
  String get hideOthers => 'Andere ausblenden';
  @override
  String get showAll => 'Alle einblenden';
  @override
  String get quit => 'kinhin beenden';
}

// Path: menu.edit
class _Translations$menu$edit$de extends Translations$menu$edit$en {
  _Translations$menu$edit$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Bearbeiten';
  @override
  String get undo => 'Widerrufen';
  @override
  String get redo => 'Wiederholen';
  @override
  String get cut => 'Ausschneiden';
  @override
  String get copy => 'Kopieren';
  @override
  String get paste => 'Einsetzen';
  @override
  String get selectAll => 'Alles auswählen';
}

// Path: menu.window
class _Translations$menu$window$de extends Translations$menu$window$en {
  _Translations$menu$window$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Fenster';
  @override
  String get minimize => 'Im Dock ablegen';
  @override
  String get close => 'Schließen';
}

// Path: menu.help
class _Translations$menu$help$de extends Translations$menu$help$en {
  _Translations$menu$help$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Hilfe';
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
  String lockHint({required Object name}) => 'Anteil von ${name} sperren, damit andere Regler ihn nicht ändern';
  @override
  String unlockHint({required Object name}) => '${name} entsperren';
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

// Path: runtimesPage.image
class _Translations$runtimesPage$image$de extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'Basis-Image';
  @override
  String get needsTart => 'braucht zuerst tart';
  @override
  String get ready => 'bereit ✓';
  @override
  String get notPrepared => 'noch nicht vorbereitet';
  @override
  String get prepare => 'Image vorbereiten';
  @override
  String get rebuild => 'Image neu bauen…';
  @override
  String get build => 'Image bauen…';
  @override
  String cost({required Object gb, required Object time}) =>
      'Das Vorbereiten des macOS-Images lädt etwa ${gb} GB herunter, speichert sie und dauert einmalig ungefähr ${time}. Du kannst die Flotte währenddessen starten: Es läuft im Hintergrund weiter, und macOS-Jobs beginnen, sobald es fertig ist. Linux-Runtimes sind deutlich kleiner.';
  @override
  String get other => 'Andere…';
  @override
  String usual({required Object title}) => '${title} (Standard)';
  @override
  String get custom => 'Eigenes Basis-Image';
  @override
  String get customHint => 'z. B. debian:12 oder ghcr.io/org/image:tag';
  @override
  String get pin => 'Anheften…';
  @override
  String get resolving => 'Wird aufgelöst…';
  @override
  String get pinHelp =>
      'Fragt die Registry, welchen Digest sie ausliefert, und speichert die angeheftete Referenz, damit jeder Bake identische Bits verwendet';
  @override
  String get saved => 'Basis-Image gespeichert. Baue das Image neu, damit es wirksam wird.';
  @override
  String savedNamed({required Object name}) => 'Basis-Image gespeichert. Baue „${name}“ neu, damit es wirksam wird.';
  @override
  String get costTime => '20 bis 60 Minuten';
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
  String get show => 'Beim Start anzeigen';
  @override
  String get shows => 'Was kinhin beim Start zeigt';
  @override
  late final _Translations$settings$launch$modes$de modes = _Translations$settings$launch$modes$de._(_root);
  @override
  late final _Translations$settings$launch$effects$de effects = _Translations$settings$launch$effects$de._(_root);
  @override
  String get noMenuBar =>
      'Dieser Desktop zeigt keine Menüleistensymbole. Unter GNOME ergänzt sie die Erweiterung AppIndicator.';
  @override
  String get atLogin => 'kinhin bei der Anmeldung starten';
  @override
  String get notInstalled => 'Gilt für die installierte kinhin.app.';
  @override
  String get startFleet => 'Flotte bei der Anmeldung starten';
  @override
  late final _Translations$settings$launch$loginFailed$de loginFailed = _Translations$settings$launch$loginFailed$de._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$de extends Translations$settings$updates$en {
  _Translations$settings$updates$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Updates';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — zuletzt geprüft ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — Prüfung läuft…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} ist aktuell';
  @override
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} ist aktuell — zuletzt geprüft ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'Update verfügbar – kinhin ${version} (du hast ${current}).';
  @override
  String failed({required Object reason}) => 'Update-Prüfung fehlgeschlagen: ${reason}';
  @override
  String get check => 'Nach Updates suchen…';
  @override
  String get install => 'Update installieren…';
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

// Path: setup.steps
class _Translations$setup$steps$de extends Translations$setup$steps$en {
  _Translations$setup$steps$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'Code verbinden';
  @override
  late final _Translations$setup$steps$machine$de machine = _Translations$setup$steps$machine$de._(_root);
  @override
  String get review => 'Prüfen & starten';
}

// Path: setup.buttons
class _Translations$setup$buttons$de extends Translations$setup$buttons$en {
  _Translations$setup$buttons$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Vorerst überspringen';
  @override
  String get openConfig => 'config.yaml öffnen';
  @override
  String get next => 'Fortfahren';
  @override
  String get start => 'Flotte starten';
}

// Path: setup.blockers
class _Translations$setup$blockers$de extends Translations$setup$blockers$en {
  _Translations$setup$blockers$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) =>
      'Verbinde ${forges} und wähle ein Repository, Projekt oder eine Gruppe (Schritt 1).';
  @override
  String get runtime =>
      'Richte etwas zum Ausführen von Jobs ein (Schritt 2): eine Linux-Runtime (Docker oder Apple-Container) oder tart für macOS-Jobs.';
  @override
  String label({required Object reasons}) => 'Noch nicht möglich: ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$de extends Translations$setup$mac$en {
  _Translations$setup$mac$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'macOS-Jobs (optional)';
  @override
  String get subtitle =>
      'Führe macOS-Workflows in Wegwerf-VMs auf Basis von tart aus. Überspringe das, wenn du nur Linux-Jobs brauchst.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'Basis-Image';
  @override
  String get prepare => 'Image vorbereiten';
  @override
  String get rebuild => 'Image neu bauen…';
  @override
  String get needsTart => 'braucht zuerst tart';
  @override
  String imageReady({required Object image}) => '${image} bereit ✓';
  @override
  String imageMissing({required Object image}) => '${image} noch nicht vorbereitet – dauert einmalig eine Weile';
  @override
  String get imageBuilding => 'Runner-Image wird vorbereitet – das dauert eine Weile…';
  @override
  String cost({required Object gb, required Object time}) =>
      'Das Vorbereiten des macOS-Images lädt etwa ${gb} GB herunter, speichert sie und dauert einmalig ungefähr ${time}. Du kannst die Flotte währenddessen starten: Es läuft im Hintergrund weiter, und macOS-Jobs beginnen, sobald es fertig ist. Linux-Runtimes sind deutlich kleiner.';
  @override
  String get imagesHint =>
      'Zusätzliche vorbereitete Images, etwa auf Xcode- oder Linux-Basis. Jedes hat seine eigene Basis und wird separat neu gebaut. Ein Image mit Linux im Namen entfernt automatisch das Label `macos` der Flotte.';
  @override
  String get servesLinux =>
      'tart bedient Linux-Jobs – sein Basis-Image wird unten unter „Linux-Jobs“ gewählt. Füge unter „Weitere Images“ ein macOS-Image hinzu, damit macOS-Jobs weiterhin laufen können.';
  @override
  String get costTime => '20 bis 60 Minuten';
  @override
  String get rebuildTitle => 'Runner-Image neu bauen?';
  @override
  String get rebuildMessage =>
      'Dadurch wird das vorhandene Image durch ein frisch gebackenes aus dem gewählten Basis-Image ersetzt; das dauert eine Weile. Laufende VMs arbeiten weiter; neue verwenden das neu gebaute Image.';
  @override
  String get rebuildConfirm => 'Neu bauen';
}

// Path: setup.linux
class _Translations$setup$linux$de extends Translations$setup$linux$en {
  _Translations$setup$linux$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Linux-Jobs (optional)';
  @override
  late final _Translations$setup$linux$subtitle$de subtitle = _Translations$setup$linux$subtitle$de._(_root);
  @override
  String get setUp => 'Linux-Jobs einrichten…';
  @override
  String get appleContainer => 'Apple-Container';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (Linux-VM)';
  @override
  String get buildImage => 'Image bauen…';
  @override
  String get macosLabel =>
      'Deine Flotten-Labels enthalten „macos“, daher würden macOS-Jobs an diese Linux-VM gesendet. Entferne in config.yaml „macos“ aus labels (füge „linux“ hinzu, falls Jobs es anfordern).';
  @override
  String get tartImage => 'Basis-Image gespeichert. Baue das Image neu, damit es wirksam wird.';
  @override
  late final _Translations$setup$linux$switchedOn$de switchedOn = _Translations$setup$linux$switchedOn$de._(_root);
  @override
  String get chooseTitle => 'Linux-Runtime wählen';
  @override
  late final _Translations$setup$linux$summaries$de summaries = _Translations$setup$linux$summaries$de._(_root);
  @override
  late final _Translations$setup$linux$needs$de needs = _Translations$setup$linux$needs$de._(_root);
  @override
  String get use => 'Verwenden';
  @override
  String get installAndUse => 'Installieren & verwenden';
  @override
  String get startAndUse => 'Dienst starten & verwenden';
  @override
  String get unavailable => 'braucht zuerst tart';
}

// Path: setup.tools
class _Translations$setup$tools$de extends Translations$setup$tools$en {
  _Translations$setup$tools$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installiert ✓';
  @override
  String get missing => 'nicht installiert';
  @override
  String get stopped => 'installiert, aber der Dienst läuft nicht';
  @override
  String unsupported({required Object reason}) => 'nicht unterstützt – ${reason}';
  @override
  String get install => 'Installieren…';
  @override
  String get startService => 'Dienst starten';
}

// Path: setup.install
class _Translations$setup$install$de extends Translations$setup$install$en {
  _Translations$setup$install$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '${tool} installieren?';
  @override
  String get hint =>
      'kinhin führt dies mit Homebrew aus. Das kann mehrere Minuten dauern, und manche Installer fragen nach deinem Passwort oder müssen danach einmal gestartet werden.';
  @override
  String get confirm => 'Installieren';
  @override
  String get copy => 'Befehl kopieren';
  @override
  String get copied => 'Kopiert';
  @override
  String download({required Object tool}) => '${tool} laden';
  @override
  String get brewTitle => 'Homebrew ist nicht installiert';
  @override
  String brewHint({required Object tool}) =>
      'kinhin installiert ${tool} mit Homebrew. Installiere zuerst Homebrew oder lade ${tool} selbst herunter.';
  @override
  String get getBrew => 'Homebrew laden';
}

// Path: setup.review
class _Translations$setup$review$de extends Translations$setup$review$en {
  _Translations$setup$review$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'Bedient:';
  @override
  String get servingNothing => 'Bedient:  — noch nicht gewählt';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, Account ${name}';
  @override
  String runsOn({required Object runtimes}) => 'Läuft auf:  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'Image:  wird noch vorbereitet (etwa ${gb} GB). Es läuft im Hintergrund weiter; macOS-Jobs starten, sobald es fertig ist.';
  @override
  String capacity({required Object shares}) => 'Kapazität:  ${shares}';
  @override
  String get needed => 'Noch nötig:';
  @override
  String get autostart => 'Flotte bei der Anmeldung automatisch starten';
  @override
  late final _Translations$setup$review$labels$de labels = _Translations$setup$review$labels$de._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$de extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'macOS-Jobs (tart)';
  @override
  String both({required Object linux}) => 'macOS-Jobs (tart) und Linux-Jobs (${linux})';
  @override
  String linux({required Object linux}) =>
      'Nur Linux-Jobs (${linux}) – macOS-Jobs brauchen tart, das nicht eingerichtet ist';
  @override
  String get nothing => 'noch nichts';
}

// Path: setup.tune
class _Translations$setup$tune$de extends Translations$setup$tune$en {
  _Translations$setup$tune$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Feinabstimmung (optional)';
  @override
  late final _Translations$setup$tune$single$de single = _Translations$setup$tune$single$de._(_root);
  @override
  String get toolchains => 'Toolchains';
  @override
  String get intro =>
      'Jedes Repo braucht seine eigenen Toolchains, und in dieser App wird nichts ausgewählt. Deklariere sie in der .kinhin/config.yml des Repos (oder der älteren .kinhin.yml; aktiviert durch einen projects:-Eintrag mit repo_file: true in config.yaml) oder liste sie direkt unter projects[].toolchains in config.yaml auf.';
  @override
  String get repoTitle => 'Im Repo: .kinhin/config.yml';
  @override
  String get repoNote =>
      'Committe dies als .kinhin/config.yml ins Repository und aktiviere es dann mit dem zweiten Snippet in config.yaml.';
  @override
  String get honorTitle => 'In config.yaml: Repo-Datei berücksichtigen';
  @override
  late final _Translations$setup$tune$honorNote$de honorNote = _Translations$setup$tune$honorNote$de._(_root);
  @override
  String get directTitle => 'In config.yaml: Toolchains direkt aufgelistet';
  @override
  String get directNote => 'Keine Repo-Datei nötig. Diese Versionen gelten für jedes passende Repo.';
  @override
  String get none =>
      'Repos mit keinem von beiden erhalten das einfache Basis-Image ohne gebackene Toolchains. Ihre Jobs können weiterhin pro Job `kinhin-toolchain install` ausführen.';
  @override
  String get docs => 'Doku lesen: Toolchains pro Projekt';
}

// Path: system.failure
class _Translations$system$failure$de extends Translations$system$failure$en {
  _Translations$system$failure$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Bei kinhin ist ein Problem aufgetreten';
  @override
  String message({required Object reason}) =>
      'kinhin ist unerwartet abgestürzt:\n\n${reason}\n\nLogs: ~/Library/Application Support/Kinhin/logs/';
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

// Path: tasks.gallery
class _Translations$tasks$gallery$de extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tasks$gallery$fields$de fields = _Translations$tasks$gallery$fields$de._(_root);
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
  String checked({required Object time}) => 'Geprüft ${time}';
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

// Path: toolchains.guide
class _Translations$toolchains$guide$de extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'Jedes Repo braucht seine eigenen Toolchains, und in dieser App wird nichts ausgewählt. Deklariere sie in der .kinhin/config.yml des Repos (oder der älteren .kinhin.yml; aktiviert durch einen projects:-Eintrag mit repo_file: true in config.yaml) oder liste sie direkt unter projects[].toolchains in config.yaml auf.';
  @override
  String get neither =>
      'Repos mit keinem von beiden erhalten das einfache Basis-Image ohne gebackene Toolchains. Ihre Jobs können weiterhin pro Job `kinhin-toolchain install` ausführen.';
  @override
  String get docs => 'Doku lesen: Toolchains pro Projekt';
  @override
  late final _Translations$toolchains$guide$repoFile$de repoFile = _Translations$toolchains$guide$repoFile$de._(_root);
  @override
  late final _Translations$toolchains$guide$honor$de honor = _Translations$toolchains$guide$honor$de._(_root);
  @override
  late final _Translations$toolchains$guide$direct$de direct = _Translations$toolchains$guide$direct$de._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$de extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Repos';
  @override
  String baseImage({required Object name}) => 'Basis-Image: ${name}';
  @override
  late final _Translations$toolchains$repos$source$de source = _Translations$toolchains$repos$source$de._(_root);
  @override
  late final _Translations$toolchains$repos$detail$de detail = _Translations$toolchains$repos$detail$de._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$de extends Translations$toolchains$images$en {
  _Translations$toolchains$images$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'zuletzt verwendet ${when}';
  @override
  String get repoFileTitle => 'Images aus .kinhin/config.yml-Dateien';
  @override
  String get repoFileSubtitle =>
      'Abgeleitete Images, die keine feste Toolchain-Liste abdeckt. Ihre Versionen stammen aus Repo-Dateien zur Jobzeit.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$de extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Image';
}

// Path: toolchains.base
class _Translations$toolchains$base$de extends Translations$toolchains$base$en {
  _Translations$toolchains$base$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Basis-Images';
  @override
  String get subtitle => 'Das Image, von dem jeder Job ausgeht. Images pro Repo mit Toolchains werden davon geklont.';
  @override
  String get defaultImage => 'Standard';
  @override
  String get macos => 'macOS-Image (tart)';
  @override
  String get appleContainer => 'Linux-Image (Apple-Container)';
  @override
  String get docker => 'Linux-Image (Docker)';
  @override
  String get rebuild => 'Basis-Image neu bauen…';
  @override
  String confirmTitle({required Object image}) => '${image} neu bauen?';
  @override
  String get confirmMessage =>
      'Dadurch wird das Basis-Image durch ein frisches ersetzt, das nur die Runner-Agents enthält. Das kann 10–30 Minuten dauern und lädt viel herunter. Images pro Repo mit Toolchains werden separat gebacken, wenn ein Job sie braucht.';
  @override
  String get confirm => 'Image neu bauen';
  @override
  String running({required Object image}) => '${image} wird neu gebaut… Das kann eine Weile dauern.';
  @override
  String succeeded({required Object image}) => '${image} neu gebaut ✓';
  @override
  String get cancelled => 'Abgebrochen – das vorherige Image bleibt unverändert';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$de extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get examples => 'Beispiele';
  @override
  String get stacksNote => 'Gebündelte Rezepte: mehrere Tools, gemeinsam installiert.';
  @override
  String get examplesNote => 'In .kinhin/config.yml in einem Repository (oder in config.yaml) kopieren.';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'Nur macOS';
  @override
  String get linuxOnly => 'Nur Linux';
  @override
  String get latest => 'latest';
  @override
  String get noVersion => 'kein @version';
  @override
  String requires({required Object names}) => 'braucht ${names} in den Specs (wird nie implizit installiert)';
  @override
  String get bakeTitle => 'Wie Images gebacken werden';
  @override
  String get bake =>
      'Die Toolchains jedes Projekts werden einmal in ein Image gebacken, das vom Basis-Image geklont wird; identische Sets in mehreren Repos teilen sich also ein Image. Ein wartender Job ermittelt sein Set aus der .kinhin/config.yml (oder .kinhin.yml) des Repos am Branch oder Tag des Jobs (nur wenn der Projekteintrag repo_file: true hat) und danach aus den eigenen toolchains des Projekteintrags. Repos mit keinem von beiden erhalten das einfache Basis-Image und können weiterhin pro Job kinhin-toolchain install ausführen. Ist das Image noch nicht gebacken, startet das Backen im Hintergrund und der Job läuft währenddessen auf dem Basis-Image; spätere Jobs verwenden das gebackene Image. Fork-Pull-Requests verwenden nie die eigene Datei des Repos. Abgeleitete Images, die ungenutzt bleiben oder das Image-Limit überschreiten, werden bereinigt.';
  @override
  String get platforms =>
      'Nur-macOS-Einträge (z. B. react-native) werden in Linux-Images übersprungen. Tools ohne @version (php, dotnet, yamllint, composer) installieren die aktuelle Version der Plattform.';
  @override
  late final _Translations$toolchains$catalog$goNode$de goNode = _Translations$toolchains$catalog$goNode$de._(_root);
  @override
  late final _Translations$toolchains$catalog$web$de web = _Translations$toolchains$catalog$web$de._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$de flutter = _Translations$toolchains$catalog$flutter$de._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$de expo = _Translations$toolchains$catalog$expo$de._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$de jvm = _Translations$toolchains$catalog$jvm$de._(_root);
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
  late final _Translations$tools$video$show$de show = _Translations$tools$video$show$de._(_root);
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

// Path: tray.label
class _Translations$tray$label$de extends Translations$tray$label$en {
  _Translations$tray$label$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin, läuft nicht';
  @override
  String get starting => 'kinhin, startet';
  @override
  String get stopping => 'kinhin, wird beendet';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: 'kinhin, ${n} Runner',
    other: 'kinhin, ${n} Runner',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('de'))(
    n,
    one: 'kinhin, ${n} Runner, pausiert',
    other: 'kinhin, ${n} Runner, pausiert',
  );
  @override
  String get updatingQueue => 'kinhin, aktualisiert die Warteschlange';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$de extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Token in deinem Schlüsselbund gespeichert ✓ – füge nur ein neues ein, um es zu ersetzen.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$de extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Schlüsselbundfehler – ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$de extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Verwende owner/name für ein Repo oder nur einen Org-Namen, um jedes Repo darin zu bedienen. Das Token wird in deinem Schlüsselbund gespeichert, nie in einer Datei. GitHub wird standardmäßig unter github.com gehostet. Füge einen Enterprise-Host nur für GHES (https://github.example.com) oder GHEC-Datenresidenz (https://acme.ghe.com) hinzu.';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$de extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Verwende einen Pfad für ein Repository (oder Projekt) oder einen Gruppen-/Org-Namen, um alles darunter zu bedienen. Das Token wird in deinem Schlüsselbund gespeichert, nie in einer Datei.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$de extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get sandboxUsers => 'Sandbox-Benutzer';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$de extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'Container';
  @override
  String get none => 'Unisoliert';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$de extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Virtuelle Maschine';
  @override
  String get badge => 'Standard';
  @override
  String get summary => 'Eine neue Tart-VM oder ein neuer Apple-Container. Der Standard, `isolation: strict`.';
  @override
  String get ownKernel => 'Eigener Kernel, eigene Festplatte und Prozesse';
  @override
  String get oneRunner => 'Standardmäßig ein Runner pro VM';
  @override
  String get lan => 'Apple-Container erreichen dein LAN';
  @override
  String get twoVms => 'Nur zwei macOS-VMs laufen gleichzeitig';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$de extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Sandbox';
  @override
  String get badge => 'Aufgaben';
  @override
  String get home => 'Kann weder deinen Benutzerordner noch andere Volumes lesen';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$de extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Keine';
  @override
  String get badge => 'Unisoliert';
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

// Path: settings.launch.modes
class _Translations$settings$launch$modes$de extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Fenster + Menüleiste';
  @override
  String get windowOnly => 'Nur Fenster';
  @override
  String get menuBarOnly => 'Nur Menüleiste';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$de extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Öffnet ein Flottenfenster und behält das ○ in der Menüleiste.';
  @override
  String get windowOnly => 'Eine normale App – kein Menüleistensymbol; das Schließen des Fensters beendet kinhin.';
  @override
  String get menuBarOnly => 'Die klassische Tray-App – öffne das Fenster jederzeit über das Menü.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$de extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Beim Anmelden öffnen';
  @override
  String get needsApproval =>
      'kinhin braucht deine Genehmigung, um bei der Anmeldung zu öffnen. Genehmige es in Systemeinstellungen → Allgemein → Anmeldeobjekte.';
  @override
  String notAdded({required Object reason}) =>
      'kinhin konnte nicht zu deinen Anmeldeobjekten hinzugefügt werden: ${reason}';
  @override
  String notRemoved({required Object reason}) =>
      'kinhin konnte nicht aus deinen Anmeldeobjekten entfernt werden: ${reason}';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$de extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Sandbox-Benutzer';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$de extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Diesen Mac vorbereiten';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$de extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Aktiviere eine, um Linux-Workflows auszuführen. Ohne tart ist das alles, was du brauchst.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$de extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart ist nicht installiert, daher ist ${runtime} für Linux-Jobs aktiviert. Du kannst das unten jederzeit ändern.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$de extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'VM-Isolation, kein Daemon, hohe Dichte, 8 GB/Instanz – nur Debian-/Ubuntu-basiertes Image, kein amd64, Beta.';
  @override
  String get docker =>
      'Höchste Dichte, wenn bereits ein Docker-Anbieter läuft; amd64 per Emulation mit Einschränkungen bei JIT/Go/Java/.NET; gemeinsamer Kernel.';
  @override
  String get tart =>
      'Volle Kontrolle: deine Distribution, Kernelmodule, langes sudo; geringste Dichte, 50 GB/Instanz, braucht ein ISO oder veröffentlichtes Image.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$de extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'Apple-Container-CLI (brew install container)';
  @override
  String get docker => 'Docker Desktop, OrbStack oder colima';
  @override
  String get tart => 'tart (auch für macOS-VMs)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$de extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Image';
  @override
  String get capacity => 'Kapazität';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$de extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Es ist nur eine Runtime aktiviert, daher gibt es nichts aufzuteilen. Aktiviere im vorherigen Schritt eine weitere (Docker, Apple-Container oder tart), um die Kapazität dieses Macs aufzuteilen.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$de extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Standardmäßig aus: Eine Repo-Datei bestimmt, was auf diesem Mac installiert wird.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$de extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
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

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$de extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Im Repo: .kinhin/config.yml';
  @override
  String get note =>
      'Committe dies als .kinhin/config.yml ins Repository und aktiviere es dann mit dem zweiten Snippet in config.yaml.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$de extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'In config.yaml: Repo-Datei berücksichtigen';
  @override
  String get note => 'Standardmäßig aus: Eine Repo-Datei bestimmt, was auf diesem Mac installiert wird.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$de extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'In config.yaml: Toolchains direkt aufgelistet';
  @override
  String get note => 'Keine Repo-Datei nötig. Diese Versionen gelten für jedes passende Repo.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$de extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml berücksichtigt';
  @override
  String get project => 'Projekt-Toolchains';
  @override
  String get none => 'Keine Toolchains';
  @override
  String get others => 'Keine Toolchains gebacken';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$de extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'Versionen stammen aus .kinhin/config.yml (oder der älteren .kinhin.yml) im Repo am Branch/Tag des jeweiligen Jobs. Wird verwendet, wenn ein Repo keine brauchbare Datei hat: die Projekt-Toolchains unten.';
  @override
  String get repoFile =>
      'Versionen stammen aus .kinhin/config.yml (oder der älteren .kinhin.yml) im Repo am Branch/Tag des jeweiligen Jobs. Ohne brauchbare Datei verwenden Jobs das Basis-Image.';
  @override
  String get project => 'Die .kinhin/config.yml des Repos wird ignoriert (repo_file ist aus); diese Versionen gelten.';
  @override
  String get none => 'Keine Toolchains in diesem Projekteintrag und repo_file ist aus: Jobs verwenden das Basis-Image.';
  @override
  String get others =>
      'Keine Toolchains gebacken: Jobs verwenden das Basis-Image (sie können pro Job weiterhin `kinhin-toolchain install` ausführen).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$de extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'Zwei angeheftete Sprachen. Repos, die zum selben Set führen, teilen sich ein Image.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$de extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Web-App mit pnpm und Playwright';
  @override
  String get note => 'pnpm und Playwright brauchen Node, daher ist auch node aufgeführt.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$de extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Flutter-Stack';
  @override
  String get note => 'macOS und Linux. Die Version nach @ ist die Flutter-SDK-Version.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$de extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native mit Node)';
  @override
  String get note => 'Der Expo-Stack braucht Node, daher steht node in den Specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$de extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM mit Gradle';
  @override
  String get note => 'gradle braucht ein JDK, daher ist auch java aufgeführt.';
}

// Path: tools.video.show
class _Translations$tools$video$show$de extends Translations$tools$video$show$en {
  _Translations$tools$video$show$de._(TranslationsDe root) : this._root = root, super.internal(root);

  final TranslationsDe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Im Finder zeigen';
}
