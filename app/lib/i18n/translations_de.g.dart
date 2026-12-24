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
  late final _Translations$isolation$de isolation = _Translations$isolation$de._(_root);
  @override
  late final _Translations$toolchains$de toolchains = _Translations$toolchains$de._(_root);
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
  String get copied => 'Kopiert';
  @override
  String copyNamed({required Object name}) => '${name} kopieren';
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
