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
  late final _Translations$accounts$de accounts = _Translations$accounts$de._(_root);
  @override
  late final _Translations$fleet$de fleet = _Translations$fleet$de._(_root);
  @override
  late final _Translations$setup$de setup = _Translations$setup$de._(_root);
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
  String get pastePersonal => 'Persönliches Zugriffstoken einfügen';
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
