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
class TranslationsFr extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsFr({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.fr,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <fr>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsFr _root = this; // ignore: unused_field

  @override
  TranslationsFr $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsFr(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$fr sections = _Translations$sections$fr._(_root);
  @override
  late final _Translations$shell$fr shell = _Translations$shell$fr._(_root);
  @override
  late final _Translations$common$fr common = _Translations$common$fr._(_root);
  @override
  late final _Translations$runtimes$fr runtimes = _Translations$runtimes$fr._(_root);
  @override
  late final _Translations$phases$fr phases = _Translations$phases$fr._(_root);
  @override
  late final _Translations$daemonStart$fr daemonStart = _Translations$daemonStart$fr._(_root);
  @override
  late final _Translations$jobs$fr jobs = _Translations$jobs$fr._(_root);
  @override
  late final _Translations$accounts$fr accounts = _Translations$accounts$fr._(_root);
  @override
  late final _Translations$diagnostics$fr diagnostics = _Translations$diagnostics$fr._(_root);
  @override
  late final _Translations$fleet$fr fleet = _Translations$fleet$fr._(_root);
  @override
  late final _Translations$intents$fr intents = _Translations$intents$fr._(_root);
  @override
  late final _Translations$isolation$fr isolation = _Translations$isolation$fr._(_root);
  @override
  late final _Translations$menu$fr menu = _Translations$menu$fr._(_root);
  @override
  late final _Translations$pipeline$fr pipeline = _Translations$pipeline$fr._(_root);
  @override
  late final _Translations$runtimesPage$fr runtimesPage = _Translations$runtimesPage$fr._(_root);
  @override
  late final _Translations$settings$fr settings = _Translations$settings$fr._(_root);
  @override
  late final _Translations$setup$fr setup = _Translations$setup$fr._(_root);
  @override
  late final _Translations$system$fr system = _Translations$system$fr._(_root);
  @override
  late final _Translations$tasks$fr tasks = _Translations$tasks$fr._(_root);
  @override
  late final _Translations$toolchains$fr toolchains = _Translations$toolchains$fr._(_root);
  @override
  late final _Translations$tools$fr tools = _Translations$tools$fr._(_root);
  @override
  late final _Translations$tray$fr tray = _Translations$tray$fr._(_root);
}

// Path: sections
class _Translations$sections$fr extends Translations$sections$en {
  _Translations$sections$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'Flotte';
  @override
  String get tasks => 'Tâches';
  @override
  String get runtimes => 'Runtimes';
  @override
  String get accounts => 'Comptes';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get isolation => 'Isolation';
  @override
  String get settings => 'Réglages';
}

// Path: shell
class _Translations$shell$fr extends Translations$shell$en {
  _Translations$shell$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get showSidebar => 'Afficher la barre latérale';
  @override
  String get hideSidebar => 'Masquer la barre latérale';
  @override
  String get sidebarNeedsRoom => 'Élargissez la fenêtre pour afficher la barre latérale';
  @override
  String notResponding({required Object reason}) => 'La flotte ne répond pas — ${reason}';
}

// Path: common
class _Translations$common$fr extends Translations$common$en {
  _Translations$common$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'Annuler';
  @override
  String get ok => 'OK';
  @override
  String get dismiss => 'Ignorer';
  @override
  String get delete => 'Supprimer';
  @override
  String get save => 'Enregistrer';
  @override
  String get back => 'Retour';
  @override
  String get close => 'Fermer';
  @override
  String get copy => 'Copier';
  @override
  String get copied => 'Copié';
  @override
  String copyNamed({required Object name}) => 'Copier ${name}';
  @override
  String deleteNamed({required Object name}) => 'Supprimer ${name}';
  @override
  String get working => 'En cours';
  @override
  String get add => 'Ajouter';
  @override
  String get remove => 'Retirer';
  @override
  String get edit => 'Édition';
  @override
  String get retry => 'Réessayer';
  @override
  String get refresh => 'Actualiser';
  @override
  String get apply => 'Appliquer';
  @override
  String get revert => 'Rétablir';
  @override
  String get showValue => 'Afficher la valeur';
  @override
  String get hideValue => 'Masquer la valeur';
}

// Path: runtimes
class _Translations$runtimes$fr extends Translations$runtimes$en {
  _Translations$runtimes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'Hôte';
}

// Path: phases
class _Translations$phases$fr extends Translations$phases$en {
  _Translations$phases$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get failed => 'échec';
}

// Path: daemonStart
class _Translations$daemonStart$fr extends Translations$daemonStart$en {
  _Translations$daemonStart$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get stillStarting => 'Le daemon en arrière-plan démarre encore. Rouvrez kinhin dans une minute.';
  @override
  String failed({required Object reason}) => 'kinhin n’a pas pu démarrer son daemon en arrière-plan : ${reason}';
  @override
  String get noAnswer => 'il ne répond pas';
  @override
  String get needsMove =>
      'kinhin n’a pas pu démarrer son daemon en arrière-plan : placez kinhin dans le dossier Applications, puis rouvrez-le.';
}

// Path: jobs
class _Translations$jobs$fr extends Translations$jobs$en {
  _Translations$jobs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Terminé.';
  @override
  String byHand({required Object command}) => '\nVous pouvez aussi l’exécuter dans le Terminal : ${command}';
  @override
  String get cancelled => 'Annulé.';
}

// Path: accounts
class _Translations$accounts$fr extends Translations$accounts$en {
  _Translations$accounts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$fr picker = _Translations$accounts$picker$fr._(_root);
  @override
  late final _Translations$accounts$status$fr status = _Translations$accounts$status$fr._(_root);
  @override
  late final _Translations$accounts$card$fr card = _Translations$accounts$card$fr._(_root);
  @override
  late final _Translations$accounts$scopeLabel$fr scopeLabel = _Translations$accounts$scopeLabel$fr._(_root);
  @override
  late final _Translations$accounts$scopeHint$fr scopeHint = _Translations$accounts$scopeHint$fr._(_root);
  @override
  late final _Translations$accounts$serverHint$fr serverHint = _Translations$accounts$serverHint$fr._(_root);
  @override
  late final _Translations$accounts$removal$fr removal = _Translations$accounts$removal$fr._(_root);
  @override
  late final _Translations$accounts$more$fr more = _Translations$accounts$more$fr._(_root);
  @override
  late final _Translations$accounts$needs$fr needs = _Translations$accounts$needs$fr._(_root);
}

// Path: diagnostics
class _Translations$diagnostics$fr extends Translations$diagnostics$en {
  _Translations$diagnostics$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$panes$fr panes = _Translations$diagnostics$panes$fr._(_root);
  @override
  late final _Translations$diagnostics$health$fr health = _Translations$diagnostics$health$fr._(_root);
  @override
  late final _Translations$diagnostics$checks$fr checks = _Translations$diagnostics$checks$fr._(_root);
  @override
  late final _Translations$diagnostics$posture$fr posture = _Translations$diagnostics$posture$fr._(_root);
  @override
  late final _Translations$diagnostics$healing$fr healing = _Translations$diagnostics$healing$fr._(_root);
  @override
  late final _Translations$diagnostics$outcomes$fr outcomes = _Translations$diagnostics$outcomes$fr._(_root);
  @override
  late final _Translations$diagnostics$keychain$fr keychain = _Translations$diagnostics$keychain$fr._(_root);
  @override
  late final _Translations$diagnostics$logs$fr logs = _Translations$diagnostics$logs$fr._(_root);
  @override
  late final _Translations$diagnostics$suites$fr suites = _Translations$diagnostics$suites$fr._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$fr benchmarks = _Translations$diagnostics$benchmarks$fr._(_root);
  @override
  late final _Translations$diagnostics$containers$fr containers = _Translations$diagnostics$containers$fr._(_root);
  @override
  late final _Translations$diagnostics$tools$fr tools = _Translations$diagnostics$tools$fr._(_root);
}

// Path: fleet
class _Translations$fleet$fr extends Translations$fleet$en {
  _Translations$fleet$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$fr state = _Translations$fleet$state$fr._(_root);
  @override
  late final _Translations$fleet$actions$fr actions = _Translations$fleet$actions$fr._(_root);
  @override
  late final _Translations$fleet$actionNamed$fr actionNamed = _Translations$fleet$actionNamed$fr._(_root);
  @override
  late final _Translations$fleet$actionFailed$fr actionFailed = _Translations$fleet$actionFailed$fr._(_root);
  @override
  late final _Translations$fleet$notes$fr notes = _Translations$fleet$notes$fr._(_root);
  @override
  late final _Translations$fleet$deleteInstance$fr deleteInstance = _Translations$fleet$deleteInstance$fr._(_root);
  @override
  late final _Translations$fleet$summary$fr summary = _Translations$fleet$summary$fr._(_root);
  @override
  late final _Translations$fleet$lane$fr lane = _Translations$fleet$lane$fr._(_root);
  @override
  late final _Translations$fleet$jobs$fr jobs = _Translations$fleet$jobs$fr._(_root);
  @override
  late final _Translations$fleet$queue$fr queue = _Translations$fleet$queue$fr._(_root);
  @override
  String get daemonBadge => 'daemon en arrière-plan';
  @override
  late final _Translations$fleet$eta$fr eta = _Translations$fleet$eta$fr._(_root);
}

// Path: intents
class _Translations$intents$fr extends Translations$intents$en {
  _Translations$intents$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$fr status = _Translations$intents$status$fr._(_root);
  @override
  late final _Translations$intents$pause$fr pause = _Translations$intents$pause$fr._(_root);
  @override
  late final _Translations$intents$resume$fr resume = _Translations$intents$resume$fr._(_root);
  @override
  late final _Translations$intents$start$fr start = _Translations$intents$start$fr._(_root);
  @override
  late final _Translations$intents$stop$fr stop = _Translations$intents$stop$fr._(_root);
  @override
  late final _Translations$intents$vm$fr vm = _Translations$intents$vm$fr._(_root);
  @override
  late final _Translations$intents$diagnosis$fr diagnosis = _Translations$intents$diagnosis$fr._(_root);
  @override
  late final _Translations$intents$autoResume$fr autoResume = _Translations$intents$autoResume$fr._(_root);
  @override
  late final _Translations$intents$doctor$fr doctor = _Translations$intents$doctor$fr._(_root);
}

// Path: isolation
class _Translations$isolation$fr extends Translations$isolation$en {
  _Translations$isolation$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'Ouvrir config.yaml';
  @override
  late final _Translations$isolation$banner$fr banner = _Translations$isolation$banner$fr._(_root);
  @override
  late final _Translations$isolation$reach$fr reach = _Translations$isolation$reach$fr._(_root);
  @override
  late final _Translations$isolation$levels$fr levels = _Translations$isolation$levels$fr._(_root);
  @override
  late final _Translations$isolation$jobs$fr jobs = _Translations$isolation$jobs$fr._(_root);
  @override
  late final _Translations$isolation$accounts$fr accounts = _Translations$isolation$accounts$fr._(_root);
  @override
  late final _Translations$isolation$runners$fr runners = _Translations$isolation$runners$fr._(_root);
  @override
  late final _Translations$isolation$profile$fr profile = _Translations$isolation$profile$fr._(_root);
  @override
  late final _Translations$isolation$cache$fr cache = _Translations$isolation$cache$fr._(_root);
  @override
  late final _Translations$isolation$engine$fr engine = _Translations$isolation$engine$fr._(_root);
  @override
  late final _Translations$isolation$ownUser$fr ownUser = _Translations$isolation$ownUser$fr._(_root);
  @override
  late final _Translations$isolation$users$fr users = _Translations$isolation$users$fr._(_root);
  @override
  late final _Translations$isolation$host$fr host = _Translations$isolation$host$fr._(_root);
}

// Path: menu
class _Translations$menu$fr extends Translations$menu$en {
  _Translations$menu$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$fr app = _Translations$menu$app$fr._(_root);
  @override
  late final _Translations$menu$edit$fr edit = _Translations$menu$edit$fr._(_root);
  @override
  late final _Translations$menu$window$fr window = _Translations$menu$window$fr._(_root);
  @override
  late final _Translations$menu$help$fr help = _Translations$menu$help$fr._(_root);
}

// Path: pipeline
class _Translations$pipeline$fr extends Translations$pipeline$en {
  _Translations$pipeline$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  late final _Translations$pipeline$states$fr states = _Translations$pipeline$states$fr._(_root);
  @override
  String get thisVm => 'cette VM';
  @override
  String get loading => 'Chargement…';
  @override
  String get none => 'Aucun job ne s’exécute sur cette VM.';
  @override
  String get ended => 'Ce job est terminé ; dernier état connu affiché.';
  @override
  String jobsOnly({required Object forge}) => '${forge} signale des jobs, pas des étapes individuelles.';
  @override
  String get wholeJob => 'Sortie du job entier';
  @override
  String get loadingOutput => 'Chargement de la sortie…';
  @override
  String get notStarted => 'Pas encore démarré.';
  @override
  String noJobOutput({required Object forge}) => '${forge} n’a (encore) aucune sortie pour ce job.';
  @override
  String noStepOutput({required Object forge}) => '${forge} n’a (encore) aucune sortie pour cette étape.';
  @override
  String get noOutput => 'Aucune sortie pour l’instant.';
  @override
  String get truncated => 'Seule la sortie la plus récente est affichée.';
  @override
  String get allJobs => 'Tous les jobs';
  @override
  String get openInBrowser => 'Ouvrir dans le navigateur';
}

// Path: runtimesPage
class _Translations$runtimesPage$fr extends Translations$runtimesPage$en {
  _Translations$runtimesPage$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$runtimesPage$configProblem$fr configProblem = _Translations$runtimesPage$configProblem$fr._(
    _root,
  );
  @override
  String get editYaml => 'Modifier le YAML…';
  @override
  String get updateFailed => 'Impossible de mettre à jour la config de routage';
  @override
  String labels({required Object labels}) => 'labels : ${labels}';
  @override
  String get thisMac => 'Hôte (ce Mac)';
  @override
  String get appleContainer => 'Conteneur Apple';
  @override
  late final _Translations$runtimesPage$capacity$fr capacity = _Translations$runtimesPage$capacity$fr._(_root);
  @override
  late final _Translations$runtimesPage$idle$fr idle = _Translations$runtimesPage$idle$fr._(_root);
  @override
  late final _Translations$runtimesPage$apply$fr apply = _Translations$runtimesPage$apply$fr._(_root);
  @override
  late final _Translations$runtimesPage$split$fr split = _Translations$runtimesPage$split$fr._(_root);
  @override
  late final _Translations$runtimesPage$card$fr card = _Translations$runtimesPage$card$fr._(_root);
  @override
  late final _Translations$runtimesPage$tool$fr tool = _Translations$runtimesPage$tool$fr._(_root);
  @override
  late final _Translations$runtimesPage$image$fr image = _Translations$runtimesPage$image$fr._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$fr rebuild = _Translations$runtimesPage$rebuild$fr._(_root);
  @override
  late final _Translations$runtimesPage$images$fr images = _Translations$runtimesPage$images$fr._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$fr tartLinux = _Translations$runtimesPage$tartLinux$fr._(_root);
  @override
  late final _Translations$runtimesPage$docker$fr docker = _Translations$runtimesPage$docker$fr._(_root);
  @override
  late final _Translations$runtimesPage$pools$fr pools = _Translations$runtimesPage$pools$fr._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$fr poolSheet = _Translations$runtimesPage$poolSheet$fr._(_root);
  @override
  late final _Translations$runtimesPage$routes$fr routes = _Translations$runtimesPage$routes$fr._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$fr addRoute = _Translations$runtimesPage$addRoute$fr._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$fr editConfig = _Translations$runtimesPage$editConfig$fr._(_root);
  @override
  late final _Translations$runtimesPage$install$fr install = _Translations$runtimesPage$install$fr._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$fr homebrew = _Translations$runtimesPage$homebrew$fr._(_root);
  @override
  late final _Translations$runtimesPage$linux$fr linux = _Translations$runtimesPage$linux$fr._(_root);
}

// Path: settings
class _Translations$settings$fr extends Translations$settings$en {
  _Translations$settings$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'Non enregistré — ${reason}';
  @override
  String get notApplied => 'Modification de config non appliquée';
  @override
  late final _Translations$settings$language$fr language = _Translations$settings$language$fr._(_root);
  @override
  late final _Translations$settings$launch$fr launch = _Translations$settings$launch$fr._(_root);
  @override
  late final _Translations$settings$updates$fr updates = _Translations$settings$updates$fr._(_root);
  @override
  late final _Translations$settings$commandLine$fr commandLine = _Translations$settings$commandLine$fr._(_root);
  @override
  late final _Translations$settings$files$fr files = _Translations$settings$files$fr._(_root);
  @override
  late final _Translations$settings$telemetry$fr telemetry = _Translations$settings$telemetry$fr._(_root);
  @override
  late final _Translations$settings$webhook$fr webhook = _Translations$settings$webhook$fr._(_root);
  @override
  late final _Translations$settings$daemon$fr daemon = _Translations$settings$daemon$fr._(_root);
  @override
  late final _Translations$settings$sandbox$fr sandbox = _Translations$settings$sandbox$fr._(_root);
  @override
  late final _Translations$settings$reset$fr reset = _Translations$settings$reset$fr._(_root);
  @override
  late final _Translations$settings$feedback$fr feedback = _Translations$settings$feedback$fr._(_root);
  @override
  late final _Translations$settings$support$fr support = _Translations$settings$support$fr._(_root);
}

// Path: setup
class _Translations$setup$fr extends Translations$setup$en {
  _Translations$setup$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'Étape ${n} sur ${total} — ${title}';
  @override
  late final _Translations$setup$steps$fr steps = _Translations$setup$steps$fr._(_root);
  @override
  late final _Translations$setup$buttons$fr buttons = _Translations$setup$buttons$fr._(_root);
  @override
  String get startFailed => 'Impossible de démarrer la flotte';
  @override
  late final _Translations$setup$blockers$fr blockers = _Translations$setup$blockers$fr._(_root);
  @override
  late final _Translations$setup$mac$fr mac = _Translations$setup$mac$fr._(_root);
  @override
  late final _Translations$setup$linux$fr linux = _Translations$setup$linux$fr._(_root);
  @override
  late final _Translations$setup$tools$fr tools = _Translations$setup$tools$fr._(_root);
  @override
  late final _Translations$setup$install$fr install = _Translations$setup$install$fr._(_root);
  @override
  String notSaved({required Object reason}) => 'Non enregistré — ${reason}';
  @override
  late final _Translations$setup$review$fr review = _Translations$setup$review$fr._(_root);
  @override
  late final _Translations$setup$runsOn$fr runsOn = _Translations$setup$runsOn$fr._(_root);
  @override
  late final _Translations$setup$tune$fr tune = _Translations$setup$tune$fr._(_root);
}

// Path: system
class _Translations$system$fr extends Translations$system$en {
  _Translations$system$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin requiert votre attention';
  @override
  String get notResponding => 'La flotte kinhin ne répond pas';
  @override
  String get fixedProblem => 'kinhin a corrigé un problème';
  @override
  String get servingJobs => 'kinhin traite des jobs CI';
  @override
  late final _Translations$system$failure$fr failure = _Translations$system$failure$fr._(_root);
}

// Path: tasks
class _Translations$tasks$fr extends Translations$tasks$en {
  _Translations$tasks$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Jobs Cron et tâches ponctuelles, chacun s’exécute de son côté.';
  @override
  String get newTask => 'Nouvelle tâche…';
  @override
  String get stopped =>
      'Le démon kinhin n’est pas en cours d’exécution, aucune tâche planifiée ne démarrera. Les exécutions manquées suivent le réglage d’exécution manquée de chaque tâche à son retour.';
  @override
  String get openDaemonSettings => 'Ouvrir les réglages du démon';
  @override
  String get readOnly => 'Les tâches sont en lecture seule jusqu’au retour du démon.';
  @override
  String get openConfig => 'Ouvrir config.yaml';
  @override
  late final _Translations$tasks$empty$fr empty = _Translations$tasks$empty$fr._(_root);
  @override
  String caughtUp({required Object name}) =>
      'Une exécution planifiée a été manquée. ${name} s’est exécutée une fois pour rattraper son retard.';
  @override
  String missedRun({required Object name}) =>
      '${name} a manqué une exécution planifiée pendant que kinhin n’était pas en cours d’exécution.';
  @override
  String get seeRun => 'Voir l’exécution';
  @override
  late final _Translations$tasks$gallery$fr gallery = _Translations$tasks$gallery$fr._(_root);
  @override
  late final _Translations$tasks$tiles$fr tiles = _Translations$tasks$tiles$fr._(_root);
  @override
  late final _Translations$tasks$list$fr list = _Translations$tasks$list$fr._(_root);
  @override
  String get back => '‹ Toutes les tâches';
  @override
  String get runNow => 'Exécuter maintenant';
  @override
  String runNamed({required Object name}) => 'Exécuter ${name} maintenant';
  @override
  String get edit => 'Modifier…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · prochaine exécution ${time}';
  @override
  late final _Translations$tasks$places$fr places = _Translations$tasks$places$fr._(_root);
  @override
  late final _Translations$tasks$states$fr states = _Translations$tasks$states$fr._(_root);
  @override
  late final _Translations$tasks$triggers$fr triggers = _Translations$tasks$triggers$fr._(_root);
  @override
  late final _Translations$tasks$reasons$fr reasons = _Translations$tasks$reasons$fr._(_root);
  @override
  late final _Translations$tasks$schedule$fr schedule = _Translations$tasks$schedule$fr._(_root);
  @override
  late final _Translations$tasks$overlap$fr overlap = _Translations$tasks$overlap$fr._(_root);
  @override
  late final _Translations$tasks$whenMissed$fr whenMissed = _Translations$tasks$whenMissed$fr._(_root);
  @override
  late final _Translations$tasks$check$fr check = _Translations$tasks$check$fr._(_root);
  @override
  late final _Translations$tasks$history$fr history = _Translations$tasks$history$fr._(_root);
  @override
  late final _Translations$tasks$log$fr log = _Translations$tasks$log$fr._(_root);
  @override
  late final _Translations$tasks$artifacts$fr artifacts = _Translations$tasks$artifacts$fr._(_root);
  @override
  late final _Translations$tasks$settings$fr settings = _Translations$tasks$settings$fr._(_root);
  @override
  late final _Translations$tasks$isolationDetail$fr isolationDetail = _Translations$tasks$isolationDetail$fr._(_root);
  @override
  late final _Translations$tasks$form$fr form = _Translations$tasks$form$fr._(_root);
  @override
  late final _Translations$tasks$command$fr command = _Translations$tasks$command$fr._(_root);
}

// Path: toolchains
class _Translations$toolchains$fr extends Translations$toolchains$en {
  _Translations$toolchains$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$fr guide = _Translations$toolchains$guide$fr._(_root);
  @override
  late final _Translations$toolchains$repos$fr repos = _Translations$toolchains$repos$fr._(_root);
  @override
  late final _Translations$toolchains$images$fr images = _Translations$toolchains$images$fr._(_root);
  @override
  late final _Translations$toolchains$inspect$fr inspect = _Translations$toolchains$inspect$fr._(_root);
  @override
  late final _Translations$toolchains$base$fr base = _Translations$toolchains$base$fr._(_root);
  @override
  late final _Translations$toolchains$catalog$fr catalog = _Translations$toolchains$catalog$fr._(_root);
}

// Path: tools
class _Translations$tools$fr extends Translations$tools$en {
  _Translations$tools$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$fr workflow = _Translations$tools$workflow$fr._(_root);
  @override
  late final _Translations$tools$video$fr video = _Translations$tools$video$fr._(_root);
}

// Path: tray
class _Translations$tray$fr extends Translations$tray$en {
  _Translations$tray$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$fr label = _Translations$tray$label$fr._(_root);
  @override
  String get instances => 'VM';
  @override
  String get noInstances => '  (aucune VM)';
  @override
  String taskRunning({required Object name, required Object place}) => '  En cours : ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  Suivant : ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  Dernier échec : ${name} · ${time}';
  @override
  String get notScheduled => '  Non planifiée — le démon n’est pas en cours d’exécution';
  @override
  String get runTask => 'Exécuter une tâche';
  @override
  String get runFailed => 'Impossible de demander l’exécution';
  @override
  String get openTasks => 'Ouvrir les tâches…';
  @override
  String get open => 'Ouvrir kinhin';
  @override
  String get setup => 'Configuration…';
  @override
  String get settings => 'Réglages…';
  @override
  String get start => 'Démarrer la flotte';
  @override
  String get stop => 'Arrêter la flotte';
  @override
  String get pause => 'Mettre la flotte en pause';
  @override
  String get resume => 'Reprendre la flotte';
  @override
  String update({required Object version}) => 'Mise à jour disponible — kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (à jour)';
  @override
  String get logs => 'Ouvrir les journaux';
  @override
  String get support => 'Soutenir kinhin…';
  @override
  String get quit => 'Quitter';
}

// Path: accounts.picker
class _Translations$accounts$picker$fr extends Translations$accounts$picker$en {
  _Translations$accounts$picker$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Où se trouve votre code ?';
  @override
  String get hint => 'Sélectionnez chaque forge que kinhin doit servir ; chacune a sa propre carte ci-dessous.';
  @override
  String get experimental => 'Expérimental';
}

// Path: accounts.status
class _Translations$accounts$status$fr extends Translations$accounts$status$en {
  _Translations$accounts$status$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'Pas encore connecté.';
  @override
  String get noToken => 'Aucun jeton — collez-en un pour vous connecter.';
  @override
  late final _Translations$accounts$status$stored$fr stored = _Translations$accounts$status$stored$fr._(_root);
  @override
  late final _Translations$accounts$status$locked$fr locked = _Translations$accounts$status$locked$fr._(_root);
  @override
  String needsServer({required Object forge}) => 'Saisissez d’abord l’adresse de votre serveur ${forge}.';
  @override
  String get needsToken => 'Collez d’abord un jeton.';
  @override
  String get checking => 'Vérification du jeton…';
  @override
  String refused({required Object reason, required Object needs}) =>
      'Ce jeton n’a pas fonctionné — ${reason}\nIl nécessite — ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: 'Connecté ✓ — ${n} dépôts visibles. Choisissez-en un ci-dessous.',
    one: 'Connecté ✓ — ${n} dépôt visible. Choisissez-en un ci-dessous.',
    other: 'Connecté ✓ — ${n} dépôts visibles. Choisissez-en un ci-dessous.',
  );
  @override
  String serving({required Object scope}) => 'Sert maintenant ${scope} ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => 'Sert maintenant ${scope} sur ${forge} ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'Impossible d’enregistrer le jeton — ${reason}';
  @override
  String notSaved({required Object reason}) => 'Non enregistré — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossible de retirer — ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$fr extends Translations$accounts$card$en {
  _Translations$accounts$card$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => 'Adresse du serveur ${forge}';
  @override
  String tokenOf({required Object name}) => 'Jeton d’accès ${name}';
  @override
  String pasteToken({required Object forge}) => 'Collez un jeton d’accès ${forge}';
  @override
  String get connect => 'Connecter';
  @override
  String get replace => 'Remplacer';
  @override
  String get connectFirst => 'Connectez-vous d’abord pour choisir un dépôt';
  @override
  String scopeOf({required Object forge}) => 'Dépôt ou organisation ${forge} à servir';
  @override
  late final _Translations$accounts$card$gitHubHint$fr gitHubHint = _Translations$accounts$card$gitHubHint$fr._(_root);
  @override
  late final _Translations$accounts$card$hint$fr hint = _Translations$accounts$card$hint$fr._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$fr extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Dépôt ou organisation';
  @override
  String get gitlab => 'Groupe ou projet';
  @override
  String get buildkite => 'Organisation et cluster';
  @override
  String get azuredevops => 'Pool d’agents';
  @override
  String get bitbucket => 'Workspace ou workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$fr extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name, ou le nom d’une organisation';
  @override
  String get gitlab => 'groupe/sous-groupe ou groupe/projet';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'nom du pool d’agents';
  @override
  String get bitbucket => 'workspace, ou workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$fr extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'p. ex. https://github.example.com ou https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (facultatif)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$fr extends Translations$accounts$removal$en {
  _Translations$accounts$removal$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => 'Ne plus servir ${name} ?';
  @override
  String get message => 'Cela retire son compte et son jeton.';
  @override
  String get confirm => 'Retirer le compte et le jeton';
}

// Path: accounts.more
class _Translations$accounts$more$fr extends Translations$accounts$more$en {
  _Translations$accounts$more$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Autres comptes…';
  @override
  String get subtitle =>
      'Servez des comptes supplémentaires (une autre organisation, un second serveur, un groupe GitLab) avec leurs propres jetons.';
  @override
  String get add => 'Ajouter un compte';
  @override
  String get name => 'Nom';
  @override
  String get nameHint => 'nom, p. ex. work';
  @override
  String get addButton => 'Ajouter un compte';
  @override
  String added({required Object name}) => '« ${name} » ajouté — collez son jeton ci-dessous.';
  @override
  String removed({required Object name}) => '« ${name} » retiré.';
  @override
  String notAdded({required Object reason}) => 'Non ajouté — ${reason}';
  @override
  String needsServer({required Object forge}) => 'Non ajouté — saisissez l’adresse du serveur ${forge}.';
}

// Path: accounts.needs
class _Translations$accounts$needs$fr extends Translations$accounts$needs$en {
  _Translations$accounts$needs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Autorisations du jeton requises';
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$fr extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get benchmarks => 'Benchmarks';
  @override
  String get containers => 'Conteneurs';
  @override
  String get tools => 'Outils';
  @override
  String get isolation => 'Isolation';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$fr extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get probingMac => 'Analyse de ce Mac…';
  @override
  String checked({required Object time}) => 'Vérifié à ${time}';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$fr extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Hôte';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cœurs · ${memory} Go de RAM · ${disk} Go libres · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cœurs · ${memory} Go de RAM · ${disk} Go libres · Intel';
  @override
  String get clt => 'Outils en ligne de commande';
  @override
  String get tart => 'Tart (VM macOS)';
  @override
  String get healthy => 'sain';
  @override
  String fix({required Object command}) => 'Correctif : ${command}';
  @override
  String get baseImage => 'Image de base (VM macOS)';
  @override
  String get container => 'Conteneur Apple (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'prêt — image ${image}';
  @override
  String containerImageMissing({required Object image}) =>
      'image ${image} pas encore construite (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) =>
      'image ${image} pas encore construite (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'non pris en charge sur ce Mac — ${reason}';
  @override
  String get images => 'Espace disque des images';
  @override
  String get unusedImages => 'Images inutilisées';
  @override
  String get capacity => 'Capacité';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VM · ${slots} emplacements de job — ${limit}';
  @override
  String get diskPressure => 'Pression sur le disque';
  @override
  String get isolation => 'Isolation et transport';
  @override
  String softnetMissing({required Object fix}) =>
      'Softnet est requis mais n’est pas installé — ${fix}. Les VM des runners ne démarreront pas.';
  @override
  String get softnetOn => 'Softnet activé — les VM de runner sont isolées entre elles et du réseau local';
  @override
  String get softnetStrict => 'Softnet activé pour les VM strict uniquement — les autres VM partagent un réseau';
  @override
  String get softnetOff => 'Softnet désactivé — les VM de runner partagent un seul réseau';
  @override
  String get toolchainCache => 'Cache des toolchains';
  @override
  String cached({required Object size}) => '${size} en cache';
  @override
  String cachedEmpty({required Object size}) =>
      '${size} en cache — partagé avec les runners mais vide (lancez image prepare)';
  @override
  String get projectImages => 'Images de projet';
  @override
  late final _Translations$diagnostics$checks$parts$fr parts = _Translations$diagnostics$checks$parts$fr._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$fr extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'requis mais non installé — les VM ne démarreront pas';
  @override
  String get softnetStrict => 'activé pour les VM strict uniquement — les autres VM partagent un réseau';
  @override
  String get runnerSandbox => 'Bac à sable des runners';
  @override
  String get runnerSandboxOn => 'activé — chaque runner d’un invité Linux non strict est isolé dans un bac à sable';
  @override
  String get off => 'désactivé';
  @override
  String get hostileSuiteDetail =>
      'exécutée — une tâche en bac à sable exécutée sous votre utilisateur peut lire les variables de vos autres programmes (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$fr extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Auto-correction';
  @override
  String get off => 'Désactivé — kinhin ne corrige pas les problèmes de lui-même (healing.enabled est false).';
  @override
  String get automatic => 'Les correctifs sûrs s’appliquent automatiquement ; les autres attendent votre approbation.';
  @override
  String get approvalOnly => 'Approbation uniquement : chaque correctif attend votre accord.';
  @override
  String advisor({required Object name}) => 'Conseiller : ${name}';
  @override
  String get noAdvisor => 'Règles uniquement — aucun conseiller disponible.';
  @override
  String get waiting => 'En attente de votre approbation';
  @override
  String get needsYou => 'Votre intervention';
  @override
  String get fixing => 'Correction en cours';
  @override
  String get recent => 'Récents';
  @override
  String get quiet => 'Rien à corriger pour l’instant.';
  @override
  String get approve => 'Approuver';
  @override
  String reasoning({required Object text}) => 'Raisonnement du conseiller : ${text}';
  @override
  String approveFailed({required Object id}) => 'Impossible d’approuver le correctif ${id}';
  @override
  String dismissFailed({required Object id}) => 'Impossible d’ignorer ${id}';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$fr extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'Approbation requise';
  @override
  String get running => 'En cours';
  @override
  String get succeeded => 'Corrigé';
  @override
  String get failed => 'Échec du correctif';
  @override
  String get surfaced => 'Votre intervention';
  @override
  String get dismissed => 'Ignoré';
  @override
  String get resolved => 'Disparu';
  @override
  String get expired => 'Expiré';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$fr extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Accès au trousseau';
  @override
  String get subtitle =>
      'Rétablissez l’accès de cette version aux jetons enregistrés par une version précédente. Cliquez sur « Toujours autoriser » à chaque demande.';
  @override
  String get restore => 'Rétablir l’accès au trousseau';
  @override
  String get restoring => 'Rétablissement…';
  @override
  String get environment => 'Mode environnement : aucun accès au trousseau à réparer.';
  @override
  String get empty => 'Aucun élément trouvé dans le trousseau.';
  @override
  String restored({required Object count, required Object total}) =>
      'Accès rétabli à ${count} élément(s) sur ${total}. Vérifié dans un nouveau processus.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      '${count} sur ${total} rétablis ; toujours bloqués : ${names}. Cliquez sur « Toujours autoriser » à chaque demande et recommencez.';
  @override
  String unverified({required Object count, required Object total}) =>
      '${count} élément(s) sur ${total} lus via la demande d’accès. Vérification impossible dans un nouveau processus.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      '${count} élément(s) sur ${total} lus ; la demande a échoué pour : ${names}. Vérification impossible dans un nouveau processus. Cliquez sur « Toujours autoriser » à chaque demande et recommencez.';
  @override
  String gone({required Object names}) => 'Absents du trousseau désormais : ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$fr extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get search => 'Rechercher dans les journaux (message, composant, niveau)';
  @override
  String get searchShort => 'Rechercher dans les journaux';
  @override
  String get level => 'Filtrer par niveau de journal';
  @override
  String get all => 'Tout';
  @override
  String get info => 'Info+';
  @override
  String get warnings => 'Avertissements+';
  @override
  String get errors => 'Erreurs';
  @override
  String get follow => 'Suivre';
  @override
  String lines({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} lignes',
    one: '${n} ligne',
    other: '${n} lignes',
  );
  @override
  String get empty => 'Aucune ligne de journal.';
  @override
  String get noMatch => 'Aucune ligne ne correspond.';
  @override
  String get output => 'Sortie du journal';
  @override
  String get openFolder => 'Ouvrir le dossier des journaux';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$fr extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'Démarrage';
  @override
  String get bootDetail => 'Temps de démarrage de chaque runtime';
  @override
  String get casual => 'Occasionnel';
  @override
  String get casualDetail => 'E/S de fichiers, git et un build Swift dans un invité';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'Builds xcodebuild complets et incrémentaux';
  @override
  String get large => 'Grand';
  @override
  String get largeDetail => 'Débit disque de plusieurs gigaoctets et CPU multicœur';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get toolchainsDetail => 'Installer, vérifier et construire avec chaque toolchain du catalogue';
  @override
  String get video => 'Vidéo';
  @override
  String get videoDetail => 'Téléchargement d’image, builds vidéo à froid et en cache dans un conteneur';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$fr extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitleMac =>
      'Mesurez la vitesse de démarrage des runtimes, d’exécution des charges et d’installation des toolchains sur ce Mac. Les VM et conteneurs temporaires sont supprimés ensuite.';
  @override
  String lastRun({required Object when, required Object chip}) => 'Dernière exécution ${when} sur ${chip}';
  @override
  String get quick => 'Rapide';
  @override
  String get thorough => 'Approfondi';
  @override
  String get run => 'Lancer…';
  @override
  String get toolchainsWarning =>
      'Une exécution approfondie des toolchains installe chaque outil du catalogue sur un invité neuf et prend de 15 à 30 minutes, voire plus.';
  @override
  String get confirmTitle => 'Lancer le benchmark ?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many:
        'La flotte compte ${n} VM actives. Elle est mise en pause pendant le benchmark puis reprise ; les VM occupées terminent d’abord leurs jobs.',
    one:
        'La flotte compte ${n} VM active. Elle est mise en pause pendant le benchmark puis reprise ; les VM occupées terminent d’abord leurs jobs.',
    other:
        'La flotte compte ${n} VM actives. Elle est mise en pause pendant le benchmark puis reprise ; les VM occupées terminent d’abord leurs jobs.',
  );
  @override
  String get confirmIdle => 'Le benchmark crée des VM et conteneurs temporaires et les supprime à la fin.';
  @override
  String get confirm => 'Lancer';
  @override
  String get finished => 'Benchmark terminé.';
  @override
  String get cancelled => 'Benchmark annulé.';
  @override
  String get running => 'En cours';
  @override
  String skipped({required Object reason}) => 'Ignoré — ${reason}';
  @override
  String failed({required Object reason}) => 'Échec — ${reason}';
  @override
  String get stepSkipped => 'ignoré';
  @override
  String get tool => 'Outil';
  @override
  String get install => 'Installer';
  @override
  String get verify => 'Vérifier';
  @override
  String get workload => 'Charge';
  @override
  String sortBy({required Object column}) => 'Trier par ${column}';
  @override
  String get history => 'Historique';
  @override
  String get historyHint => 'Les rapports les plus récents sont conservés ; cliquez sur l’un d’eux pour le voir.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$fr extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'Outil';
  @override
  String get title => 'Conteneurs';
  @override
  String get volumes => 'Volumes';
  @override
  String get appleContainer => 'Conteneur Apple';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'Aucun conteneur.';
  @override
  String get noVolumes => 'Aucun volume.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} n’est pas installé sur ce Mac. Installez Docker Desktop, OrbStack ou colima, ou la CLI container d’Apple.';
  @override
  String get start => 'Démarrer';
  @override
  String get stop => 'Arrêter';
  @override
  String get restart => 'Redémarrer';
  @override
  String get delete => 'Supprimer…';
  @override
  String startNamed({required Object name}) => 'Démarrer le conteneur ${name}';
  @override
  String stopNamed({required Object name}) => 'Arrêter le conteneur ${name}';
  @override
  String restartNamed({required Object name}) => 'Redémarrer le conteneur ${name}';
  @override
  String deleteNamed({required Object name}) => 'Supprimer le conteneur ${name}';
  @override
  String deleteVolumeNamed({required Object name}) => 'Supprimer le volume ${name}';
  @override
  String stopTitle({required Object name}) => 'Arrêter le conteneur « ${name} » ?';
  @override
  String get stopMessage => 'Il semble s’agir d’un runner CI kinhin — l’arrêter annule le job en cours.';
  @override
  String restartTitle({required Object name}) => 'Redémarrer le conteneur « ${name} » ?';
  @override
  String get restartMessage => 'Il semble s’agir d’un runner CI kinhin — le redémarrer annule le job en cours.';
  @override
  String deleteTitle({required Object name}) => 'Supprimer le conteneur « ${name} » ?';
  @override
  String deleteMessage({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Cette action est irréversible.';
  @override
  String deleteRunning({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Il est en cours d’exécution et sera d’abord arrêté. Cette action est irréversible.';
  @override
  String deleteRunner({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Il semble s’agir d’un runner CI kinhin : le supprimer annule le job en cours. Cette action est irréversible.';
  @override
  String deleteRunningRunner({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Il est en cours d’exécution et sera d’abord arrêté. Il semble s’agir d’un runner CI kinhin : le supprimer annule le job en cours. Cette action est irréversible.';
  @override
  String deleted({required Object name}) => 'Conteneur « ${name} » supprimé.';
  @override
  String deleteVolumeTitle({required Object name}) => 'Supprimer le volume « ${name} » ?';
  @override
  String get deleteVolumeMessage =>
      'Le volume et toutes les données qu’il contient seront définitivement supprimés. Cette action est irréversible.';
  @override
  String deletedVolume({required Object name}) => 'Volume « ${name} » supprimé.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$fr extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'Choisir un fichier de workflow…';
  @override
  String get makeVideo => 'Créer une vidéo…';
}

// Path: fleet.state
class _Translations$fleet$state$fr extends Translations$fleet$state$en {
  _Translations$fleet$state$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Vérification…';
  @override
  String get running => 'En cours';
  @override
  String get starting => 'Démarrage…';
  @override
  String get stopping => 'Arrêt…';
}

// Path: fleet.actions
class _Translations$fleet$actions$fr extends Translations$fleet$actions$en {
  _Translations$fleet$actions$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Démarrer';
  @override
  String get stop => 'Arrêter';
  @override
  String get pause => 'Pause';
  @override
  String get resume => 'Reprendre';
  @override
  String get runNext => 'Lancer ensuite';
  @override
  String get clearNext => 'Retirer';
  @override
  String get pipeline => 'Pipeline';
  @override
  String get viewJob => 'Voir le job';
  @override
  String get requeue => 'Remettre en file';
  @override
  String get skip => 'Ignorer';
  @override
  String get moveUp => 'Monter';
  @override
  String get moveDown => 'Descendre';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$fr extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Démarrer la flotte';
  @override
  String get starting => 'Démarrage de la flotte';
  @override
  String get stop => 'Arrêter la flotte';
  @override
  String get stopping => 'Arrêt de la flotte';
  @override
  String runNext({required Object name}) => 'Lancer ${name} ensuite';
  @override
  String clearNext({required Object name}) => 'Retirer « Lancer ensuite » de ${name}';
  @override
  String pipeline({required Object id}) => 'Afficher le pipeline de ${id}';
  @override
  String viewJob({required Object name}) => 'Voir le job ${name}';
  @override
  String requeue({required Object account}) => 'Remettre en file les jobs en attente sur ${account}';
  @override
  String skip({required Object account}) => 'Ignorer les jobs en attente sur ${account}';
  @override
  String get dismissDisk => 'Ignorer l’avertissement de pression sur le disque';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$fr extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Impossible de démarrer la flotte';
  @override
  String get stop => 'Impossible d’arrêter la flotte';
  @override
  String get pause => 'Impossible de mettre la flotte en pause';
  @override
  String get resume => 'Impossible de reprendre la flotte';
  @override
  String deleteInstance({required Object id}) => 'Impossible de supprimer ${id}';
  @override
  String get requeue => 'Impossible de remettre en file les jobs en attente';
  @override
  String get skip => 'Impossible d’ignorer les jobs en attente';
}

// Path: fleet.notes
class _Translations$fleet$notes$fr extends Translations$fleet$notes$en {
  _Translations$fleet$notes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Vérification de la flotte…';
  @override
  String get autoResume =>
      'La reprise automatique est activée — la flotte se libère d’elle-même lorsque la file est vide.';
  @override
  String get startDaemon =>
      'Cette version de kinhin ne peut pas installer le daemon en arrière-plan. Lancez `kinhin daemon` dans Terminal pour le démarrer.';
  @override
  String configProblem({required Object reason}) =>
      'Votre modification de config a été enregistrée mais n’a pas pu être appliquée : ${reason}. La flotte utilise toujours la config précédente.';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$fr extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => 'Supprimer ${id} ?';
  @override
  String get message => 'Cela arrête la VM et la supprime. Tout job en cours dessus est annulé.';
}

// Path: fleet.summary
class _Translations$fleet$summary$fr extends Translations$fleet$summary$en {
  _Translations$fleet$summary$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Hôte';
}

// Path: fleet.lane
class _Translations$fleet$lane$fr extends Translations$fleet$lane$en {
  _Translations$fleet$lane$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'inactif';
  @override
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} instances',
    one: '${n} instance',
    other: '${n} instances',
  );
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
        n,
        many: '${n} instances · cap ${cap}',
        one: '${n} instance · cap ${cap}',
        other: '${n} instances · cap ${cap}',
      );
  @override
  String pool({required Object name}) => 'pool ${name}';
  @override
  late final _Translations$fleet$lane$isolation$fr isolation = _Translations$fleet$lane$isolation$fr._(_root);
}

// Path: fleet.jobs
class _Translations$fleet$jobs$fr extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Jobs en cours';
  @override
  String get none => 'Aucun job en cours.';
}

// Path: fleet.queue
class _Translations$fleet$queue$fr extends Translations$fleet$queue$en {
  _Translations$fleet$queue$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Travail en file';
  @override
  String get empty => 'Les plus anciens d’abord';
  @override
  String total({required Object total}) => 'Les plus anciens d’abord · ${total} en file';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'Les plus anciens d’abord · ${pinned} épinglés · ${total} en file';
  @override
  String get next => 'Suivant';
  @override
  String get noForges => 'Aucune forge reliée — la file sera toujours vide.';
  @override
  String get pinnedNote =>
      'Les jobs épinglés sont prioritaires pour la prochaine VM libre quand leur runtime peut en accueillir une. C’est toujours la forge qui choisit le job qu’un runner prend.';
  @override
  String get dragNote =>
      'Faites glisser les jobs épinglés pour choisir quel runtime est prioritaire pour la prochaine VM libre. C’est toujours la forge qui choisit le job qu’un runner prend.';
}

// Path: fleet.eta
class _Translations$fleet$eta$fr extends Translations$fleet$eta$en {
  _Translations$fleet$eta$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'Désactivé';
}

// Path: intents.status
class _Translations$intents$status$fr extends Translations$intents$status$en {
  _Translations$intents$status$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'La flotte est arrêtée.';
  @override
  String get paused => 'La flotte est en pause.';
  @override
  String get running => 'La flotte tourne.';
  @override
  String get autoResume => 'La reprise automatique est activée — elle libérera la flotte lorsque la file sera vide.';
  @override
  String active({required Object active, required Object capacity}) => '${active} VM actives sur ${capacity}.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} jobs en file.',
    one: '${n} job en file.',
    other: '${n} jobs en file.',
  );
  @override
  String lastError({required Object error}) => 'Dernière erreur : ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$fr extends Translations$intents$pause$en {
  _Translations$intents$pause$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flotte ne tourne pas, il n’y a donc rien à mettre en pause.';
  @override
  String get already => 'La flotte est déjà en pause.';
  @override
  String get done => 'En pause. Les jobs en cours se terminent, mais aucune nouvelle VM ne démarrera.';
}

// Path: intents.resume
class _Translations$intents$resume$fr extends Translations$intents$resume$en {
  _Translations$intents$resume$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flotte ne tourne pas, il n’y a donc rien à reprendre.';
  @override
  String get already => 'La flotte n’est pas en pause.';
  @override
  String get done => 'Repris.';
}

// Path: intents.start
class _Translations$intents$start$fr extends Translations$intents$start$en {
  _Translations$intents$start$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flotte tourne déjà.';
  @override
  String get done => 'Démarrée. Les jobs en file peuvent commencer.';
  @override
  String get uncertain => 'Le démarrage est en cours — vérifiez l’état de la flotte dans un instant.';
}

// Path: intents.stop
class _Translations$intents$stop$fr extends Translations$intents$stop$en {
  _Translations$intents$stop$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flotte est déjà arrêtée.';
  @override
  String get done => 'Arrêtée. Aucune nouvelle VM ne démarrera.';
  @override
  String get uncertain => 'L’arrêt est en cours — vérifiez l’état de la flotte dans un instant.';
}

// Path: intents.vm
class _Translations$intents$vm$fr extends Translations$intents$vm$en {
  _Translations$intents$vm$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'Aucune VM n’a été choisie.';
  @override
  String unknown({required Object id}) => 'Aucune VM nommée ${id} dans la flotte.';
  @override
  String deleted({required Object id}) => 'VM ${id} supprimée.';
  @override
  String deletedAutoResume({required Object id}) =>
      'VM ${id} supprimée. La flotte est en pause ; la reprise automatique la libérera lorsque la file sera vide.';
  @override
  String deletedPaused({required Object id}) =>
      'VM ${id} supprimée. La flotte est en pause ; elle ne sera pas recréée avant la reprise.';
  @override
  String deleting({required Object id}) =>
      'La suppression de ${id} est en cours — vérifiez l’état de la flotte dans un instant.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$fr extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'La VM ${id} est encore en cours de clonage.';
  @override
  String booting({required Object id}) => 'La VM ${id} démarre.';
  @override
  String registering({required Object id}) => 'La VM ${id} s’enregistre.';
  @override
  String warm({required Object id}) => 'La VM ${id} est chaude et attend d’être attribuée à un job.';
  @override
  String ready({required Object id}) => 'La VM ${id} est prête et attend un job.';
  @override
  String busy({required Object id}) => 'La VM ${id} exécute un job.';
  @override
  String deleting({required Object id}) => 'La VM ${id} est en cours de suppression.';
  @override
  String failed({required Object id}) => 'La VM ${id} a échoué.';
  @override
  String job({required Object job}) => 'Elle traite le job ${job}.';
  @override
  String lastJob({required Object job}) => 'Son dernier job était ${job}.';
  @override
  String lastError({required Object error}) => 'Dernière erreur : ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$fr extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'La reprise automatique est déjà activée.';
  @override
  String get alreadyOff => 'La reprise automatique est déjà désactivée.';
  @override
  String get on =>
      'La reprise automatique est activée. Une flotte en pause se libère d’elle-même lorsque la file est vide.';
  @override
  String get off => 'La reprise automatique est désactivée. Une pause dure jusqu’à ce que vous repreniez la flotte.';
}

// Path: intents.doctor
class _Translations$intents$doctor$fr extends Translations$intents$doctor$en {
  _Translations$intents$doctor$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'Tout est en ordre.';
  @override
  String get notReady => 'kinhin n’est pas tout à fait prêt. Ouvrez le diagnostic pour plus de détails.';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title} : ${detail} (et ${more} de plus)';
}

// Path: isolation.banner
class _Translations$isolation$banner$fr extends Translations$isolation$banner$en {
  _Translations$isolation$banner$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'Testé en conditions réelles contre des jobs hostiles. Une tâche en bac à sable exécutée sous votre propre utilisateur peut lire les variables de vos autres programmes, et le profil xcode atteint aussi launchd et votre dossier temporaire.';
  @override
  String get ownUserOff =>
      'Testé en conditions réelles contre des jobs hostiles. Les tâches en bac à sable sous votre propre utilisateur sont désactivées : une tâche en bac à sable s’exécute donc sous un utilisateur distinct et ne lit que ce que tout utilisateur de ce Mac peut lire.';
}

// Path: isolation.reach
class _Translations$isolation$reach$fr extends Translations$isolation$reach$en {
  _Translations$isolation$reach$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ce qu’une tâche en bac à sable peut encore atteindre';
  @override
  String get ownUser => 'Sous votre propre utilisateur (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Les variables et les arguments de vos autres programmes, ainsi que les fichiers hors de votre dossier personnel, comme /Applications, /opt et /usr/local.';
  @override
  String get xcode => 'Avec le profil xcode, sous votre propre utilisateur';
  @override
  String get xcodeText =>
      'Aussi votre dossier temporaire et launchd : elle peut lire les variables définies dans launchd et démarrer, désactiver ou supprimer des jobs chargés. kinhin rétablit ce qu’il peut.';
  @override
  String get sandboxUser => 'Sous un utilisateur de bac à sable (`isolation: strict`)';
  @override
  String get sandboxUserText =>
      'Uniquement ce que tout utilisateur de ce Mac peut lire. Les tests hostiles n’ont rien trouvé de plus.';
  @override
  String get network => 'Réseau';
  @override
  String get networkText =>
      'Uniquement les hôtes de `network:`. On peut demander à un hôte autorisé d’autres sites qu’il sert, sauf si la tâche définit `inspect_tls: true`.';
  @override
  String get closed => 'Fermé';
  @override
  String get closedText =>
      'La mémoire partagée est refusée, et un hook git posé par une tâche reste dans son exécution.';
  @override
  String get guide => 'Lire le guide sur l’isolation';
}

// Path: isolation.levels
class _Translations$isolation$levels$fr extends Translations$isolation$levels$en {
  _Translations$isolation$levels$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$fr vm = _Translations$isolation$levels$vm$fr._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$fr sandboxed = _Translations$isolation$levels$sandboxed$fr._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$fr none = _Translations$isolation$levels$none$fr._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$fr extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get unset => 'non défini (strict)';
  @override
  String project({required Object pattern}) => 'Projet ${pattern}';
  @override
  String route({required Object pattern}) => 'Route ${pattern}';
  @override
  String get runnerSandbox => 'Isole chaque runner d’un invité Linux non strict. Ils partagent le noyau de l’invité.';
  @override
  String get runnerSandboxIdle => 'Sans effet : ici tous les runners sont strict.';
  @override
  String get on => 'Oui';
  @override
  String get off => 'Désactivé';
  @override
  String get unsetMeans =>
      'Non défini signifie strict : chaque runner traite un seul job, quelle que soit son origine. Pour un compte avec plusieurs dépôts, seul son propre `isolation:` ou celui du niveau supérieur peut assouplir cela.';
  @override
  String get olderServers =>
      'Les runners Gitea ou Forgejo sur des serveurs plus anciens peuvent prendre un second job avant leur suppression.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$fr extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Comptes';
  @override
  String get subtitle =>
      'Un compte peut choisir son propre niveau pour ses runners. Non défini, il suit celui de la flotte.';
  @override
  String level({required Object name}) => 'Niveau d’isolation de ${name}';
  @override
  String followsFleet({required Object mode}) => 'Flotte (${mode})';
  @override
  String get refused => 'Strict ne démarre aucun runner pour ce compte : ses jobs attendent.';
  @override
  String get trust => '`shared` ou `none` signifie que vous faites confiance à tout ce que ce compte exécute.';
}

// Path: isolation.runners
class _Translations$isolation$runners$fr extends Translations$isolation$runners$en {
  _Translations$isolation$runners$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'Les jobs partagent chaque VM macOS strict en tant qu\'utilisateurs invités distincts sans sudo, sans frontière de VM entre eux. Chaque VM Linux et chaque conteneur prend un seul job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limité à 1 : ${names} ne peut pas partager une VM strict, donc chaque VM et chaque conteneur prend un seul job.';
  @override
  String get heldWithoutMacVm =>
      'Limité à 1 : strict ne partage que les VM macOS. Chaque VM Linux et chaque conteneur prend un seul job.';
}

// Path: isolation.profile
class _Translations$isolation$profile$fr extends Translations$isolation$profile$en {
  _Translations$isolation$profile$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle =>
      'Une tâche en choisit un avec `profile:`, puis ajoute des hôtes avec `network:` et des chemins avec `allow_read:`.';
  @override
  String get stillReadable => 'Le dossier de l’exécution, ses outils et ce que désigne `allow_read:` restent lisibles.';
  @override
  String get sharedTemp =>
      'Ce profil ouvre le dossier temporaire partagé par vos apps : réservez-le au code de confiance.';
}

// Path: isolation.cache
class _Translations$isolation$cache$fr extends Translations$isolation$cache$en {
  _Translations$isolation$cache$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get text =>
      'Uniquement pour les projets qui activent `share_cache`. Les instances strict ne le montent pas ; les instances shared reçoivent une copie privée issue d’une base en lecture seule.';
}

// Path: isolation.engine
class _Translations$isolation$engine$fr extends Translations$isolation$engine$en {
  _Translations$isolation$engine$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'Copier la commande';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$fr extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Bac à sable sous votre propre utilisateur';
  @override
  String get allow => 'Autoriser les tâches en bac à sable sous votre utilisateur';
  @override
  String get keys => '`isolation: shared` avec `runtime: sandboxed`';
  @override
  String get text =>
      'Désactivé tant qu’un administrateur ne l’active pas, car une telle tâche peut lire les variables de vos autres programmes. Le modifier demande le nom et le mot de passe d’un administrateur. Tant qu’il est désactivé, ces tâches sont refusées, et `isolation: strict` les exécute sous un utilisateur de bac à sable.';
}

// Path: isolation.users
class _Translations$isolation$users$fr extends Translations$isolation$users$en {
  _Translations$isolation$users$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Utilisateurs du bac à sable';
  @override
  String get text =>
      'Les tâches avec `isolation: strict` et `runtime: sandboxed` s’exécutent sous l’un de ces utilisateurs macOS, pas sous le vôtre : elles ne peuvent pas lire vos processus.';
  @override
  String get status => 'État';
  @override
  String get installed => 'Installé';
  @override
  String get notInstalled => 'Non installé';
  @override
  String get needsAttention => 'À vérifier';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'Occupé';
  @override
  String get idle => 'Libre';
  @override
  String get ready => 'Les utilisateurs du bac à sable sont installés.';
  @override
  String get checking => 'Vérification des utilisateurs du bac à sable…';
  @override
  String get missingBanner =>
      'Les utilisateurs du bac à sable ne sont pas installés. D’ici là, les tâches strictes en bac à sable sont refusées.';
  @override
  String get brokenBanner =>
      'Les utilisateurs du bac à sable ne sont pas prêts. Les tâches strictes en bac à sable risquent d’être refusées.';
  @override
  String get installCommand =>
      'Installez les utilisateurs du bac à sable et leurs outils dans Terminal (une commande) :';
  @override
  String get repairCommand => 'Réparez-les dans Terminal (une commande) :';
}

// Path: isolation.host
class _Translations$isolation$host$fr extends Translations$isolation$host$en {
  _Translations$isolation$host$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Hôte (ce Mac)';
  @override
  String get unisolated => 'Non isolé';
  @override
  String get blocksSimulator => 'le simulateur iOS';
}

// Path: menu.app
class _Translations$menu$app$fr extends Translations$menu$app$en {
  _Translations$menu$app$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'À propos de kinhin';
  @override
  String get hide => 'Masquer kinhin';
  @override
  String get hideOthers => 'Masquer les autres';
  @override
  String get showAll => 'Tout afficher';
  @override
  String get quit => 'Quitter kinhin';
}

// Path: menu.edit
class _Translations$menu$edit$fr extends Translations$menu$edit$en {
  _Translations$menu$edit$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Édition';
  @override
  String get undo => 'Annuler';
  @override
  String get redo => 'Refaire';
  @override
  String get cut => 'Couper';
  @override
  String get copy => 'Copier';
  @override
  String get paste => 'Coller';
  @override
  String get selectAll => 'Tout sélectionner';
}

// Path: menu.window
class _Translations$menu$window$fr extends Translations$menu$window$en {
  _Translations$menu$window$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Fenêtre';
  @override
  String get minimize => 'Placer dans le Dock';
  @override
  String get close => 'Fermer';
}

// Path: menu.help
class _Translations$menu$help$fr extends Translations$menu$help$en {
  _Translations$menu$help$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aide';
}

// Path: pipeline.states
class _Translations$pipeline$states$fr extends Translations$pipeline$states$en {
  _Translations$pipeline$states$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'En cours';
  @override
  String get cancelled => 'Annulé';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$fr extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) =>
      'config.yaml pose problème — ${reason}. Corrigez-le avec Modifier le YAML…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$fr extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'Nombre maximal de VM simultanées';
  @override
  String get minRunners => 'Le moins gardés prêts';
  @override
  String get runnersPerVm => 'Jobs par VM';
  @override
  String get autoResume => 'Reprendre d’elle-même une fois la file vide';
  @override
  String get ephemeral => 'Une VM neuve pour chaque job (recommandé)';
  @override
  String get cpuCores => 'Cœurs CPU';
  @override
  String get memory => 'Mémoire (Go)';
  @override
  String get sharesMacOs =>
      'Les jobs partagent chaque VM macOS strict en tant qu\'utilisateurs invités distincts sans sudo, sans frontière de VM entre eux. Chaque VM Linux et chaque conteneur prend un seul job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limité à 1 : ${names} ne peut pas partager une VM strict, donc chaque VM et chaque conteneur prend un seul job.';
  @override
  String get noMacOsVm =>
      'Limité à 1 : strict ne partage que les VM macOS. Chaque VM Linux et chaque conteneur prend un seul job.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$fr extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'VM gardées prêtes';
  @override
  String get defaultPoolHint => 'Utilisé par le pool par défaut';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$fr extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} modifications non appliquées — Appliquer redémarre la flotte si nécessaire.',
    one: '${n} modification non appliquée — Appliquer redémarre la flotte si nécessaire.',
    other: '${n} modifications non appliquées — Appliquer redémarre la flotte si nécessaire.',
  );
  @override
  String get applied => 'Appliqué ✓';
  @override
  String notApplied({required Object reason}) => 'Non appliqué — ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$fr extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Répartition entre runtimes';
  @override
  String lockHint({required Object name}) =>
      'Verrouille la part de ${name} pour que les autres curseurs n’y touchent pas';
  @override
  String unlockHint({required Object name}) => 'Déverrouiller ${name}';
  @override
  String lockShare({required Object name}) => 'Verrouiller la part de ${name}';
  @override
  String unlockShare({required Object name}) => 'Déverrouiller la part de ${name}';
  @override
  String share({required Object name}) => 'Part du budget ${name}';
  @override
  String percent({required Object name}) => 'Pourcentage du budget ${name}';
  @override
  String summary({required Object parts}) => 'Répartition de la capacité : ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Plafonné à ${limit} — ${name} est verrouillé.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Plafonné à ${limit} — ${names} sont verrouillés.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$fr extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'par défaut';
  @override
  String enable({required Object name}) => 'Activer le pool ${name}';
  @override
  String get staysOn => 'Le runtime par défaut, ou un runtime utilisé par une route, reste activé.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$fr extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installé ✓';
  @override
  String get serviceStopped => 'installé, mais son service ne tourne pas';
  @override
  String get notInstalled => 'non installé';
  @override
  String missingPath({required Object path}) => 'non installé — tart_path : ${path} n’existe pas';
  @override
  String unsupported({required Object reason}) => 'non pris en charge — ${reason}';
  @override
  String get install => 'Installer…';
  @override
  String get startService => 'Démarrer le service';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$fr extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'Image de base';
  @override
  String get needsTart => 'nécessite d’abord tart';
  @override
  String get ready => 'prêt ✓';
  @override
  String get notPrepared => 'pas encore préparée';
  @override
  String get prepare => 'Préparer l’image';
  @override
  String get rebuild => 'Reconstruire l’image…';
  @override
  String get build => 'Construire l’image…';
  @override
  String cost({required Object gb, required Object time}) =>
      'La préparation de l’image macOS télécharge et stocke environ ${gb} Go et prend environ ${time}, une seule fois. Vous pouvez démarrer la flotte pendant ce temps : elle continue en arrière-plan et les jobs macOS commencent à la fin. Les runtimes Linux sont bien plus légers.';
  @override
  String get other => 'Autre…';
  @override
  String usual({required Object title}) => '${title} (par défaut)';
  @override
  String get custom => 'Image de base personnalisée';
  @override
  String get customHint => 'p. ex. debian:12 ou ghcr.io/org/image:tag';
  @override
  String get pin => 'Épingler…';
  @override
  String get resolving => 'Résolution…';
  @override
  String get pinHelp =>
      'Demande au registre quel digest il sert et enregistre la référence épinglée, afin que chaque build utilise des bits identiques';
  @override
  String get saved => 'Image de base enregistrée. Reconstruisez l’image pour qu’elle soit prise en compte.';
  @override
  String savedNamed({required Object name}) =>
      'Image de base enregistrée. Reconstruisez « ${name} » pour qu’elle soit prise en compte.';
  @override
  String get costTime => '20 à 60 minutes';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$fr extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'Reconstruire l’image du runner ?';
  @override
  String get tartMessage =>
      'Cela remplace l’image existante par une nouvelle construction depuis l’image de base sélectionnée et prend du temps. Les VM en cours continuent de fonctionner ; les nouvelles utilisent l’image reconstruite.';
  @override
  String namedTitle({required Object name}) => 'Reconstruire l’image « ${name} » ?';
  @override
  String get namedMessage =>
      'Cela remplace l’image existante par une nouvelle construction depuis son image de base et prend du temps.';
  @override
  String get confirm => 'Reconstruire';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$fr extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Plus d’images';
  @override
  String get labels => 'Exécuter les jobs avec les labels';
  @override
  String get labelsHint => 'p. ex. xcode';
  @override
  String get prepare => 'Préparer';
  @override
  String get rebuild => 'Reconstruire…';
  @override
  String get newName => 'Nom de la nouvelle image';
  @override
  String get add => 'Ajouter une image';
  @override
  String removed({required Object name}) =>
      '« ${name} » retiré de la config. Sa VM préparée est toujours sur le disque (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$fr extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get labelWarning =>
      'Les labels de votre flotte incluent « macos », donc les jobs macOS seraient envoyés à cette VM Linux. Dans config.yaml, retirez « macos » des labels (ajoutez « linux » si les jobs le demandent).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$fr extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'Architecture';
  @override
  String get native => 'arm64 (natif)';
  @override
  String get emulated => 'amd64 (émulé)';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$fr extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pools';
  @override
  String get none => 'Aucun pool nommé — chaque job de conteneur s\'exécute dans le seul pool décrit par container:.';
  @override
  String get add => 'Ajouter un pool de conteneurs…';
  @override
  String get edit => 'Modifier…';
  @override
  String editNamed({required Object name}) => 'Modifier le pool de conteneurs ${name}';
  @override
  String removeNamed({required Object name}) => 'Retirer le pool de conteneurs ${name}';
  @override
  String get off => 'Désactivé';
  @override
  String get kDefault => 'Par défaut';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} Go';
  @override
  String max({required Object n}) => 'au plus ${n} à la fois';
  @override
  String minIdle({required Object n}) => 'min. inactifs ${n}';
  @override
  String get dockerOn => 'Docker activé';
  @override
  String get dockerOff => 'Docker désactivé';
  @override
  String get takesUnmatched => 'reçoit les tâches sans correspondance';
  @override
  String get takesUnmatchedFewest => 'reçoit les tâches sans correspondance (le moins d\'étiquettes)';
  @override
  String image({required Object name}) => 'image : ${name}';
  @override
  String get takesNone => 'ne prend aucun job, et ses runners s’arrêtent.';
  @override
  String get takesNoneMarked => 'ne prend aucun job, et la marque Par défaut s\'applique de nouveau quand il revient.';
  @override
  String buildIt({required Object name}) =>
      'Pas encore construite, ses tâches attendent donc. Construisez-la : kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'Retirer le pool de conteneurs « ${name} » ?';
  @override
  String get removeMessage =>
      'kinhin cesse de lancer des runners pour ce pool, et les tâches qui demandent ses labels attendent. Son image reste sur le disque.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$fr extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Ajouter un pool de conteneurs';
  @override
  String get editTitle => 'Modifier le pool de conteneurs';
  @override
  String get firstPool =>
      'Les pools nommés remplacent le pool de conteneurs unique : les clés sous container: deviennent les valeurs par défaut de chaque pool, et un job qu\'aucun pool ne réclame par ses étiquettes va au pool par défaut — celui marqué Par défaut qui est activé et peut exécuter le job (son architecture, x64 ou arm64, et les étiquettes d\'outils demandées correspondent), sinon au pool activé avec le moins d\'étiquettes capable de l\'exécuter.';
  @override
  String get name => 'Nom';
  @override
  String get nameHint => 'p. ex. big';
  @override
  String get labelsHint => 'p. ex. linux, big';
  @override
  String inherits({required Object value}) => 'hérite de ${value}';
  @override
  String get noLimit => 'sans limite';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'Par défaut (oui)';
  @override
  String get dockerDefaultOff => 'Par défaut (non)';
  @override
  String get on => 'Oui';
  @override
  String get off => 'Désactivé';
  @override
  String get takesUnclaimed => 'Prend les jobs qu\'aucun pool ne réclame par ses étiquettes';
  @override
  String get defaultHelp =>
      'Un pool est le pool par défaut : il prend les jobs de conteneurs qu\'aucun pool ne réclame par ses étiquettes et qu\'il peut exécuter — l\'architecture du job (x64 ou arm64) et les étiquettes d\'outils demandées correspondent — ainsi que les instances dont le pool est inconnu. Marquer ce pool efface la marque d\'un autre pool. Si le pool marqué est désactivé ou ne peut pas exécuter un job, le pool activé avec le moins d\'étiquettes capable de l\'exécuter prend le job ; sans marque, ce pool est le pool par défaut.';
  @override
  String get image => 'Image';
  @override
  String get baseImage => 'Image de base';
  @override
  String get help =>
      'Laissez un champ vide pour reprendre la valeur de la section container:. Les options d’exécution prennent un argument par ligne. Les runners du pool portent aussi le label kinhin-container-<name> ; construisez son image avec kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$fr problem =
      _Translations$runtimesPage$poolSheet$problem$fr._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$fr extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Routes';
  @override
  String get add => 'Ajouter une route…';
  @override
  String get none => 'Aucune route — chaque job utilise le pool par défaut.';
  @override
  String removeNamed({required Object pattern}) => 'Retirer la route ${pattern}';
  @override
  String get defaultHelp => 'Le pool par défaut garde aussi la part que les autres laissent.';
  @override
  String unmatched({required Object name}) => 'Jobs sans correspondance → ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$fr extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  ou  acme/api@Workflow Name';
  @override
  String get runtime => 'Moteur d’exécution';
  @override
  String get consentMac => 'Hôte uniquement : exécuter le code de ce dépôt directement sur mon Mac, sans isolation';
  @override
  late final _Translations$runtimesPage$addRoute$problem$fr problem = _Translations$runtimesPage$addRoute$problem$fr._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$fr extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Modifier config.yaml';
  @override
  String get openFailed => 'Impossible d’ouvrir config.yaml';
  @override
  String get editor => 'Éditeur config.yaml';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$fr extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'Installer ${tool} ?';
  @override
  String get withHomebrew =>
      'kinhin exécutera ceci avec Homebrew. Cela peut prendre plusieurs minutes, et certains installeurs demandent votre mot de passe ou un premier lancement ensuite.';
  @override
  String get copyCommand => 'Copier la commande';
  @override
  String get copied => 'Copié';
  @override
  String get install => 'Installer';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$fr extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew n’est pas installé';
  @override
  String message({required Object tool}) =>
      'kinhin installe ${tool} avec Homebrew. Installez d’abord Homebrew, ou téléchargez ${tool} vous-même.';
  @override
  String download({required Object tool}) => 'Télécharger ${tool}';
  @override
  String get get => 'Obtenir Homebrew';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$fr extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'Configurer les jobs Linux…';
  @override
  String get title => 'Choisir un runtime Linux';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get containerSummary =>
      'Isolation de niveau VM, sans daemon, haute densité, 8 Go/instance — image Debian/Ubuntu uniquement, pas d’amd64, bêta.';
  @override
  String get dockerSummary =>
      'Densité maximale si un fournisseur Docker tourne déjà ; amd64 par émulation avec réserves pour JIT/Go/Java/.NET ; noyau partagé.';
  @override
  String get tartSummary =>
      'Contrôle total : votre distribution, modules du noyau, longs sudo ; densité la plus faible, 50 Go/instance, nécessite une ISO ou une image publiée.';
  @override
  String get containerNeeds => 'CLI Apple container (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack ou colima';
  @override
  String get tartNeeds => 'tart (pour les VM macOS aussi)';
  @override
  String get useIt => 'L’utiliser';
}

// Path: settings.language
class _Translations$settings$language$fr extends Translations$settings$language$en {
  _Translations$settings$language$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Langage';
}

// Path: settings.launch
class _Translations$settings$launch$fr extends Translations$settings$launch$en {
  _Translations$settings$launch$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lancement';
  @override
  String get show => 'Afficher au lancement';
  @override
  String get shows => 'Ce que kinhin affiche au lancement';
  @override
  late final _Translations$settings$launch$modes$fr modes = _Translations$settings$launch$modes$fr._(_root);
  @override
  late final _Translations$settings$launch$effects$fr effects = _Translations$settings$launch$effects$fr._(_root);
  @override
  String get noMenuBar =>
      'Ce bureau n’affiche pas d’éléments dans la barre des menus. Sous GNOME, l’extension AppIndicator les ajoute.';
  @override
  String get atLogin => 'Lancer kinhin à l’ouverture de session';
  @override
  String get notInstalled => 'S’applique à l’app kinhin.app installée.';
  @override
  String get startFleet => 'Démarrer la flotte à l’ouverture de session';
  @override
  late final _Translations$settings$launch$loginFailed$fr loginFailed = _Translations$settings$launch$loginFailed$fr._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$fr extends Translations$settings$updates$en {
  _Translations$settings$updates$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Mises à jour';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String lastChecked({required Object current, required Object when}) =>
      'kinhin ${current} — dernière vérification : ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — vérification…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} est à jour';
  @override
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} est à jour — dernière vérification : ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'Mise à jour disponible — kinhin ${version} (vous avez ${current}).';
  @override
  String failed({required Object reason}) => 'Échec de la recherche de mise à jour : ${reason}';
  @override
  String get check => 'Rechercher des mises à jour…';
  @override
  String get install => 'Installer la mise à jour…';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$fr extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Outil en ligne de commande';
  @override
  String get subtitle => 'Utilisez `kinhin` dans Terminal.';
  @override
  String get installed => 'Installé';
  @override
  String get otherCopy => 'Pointe vers une autre copie de kinhin';
  @override
  String get foreign => 'Un autre kinhin est déjà installé';
  @override
  String get notInstalled => 'Non installé';
  @override
  String foreignFrom({required Object path, required Object source}) =>
      '${path} (${source}). kinhin le laisse tel quel.';
  @override
  String foreignAt({required Object path}) => '${path}. kinhin le laisse tel quel.';
  @override
  String linksInto({required Object folder}) => 'Crée un lien vers la commande dans ${folder}.';
  @override
  String get noFolder => 'Aucun dossier accessible en écriture : /opt/homebrew/bin, /usr/local/bin ou ~/.local/bin.';
  @override
  String get notBundled => 'Disponible dans l’app kinhin.app installée.';
  @override
  String get needsMove => 'Déplacez d’abord kinhin dans le dossier Applications.';
  @override
  String get install => 'Installer l’outil en ligne de commande';
  @override
  String get useThisCopy => 'Utiliser cette copie';
  @override
  String get pathHint => 'Si Terminal ne trouve pas kinhin, ajoutez ~/.local/bin à votre PATH.';
}

// Path: settings.files
class _Translations$settings$files$fr extends Translations$settings$files$en {
  _Translations$settings$files$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Fichiers';
  @override
  String get openConfig => 'Ouvrir le fichier de config';
  @override
  String get openLogs => 'Ouvrir le dossier des journaux';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$fr extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Télémétrie';
  @override
  String get send => 'Envoyer la télémétrie';
  @override
  String on({required Object signals}) => 'La télémétrie est activée et exporte ${signals}.';
  @override
  String get notRunning =>
      'La télémétrie est activée dans config.yaml mais ne tourne pas. OTEL_SDK_DISABLED est peut-être définie, ou les exporteurs n’ont pas pu démarrer ; consultez les journaux.';
  @override
  String get waiting => 'La télémétrie est activée dans config.yaml et démarre avec la flotte.';
  @override
  String get off => 'La télémétrie est désactivée.';
  @override
  String unreachable({required Object reason}) => 'Impossible de lire l’état de la télémétrie du daemon : ${reason}';
  @override
  String get exportedBy => 'Exporté par le daemon.';
  @override
  String get prometheusAddress => 'Adresse Prometheus';
  @override
  String get noProblems => 'Aucun problème d’export signalé.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'Problème d’export ${when} (${count} jusqu’ici) : ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'Dernier problème d’export ${when} (${count} jusqu’ici) : ${message}';
  @override
  String get turnedOn => 'Télémétrie activée dans config.yaml.';
  @override
  String get turnedOff => 'Télémétrie désactivée dans config.yaml.';
  @override
  String get addressSaved => 'Adresse Prometheus enregistrée dans config.yaml.';
  @override
  String get addressRemoved => 'Point de terminaison Prometheus supprimé de config.yaml.';
  @override
  String get hint =>
      'L’adresse du collecteur, les signaux et le reste se définissent dans config.yaml. Mettez les identifiants du collecteur dans la variable d’environnement OTEL_EXPORTER_OTLP_HEADERS, jamais dans le fichier.';
}

// Path: settings.webhook
class _Translations$settings$webhook$fr extends Translations$settings$webhook$en {
  _Translations$settings$webhook$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Nom';
  @override
  String get defaultSeverity => 'Par défaut';
}

// Path: settings.daemon
class _Translations$settings$daemon$fr extends Translations$settings$daemon$en {
  _Translations$settings$daemon$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Mode daemon';
  @override
  String get subtitleMac =>
      'La flotte s’exécute dans un LaunchAgent en arrière-plan qui continue après avoir quitté kinhin.';
  @override
  String get installed => 'Installé';
  @override
  String get running => 'En cours';
  @override
  String get serving => 'Dessert la flotte';
  @override
  String get notServing => 'Ne sert pas';
  @override
  String get restart => 'Redémarrer le démon';
  @override
  String get install => 'Installer le daemon…';
  @override
  String get uninstall => 'Désinstaller le daemon…';
  @override
  String get restarting => 'Redémarrage du démon…';
  @override
  String get installing => 'Installation du daemon…';
  @override
  String get uninstalling => 'Désinstallation du daemon…';
  @override
  String get uninstallHint =>
      'La désinstallation arrête la flotte. kinhin réinstallera le daemon à la prochaine ouverture.';
  @override
  String get confirmTitle => 'Désinstaller le daemon ?';
  @override
  String get confirmMessage =>
      'La flotte s’arrête, ses VM sont supprimées et les tâches en cours annulées. kinhin réinstallera le daemon à la prochaine ouverture.';
  @override
  String get confirm => 'Désinstaller';
  @override
  String get binaryMissing =>
      'le LaunchAgent du daemon est installé mais son binaire est introuvable — exécutez `kinhin daemon uninstall` pour le retirer';
  @override
  String mismatch({required Object daemon, required Object app}) =>
      'Le démon en arrière-plan exécute la version ${daemon}, cette app est en ${app}.';
  @override
  String olderBuild({required Object app}) =>
      'Le démon en arrière-plan exécute une version plus ancienne que cette app (${app}).';
  @override
  String get useThisCopy => 'Utiliser la copie de cette app';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$fr extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get users => 'Utilisateurs du bac à sable';
  @override
  String get ready => 'Installé';
  @override
  String get notInstalled => 'Non installé';
  @override
  String get needsAttention => 'À vérifier';
  @override
  String get missing =>
      'Les utilisateurs du bac à sable ne sont pas installés. D’ici là, les tâches strictes en bac à sable sont refusées.';
  @override
  String get broken =>
      'Les utilisateurs du bac à sable ne sont pas prêts. Les tâches strictes en bac à sable risquent d’être refusées.';
  @override
  String get installWith => 'Installez les utilisateurs du bac à sable et leurs outils dans Terminal (une commande) :';
  @override
  String get repairWith => 'Réparez-les dans Terminal (une commande) :';
  @override
  String get copyCommand => 'Copier la commande';
}

// Path: settings.reset
class _Translations$settings$reset$fr extends Translations$settings$reset$en {
  _Translations$settings$reset$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Réinitialisation';
  @override
  String get action => 'Réinitialiser kinhin…';
  @override
  String get preparing => 'Préparation de la réinitialisation…';
  @override
  String get scopeTitle => 'Réinitialiser kinhin';
  @override
  String get scopeMessage =>
      'Choisissez ce qu’il faut effacer. L’écran suivant liste précisément ce qui sera supprimé — cette action est irréversible.';
  @override
  String get next => 'Continuer';
  @override
  String planTitle({required Object scope}) => 'Réinitialiser kinhin — ${scope} ?';
  @override
  String get wordTitle => 'Saisissez reset pour confirmer';
  @override
  String get wordMessage =>
      'kinhin supprimera définitivement tout ce qui est listé ci-dessus. Aucune annulation possible et rien n’est conservé.';
  @override
  String wordHint({required Object word}) => 'saisissez ${word}';
  @override
  String get erase => 'Effacer';
  @override
  late final _Translations$settings$reset$scopes$fr scopes = _Translations$settings$reset$scopes$fr._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$fr extends Translations$settings$feedback$en {
  _Translations$settings$feedback$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Commentaires';
}

// Path: settings.support
class _Translations$settings$support$fr extends Translations$settings$support$en {
  _Translations$settings$support$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Soutenir kinhin';
  @override
  String get open => 'Soutenir kinhin…';
  @override
  String get message => 'kinhin est gratuit et développé par une seule personne. Les dons et sponsors le font vivre.';
  @override
  String get wantLogo => 'Votre logo ici ?';
  @override
  String get becomeSponsor => 'Devenir sponsor';
}

// Path: setup.steps
class _Translations$setup$steps$fr extends Translations$setup$steps$en {
  _Translations$setup$steps$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'Connectez votre code';
  @override
  late final _Translations$setup$steps$machine$fr machine = _Translations$setup$steps$machine$fr._(_root);
  @override
  String get review => 'Vérifier et démarrer';
}

// Path: setup.buttons
class _Translations$setup$buttons$fr extends Translations$setup$buttons$en {
  _Translations$setup$buttons$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Plus tard';
  @override
  String get openConfig => 'Ouvrir config.yaml';
  @override
  String get next => 'Continuer';
  @override
  String get start => 'Démarrer la flotte';
}

// Path: setup.blockers
class _Translations$setup$blockers$fr extends Translations$setup$blockers$en {
  _Translations$setup$blockers$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) =>
      'Connectez ${forges} et choisissez un dépôt, un projet ou un groupe (étape 1).';
  @override
  String get runtime =>
      'Configurez de quoi exécuter les jobs (étape 2) : un runtime Linux (Docker ou conteneur Apple), ou tart pour les jobs macOS.';
  @override
  String label({required Object reasons}) => 'Impossible de continuer pour l’instant : ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$fr extends Translations$setup$mac$en {
  _Translations$setup$mac$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Jobs macOS (facultatif)';
  @override
  String get subtitle =>
      'Exécutez des workflows macOS dans des machines virtuelles jetables propulsées par tart. Ignorez ceci si vous n’avez besoin que de jobs Linux.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'Image de base';
  @override
  String get prepare => 'Préparer l’image';
  @override
  String get rebuild => 'Reconstruire l’image…';
  @override
  String get needsTart => 'nécessite d’abord tart';
  @override
  String imageReady({required Object image}) => '${image} prête ✓';
  @override
  String imageMissing({required Object image}) => '${image} pas encore préparée — prend du temps, une seule fois';
  @override
  String get imageBuilding => 'Préparation de l’image du runner — cela prend du temps…';
  @override
  String cost({required Object gb, required Object time}) =>
      'La préparation de l’image macOS télécharge et stocke environ ${gb} Go et prend environ ${time}, une seule fois. Vous pouvez démarrer la flotte pendant ce temps : elle continue en arrière-plan et les jobs macOS commencent à la fin. Les runtimes Linux sont bien plus légers.';
  @override
  String get imagesHint =>
      'Images préparées supplémentaires, par exemple sur une base Xcode ou Linux. Chacune a sa propre base et est reconstruite séparément. Une image au nom Linux retire automatiquement le label `macos` de la flotte.';
  @override
  String get servesLinux =>
      'tart exécute des jobs Linux — son image de base se choisit sous Jobs Linux ci-dessous. Ajoutez une image macOS sous Plus d’images pour que les jobs macOS aient encore où s’exécuter.';
  @override
  String get costTime => '20 à 60 minutes';
  @override
  String get rebuildTitle => 'Reconstruire l’image du runner ?';
  @override
  String get rebuildMessage =>
      'Cela remplace l’image existante par une nouvelle construction depuis l’image de base sélectionnée et prend du temps. Les VM en cours continuent de fonctionner ; les nouvelles utilisent l’image reconstruite.';
  @override
  String get rebuildConfirm => 'Reconstruire';
}

// Path: setup.linux
class _Translations$setup$linux$fr extends Translations$setup$linux$en {
  _Translations$setup$linux$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Jobs Linux (facultatif)';
  @override
  late final _Translations$setup$linux$subtitle$fr subtitle = _Translations$setup$linux$subtitle$fr._(_root);
  @override
  String get setUp => 'Configurer les jobs Linux…';
  @override
  String get appleContainer => 'Conteneur Apple';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get buildImage => 'Construire l’image…';
  @override
  String get macosLabel =>
      'Les labels de votre flotte incluent « macos », donc les jobs macOS seraient envoyés à cette VM Linux. Dans config.yaml, retirez « macos » des labels (ajoutez « linux » si les jobs le demandent).';
  @override
  String get tartImage => 'Image de base enregistrée. Reconstruisez l’image pour qu’elle soit prise en compte.';
  @override
  late final _Translations$setup$linux$switchedOn$fr switchedOn = _Translations$setup$linux$switchedOn$fr._(_root);
  @override
  String get chooseTitle => 'Choisir un runtime Linux';
  @override
  late final _Translations$setup$linux$summaries$fr summaries = _Translations$setup$linux$summaries$fr._(_root);
  @override
  late final _Translations$setup$linux$needs$fr needs = _Translations$setup$linux$needs$fr._(_root);
  @override
  String get use => 'L’utiliser';
  @override
  String get installAndUse => 'Installer et l’utiliser';
  @override
  String get startAndUse => 'Démarrer le service et l’utiliser';
  @override
  String get unavailable => 'nécessite d’abord tart';
}

// Path: setup.tools
class _Translations$setup$tools$fr extends Translations$setup$tools$en {
  _Translations$setup$tools$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'installé ✓';
  @override
  String get missing => 'non installé';
  @override
  String get stopped => 'installé, mais son service ne tourne pas';
  @override
  String unsupported({required Object reason}) => 'non pris en charge — ${reason}';
  @override
  String get install => 'Installer…';
  @override
  String get startService => 'Démarrer le service';
}

// Path: setup.install
class _Translations$setup$install$fr extends Translations$setup$install$en {
  _Translations$setup$install$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'Installer ${tool} ?';
  @override
  String get hint =>
      'kinhin exécutera ceci avec Homebrew. Cela peut prendre plusieurs minutes, et certains installeurs demandent votre mot de passe ou un premier lancement ensuite.';
  @override
  String get confirm => 'Installer';
  @override
  String get copy => 'Copier la commande';
  @override
  String get copied => 'Copié';
  @override
  String download({required Object tool}) => 'Télécharger ${tool}';
  @override
  String get brewTitle => 'Homebrew n’est pas installé';
  @override
  String brewHint({required Object tool}) =>
      'kinhin installe ${tool} avec Homebrew. Installez d’abord Homebrew, ou téléchargez ${tool} vous-même.';
  @override
  String get getBrew => 'Obtenir Homebrew';
}

// Path: setup.review
class _Translations$setup$review$fr extends Translations$setup$review$en {
  _Translations$setup$review$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'Sert :';
  @override
  String get servingNothing => 'Sert :  — pas encore choisi';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, compte ${name}';
  @override
  String runsOn({required Object runtimes}) => 'S’exécute sur :  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'Image :  encore en préparation (environ ${gb} Go). Elle continue en arrière-plan ; les jobs macOS démarrent à la fin.';
  @override
  String capacity({required Object shares}) => 'Capacité :  ${shares}';
  @override
  String get needed => 'Reste à faire :';
  @override
  String get autostart => 'Démarrer automatiquement la flotte à l’ouverture de session';
  @override
  late final _Translations$setup$review$labels$fr labels = _Translations$setup$review$labels$fr._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$fr extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Jobs macOS (tart)';
  @override
  String both({required Object linux}) => 'Jobs macOS (tart) et jobs Linux (${linux})';
  @override
  String linux({required Object linux}) =>
      'Jobs Linux uniquement (${linux}) — les jobs macOS nécessitent tart, qui n’est pas configuré';
  @override
  String get nothing => 'rien pour l’instant';
}

// Path: setup.tune
class _Translations$setup$tune$fr extends Translations$setup$tune$en {
  _Translations$setup$tune$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ajuster (facultatif)';
  @override
  late final _Translations$setup$tune$single$fr single = _Translations$setup$tune$single$fr._(_root);
  @override
  String get toolchains => 'Toolchains';
  @override
  String get intro =>
      'Chaque dépôt a besoin de ses propres toolchains, et rien ne se choisit dans cette app. Déclarez-les dans .kinhin/config.yml du dépôt (ou l’ancien .kinhin.yml ; activé par une entrée projects: avec repo_file: true dans config.yaml), ou listez-les directement sous projects[].toolchains dans config.yaml.';
  @override
  String get repoTitle => 'Dans le dépôt : .kinhin/config.yml';
  @override
  String get repoNote =>
      'Validez ceci comme .kinhin/config.yml dans le dépôt, puis activez-le dans config.yaml avec le second extrait.';
  @override
  String get honorTitle => 'Dans config.yaml : respecter le fichier du dépôt';
  @override
  late final _Translations$setup$tune$honorNote$fr honorNote = _Translations$setup$tune$honorNote$fr._(_root);
  @override
  String get directTitle => 'Dans config.yaml : toolchains listées directement';
  @override
  String get directNote => 'Aucun fichier de dépôt nécessaire. Ces versions s’appliquent à tous les dépôts concernés.';
  @override
  String get none =>
      'Les dépôts sans l’un ni l’autre reçoivent l’image de base simple, sans toolchain construite. Leurs jobs peuvent toujours exécuter `kinhin-toolchain install` par job.';
  @override
  String get docs => 'Lire la doc : toolchains par projet';
}

// Path: system.failure
class _Translations$system$failure$fr extends Translations$system$failure$en {
  _Translations$system$failure$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin a rencontré un problème';
  @override
  String message({required Object reason}) =>
      'kinhin a planté de façon inattendue :\n\n${reason}\n\nJournaux : ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$fr extends Translations$tasks$empty$en {
  _Translations$tasks$empty$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aucune tâche pour le moment';
  @override
  String get text =>
      'Planifiez un script ou une commande. Chaque exécution reçoit une VM neuve ou un bac à sable avec son propre dossier, supprimé ensuite, sauf les artefacts que vous conservez.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$fr extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tasks$gallery$fields$fr fields = _Translations$tasks$gallery$fields$fr._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$fr extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'Prochaine exécution';
  @override
  String get lastDay => 'Dernières 24 heures';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} réussies',
    one: '${n} réussie',
    other: '${n} réussies',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) => '${failed} en échec · ${missed} manquées';
  @override
  String get runningNow => 'En cours d’exécution';
  @override
  String tasks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} tâches',
    one: '${n} tâche',
    other: '${n} tâches',
  );
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} en bac à sable · ${vm} dans une VM · ${unisolated} non isolées';
  @override
  String docker({required Object n}) => '${n} dans Docker';
}

// Path: tasks.list
class _Translations$tasks$list$fr extends Translations$tasks$list$en {
  _Translations$tasks$list$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Toutes les tâches';
  @override
  String get subtitle => 'Les jobs CI restent sur Fleet. Ce sont des exécutions que kinhin lance lui-même.';
  @override
  String get task => 'Tâche';
  @override
  String get isolation => 'Isolation';
  @override
  String get nextRun => 'Prochaine exécution';
  @override
  String get on => 'Oui';
  @override
  String schedule({required Object name}) => 'Planifier ${name}';
  @override
  String unisolated({required Object name}) =>
      '${name} n’est pas isolée : elle s’exécute en tant qu’utilisateur sans bac à sable.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} ne peut pas s’exécuter : sur un Mac, isolation strict n’autorise pas Docker. Définissez runtime sur tart, container ou sandboxed, ou isolation sur shared, dans config.yaml.';
}

// Path: tasks.places
class _Translations$tasks$places$fr extends Translations$tasks$places$en {
  _Translations$tasks$places$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'Bac à sable';
  @override
  String get sandboxUser => 'Utilisateur séparé';
  @override
  String get sandboxYou => 'Bac à sable (vous)';
  @override
  String get unisolated => 'Non isolé';
  @override
  String get unavailable => 'Impossible d’exécuter';
}

// Path: tasks.states
class _Translations$tasks$states$fr extends Translations$tasks$states$en {
  _Translations$tasks$states$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'jamais exécutée';
  @override
  String get running => 'en cours';
  @override
  String get succeeded => 'réussie';
  @override
  String get failed => 'échec';
  @override
  String get timedOut => 'délai dépassé';
  @override
  String get cancelled => 'annulée';
  @override
  String get skipped => 'ignoré';
  @override
  String get missed => 'manquée';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$fr extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'planification';
  @override
  String get manual => 'manuel';
  @override
  String get catchUp => 'manquée → exécuter une fois';
  @override
  String get check => 'vérification';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$fr extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'terminé avec le code ${code}';
  @override
  String timedOut({required Object limit}) => 'a dépassé le délai de ${limit} et a été arrêté';
  @override
  String get interrupted => 'interrompu : le processus qui l’exécutait s’est arrêté';
  @override
  String get overlapped => 'ignoré : une exécution précédente est toujours en cours (concurrency: forbid)';
  @override
  String get queueFull => 'ignoré : la file des exécutions en attente est pleine';
  @override
  String missed({
    required num n,
    required Object time,
  }) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many:
        '${n} exécutions planifiées ont été manquées depuis ${time} pendant que kinhin n’était pas en cours d’exécution',
    one: '${n} exécution planifiée a été manquée depuis ${time} pendant que kinhin n’était pas en cours d’exécution',
    other:
        '${n} exécutions planifiées ont été manquées depuis ${time} pendant que kinhin n’était pas en cours d’exécution',
  );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$fr extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'Exécuter à la main';
  @override
  String every({required Object time}) => 'Toutes les ${time}';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$fr extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Ignorer la nouvelle exécution';
  @override
  String get queue => 'Mettre la nouvelle exécution en file';
  @override
  String get both => 'Exécuter les deux';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$fr extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'L’ignorer';
  @override
  String get runOnce => 'Exécuter une fois au réveil';
}

// Path: tasks.check
class _Translations$tasks$check$fr extends Translations$tasks$check$en {
  _Translations$tasks$check$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Vérification';
  @override
  String get subtitle =>
      'Exécute la tâche une fois sur son runner et liste les outils trouvés. C’est une exécution réelle, sans nouvelles tentatives.';
  @override
  String get button => 'Vérification';
  @override
  String get running => 'Vérification sur le runner…';
  @override
  String checked({required Object time}) => 'Vérifié à ${time}';
  @override
  String get never =>
      'Pas encore vérifié. Une vérification démarre une fois la VM, le conteneur ou le bac à sable de la tâche et exécute la commande telle qu’écrite.';
  @override
  String get found => 'trouvé';
  @override
  String get missing => 'manquant';
  @override
  String get unknown => 'inconnu';
  @override
  late final _Translations$tasks$check$summary$fr summary = _Translations$tasks$check$summary$fr._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$fr extends Translations$tasks$history$en {
  _Translations$tasks$history$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Historique des exécutions';
  @override
  String get subtitle => 'Les 50 dernières exécutions, avec leurs journaux et artefacts.';
  @override
  String get none => 'Aucune exécution pour le moment.';
}

// Path: tasks.log
class _Translations$tasks$log$fr extends Translations$tasks$log$en {
  _Translations$tasks$log$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Journal';
  @override
  String get finished => 'terminé';
  @override
  String get none => 'Aucune sortie.';
  @override
  String get newest => 'La sortie affiche les 500 lignes les plus récentes.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$fr extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Artefacts';
  @override
  String get subtitle => 'Copiés avant la suppression du dossier de l’exécution.';
}

// Path: tasks.settings
class _Translations$tasks$settings$fr extends Translations$tasks$settings$en {
  _Translations$tasks$settings$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Réglages';
  @override
  String get schedule => 'Planification';
  @override
  String get command => 'Commande';
  @override
  String get isolation => 'Isolation';
  @override
  String get overlap => 'Quand des exécutions se chevauchent';
  @override
  String get missed => 'En cas d’exécution manquée';
  @override
  String get timeout => 'Délai d’expiration';
  @override
  String get network => 'Réseau';
  @override
  String get noNetwork => 'Aucun réseau';
  @override
  String get artifacts => 'Conserver les artefacts';
  @override
  String get environment => 'Environnement';
  @override
  String get stored => 'enregistré';
  @override
  String get missing => 'manquant';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$fr extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'Une nouvelle VM Tart à chaque exécution, supprimée ensuite';
  @override
  String get container => 'Un nouveau conteneur Apple à chaque exécution, supprimé ensuite';
  @override
  String get docker => 'Un nouveau conteneur Docker à chaque exécution, supprimé ensuite · partage son noyau';
  @override
  String sandboxUser({required Object profile}) =>
      'Profil : ${profile} · s’exécute sous un utilisateur de bac à sable distinct';
  @override
  String sandboxYou({required Object profile}) =>
      'Profil : ${profile} · s’exécute sous votre compte et peut lire vos autres processus';
}

// Path: tasks.form
class _Translations$tasks$form$fr extends Translations$tasks$form$en {
  _Translations$tasks$form$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nouvelle tâche';
  @override
  String get add => 'Ajouter la tâche';
  @override
  late final _Translations$tasks$form$source$fr source = _Translations$tasks$form$source$fr._(_root);
  @override
  String get task => 'Tâche';
  @override
  String get name => 'Nom';
  @override
  String get command => 'Commande ou script';
  @override
  String get schedule => 'Planification';
  @override
  String get cronExpression => 'Expression Cron';
  @override
  String get byHand => 'À la main';
  @override
  String get timeZone => 'Fuseau horaire';
  @override
  String get interval => 'Intervalle (par exemple 30m ou 6h)';
  @override
  String next({required Object times}) => 'Suivant : ${times}';
  @override
  String get overlap => 'Si l’exécution précédente est encore en cours';
  @override
  String get overlapSkip => 'Ignorer';
  @override
  String get overlapQueue => 'File';
  @override
  String get overlapAllow => 'Autoriser le chevauchement';
  @override
  String get missedMac => 'Si le Mac était en veille à ce moment-là';
  @override
  String get timeout => 'Délai d’expiration (min)';
  @override
  String get retries => 'Nouvelles tentatives';
  @override
  String get isolation => 'Isolation';
  @override
  String get modeNone => 'Aucune';
  @override
  String get noneWarning =>
      'Aucune s’exécute avec votre compte et un accès complet. Choisissez VM ou Bac à sable, sauf si la tâche a besoin de votre trousseau ou de vos fichiers.';
  @override
  String get consent => 'Je comprends que cette tâche n’est pas isolée';
  @override
  String get runtime => 'Moteur d’exécution';
  @override
  String get tart => 'VM Tart';
  @override
  String get container => 'Conteneur';
  @override
  String get image => 'Image (facultatif)';
  @override
  String get vmHelp =>
      'Une VM Tart neuve ou un conteneur Apple par exécution, supprimés ensuite. L’image doit être une image construite avec `kinhin image prepare` et contenir déjà les outils que la vérification liste.';
  @override
  String get dockerHelp =>
      'Un conteneur Docker neuf et verrouillé par exécution, supprimé ensuite. Il protège moins qu’une VM : il partage un noyau Linux avec vos autres conteneurs. Docker doit être lancé, et l’image doit contenir bash et les outils que la vérification liste. Laissez l’image vide pour utiliser celle de vos runners Docker.';
  @override
  String get profile => 'Profil';
  @override
  String get generic => 'Générique';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'Hôtes réseau (facultatif)';
  @override
  String get inspect => 'Inspecter HTTPS';
  @override
  String get inspectHelp =>
      'Le bac à sable déchiffre HTTPS vers ces hôtes et refuse une requête destinée à un autre site. Les programmes qui épinglent des certificats cessent de fonctionner.';
  @override
  String get inspectNeedsHost => 'Inspecter HTTPS nécessite un hôte réseau.';
  @override
  String get sandboxUserHelp =>
      'S’exécute sous un utilisateur de bac à sable distinct, pas sous le vôtre : elle ne peut pas lire vos processus. Pas de simulateur iOS ni de signature avec le trousseau de session, et pas de réseau sauf les hôtes de config.yaml. Pour l’exécuter sous votre compte, définissez `isolation: shared` dans config.yaml.';
  @override
  String get environment => 'Environnement';
  @override
  String get environmentHelp => 'Variables simples. Les valeurs sont stockées sous forme de texte dans config.yaml.';
  @override
  String get value => 'Valeur';
  @override
  String get addVariable => 'Ajouter une variable';
  @override
  String get removeVariable => 'Retirer la variable';
  @override
  String get secrets => 'Secrets';
  @override
  String get item => 'Élément du trousseau';
  @override
  String get addSecret => 'Ajouter un secret';
  @override
  String get removeSecret => 'Retirer le secret';
  @override
  String get secretEnvDocker =>
      'Une tâche Docker reçoit ses secrets uniquement sous forme de fichiers. Pour Env, choisissez VM ou Bac à sable.';
  @override
  String get checkSubtitle =>
      'Exécute la tâche une fois sur son runner, avec une sonde pour chaque outil dont elle a besoin.';
  @override
  String get checkNever =>
      'Pas encore vérifié. Une vérification est une exécution réelle et peut donc avoir des effets secondaires.';
  @override
  late final _Translations$tasks$form$problems$fr problems = _Translations$tasks$form$problems$fr._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$fr extends Translations$tasks$command$en {
  _Translations$tasks$command$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get command => 'Commande';
  @override
  String get isolation => 'Isolation';
  @override
  String get timeout => 'Délai d’expiration';
  @override
  String get run => 'Lancer';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$fr extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'Chaque dépôt a besoin de ses propres toolchains, et rien ne se choisit dans cette app. Déclarez-les dans .kinhin/config.yml du dépôt (ou l’ancien .kinhin.yml ; activé par une entrée projects: avec repo_file: true dans config.yaml), ou listez-les directement sous projects[].toolchains dans config.yaml.';
  @override
  String get neither =>
      'Les dépôts sans l’un ni l’autre reçoivent l’image de base simple, sans toolchain construite. Leurs jobs peuvent toujours exécuter `kinhin-toolchain install` par job.';
  @override
  String get docs => 'Lire la doc : toolchains par projet';
  @override
  late final _Translations$toolchains$guide$repoFile$fr repoFile = _Translations$toolchains$guide$repoFile$fr._(_root);
  @override
  late final _Translations$toolchains$guide$honor$fr honor = _Translations$toolchains$guide$honor$fr._(_root);
  @override
  late final _Translations$toolchains$guide$direct$fr direct = _Translations$toolchains$guide$direct$fr._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$fr extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dépôts';
  @override
  String baseImage({required Object name}) => 'Image de base : ${name}';
  @override
  late final _Translations$toolchains$repos$source$fr source = _Translations$toolchains$repos$source$fr._(_root);
  @override
  late final _Translations$toolchains$repos$detail$fr detail = _Translations$toolchains$repos$detail$fr._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$fr extends Translations$toolchains$images$en {
  _Translations$toolchains$images$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'dernière utilisation ${when}';
  @override
  String get repoFileTitle => 'Images issues des fichiers .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Images dérivées qu’aucune liste de toolchains fixe ne couvre. Leurs versions proviennent de fichiers du dépôt au moment du job.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$fr extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Image';
}

// Path: toolchains.base
class _Translations$toolchains$base$fr extends Translations$toolchains$base$en {
  _Translations$toolchains$base$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Images de base';
  @override
  String get subtitle => 'L’image de départ de chaque job. Les images par dépôt avec toolchains en sont clonées.';
  @override
  String get defaultImage => 'par défaut';
  @override
  String get macos => 'Image macOS (tart)';
  @override
  String get appleContainer => 'Image Linux (conteneur Apple)';
  @override
  String get docker => 'Image Linux (Docker)';
  @override
  String get rebuild => 'Reconstruire l’image de base…';
  @override
  String confirmTitle({required Object image}) => 'Reconstruire ${image} ?';
  @override
  String get confirmMessage =>
      'Cela remplace l’image de base par une image neuve contenant uniquement les agents de runner. Cela peut prendre 10 à 30 minutes et télécharge beaucoup de données. Les images par dépôt avec toolchains sont construites séparément, quand un job en a besoin.';
  @override
  String get confirm => 'Reconstruire l’image';
  @override
  String running({required Object image}) => 'Reconstruction de ${image}… cela peut prendre du temps.';
  @override
  String succeeded({required Object image}) => '${image} reconstruit ✓';
  @override
  String get cancelled => 'Annulé — l’image précédente est intacte';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$fr extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get examples => 'Exemples';
  @override
  String get stacksNote => 'Recettes fournies : plusieurs outils installés ensemble.';
  @override
  String get examplesNote => 'À copier dans .kinhin/config.yml d’un dépôt (ou dans config.yaml).';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'macOS uniquement';
  @override
  String get linuxOnly => 'Linux uniquement';
  @override
  String get latest => 'dernière';
  @override
  String get noVersion => 'sans @version';
  @override
  String requires({required Object names}) => 'nécessite ${names} dans les specs (jamais installé implicitement)';
  @override
  String get bakeTitle => 'Construction des images';
  @override
  String get bake =>
      'Les toolchains de chaque projet sont construites une fois dans une image clonée depuis l’image de base, de sorte que des ensembles identiques entre dépôts partagent une image. Un job en file résout son ensemble depuis .kinhin/config.yml (ou .kinhin.yml) du dépôt à la branche ou au tag du job (seulement si l’entrée du projet a repo_file: true), puis depuis les toolchains propres à l’entrée du projet. Les dépôts sans l’un ni l’autre reçoivent l’image de base simple et peuvent toujours exécuter kinhin-toolchain install par job. Si l’image n’est pas encore construite, la construction démarre en arrière-plan et le job s’exécute entre-temps sur l’image de base ; les jobs suivants utilisent l’image construite. Les pull requests de forks n’utilisent jamais le fichier du dépôt. Les images dérivées inutilisées, ou au-delà de la limite d’images, sont supprimées.';
  @override
  String get platforms =>
      'Les entrées réservées à macOS (par exemple react-native) sont ignorées dans les images Linux. Les outils sans @version (php, dotnet, yamllint, composer) installent la version actuelle de la plateforme.';
  @override
  late final _Translations$toolchains$catalog$goNode$fr goNode = _Translations$toolchains$catalog$goNode$fr._(_root);
  @override
  late final _Translations$toolchains$catalog$web$fr web = _Translations$toolchains$catalog$web$fr._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$fr flutter = _Translations$toolchains$catalog$flutter$fr._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$fr expo = _Translations$toolchains$catalog$expo$fr._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$fr jvm = _Translations$toolchains$catalog$jvm$fr._(_root);
}

// Path: tools.workflow
class _Translations$tools$workflow$fr extends Translations$tools$workflow$en {
  _Translations$tools$workflow$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'Choisir un fichier de workflow…';
  @override
  String get job => 'Job';
  @override
  String get jobLabel => 'Job de workflow';
  @override
  String get allJobs => 'Tous les jobs';
  @override
  String get noJobs => 'Aucun job à exécuter';
  @override
  String get run => 'Exécuter le workflow';
  @override
  String get runAgain => 'Relancer';
  @override
  String get done => 'OK';
  @override
  String get running => 'en cours';
  @override
  String partial({required Object n}) => 'partiel — ${n} ignorés car non pris en charge';
  @override
  String failedJobs({required Object n}) => '${n} en échec';
}

// Path: tools.video
class _Translations$tools$video$fr extends Translations$tools$video$en {
  _Translations$tools$video$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Choisir un dépôt…';
  @override
  String get changeRepository => 'Changer de dépôt…';
  @override
  String get repositoryHint => 'Choisissez le dépôt dont le dossier .kinhin/videos/ contient vos vidéos.';
  @override
  String get video => 'Vidéo';
  @override
  String get none => 'Aucune vidéo pour l’instant. Créez-en une ci-dessous.';
  @override
  String get newName => 'Nom de la nouvelle vidéo (par défaut : launch)';
  @override
  String get create => 'Nouvelle vidéo';
  @override
  String get fast => 'Aperçu rapide';
  @override
  String get build => 'Construire';
  @override
  late final _Translations$tools$video$show$fr show = _Translations$tools$video$show$fr._(_root);
  @override
  String get imageNote =>
      'Les builds s’exécutent dans un conteneur (conteneur Apple ou Docker) ; le premier build télécharge l’image vidéo.';
  @override
  String get searchHint => 'Rechercher de la musique libre (CC0 et domaine public)';
  @override
  String get search => 'Rechercher';
  @override
  String get addToVideo => 'Ajouter à la vidéo';
  @override
  String added({required Object title, required Object video}) => '« ${title} » ajouté à ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      '« ${title} » enregistré. Ajoutez ceci à la config de la vidéo :\n${lines}';
  @override
  String get license =>
      'Les licences sont celles déclarées par la source. Vous êtes responsable de l’usage que vous faites d’un morceau.';
}

// Path: tray.label
class _Translations$tray$label$fr extends Translations$tray$label$en {
  _Translations$tray$label$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin, inactif';
  @override
  String get starting => 'kinhin, démarrage';
  @override
  String get stopping => 'kinhin, arrêt';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: 'kinhin, ${n} runners',
    one: 'kinhin, ${n} runner',
    other: 'kinhin, ${n} runners',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: 'kinhin, ${n} runners, en pause',
    one: 'kinhin, ${n} runner, en pause',
    other: 'kinhin, ${n} runners, en pause',
  );
  @override
  String get updatingQueue => 'kinhin, mise à jour de la file';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$fr extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Jeton enregistré dans votre trousseau ✓ — n’en collez un nouveau que pour le remplacer.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$fr extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Erreur du trousseau — ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$fr extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Utilisez owner/name pour un dépôt, ou simplement un nom d’organisation pour servir tous ses dépôts. Le jeton est conservé dans votre trousseau, jamais dans un fichier. GitHub est hébergé sur github.com par défaut. N’ajoutez un hôte d’entreprise que pour GHES (https://github.example.com) ou la résidence des données GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$fr extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Utilisez un chemin pour un dépôt (ou projet), ou un nom de groupe/organisation pour servir tout son contenu. Le jeton est conservé dans votre trousseau, jamais dans un fichier.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$fr extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get sandboxUsers => 'Utilisateurs du bac à sable';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$fr extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'Conteneur';
  @override
  String get none => 'Non isolé';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$fr extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Machine virtuelle';
  @override
  String get badge => 'Par défaut';
  @override
  String get summary => 'Une VM Tart ou un conteneur Apple neuf. Le réglage par défaut, `isolation: strict`.';
  @override
  String get ownKernel => 'Noyau, disque et processus propres';
  @override
  String get oneRunner => 'Un runner par VM par défaut';
  @override
  String get lan => 'Les conteneurs Apple peuvent atteindre votre réseau local';
  @override
  String get twoVms => 'Seules deux VM macOS s’exécutent à la fois';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$fr extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Bac à sable';
  @override
  String get badge => 'Tâches';
  @override
  String get home => 'Ne peut pas lire votre dossier personnel ni les autres volumes';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$fr extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Aucune';
  @override
  String get badge => 'Non isolé';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$fr extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Saisissez un nom de pool.';
  @override
  String get badName =>
      'Un nom de pool se compose de minuscules, de chiffres et de tirets internes, 32 caractères au plus (il fait partie d’un label de runner).';
  @override
  String get badCpus => 'Les CPU doivent être un nombre entier, 1 ou plus.';
  @override
  String get badMemory => 'La mémoire doit être un nombre entier de Go, 1 ou plus.';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$fr extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'Saisissez d’abord un dépôt (owner/repo).';
  @override
  String exists({required Object pattern}) => 'Une route pour « ${pattern} » existe déjà.';
  @override
  String get consentMac =>
      'Les routes hôte exécutent le code de ce dépôt directement sur votre Mac avec vos privilèges. Cochez la case pour confirmer, ou choisissez un autre runtime.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$fr extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Fenêtre + barre des menus';
  @override
  String get windowOnly => 'Fenêtre uniquement';
  @override
  String get menuBarOnly => 'Barre des menus uniquement';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$fr extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Ouvre une fenêtre de flotte et conserve le ○ dans la barre des menus.';
  @override
  String get windowOnly => 'Une app normale — pas d’élément dans la barre des menus ; fermer la fenêtre quitte kinhin.';
  @override
  String get menuBarOnly => 'L’app classique de barre des menus — ouvrez la fenêtre à tout moment depuis le menu.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$fr extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ouverture à la connexion';
  @override
  String get needsApproval =>
      'kinhin a besoin de votre approbation pour s’ouvrir à la connexion. Approuvez-le dans Réglages Système → Général → Éléments de connexion.';
  @override
  String notAdded({required Object reason}) => 'kinhin n’a pas pu être ajouté à vos éléments d’ouverture : ${reason}';
  @override
  String notRemoved({required Object reason}) =>
      'kinhin n’a pas pu être retiré de vos éléments d’ouverture : ${reason}';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$fr extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Utilisateurs du bac à sable';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$fr extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Préparer ce Mac';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$fr extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Activez-en un pour exécuter des workflows Linux. Sans tart, c’est tout ce qu’il vous faut.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$fr extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart n’est pas installé, donc ${runtime} est activé pour les jobs Linux. Vous pouvez le changer ci-dessous à tout moment.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$fr extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'Isolation de niveau VM, sans daemon, haute densité, 8 Go/instance — image Debian/Ubuntu uniquement, pas d’amd64, bêta.';
  @override
  String get docker =>
      'Densité maximale si un fournisseur Docker tourne déjà ; amd64 par émulation avec réserves pour JIT/Go/Java/.NET ; noyau partagé.';
  @override
  String get tart =>
      'Contrôle total : votre distribution, modules du noyau, longs sudo ; densité la plus faible, 50 Go/instance, nécessite une ISO ou une image publiée.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$fr extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'CLI Apple container (brew install container)';
  @override
  String get docker => 'Docker Desktop, OrbStack ou colima';
  @override
  String get tart => 'tart (pour les VM macOS aussi)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$fr extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Image';
  @override
  String get capacity => 'Capacité';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$fr extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Un seul runtime est activé, il n’y a donc rien à répartir. Activez-en un autre à l’étape précédente (Docker, conteneur Apple ou tart) pour répartir la capacité de ce Mac.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$fr extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Désactivé par défaut : un fichier du dépôt choisit ce qui est installé sur ce Mac.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$fr extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Hôte';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$fr extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'manquant : ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: '${n} outils non sondés',
    one: '${n} outil non sondé',
    other: '${n} outils non sondés',
  );
  @override
  String get noTools => 'aucun outil indiqué';
  @override
  String get oneFound => '1 outil trouvé';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many: 'tous les ${n} outils trouvés',
    one: 'l’unique outil (${n}) trouvé',
    other: 'tous les ${n} outils trouvés',
  );
  @override
  String get succeeded => 'l’exécution a réussi';
  @override
  String failed({required Object code}) => 'l’exécution a échoué (code de sortie ${code})';
  @override
  String get timedOut => 'l’exécution a expiré';
  @override
  String get cancelled => 'l’exécution a été annulée';
  @override
  String get skipped => 'l’exécution a été ignorée';
  @override
  String get running => 'l’exécution est toujours en cours';
  @override
  String get missed => 'l’exécution a été manquée';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$fr extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Depuis la source';
  @override
  String get choose => 'Choisir un fichier ou un dossier…';
  @override
  String get help =>
      'kinhin lit les manifestes du dossier, ou le shebang et les commandes du script, puis remplit la tâche. Une VM de runner ne voit aucun dossier de ce Mac, donc un script est copié dans la tâche.';
  @override
  String get reading => 'Lecture de la source…';
  @override
  String get language => 'Langage';
  @override
  String get detected => 'détecté';
  @override
  String called({required Object command}) => 'le script appelle ${command}';
  @override
  String get noTools => 'Aucun outil n’a été détecté ; la commande ci-dessous est un point de départ.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$fr extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'Chaque variable d’environnement doit avoir un nom.';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$fr extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dans le dépôt : .kinhin/config.yml';
  @override
  String get note =>
      'Validez ceci comme .kinhin/config.yml dans le dépôt, puis activez-le dans config.yaml avec le second extrait.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$fr extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dans config.yaml : respecter le fichier du dépôt';
  @override
  String get note => 'Désactivé par défaut : un fichier du dépôt choisit ce qui est installé sur ce Mac.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$fr extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Dans config.yaml : toolchains listées directement';
  @override
  String get note => 'Aucun fichier de dépôt nécessaire. Ces versions s’appliquent à tous les dépôts concernés.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$fr extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml pris en compte';
  @override
  String get project => 'Toolchains de projet';
  @override
  String get none => 'Aucune toolchain';
  @override
  String get others => 'Aucune toolchain construite';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$fr extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'Les versions proviennent de .kinhin/config.yml (ou de l’ancien .kinhin.yml) du dépôt à la branche/au tag de chaque job. Utilisées quand un dépôt n’a aucun fichier exploitable : les toolchains de projet ci-dessous.';
  @override
  String get repoFile =>
      'Les versions proviennent de .kinhin/config.yml (ou de l’ancien .kinhin.yml) du dépôt à la branche/au tag de chaque job. Sans fichier exploitable, les jobs utilisent l’image de base.';
  @override
  String get project =>
      'Le .kinhin/config.yml du dépôt est ignoré (repo_file est désactivé) ; ces versions s’appliquent.';
  @override
  String get none =>
      'Aucune toolchain sur cette entrée de projet et repo_file est désactivé : les jobs utilisent l’image de base.';
  @override
  String get others =>
      'Aucune toolchain construite : les jobs utilisent l’image de base (ils peuvent toujours exécuter `kinhin-toolchain install` par job).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$fr extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'Deux langages épinglés. Les dépôts qui aboutissent au même ensemble partagent une image.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$fr extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'App web avec pnpm et Playwright';
  @override
  String get note => 'pnpm et Playwright nécessitent Node, donc node figure aussi dans la liste.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$fr extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Stack Flutter';
  @override
  String get note => 'macOS et Linux. La version après @ est celle du SDK Flutter.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$fr extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native avec Node)';
  @override
  String get note => 'La stack expo nécessite Node, donc node figure dans les specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$fr extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM avec Gradle';
  @override
  String get note => 'gradle nécessite un JDK, donc java figure aussi dans la liste.';
}

// Path: tools.video.show
class _Translations$tools$video$show$fr extends Translations$tools$video$show$en {
  _Translations$tools$video$show$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Afficher dans le Finder';
}
