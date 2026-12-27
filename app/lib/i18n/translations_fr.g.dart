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
  late final _Translations$time$fr time = _Translations$time$fr._(_root);
  @override
  late final _Translations$runtimes$fr runtimes = _Translations$runtimes$fr._(_root);
  @override
  late final _Translations$phases$fr phases = _Translations$phases$fr._(_root);
  @override
  late final _Translations$failures$fr failures = _Translations$failures$fr._(_root);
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
  String get diagnostics => 'Diagnostic';
  @override
  String get settings => 'Réglages';
}

// Path: shell
class _Translations$shell$fr extends Translations$shell$en {
  _Translations$shell$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'Ouvrir la navigation';
  @override
  String get showSidebar => 'Afficher la barre latérale';
  @override
  String get hideSidebar => 'Masquer la barre latérale';
  @override
  String get sidebarNeedsRoom => 'Élargissez la fenêtre pour afficher la barre latérale';
  @override
  String get updateDaemon => 'Cette page nécessite un daemon plus récent. Mettez le daemon à jour pour l’utiliser.';
  @override
  String get connecting => 'Connexion…';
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
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => 'En cours';
  @override
  String get openFailed => 'Impossible de l’ouvrir';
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
  String less({required Object name}) => '${name} : moins';
  @override
  String more({required Object name}) => '${name} : plus';
  @override
  String get showValue => 'Afficher la valeur';
  @override
  String get hideValue => 'Masquer la valeur';
}

// Path: time
class _Translations$time$fr extends Translations$time$en {
  _Translations$time$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} s';
  @override
  String minutes({required Object n}) => '${n} min';
  @override
  String hours({required Object h, required Object m}) => '${h} h ${m} min';
  @override
  String days({required Object d, required Object h}) => '${d} j ${h} h';
}

// Path: runtimes
class _Translations$runtimes$fr extends Translations$runtimes$en {
  _Translations$runtimes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (conteneur Apple)';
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
  String get cloning => 'clonage';
  @override
  String get booting => 'démarrage';
  @override
  String get registering => 'enregistrement';
  @override
  String get warm => 'préchauffée';
  @override
  String get ready => 'prête';
  @override
  String get busy => 'occupée';
  @override
  String get deleting => 'suppression';
  @override
  String get failed => 'échec';
}

// Path: failures
class _Translations$failures$fr extends Translations$failures$en {
  _Translations$failures$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'le daemon n’est pas en cours d’exécution';
  @override
  String pathTooLong({required Object path}) => 'le chemin de son socket est trop long : ${path}';
  @override
  String timedOut({required Object seconds}) => 'pas de réponse en ${seconds} s';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => 'sa réponse n’a pas pu être lue (${detail})';
  @override
  String get tooOld => 'le daemon est plus ancien que cette app — mettez-le à jour';
  @override
  String get configChanged => 'config.yaml a changé entre-temps. Il a été relu ; vérifiez-le et réessayez';
  @override
  String get cliMissing => 'cette version de kinhin ne contient pas d’outil en ligne de commande';
  @override
  String get cliTooOld => 'l’outil en ligne de commande de cette app ne sait pas encore faire cela';
  @override
  String get stopped => 'l’opération a été annulée';
}

// Path: daemonStart
class _Translations$daemonStart$fr extends Translations$daemonStart$en {
  _Translations$daemonStart$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Démarrer le daemon';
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
  String get running => 'En cours…';
  @override
  String get succeeded => 'Terminé.';
  @override
  String failed({required Object reason}) => 'Échec : ${reason}';
  @override
  String byHand({required Object command}) => '\nVous pouvez aussi l’exécuter dans le Terminal : ${command}';
  @override
  String byHandMachine({required Object command}) => '\nVous pouvez aussi l’exécuter dans un terminal : ${command}';
  @override
  String get cancelled => 'Annulé.';
  @override
  String lost({required Object reason}) => 'Aucune nouvelle pour le moment : ${reason}';
  @override
  String get cancelFailed => 'Impossible de l’arrêter';
}

// Path: accounts
class _Translations$accounts$fr extends Translations$accounts$en {
  _Translations$accounts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$fr subtitle = _Translations$accounts$subtitle$fr._(_root);
  @override
  String configProblem({required Object reason}) =>
      'config.yaml pose problème — ${reason}. Corrigez-le dans Runtimes → Modifier le YAML.';
  @override
  String get openConfig => 'Ouvrir la config';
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
  String get subtitle => 'État de santé, journaux, benchmarks et outils au même endroit.';
  @override
  String get sections => 'Sections du diagnostic';
  @override
  String ago({required Object time}) => 'il y a ${time}';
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
  late final _Translations$fleet$reloadConfig$fr reloadConfig = _Translations$fleet$reloadConfig$fr._(_root);
  @override
  late final _Translations$fleet$stopFleet$fr stopFleet = _Translations$fleet$stopFleet$fr._(_root);
  @override
  late final _Translations$fleet$pauseFleet$fr pauseFleet = _Translations$fleet$pauseFleet$fr._(_root);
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
  @override
  late final _Translations$intents$failed$fr failed = _Translations$intents$failed$fr._(_root);
}

// Path: isolation
class _Translations$isolation$fr extends Translations$isolation$en {
  _Translations$isolation$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Comment les jobs et les tâches sont tenus à l’écart de votre Mac et les uns des autres.';
  @override
  String get subtitleMachine =>
      'Comment les jobs et les tâches sont tenus à l’écart de cette machine et les uns des autres.';
  @override
  String get openConfig => 'Ouvrir config.yaml';
  @override
  String get saveFailed => 'Impossible d’enregistrer le réglage';
  @override
  String get unchecked =>
      'Le daemon ne peut pas dire si les tâches en bac à sable peuvent s’exécuter ici, donc rien dans cette liste n’est considéré comme prêt.';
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
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job} — étapes';
  @override
  String minutes({required Object m, required Object s}) => '${m} min ${s} s';
  @override
  String timeLeft({required Object time}) => 'encore ≈ ${time}';
  @override
  late final _Translations$pipeline$states$fr states = _Translations$pipeline$states$fr._(_root);
  @override
  String get waiting => 'en attente';
  @override
  String runningFor({required Object time}) => 'En cours depuis ${time}';
  @override
  String get finishedNow => 'vient de se terminer';
  @override
  String finishedAgo({required Object time}) => 'terminé il y a ${time}';
  @override
  String get thisVm => 'cette VM';
  @override
  String get thisVmMachine => 'cette instance';
  @override
  String runner({required Object name}) => 'Runner ${name}';
  @override
  String get loading => 'Chargement…';
  @override
  String get none => 'Aucun job ne s’exécute sur cette VM.';
  @override
  String get noneMachine => 'Aucun job ne s’exécute sur cette instance.';
  @override
  String get ended => 'Ce job est terminé ; dernier état connu affiché.';
  @override
  String jobsOnly({required Object forge}) => '${forge} signale des jobs, pas des étapes individuelles.';
  @override
  String noSteps({required Object forge}) => '${forge} n’expose aucune étape pour ce job.';
  @override
  String get stepsNote =>
      'Les étapes sont chargées depuis la forge. Utilisez « Ouvrir dans le navigateur » pour le journal complet.';
  @override
  String get wholeJob => 'Sortie du job entier';
  @override
  String get live => 'en direct';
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
  String get steps => 'Étapes';
  @override
  String get openInBrowser => 'Ouvrir dans le navigateur';
  @override
  String get openFailed => 'Impossible d’ouvrir le navigateur';
}

// Path: runtimesPage
class _Translations$runtimesPage$fr extends Translations$runtimesPage$en {
  _Translations$runtimesPage$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Où s’exécutent les jobs, combien, et comment ils sont acheminés.';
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
  String get thisMachine => 'Hôte (cette machine)';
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
  late final _Translations$runtimesPage$host$fr host = _Translations$runtimesPage$host$fr._(_root);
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
  String unreadableConfig({required Object reason}) =>
      'config.yaml pose problème — ${reason}. Corrigez-le dans Runtimes → Modifier le YAML.';
  @override
  String get stillSaving => 'Une autre modification est encore en cours d’enregistrement — réessayez dans un instant.';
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
  late final _Translations$settings$alerts$fr alerts = _Translations$settings$alerts$fr._(_root);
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
  String badge({required Object n, required Object total}) => 'Étape ${n} sur ${total}';
  @override
  late final _Translations$setup$steps$fr steps = _Translations$setup$steps$fr._(_root);
  @override
  late final _Translations$setup$subtitles$fr subtitles = _Translations$setup$subtitles$fr._(_root);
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
  String get buildFailed => 'Impossible de démarrer le build';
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
  String taskFailed({required Object name}) => 'La tâche ${name} a échoué';
  @override
  String taskMissed({required Object name}) => 'La tâche ${name} a manqué une exécution';
  @override
  String get servingJobs => 'kinhin traite des jobs CI';
  @override
  late final _Translations$system$failure$fr failure = _Translations$system$failure$fr._(_root);
  @override
  String updateFound({required Object version}) => 'kinhin ${version} est disponible';
  @override
  String get updateHint => 'Ouvrez Réglages pour l’installer.';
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
  String get runCommand => 'Exécuter une commande…';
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
  String get needsNewer =>
      'Les tâches s’exécutent sur ce daemon, mais en ajouter, en modifier ou en vérifier une dans l’app nécessite un daemon plus récent. D’ici là, écrivez les tâches dans config.yaml.';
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
  String get select => 'Sélectionnez une tâche';
  @override
  String get back => '‹ Toutes les tâches';
  @override
  String get runNow => 'Exécuter maintenant';
  @override
  String runNamed({required Object name}) => 'Exécuter ${name} maintenant';
  @override
  String get edit => 'Modifier…';
  @override
  String get cancelRun => 'Annuler l’exécution';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · prochaine exécution ${time}';
  @override
  late final _Translations$tasks$running$fr running = _Translations$tasks$running$fr._(_root);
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
  late final _Translations$tasks$time$fr time = _Translations$tasks$time$fr._(_root);
  @override
  late final _Translations$tasks$bytes$fr bytes = _Translations$tasks$bytes$fr._(_root);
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
  late final _Translations$tasks$failures$fr failures = _Translations$tasks$failures$fr._(_root);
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
  String get subtitle => 'Ce que chaque image de runner a d’installé.';
  @override
  String configProblem({required Object reason}) =>
      'config.yaml pose problème — ${reason}. Corrigez-le dans Runtimes → Modifier le YAML.';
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
  String get needsSetup => 'Configuration requise — ouvrez l’onglet Configuration';
  @override
  late final _Translations$tray$status$fr status = _Translations$tray$status$fr._(_root);
  @override
  String get instances => 'VM';
  @override
  String get instancesMachine => 'Instances';
  @override
  String get noInstances => '  (aucune VM)';
  @override
  String get noInstancesMachine => '  (aucune instance)';
  @override
  String get deleteHint => '(cliquez sur une VM pour la supprimer — avec confirmation)';
  @override
  String get deleteHintMachine => '(cliquez sur une instance pour la supprimer — avec confirmation)';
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
  String get open => 'Ouvrir Kinhin';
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
  @override
  String taskWaiting({required Object name, required Object place}) => '  En attente : ${name} · ${place}';
  @override
  String restart({required Object version}) => 'Redémarrer kinhin pour utiliser ${version}…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$fr extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Où kinhin prend ses jobs. Les jetons sont conservés dans votre trousseau, jamais dans un fichier.';
  @override
  String get computer =>
      'Où kinhin prend ses jobs. Les jetons sont conservés dans le magasin d’identifiants de cette machine, jamais dans config.yaml.';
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
  String needsScope({required Object field}) =>
      'Remplissez d’abord « ${field} » — kinhin ne peut vérifier ce jeton qu’avec cette information.';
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
  String notInUse({required Object reason}) => 'Jeton enregistré ✓, mais la flotte ne l’utilise pas encore — ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'Impossible d’enregistrer le jeton — ${reason}';
  @override
  String notSaved({required Object reason}) => 'Non enregistré — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'Impossible de retirer — ${reason}';
  @override
  late final _Translations$accounts$status$probe$fr probe = _Translations$accounts$status$probe$fr._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$fr extends Translations$accounts$card$en {
  _Translations$accounts$card$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'Adresse du serveur';
  @override
  String serverOf({required Object forge}) => 'Adresse du serveur ${forge}';
  @override
  String get token => 'Jeton d’accès';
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
  String get showRepositories => 'Afficher les dépôts que le jeton peut voir';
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
  String get gitea => 'https://gitea.example.com';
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
  String get hidden => 'Le formulaire d’ajout est masqué tant que config.yaml ne se charge pas.';
  @override
  String get add => 'Ajouter un compte';
  @override
  String get forge => 'Forge';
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
  @override
  String nameTaken({required Object name}) => 'un compte nommé « ${name} » existe déjà';
}

// Path: accounts.needs
class _Translations$accounts$needs$fr extends Translations$accounts$needs$en {
  _Translations$accounts$needs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Autorisations du jeton requises';
  @override
  String get create => 'Créer un jeton…';
  @override
  String createFor({required Object kind}) => 'Créer un jeton : ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$fr kinds = _Translations$accounts$needs$kinds$fr._(_root);
  @override
  late final _Translations$accounts$needs$github$fr github = _Translations$accounts$needs$github$fr._(_root);
  @override
  late final _Translations$accounts$needs$gitea$fr gitea = _Translations$accounts$needs$gitea$fr._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$fr gitlab = _Translations$accounts$needs$gitlab$fr._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$fr buildkite = _Translations$accounts$needs$buildkite$fr._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$fr azuredevops = _Translations$accounts$needs$azuredevops$fr._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$fr bitbucket = _Translations$accounts$needs$bitbucket$fr._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$fr extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get health => 'Santé';
  @override
  String get logs => 'Journaux';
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
  String get title => 'Santé';
  @override
  String get posture => 'État de l’isolation';
  @override
  String get recheck => 'Revérifier';
  @override
  String get probingMac => 'Analyse de ce Mac…';
  @override
  String get probingMachine => 'Analyse de cette machine…';
  @override
  String checked({required Object time}) => 'Vérifié à ${time}';
  @override
  String get whenProbed => 'l’analyse se fait à l’ouverture du diagnostic';
  @override
  String get none => 'aucune';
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
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} cœurs · ${memory} Go de RAM · ${disk} Go libres';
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
  String containerImageMissing({required Object image}) => 'image ${image} pas encore construite';
  @override
  String dockerImageMissing({required Object image}) =>
      'image ${image} pas encore construite (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'non pris en charge sur ce Mac — ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'non pris en charge sur cette machine — ${reason}';
  @override
  String get dockerNotEnabled => 'installé — pas activé pour les jobs Linux (activez-le dans Runtimes)';
  @override
  String get dockerNotInstalled => 'non installé — facultatif, exécute des jobs Linux (installez-le depuis Runtimes)';
  @override
  String get images => 'Espace disque des images';
  @override
  String get unusedImages => 'Images inutilisées';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count}, jusqu’à ${size}';
  @override
  String get capacity => 'Capacité';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VM · ${slots} emplacements de job — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '${vms} instances · ${slots} emplacements de job — ${limit}';
  @override
  String get diskPressure => 'Pression sur le disque';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) =>
      '${free} Go libres, une nouvelle instance ${runtime} nécessite ${disk} Go + ${reserve} Go de réserve — la flotte retient les démarrages';
  @override
  String get isolation => 'Isolation et transport';
  @override
  String get isolationFine => 'Rien trouvé qui l’affaiblisse';
  @override
  String isolationRefused({required Object names}) => 'Aucun runner ne démarre pour : ${names}';
  @override
  String get blockedTasks => 'Tâches qui ne peuvent pas s’exécuter';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String storage({required Object key}) => 'Stockage · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · sur ${mount} ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path} — inutilisable';
  @override
  String get hubCache => 'Cache Docker Hub';
  @override
  String hubRunningAt({required Object address}) => 'en cours d’exécution sur ${address} ✓';
  @override
  String get hubRunning => 'en cours d’exécution ✓';
  @override
  String hubProblem({required Object reason}) => 'arrêté — ${reason}';
  @override
  String get hubIdle => 'arrêté — il démarre avec le premier runner Docker';
  @override
  String hubCached({required Object size, required Object folder}) => '${size} en cache dans ${folder}';
  @override
  String hubEmpty({required Object folder}) => 'rien en cache dans ${folder}';
  @override
  String get hubTtlOff => 'TTL désactivé — rien n’expire';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) =>
      'config.yaml indique ${time} ; cela s’appliquera au prochain démarrage du cache';
  @override
  String hubBroken({required Object count}) =>
      'DÉFAILLANT — entrées corrompues : ${count}. Leur téléchargement échoue avec unexpected EOF ; le prochain runner Docker les supprime pour qu’elles soient récupérées à nouveau.';
  @override
  String hubExamples({required Object names}) => 'par ex. ${names}';
  @override
  String get hubIntact => 'entrées intactes ✓';
  @override
  String get notChecked => 'Non vérifié';
  @override
  String notCheckedDetail({required Object names}) => 'Ce daemon ne vérifie pas : ${names}';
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
  String get softnetOn => 'activé — les VM de runner ne peuvent atteindre ni les autres ni votre réseau local';
  @override
  String get softnetStrict => 'activé pour les VM strict uniquement — les autres VM partagent un réseau';
  @override
  String get softnetOff =>
      'désactivé — les VM de runner peuvent s’atteindre entre elles et atteindre votre réseau local';
  @override
  String get notChecked => 'non vérifié par ce daemon';
  @override
  String get engine => 'Moteur du bac à sable';
  @override
  String get engineUnused => 'non vérifié — rien dans la config n’utilise le bac à sable';
  @override
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} installé',
    many: '${n} installés',
    other: '${n} installés',
  );
  @override
  String get usersBroken => 'installés, avec des problèmes';
  @override
  String get usersNeeded => 'non installés — une tâche en a besoin';
  @override
  String get sharedGuests => 'Invités partagés';
  @override
  String sharedGuestsDetail({required Object names}) =>
      'les runners peuvent lire les identifiants les uns des autres : ${names}';
  @override
  String get unisolated => 'Routes et tâches non isolées';
  @override
  String get sharedCache => 'Cache des toolchains partagé';
  @override
  String get sharedCacheWritable => 'accessible en écriture aux jobs avec isolation: none';
  @override
  String get sharedCacheSafe => 'aucun job n’écrit directement dans le cache partagé';
  @override
  String get runnerSandbox => 'Bac à sable des runners';
  @override
  String get runnerSandboxOn => 'activé — chaque runner d’un invité Linux non strict est isolé dans un bac à sable';
  @override
  String get off => 'désactivé';
  @override
  String get hostileSuite => 'Suite de tests avec des jobs hostiles';
  @override
  String get hostileSuiteDetail =>
      'exécutée — une tâche en bac à sable exécutée sous votre utilisateur peut lire les variables de vos autres programmes (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun =>
      'a tenu sous Linux dans un conteneur cloud, pas encore essayé sur une machine physique (docs/isolation.md)';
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
  String get failed => 'Impossible de rétablir l’accès au trousseau';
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
  late final _Translations$diagnostics$logs$find$fr find = _Translations$diagnostics$logs$find$fr._(_root);
  @override
  String get title => 'Journaux';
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
  String matching({required Object n, required Object total}) => 'Lignes correspondantes : ${n} sur ${total}';
  @override
  String get empty => 'Aucune ligne de journal.';
  @override
  String get noMatch => 'Aucune ligne ne correspond.';
  @override
  String get output => 'Sortie du journal';
  @override
  String get openFolder => 'Ouvrir le dossier des journaux';
  @override
  String get openFailed => 'Impossible d’ouvrir le dossier des journaux';
  @override
  String notOpened({required Object path}) => 'Aucune app n’a ouvert ${path}';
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
  String get title => 'Lancer un benchmark';
  @override
  String get subtitleMac =>
      'Mesurez la vitesse de démarrage des runtimes, d’exécution des charges et d’installation des toolchains sur ce Mac. Les VM et conteneurs temporaires sont supprimés ensuite.';
  @override
  String get subtitleMachine =>
      'Mesurez la vitesse de démarrage des runtimes, d’exécution des charges et d’installation des toolchains sur cette machine. Les conteneurs temporaires sont supprimés ensuite.';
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
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    many:
        'La flotte compte ${n} instances actives. Elle est mise en pause pendant le benchmark puis reprise ; les instances occupées terminent d’abord leurs jobs.',
    one:
        'La flotte compte ${n} instance active. Elle est mise en pause pendant le benchmark puis reprise ; les instances occupées terminent d’abord leurs jobs.',
    other:
        'La flotte compte ${n} instances actives. Elle est mise en pause pendant le benchmark puis reprise ; les instances occupées terminent d’abord leurs jobs.',
  );
  @override
  String get confirmIdle => 'Le benchmark crée des VM et conteneurs temporaires et les supprime à la fin.';
  @override
  String get confirmIdleMachine => 'Le benchmark crée des conteneurs temporaires et les supprime à la fin.';
  @override
  String get confirm => 'Lancer';
  @override
  String get startFailed => 'Impossible de démarrer le benchmark';
  @override
  String get cancelFailed => 'Impossible d’arrêter le benchmark';
  @override
  String get readFailed => 'Impossible de lire ce rapport';
  @override
  String get finished => 'Benchmark terminé.';
  @override
  String get cancelled => 'Benchmark annulé.';
  @override
  String get running => 'En cours';
  @override
  String get comparison => 'Comparaison des démarrages';
  @override
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'Médiane de ${n} exécution',
    many: 'Médiane de ${n} exécutions',
    other: 'Médiane de ${n} exécutions',
  );
  @override
  String get median => 'Médiane par phase';
  @override
  String skipped({required Object reason}) => 'Ignoré — ${reason}';
  @override
  String failed({required Object reason}) => 'Échec — ${reason}';
  @override
  String get stepSkipped => 'ignoré';
  @override
  String throughput({required Object size}) => '${size}/s';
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
  String get managed => 'Créé par kinhin : il peut seulement être supprimé.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} n’est pas installé sur ce Mac. Installez Docker Desktop, OrbStack ou colima, ou la CLI container d’Apple.';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} n’est pas installé sur cette machine.';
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
  String deleteTitle({required Object name}) => 'Supprimer le conteneur « ${name} » ?';
  @override
  String deleteMessage({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Cette action est irréversible.';
  @override
  String deleteRunning({required Object name}) =>
      '« ${name} » sera définitivement supprimé. Il est en cours d’exécution et sera d’abord arrêté. Cette action est irréversible.';
  @override
  String deleted({required Object name}) => 'Conteneur « ${name} » supprimé.';
  @override
  String deleteVolumeTitle({required Object name}) => 'Supprimer le volume « ${name} » ?';
  @override
  String get deleteVolumeMessage =>
      'Le volume et toutes les données qu’il contient seront définitivement supprimés. Cette action est irréversible.';
  @override
  String deletedVolume({required Object name}) => 'Volume « ${name} » supprimé.';
  @override
  String actionFailed({required Object name}) => 'Impossible de faire cela avec « ${name} »';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$fr extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'Tester un workflow';
  @override
  String get workflowSubtitle => 'Exécutez un fichier de workflow en local avant de pousser';
  @override
  String get chooseWorkflow => 'Choisir un fichier de workflow…';
  @override
  String get videoTitle => 'Créer une vidéo';
  @override
  String get videoSubtitle => 'Des vidéos de lancement construites dans un conteneur';
  @override
  String get makeVideo => 'Créer une vidéo…';
  @override
  String get videoHint => 'Le premier build télécharge l’image vidéo.';
  @override
  String get notInDaemon => 'Ce daemon ne peut pas encore faire cela.';
}

// Path: fleet.state
class _Translations$fleet$state$fr extends Translations$fleet$state$en {
  _Translations$fleet$state$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Vérification…';
  @override
  String get unreachable => 'Ne répond pas';
  @override
  String get stopped => 'Arrêtée';
  @override
  String get running => 'En cours';
  @override
  String get paused => 'En pause';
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
  @override
  String get stopTrying => 'Ne plus réessayer';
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
  String get pause => 'Mettre la flotte en pause';
  @override
  String get resume => 'Reprendre la flotte';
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
  @override
  String get stopTrying => 'Ne plus réessayer de démarrer la flotte';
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
  String pinJob({required Object name}) => 'Impossible d’épingler ${name}';
  @override
  String unpinJob({required Object name}) => 'Impossible de retirer « Lancer ensuite » de ${name}';
  @override
  String get requeue => 'Impossible de remettre en file les jobs en attente';
  @override
  String get skip => 'Impossible d’ignorer les jobs en attente';
  @override
  String get useConfig => 'Impossible d’utiliser les nouveaux réglages';
}

// Path: fleet.notes
class _Translations$fleet$notes$fr extends Translations$fleet$notes$en {
  _Translations$fleet$notes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Vérification de la flotte…';
  @override
  String get stopped => 'La flotte est arrêtée. Démarrez-la pour prendre les jobs en file.';
  @override
  String get autoResume =>
      'La reprise automatique est activée — la flotte se libère d’elle-même lorsque la file est vide.';
  @override
  String autoResumeEvery({required Object seconds}) =>
      'La reprise automatique est activée — le moteur revérifie la file toutes les ${seconds} s et reprend dès qu’elle est vide.';
  @override
  String get starting => 'Démarrage de la flotte… (commandes désactivées)';
  @override
  String get stopping => 'Arrêt de la flotte… (commandes désactivées)';
  @override
  String get startDaemon =>
      'Cette version de kinhin ne peut pas installer le daemon en arrière-plan. Lancez `kinhin daemon` dans Terminal pour le démarrer.';
  @override
  String get startDaemonMachine =>
      'Cette version de kinhin ne peut pas installer le daemon en arrière-plan. Lancez `kinhin daemon` dans un terminal pour le démarrer.';
  @override
  String configProblem({required Object reason}) =>
      'Votre modification de config a été enregistrée mais n’a pas pu être appliquée : ${reason}. La flotte utilise toujours la config précédente.';
  @override
  String get updateDaemon => 'Lancez `kinhin daemon install` dans Terminal pour utiliser la version de cette app.';
  @override
  String get updateDaemonMachine =>
      'Lancez `kinhin daemon install` dans un terminal pour utiliser la version de cette app.';
  @override
  String retry({required Object time}) =>
      'kinhin réessaiera de démarrer de lui-même à ${time}. Vous n’avez rien à faire.';
  @override
  String get configChanged =>
      'config.yaml a été modifié en dehors de l’app et n’est pas encore utilisé. La flotte utilise toujours les réglages précédents.';
  @override
  String get useConfig => 'Utiliser les nouveaux réglages';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$fr extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Utiliser les nouveaux réglages maintenant ?';
  @override
  String get message => 'La flotte est en cours d’exécution. Ses jobs et ses instances continuent ; rien n’est arrêté.';
  @override
  String get confirm => 'Utiliser maintenant';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$fr extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Arrêter la flotte ?';
  @override
  String get message =>
      'Cela supprime tous les runners et annule tout job en cours sur l’un d’eux. Pour laisser les jobs en cours se terminer, mettez plutôt la flotte en pause.';
  @override
  String get confirm => 'Arrêter la flotte';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$fr extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Mettre la flotte en pause ?';
  @override
  String get message =>
      'Les jobs en cours se terminent, mais aucun nouveau ne démarre jusqu’à la reprise de la flotte.';
  @override
  String get confirm => 'Mettre la flotte en pause';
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
  @override
  String get messageMachine => 'Cela arrête l’instance et la supprime. Tout job en cours dessus est annulé.';
}

// Path: fleet.summary
class _Translations$fleet$summary$fr extends Translations$fleet$summary$en {
  _Translations$fleet$summary$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'File ${queue} · Souhaité ${desired} · Cap ${cap}';
  @override
  String jobSlots({required Object n}) => '${n} emplacements de job';
  @override
  String queueAge({required Object age}) => 'Âge de la file ${age}';
  @override
  String checkingEvery({required Object seconds}) => 'vérification toutes les ${seconds} s';
  @override
  String slowed({required Object seconds, required Object reason}) =>
      'vérification toutes les ${seconds} s (${reason})';
  @override
  String get budgetLow => 'Budget d’API faible';
  @override
  String rateLimit({required Object time}) =>
      'Le budget d’API de la forge s’épuise ; les interrogations sont ralenties jusqu’à sa réinitialisation à ${time}.';
  @override
  String get host => 'Hôte';
  @override
  String queued({required Object repos}) => 'en file : ${repos}';
  @override
  String running({required Object repos}) => 'en cours : ${repos}';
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
  String jobs({required Object n, required Object names}) => '${n} jobs : ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent} %';
  @override
  String memory({required Object used}) => 'RAM ${used} Go';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} Go';
  @override
  String unisolated({required Object summary}) => '${summary} · non isolé';
  @override
  late final _Translations$fleet$lane$isolation$fr isolation = _Translations$fleet$lane$isolation$fr._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$fr hostWarning = _Translations$fleet$lane$hostWarning$fr._(_root);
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
  @override
  String get unnamed => 'Exécute un job';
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
  String waiting({required Object time}) => 'en attente depuis ${time}';
  @override
  String more({required Object n}) => '${n} de plus';
  @override
  String get noForges => 'Aucune forge reliée — la file sera toujours vide.';
  @override
  String get none => 'Aucun job en attente.';
  @override
  String get pinnedNote =>
      'Les jobs épinglés sont prioritaires pour la prochaine VM libre quand leur runtime peut en accueillir une. C’est toujours la forge qui choisit le job qu’un runner prend.';
  @override
  String get pinnedNoteMachine =>
      'Les jobs épinglés sont prioritaires pour la prochaine instance libre quand leur runtime peut en accueillir une. C’est toujours la forge qui choisit le job qu’un runner prend.';
  @override
  String get dragNote =>
      'Faites glisser les jobs épinglés pour choisir quel runtime est prioritaire pour la prochaine VM libre. C’est toujours la forge qui choisit le job qu’un runner prend.';
  @override
  String get dragNoteMachine =>
      'Faites glisser les jobs épinglés pour choisir quel runtime est prioritaire pour la prochaine instance libre. C’est toujours la forge qui choisit le job qu’un runner prend.';
  @override
  String move({required Object name}) => 'Déplacer ${name}';
}

// Path: fleet.eta
class _Translations$fleet$eta$fr extends Translations$fleet$eta$en {
  _Translations$fleet$eta$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Délai estimé de la file';
  @override
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'D’après ${n} job terminé',
    many: 'D’après ${n} jobs terminés',
    other: 'D’après ${n} jobs terminés',
  );
  @override
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} dernier jour',
    many: '${n} derniers jours',
    other: '${n} derniers jours',
  );
  @override
  String get building => 'Collecte des échantillons';
  @override
  String get empty => 'Pas encore de données';
  @override
  String get off => 'Désactivé';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
        n,
        one: '≈ ${time} pour écouler ${n} job en file',
        many: '≈ ${time} pour écouler ${n} jobs en file',
        other: '≈ ${time} pour écouler ${n} jobs en file',
      );
  @override
  String get nothingToClear => 'La file est vide — rien à écouler';
  @override
  String get blocked => 'Aucune estimation — un job en file n’a nulle part où s’exécuter';
  @override
  String typical({required Object mean, required Object median}) => 'Moyenne ${mean} · médiane ${median}';
  @override
  String recorded({required Object n, required Object needed}) => '${n} jobs terminés enregistrés sur ${needed}';
  @override
  String buildingHint({required Object needed}) =>
      'L’estimation apparaît une fois ${needed} jobs terminés enregistrés.';
  @override
  String get emptyHint =>
      'Aucun job terminé enregistré pour l’instant. Les durées apparaissent à mesure que les jobs se terminent.';
  @override
  String get offHint => 'Définissez eta.enabled: true dans config.yaml pour enregistrer les durées des jobs terminés.';
  @override
  late final _Translations$fleet$eta$confidence$fr confidence = _Translations$fleet$eta$confidence$fr._(_root);
  @override
  late final _Translations$fleet$eta$help$fr help = _Translations$fleet$eta$help$fr._(_root);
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
  String autoResumeCadence({required Object seconds}) =>
      'La reprise automatique est activée — elle revérifie la file toutes les ${seconds} s et reprend dès qu’elle est vide.';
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
  @override
  String get stillPaused =>
      'La flotte est toujours en pause ; reprenez-la quand vous voulez que de nouveaux jobs s’exécutent.';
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
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id} : ${phase}.';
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
  String get readyInPart =>
      'Tout ce qui a été vérifié est en ordre. Ouvrez le diagnostic pour voir ce que ce daemon ne vérifie pas.';
  @override
  String get notReady => 'kinhin n’est pas tout à fait prêt. Ouvrez le diagnostic pour plus de détails.';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title} : ${detail} (et ${more} de plus)';
}

// Path: intents.failed
class _Translations$intents$failed$fr extends Translations$intents$failed$en {
  _Translations$intents$failed$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'kinhin n’est pas encore configuré. Ouvrez kinhin pour terminer la configuration.';
  @override
  String get busy => 'La flotte est déjà en train de démarrer ou de s’arrêter. Réessayez dans un instant.';
  @override
  String get tooOld => 'Cette action nécessite un daemon plus récent. Mettez le daemon à jour pour l’utiliser.';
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
  @override
  String get linux =>
      'Sous Linux, le bac à sable a résisté à des tâches hostiles dans un conteneur cloud. Aucune machine Linux physique n’a encore été essayée. Une tâche en bac à sable s’exécute sous votre propre utilisateur et partage le noyau de la machine : ne lui confiez donc que du code de confiance.';
}

// Path: isolation.reach
class _Translations$isolation$reach$fr extends Translations$isolation$reach$en {
  _Translations$isolation$reach$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ce qu’une tâche en bac à sable peut encore atteindre';
  @override
  String get details => 'Détails';
  @override
  String get ownUser => 'Sous votre propre utilisateur (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Les variables et les arguments de vos autres programmes, ainsi que les fichiers hors de votre dossier personnel, comme /Applications, /opt et /usr/local.';
  @override
  String get ownUserTextLinux =>
      'Le reste du système, comme /etc et /opt, là où votre utilisateur peut le lire. Les dossiers personnels, /tmp, /run et les autres disques sont masqués, sauf le dossier propre à la tâche, ses outils et ce que désigne `allow_read:`.';
  @override
  String get kernel => 'Noyau';
  @override
  String get kernelText =>
      'Elle partage le noyau de la machine, comme une tâche Docker : un exploit du noyau permet donc d’en sortir.';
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
  String get closedTextLinux =>
      'Elle ne voit que ses propres processus, mémoire partagée et réseau, et ne peut pas ouvrir de sockets Unix, y compris celui de Docker.';
  @override
  String get guide => 'Lire le guide sur l’isolation';
}

// Path: isolation.levels
class _Translations$isolation$levels$fr extends Translations$isolation$levels$en {
  _Translations$isolation$levels$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Niveau d’isolation';
  @override
  String get subtitle => 'Ce qu’un job ou une tâche peut voir et toucher. Se règle dans config.yaml.';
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
  String get title => 'Jobs CI';
  @override
  String get fleet => '`isolation:` pour toute la flotte';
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
  String get gvisor => 'gVisor (runsc) pour les conteneurs strict';
  @override
  String get gvisorDetail =>
      'Exécute chaque job de conteneur strict sous gVisor, un noyau en espace utilisateur. Plus lent, avec une surface d’attaque du noyau plus réduite.';
  @override
  String get gvisorMissing =>
      'Indisponible : aucun runtime runsc n’a été trouvé sur ce Mac. Installez gVisor pour l’activer.';
  @override
  String get gvisorMissingMachine =>
      'Indisponible : aucun runtime runsc n’a été trouvé sur cette machine. Installez gVisor pour l’activer.';
  @override
  String get gvisorOff => 'runsc a été trouvé. `docker.runtime_sandbox: gvisor` dans config.yaml l’active.';
  @override
  String get gvisorNotChecked =>
      'Non vérifié : le daemon n’indique pas s’il existe un runtime runsc. `docker.runtime_sandbox: gvisor` dans config.yaml l’active.';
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
  String unreachable({required Object host}) =>
      '${host} se trouve sur cette machine ou sur un réseau privé, qu’un runner strict ne peut pas atteindre ; il ne pourrait donc jamais s’enregistrer.';
  @override
  String get overridden =>
      'Un projet ou une route dans config.yaml demande strict : un autre niveau pour ce compte ne changerait rien.';
  @override
  String get trust => '`shared` ou `none` signifie que vous faites confiance à tout ce que ce compte exécute.';
}

// Path: isolation.runners
class _Translations$isolation$runners$fr extends Translations$isolation$runners$en {
  _Translations$isolation$runners$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Runners par VM strict';
  @override
  String get subtitle => 'runners_per_vm dans config.yaml. Désactivé par défaut.';
  @override
  String get label => 'Runners par VM';
  @override
  String get help =>
      'De 1 à 8. À 1, chaque job a une VM pour lui seul. Au-dessus de 1, les runners partagent une VM Tart en tant qu’utilisateurs invités distincts. Il n’y a pas de frontière de VM entre ces jobs.';
  @override
  String get held => 'Limité à 1';
  @override
  String get shared =>
      'Les runners partagent chaque VM. Ces jobs partagent le réseau, le disque, la mémoire et le noyau de l’invité.';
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
  String get title => 'Profil du bac à sable';
  @override
  String get subtitle =>
      'Une tâche en choisit un avec `profile:`, puis ajoute des hôtes avec `network:` et des chemins avec `allow_read:`.';
  @override
  String get canWrite => 'Peut écrire';
  @override
  String get cannotRead => 'Ne peut pas lire';
  @override
  String get otherRuns => 'Dossiers des autres tâches';
  @override
  String get stillReadable => 'Le dossier de l’exécution, ses outils et ce que désigne `allow_read:` restent lisibles.';
  @override
  String get sharedTemp =>
      'Ce profil ouvre le dossier temporaire partagé par vos apps : réservez-le au code de confiance.';
  @override
  String get hosts => 'Hôtes réseau autorisés';
  @override
  String get noNetwork => 'Pas de réseau.';
  @override
  String get noSimulator =>
      'Le simulateur iOS et la signature de code avec le trousseau de session ne sont pas disponibles.';
}

// Path: isolation.cache
class _Translations$isolation$cache$fr extends Translations$isolation$cache$en {
  _Translations$isolation$cache$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cache des toolchains partagé';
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
  String get title => 'Moteur du bac à sable';
  @override
  String get subtitle =>
      'kinhin utilise sandbox-runtime (srt), un projet open source d’Anthropic en bêta, pour construire le bac à sable.';
  @override
  String get missing =>
      'Les tâches en bac à sable ne peuvent pas démarrer tant que tout ce qui suit n’est pas installé.';
  @override
  String get notReady => 'Les tâches en bac à sable ne peuvent pas démarrer tant que tout ce qui suit n’est pas prêt.';
  @override
  String get install => 'Installer';
  @override
  String get installFailed => 'Impossible de lancer l’installation';
  @override
  String get copyCommand => 'Copier la commande';
  @override
  String minimum({required Object version}) => 'Nécessite ${version} ou ultérieur';
  @override
  String get seatbelt =>
      'Les bacs à sable utilisent Seatbelt d’Apple, qu’Apple a déclaré obsolète mais fournit toujours.';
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
  @override
  String get waiting =>
      'En attente d’un administrateur : macOS demande un nom et un mot de passe. Vous pouvez continuer à utiliser kinhin entre-temps.';
  @override
  String get fixed => 'Ce daemon ne peut pas encore modifier ce réglage.';
  @override
  String get failed => 'Le réglage n’a pas été modifié';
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
  String get perTask => 'Utilisateurs éphémères par tâche';
  @override
  String get perTaskYes => 'Doctor : chaque tâche reçoit un nouvel utilisateur macOS, supprimé quand elle se termine.';
  @override
  String get perTaskNo => 'Doctor : ce Mac ne peut pas créer d’utilisateurs par tâche.';
  @override
  String get perTaskUnknown => 'Doctor n’a pas encore vérifié ce point. Lancez kinhin doctor pour le voir.';
  @override
  String get available => 'Disponible';
  @override
  String get notAvailable => 'Non disponible';
  @override
  String get notChecked => 'Non vérifié';
  @override
  String get removeHint =>
      'L’app ne les installe pas et ne les supprime pas. Pour les supprimer avec leurs dossiers personnels, exécutez ceci dans Terminal :';
  @override
  String get installHint => 'L’app ne les installe pas. Exécutez ces commandes vous-même.';
  @override
  String get ready => 'Les utilisateurs du bac à sable sont installés.';
  @override
  String get checking => 'Vérification des utilisateurs du bac à sable…';
  @override
  String get unknown =>
      'Non vérifié : le daemon n’indique pas si les utilisateurs du bac à sable sont installés. Les tâches strictes en bac à sable sont refusées tant qu’ils ne le sont pas.';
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
  String get titleMachine => 'Hôte (cette machine)';
  @override
  String get subtitle => 'Tâches et routes qui s’exécutent directement sur votre Mac.';
  @override
  String get subtitleMachine => 'Tâches et routes qui s’exécutent directement sur cette machine.';
  @override
  String get unisolated => 'Non isolé';
  @override
  String refused({required Object route}) =>
      'kinhin ne peut pas encore mettre un runner CI en bac à sable, donc aucun runner hôte ne démarre (${route} demande l’isolation).';
  @override
  String refusedRoute({required Object pattern}) => 'la route hôte ${pattern}';
  @override
  String get warning =>
      'Les routes hôte s’exécutent sans isolation. Une prochaine version les mettra en bac à sable, ce qui bloquerait :';
  @override
  String get blocksHooks =>
      'l’installation de hooks git et l’écriture de .gitconfig ou des fichiers de démarrage du shell dans le répertoire de travail du job';
  @override
  String get blocksKeys =>
      'la lecture de ~/.ssh et du trousseau de session, donc aucune signature de code avec une identité qui y est stockée';
  @override
  String get blocksKeysMachine => 'la lecture de ~/.ssh et des autres identifiants de l’utilisateur';
  @override
  String get blocksDocker => 'l’utilisation de Docker';
  @override
  String get blocksSimulator => 'le simulateur iOS';
  @override
  String get blocksWrites => 'l’écriture en dehors du répertoire du job';
  @override
  String get blocksNetwork => 'l’accès réseau aux hôtes qui ne figurent pas sur une liste d’autorisation';
  @override
  String get nothing => 'Rien n’est configuré pour s’exécuter sans isolation sur ce Mac.';
  @override
  String get nothingMachine => 'Rien n’est configuré pour s’exécuter sans isolation sur cette machine.';
}

// Path: menu.app
class _Translations$menu$app$fr extends Translations$menu$app$en {
  _Translations$menu$app$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'À propos de Kinhin';
  @override
  String get hide => 'Masquer Kinhin';
  @override
  String get hideOthers => 'Masquer les autres';
  @override
  String get showAll => 'Tout afficher';
  @override
  String get quit => 'Quitter Kinhin';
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
  String get pending => 'En file';
  @override
  String get running => 'En cours';
  @override
  String get succeeded => 'Réussi';
  @override
  String get failed => 'Échec';
  @override
  String get skipped => 'Ignoré';
  @override
  String get cancelled => 'Annulé';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$fr extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Problème de config';
  @override
  String banner({required Object reason}) =>
      'config.yaml pose problème — ${reason}. Corrigez-le avec Modifier le YAML…';
  @override
  String get readOnly => 'La capacité et le routage sont en lecture seule tant que config.yaml ne se charge pas.';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$fr extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Capacité de la flotte';
  @override
  String get subtitle =>
      'S’applique à tous les runtimes. Les modifications restent en attente jusqu’à ce que vous cliquiez sur Appliquer.';
  @override
  String get maxRunners => 'Nombre maximal de VM simultanées';
  @override
  String get maxRunnersMachine => 'Nombre maximal d’instances simultanées';
  @override
  String get minRunners => 'Le moins gardés prêts';
  @override
  String get runnersPerVm => 'Jobs par VM';
  @override
  String get runnersPerVmMachine => 'Jobs par instance';
  @override
  String get pollInterval => 'Chercher des jobs toutes les (s)';
  @override
  String get autoResume => 'Reprendre d’elle-même une fois la file vide';
  @override
  String get ephemeral => 'Une VM neuve pour chaque job (recommandé)';
  @override
  String get ephemeralMachine => 'Une instance neuve pour chaque job (recommandé)';
  @override
  String get eachVm => 'Chaque VM';
  @override
  String get eachVmMachine => 'Chaque instance';
  @override
  String get cpuCores => 'Cœurs CPU';
  @override
  String get memory => 'Mémoire (Go)';
  @override
  String get keepFreeMac => 'À garder libre pour votre Mac';
  @override
  String get keepFreeOther => 'À garder libre pour cette machine';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'Disque (Go)';
  @override
  String get sharesMacOs =>
      'Les jobs partagent chaque VM macOS strict en tant qu\'utilisateurs invités distincts sans sudo, sans frontière de VM entre eux. Chaque VM Linux et chaque conteneur prend un seul job.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limité à 1 : ${names} ne peut pas partager une VM strict, donc chaque VM et chaque conteneur prend un seul job.';
  @override
  String heldByAccountsMachine({required Object names}) =>
      'Limité à 1 : ${names} ne peut pas partager une instance strict, donc chaque conteneur prend un seul job.';
  @override
  String get noMacOsVm =>
      'Limité à 1 : strict ne partage que les VM macOS. Chaque VM Linux et chaque conteneur prend un seul job.';
  @override
  String get noMacOsVmMachine => 'Limité à 1 : avec strict, chaque conteneur prend un seul job.';
  @override
  String get pollIntervalShort => 'Chercher toutes les (s)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$fr extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => 'Garder inactifs';
  @override
  String get warmVms => 'VM préchauffées';
  @override
  String get warmHint => 'Démarrées mais non enregistrées ; ≤ nombre maximal de VM simultanées';
  @override
  String get vmsKeptReady => 'VM gardées prêtes';
  @override
  String macOsLimit({required Object n}) => 'macOS autorise ${n} VM par Mac, toutes images confondues';
  @override
  String get defaultPoolHint => 'Utilisé par le pool par défaut';
  @override
  String get withoutRestart => 'S’applique sans redémarrage';
  @override
  String exceedsMost({required Object n}) => 'Dépasse « Maximum simultané » (${n})';
  @override
  String exceedsFleet({required Object n}) => 'Dépasse « Nombre maximal de VM simultanées » (${n})';
  @override
  String exceedsFleetMachine({required Object n}) => 'Dépasse « Nombre maximal d’instances simultanées » (${n})';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      '« Garder inactifs » totalise ${total}, plus que « Nombre maximal de VM simultanées » (${n})';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      '« Garder inactifs » totalise ${total}, plus que « Nombre maximal d’instances simultanées » (${n})';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String get none => 'Aucune modification non appliquée';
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
  String get subtitle =>
      'Les parts totalisent toujours 100 %. Faites glisser ou saisissez un nombre ; verrouillez un pool pour conserver sa part.';
  @override
  String get single =>
      'Un seul runtime est activé, il n’y a donc rien à répartir. Activez-en un autre pour partager la capacité.';
  @override
  String get afterApply => 'Le nombre d’instances change une fois que vous cliquez sur Appliquer';
  @override
  String get lock => 'Verrouiller';
  @override
  String get unlock => 'Déverrouiller';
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
  String cap({required Object n}) => 'cap ${n}';
  @override
  String get noCap => 's. o.';
  @override
  String summary({required Object parts}) => 'Répartition de la capacité : ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Plafonné à ${limit} — ${name} est verrouillé.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Plafonné à ${limit} — ${names} sont verrouillés.';
  @override
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
        n,
        one: '${name} a un cap de 0 avec cette répartition — ${n} route vers lui n’obtiendra jamais de runner',
        many: '${name} a un cap de 0 avec cette répartition — ${n} routes vers lui n’obtiendront jamais de runner',
        other: '${name} a un cap de 0 avec cette répartition — ${n} routes vers lui n’obtiendront jamais de runner',
      );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$fr extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'prêt';
  @override
  String missing({required Object tool}) => '${tool} manquant';
  @override
  String get needsAttention => 'à vérifier';
  @override
  String get kDefault => 'par défaut';
  @override
  String get unisolated => 'non isolé';
  @override
  String enable({required Object name}) => 'Activer le pool ${name}';
  @override
  String get staysOn => 'Le runtime par défaut, ou un runtime utilisé par une route, reste activé.';
  @override
  String get installContainerFirst => 'Installez le conteneur Apple pour l’activer.';
  @override
  String get dockerOptional => 'Docker n’est pas installé — facultatif.';
  @override
  String get openDocker => 'Ouvrir Docker';
  @override
  String get openDockerFailed => 'Impossible d’ouvrir Docker';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$fr extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'Service de conteneurs';
  @override
  String get installed => 'installé ✓';
  @override
  String get serviceRunning => 'service en cours d’exécution';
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
  @override
  String get startFailed => 'Impossible de démarrer le service de conteneurs';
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
  late final _Translations$runtimesPage$image$problem$fr problem = _Translations$runtimesPage$image$problem$fr._(_root);
  @override
  String get byHand =>
      'L’app ne peut pas encore construire d’images sur ce système. Cette commande construit l’image dans un terminal.';
  @override
  String get missingByHand =>
      'L’image du runner n’existe pas encore, donc les jobs ne peuvent pas démarrer. Cette commande la construit dans un terminal ; l’app la détecte dès qu’elle est prête.';
  @override
  String get startFailed => 'Impossible de construire l’image';
  @override
  String get costTime => '20 à 60 minutes';
  @override
  String get noTartImages =>
      'Cette version de kinhin ne peut pas créer d’images Tart. Elle peut en utiliser une déjà présente sur ce Mac : inscrivez son nom dans config.yaml. Cette commande les liste.';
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
  @override
  String get linuxTitle => 'Reconstruire l’image Linux ?';
  @override
  String get linuxMessage => 'Cela prend du temps et met en pause les nouveaux jobs Linux.';
  @override
  String get linuxConfirm => 'Reconstruire l’image Linux';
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
  String exists({required Object name}) => 'Une image nommée « ${name} » existe déjà.';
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
  String get toggle => 'Servir aussi les jobs Linux avec tart (VM Linux)';
  @override
  String get hint => 'Tart Linux sert les jobs avec le label macos retiré.';
  @override
  String get base => 'Image de base Linux';
  @override
  String get chosenBelow =>
      'tart exécute des jobs Linux — son image de base se choisit ci-dessous. Ajoutez une image macOS sous Plus d’images pour que les jobs macOS aient encore où s’exécuter.';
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
  @override
  String get nativeAmd64 => 'amd64 (natif)';
  @override
  String get emulatedArm64 => 'arm64 (émulé)';
  @override
  String get platform => 'Plateforme';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      'Chaque job reçoit un conteneur Windows dans sa propre petite VM (isolation Hyper-V). Passez d’abord Docker Desktop aux conteneurs Windows : il exécute soit ceux de Linux, soit ceux de Windows. kinhin n’a pas encore de pare-feu pour eux, donc isolation: strict les refuse ; réglez-le sur shared. Passer de Linux à Windows ou inversement réinitialise l’image et son image de base.';
  @override
  String get mostAtOnce => 'Maximum simultané';
  @override
  String get emulationNotice =>
      'linux/amd64 s’exécute par émulation sur Apple Silicon (Rosetta si elle est activée dans Docker Desktop, sinon QEMU). Attendez-vous à des jobs plus lents (QEMU peut être plusieurs fois plus lent) et à ce que certains logiciels échouent sous émulation : les JIT, certains builds Go/Java/.NET et tout ce qui utilise des instructions CPU non prises en charge. Préférez linux/arm64, sauf si un job a besoin de x86_64. L’émulation est assurée par votre fournisseur Docker ; kinhin ne la configure pas.';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} s’exécute par émulation (QEMU) sur cette machine. Attendez-vous à des jobs plusieurs fois plus lents et à ce que certains logiciels échouent sous émulation : les JIT, certains builds Go/Java/.NET et tout ce qui utilise des instructions CPU non prises en charge. Préférez linux/${native}, sauf si un job a besoin de ${other}.';
  @override
  String get rebuildAfter => 'Reconstruisez l’image Docker après avoir changé d’architecture.';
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
  String get built => 'construite';
  @override
  String get notBuilt => 'non construite';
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
      'Pas encore construite, ses tâches attendent donc. Cette version de kinhin ne peut pas la construire ; la version Swift pour Mac le peut : kinhin image prepare --container --pool ${name}';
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
  String get labels => 'Labels';
  @override
  String get labelsHint => 'p. ex. linux, big';
  @override
  String get cpus => 'CPU';
  @override
  String get most => 'Maximum simultané';
  @override
  String get idleFloor => 'Minimum inactif';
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
  String get flags => 'Options d’exécution (une par ligne)';
  @override
  String get help =>
      'Laissez un champ vide pour reprendre la valeur de la section container:. Les options d’exécution prennent un argument par ligne. Les runners du pool portent aussi le label kinhin-container-<name>. Cette version de kinhin ne peut pas construire l’image d’un pool ; la version Swift pour Mac le peut : kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$fr problem =
      _Translations$runtimesPage$poolSheet$problem$fr._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$fr extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac =>
      'Exécute des jobs directement sur votre Mac, sans isolation. Utilisé uniquement par les routes que vous ajoutez.';
  @override
  String get detailOther =>
      'Exécute des jobs directement sur cette machine, sans isolation. Utilisé uniquement par les routes que vous ajoutez.';
  @override
  String get noSwitch =>
      'Pas d’interrupteur d’activation — ajoutez une route vers un dépôt de confiance. Chaque route hôte nécessite un consentement explicite.';
  @override
  String get rights => 'Un tel job peut lire les jetons de kinhin, et utiliser Docker si votre utilisateur le peut.';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$fr extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Routes';
  @override
  String get subtitle => 'Envoyez un dépôt, ou un seul workflow, vers un runtime.';
  @override
  String get add => 'Ajouter une route…';
  @override
  String get none => 'Aucune route — chaque job utilise le pool par défaut.';
  @override
  String removeNamed({required Object pattern}) => 'Retirer la route ${pattern}';
  @override
  String get workflow => '(workflow)';
  @override
  String get defaultRuntime => 'Les jobs sans route s’exécutent sur';
  @override
  String get defaultHelp => 'Le pool par défaut garde aussi la part que les autres laissent.';
  @override
  String unmatched({required Object name}) => 'Jobs sans correspondance → ${name}';
  @override
  String get fleetLabels => 'Labels de base de la flotte (chaque runner)';
  @override
  String get containerLabels => 'Labels supplémentaires des conteneurs';
  @override
  String get labelsHelp => 'Les jobs doivent demander un sous-ensemble de ces labels via runs-on.';
  @override
  String get yamlHelp => 'Tous les réglages sans commande se trouvent dans config.yaml.';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$fr extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ajouter une route';
  @override
  String get subtitle =>
      'Envoyez un dépôt, ou un seul workflow, vers un runtime. Utilisez owner/repo ou owner/repo@Workflow Name.';
  @override
  String get pattern => 'Motif de dépôt ou de workflow';
  @override
  String get patternHint => 'acme/api  ou  acme/api@Workflow Name';
  @override
  String get runtime => 'Moteur d’exécution';
  @override
  String get consentMac => 'Hôte uniquement : exécuter le code de ce dépôt directement sur mon Mac, sans isolation';
  @override
  String get consentOther =>
      'Hôte uniquement : exécuter le code de ce dépôt directement sur cette machine, sans isolation. Un tel job peut lire les jetons de kinhin, et utiliser Docker si votre utilisateur le peut.';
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
  @override
  String get help => 'Enregistré seulement si le fichier se charge. La flotte redémarre si nécessaire.';
  @override
  String get changed =>
      'Non enregistré : config.yaml a changé depuis que vous l’avez ouvert. Enregistrez de nouveau pour remplacer cette modification par ce texte, ou annulez et rouvrez-le pour la voir.';
  @override
  String masked({required Object mask}) =>
      '${mask} remplace une valeur masquée. Laissez-le tel quel pour conserver cette valeur, ou saisissez-en une nouvelle.';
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
  String byHand({required Object tool}) =>
      'kinhin ne peut pas encore installer ${tool} depuis l’app sur ce système. Installez-le vous-même : l’app le détecte dès qu’il est là.';
  @override
  String get inTerminal => 'Ceci nécessite votre mot de passe ; exécutez-le donc vous-même dans un terminal.';
  @override
  String get prepareImage => 'Télécharger ensuite l’image de base';
  @override
  String get prepareImageCost => 'Environ 60 Go ; prend 20 à 60 minutes.';
  @override
  String get copyCommand => 'Copier la commande';
  @override
  String get copied => 'Copié';
  @override
  String get openGuide => 'Ouvrir le guide';
  @override
  String get install => 'Installer';
  @override
  String get startFailed => 'Impossible de démarrer l’installation';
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
  String get subtitle =>
      'Choisissez comment ce Mac exécute les jobs Linux. Vous pourrez changer cela plus tard dans Runtimes.';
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
  String get startInstall => 'Démarrer l’installation';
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
  @override
  String get system => 'Comme le système';
  @override
  String notKept({required Object reason}) =>
      'Cela vaut jusqu’à ce que vous quittiez kinhin, mais n’a pas pu être enregistré : ${reason}';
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
  String get noMenuBarMachine =>
      'Ce bureau n’affiche pas d’icônes dans la zone de notification. Sous GNOME, l’extension AppIndicator les ajoute.';
  @override
  String get atLogin => 'Lancer kinhin à l’ouverture de session';
  @override
  String get notInstalled => 'S’applique à l’app kinhin.app installée.';
  @override
  String get notInstalledMachine => 'S’applique à l’app installée.';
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
  String get unversioned => 'version de développement';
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
  String get elsewhere => 'Cette copie ne se met pas à jour toute seule. Mettez-la à jour comme vous l’avez installée.';
  @override
  String get check => 'Rechercher des mises à jour…';
  @override
  String get install => 'Installer la mise à jour…';
  @override
  String get badge => 'Mise à jour disponible';
  @override
  String badgeHint({required Object version}) => 'Mise à jour disponible — kinhin ${version}';
  @override
  String get automatic => 'Rechercher automatiquement les mises à jour';
  @override
  String get byPackage =>
      'Téléchargez le paquet depuis la page de la version. Lancez ensuite ceci dans un terminal, dans le dossier du téléchargement.';
  @override
  String get byCommand => 'Lancez ceci dans un terminal pour l’installer.';
  @override
  String get releasePage => 'Page de la version';
  @override
  String downloading({required Object version}) => 'Téléchargement de kinhin ${version}…';
  @override
  String installing({required Object version}) => 'Installation de kinhin ${version}…';
  @override
  String get cannotStop => 'Impossible de l’arrêter désormais. Le système peut vous demander votre autorisation.';
  @override
  String installed({required Object version}) => 'kinhin ${version} est installé. Redémarrez kinhin pour l’utiliser.';
  @override
  String daemonOld({required Object reason}) =>
      'Le daemon est encore à l’ancienne version, car il n’a pas été redémarré : ${reason}';
  @override
  String notInstalled({required Object reason}) => 'La mise à jour n’a pas été installée : ${reason}';
  @override
  String get cancelled => 'La mise à jour a été annulée. Rien n’a été modifié.';
  @override
  String confirmTitle({required Object version}) => 'Installer kinhin ${version} ?';
  @override
  String get confirmMessage => 'Le daemon redémarre avec la nouvelle version. Les jobs de la flotte continuent.';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} exécution de tâche est en cours. Le daemon attend sa fin avant de redémarrer.',
    many: '${n} exécutions de tâches sont en cours. Le daemon attend leur fin avant de redémarrer.',
    other: '${n} exécutions de tâches sont en cours. Le daemon attend leur fin avant de redémarrer.',
  );
  @override
  String get restart => 'Redémarrer kinhin';
  @override
  String get restartTitle => 'Redémarrer kinhin ?';
  @override
  String get restartMessage =>
      'Un travail que l’app effectue elle-même est encore en cours, comme l’installation d’un outil. Il s’arrêterait.';
  @override
  String get restartFailed => 'Impossible de redémarrer kinhin';
  @override
  String restartByHand({required Object reason}) => 'Quittez kinhin et ouvrez-le à nouveau. ${reason}';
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
  String get subtitleMachine => 'Utilisez `kinhin` dans un terminal.';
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
  String get noFolderMachine => 'Aucun dossier accessible en écriture : /usr/local/bin ou ~/.local/bin.';
  @override
  String get notBundled => 'Disponible dans l’app kinhin.app installée.';
  @override
  String get notBundledMachine => 'Disponible dans l’app installée.';
  @override
  String get needsMove => 'Déplacez d’abord kinhin dans le dossier Applications.';
  @override
  String get install => 'Installer l’outil en ligne de commande';
  @override
  String get useThisCopy => 'Utiliser cette copie';
  @override
  String get pathHint => 'Si Terminal ne trouve pas kinhin, ajoutez ~/.local/bin à votre PATH.';
  @override
  String get pathHintMachine => 'Si votre terminal ne trouve pas kinhin, ajoutez ~/.local/bin à votre PATH.';
  @override
  String get failed => 'Impossible de créer le lien';
}

// Path: settings.files
class _Translations$settings$files$fr extends Translations$settings$files$en {
  _Translations$settings$files$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Fichiers';
  @override
  String get subtitle =>
      'Tout ce qui se trouve ici est enregistré dans config.yaml — ouvrez-le pour les réglages sans commande.';
  @override
  String get logs => 'Journaux';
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
  String get subtitle => 'Envoyer des métriques et des traces à votre propre collecteur';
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
  String get prometheusUrl => 'URL Prometheus';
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
  String ago({required Object time}) => 'il y a ${time}';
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

// Path: settings.alerts
class _Translations$settings$alerts$fr extends Translations$settings$alerts$en {
  _Translations$settings$alerts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Alertes';
  @override
  String get subtitle => 'Webhooks pour les échecs et les événements d’auto-correction';
  @override
  String get send => 'Envoyer des alertes';
  @override
  String get allEvents => 'tous les événements';
  @override
  String get test => 'Tester';
  @override
  String get none => 'Aucun webhook pour l’instant. Ajoutez-en un pour commencer à recevoir des alertes.';
  @override
  String get add => 'Ajouter un webhook…';
  @override
  String get turnedOn => 'Alertes activées dans config.yaml.';
  @override
  String get turnedOff => 'Alertes désactivées dans config.yaml.';
  @override
  String removed({required Object name}) => 'Webhook ${name} retiré.';
  @override
  String saved({required Object name}) => 'Webhook ${name} enregistré.';
  @override
  String tested({required Object name}) => 'Alerte de test envoyée à ${name}.';
  @override
  String testFailed({required Object name, required Object reason}) => 'Échec du test vers ${name} — ${reason}';
  @override
  String get hintMac =>
      'Les URL des webhooks sont conservées dans config.yaml et affichées ici sans leur chemin. Les jetons vont dans le trousseau, jamais dans le fichier.';
  @override
  String get hint =>
      'Les URL des webhooks sont conservées dans config.yaml et affichées ici sans leur chemin. Les jetons vont dans le magasin d’identifiants du système, jamais dans le fichier.';
}

// Path: settings.webhook
class _Translations$settings$webhook$fr extends Translations$settings$webhook$en {
  _Translations$settings$webhook$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Ajouter un webhook';
  @override
  String get editTitle => 'Modifier le webhook';
  @override
  String get name => 'Nom';
  @override
  String get format => 'Format';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => 'Laissez vide pour conserver l’URL enregistrée';
  @override
  String get token => 'Jeton';
  @override
  String get tokenHintMac => 'Jeton bearer facultatif, conservé dans le trousseau';
  @override
  String get tokenHint => 'Jeton bearer facultatif, conservé hors de config.yaml';
  @override
  String get minSeverity => 'Gravité minimale';
  @override
  String get defaultSeverity => 'Par défaut';
  @override
  String get events => 'Événements';
  @override
  String get allEvents => 'Tous les types d’événements';
  @override
  String get noEvents => 'Choisissez au moins un type d’événement, ou tous.';
  @override
  String tokenNotStored({required Object reason}) =>
      'Webhook enregistré, mais le jeton n’a pas pu être stocké — ${reason}';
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
  String get subtitle => 'La flotte s’exécute dans un service en arrière-plan qui continue après avoir quitté kinhin.';
  @override
  String get installed => 'Installé';
  @override
  String get yes => 'Oui';
  @override
  String get no => 'Non';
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
  String get restartFailed => 'Impossible de redémarrer le daemon';
  @override
  String get installFailed => 'Impossible d’installer le daemon';
  @override
  String get uninstallFailed => 'Impossible de désinstaller le daemon';
  @override
  String get uninstallHint =>
      'La désinstallation arrête la flotte. kinhin réinstallera le daemon à la prochaine ouverture.';
  @override
  String get confirmTitle => 'Désinstaller le daemon ?';
  @override
  String get confirmMessage =>
      'La flotte s’arrête, ses VM sont supprimées et les tâches en cours annulées. kinhin réinstallera le daemon à la prochaine ouverture.';
  @override
  String get confirmMessageMachine =>
      'La flotte s’arrête, ses instances sont supprimées et les tâches en cours annulées. kinhin réinstallera le daemon à la prochaine ouverture.';
  @override
  String get confirm => 'Désinstaller';
  @override
  String get binaryMissing =>
      'le LaunchAgent du daemon est installé mais son binaire est introuvable — exécutez `kinhin daemon uninstall` pour le retirer';
  @override
  String get binaryMissingMachine =>
      'le daemon en arrière-plan est installé mais son binaire est introuvable — exécutez `kinhin daemon uninstall` pour le retirer';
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
  String get title => 'Bac à sable';
  @override
  String get users => 'Utilisateurs du bac à sable';
  @override
  String get ready => 'Installé';
  @override
  String get notInstalled => 'Non installé';
  @override
  String get needsAttention => 'À vérifier';
  @override
  String get notChecked => 'Non vérifié';
  @override
  String get unknown =>
      'Cette version ne peut pas vérifier les utilisateurs du bac à sable ; ils sont donc peut-être encore sur ce Mac.';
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
  @override
  String get removal => 'la commande qui supprime les utilisateurs du bac à sable';
  @override
  String get removeWith =>
      'Pour supprimer les utilisateurs du bac à sable (_kinhinsb*) et leurs dossiers personnels, exécutez ceci dans Terminal. La commande demande votre mot de passe d’administrateur et elle est irréversible. Les tâches strictes en bac à sable ont besoin de ces utilisateurs : elles ne fonctionneront plus avant une nouvelle exécution de `kinhin sandbox setup`.';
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
  String get detail => 'Effacez les identifiants, le daemon ou tout. Trois confirmations.';
  @override
  String get preparing => 'Préparation de la réinitialisation…';
  @override
  String get failed => 'Impossible de réinitialiser kinhin';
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
  String get planMessage => 'Ceci sera effacé. Cette action est irréversible.';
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
  late final _Translations$settings$reset$sandboxToo$fr sandboxToo = _Translations$settings$reset$sandboxToo$fr._(
    _root,
  );
  @override
  String get sandboxByHand =>
      'Seul un administrateur peut supprimer les utilisateurs du bac à sable. S’ils restent, exécutez ceci dans Terminal :';
  @override
  late final _Translations$settings$reset$scopes$fr scopes = _Translations$settings$reset$scopes$fr._(_root);
  @override
  late final _Translations$settings$reset$summaries$fr summaries = _Translations$settings$reset$summaries$fr._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$fr extends Translations$settings$feedback$en {
  _Translations$settings$feedback$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Commentaires';
  @override
  String get report => 'Signaler un problème';
  @override
  String get hint => 'Ouvre un ticket GitHub dans votre navigateur.';
  @override
  String get withSupport => 'Commentaires et soutien';
}

// Path: settings.support
class _Translations$settings$support$fr extends Translations$settings$support$en {
  _Translations$settings$support$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Soutenir kinhin';
  @override
  String get subtitle => 'kinhin est gratuit et développé par une seule personne.';
  @override
  String get open => 'Soutenir kinhin…';
  @override
  String get hint => 'Ouvre la même fenêtre que l’étoile de la barre latérale.';
  @override
  String get message => 'kinhin est gratuit et développé par une seule personne. Les dons et sponsors le font vivre.';
  @override
  String get gitHub => 'Parrainage mensuel ou ponctuel, avec paliers';
  @override
  String get payPal => 'Don ponctuel';
  @override
  String get coffee => 'Ponctuel ou 1 \$/mois';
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

// Path: setup.subtitles
class _Translations$setup$subtitles$fr extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$fr connect = _Translations$setup$subtitles$connect$fr._(_root);
  @override
  String get machine =>
      'Installez ce qu’il vous faut pour exécuter des jobs. Vous pourrez en ajouter plus tard dans Runtimes.';
  @override
  String get review => 'Vérifiez le résumé, puis démarrez. Tout peut être modifié plus tard dans Comptes et Runtimes.';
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
  String get runtimeDocker => 'Configurez de quoi exécuter les jobs (étape 2) : Docker.';
  @override
  String label({required Object reasons}) => 'Impossible de continuer pour l’instant : ${reasons}';
  @override
  String get none => 'Prêt à démarrer.';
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
  String get none => 'Aucun runtime Linux n’est actif.';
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
  String get chooseHint =>
      'Choisissez comment ce Mac exécute les jobs Linux. Vous pourrez changer cela plus tard dans Runtimes.';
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
  String missingBecause({required Object reason}) => 'non installé — ${reason}';
  @override
  String get stopped => 'installé, mais son service ne tourne pas';
  @override
  String stoppedBecause({required Object reason}) => 'installé, mais ne fonctionne pas — ${reason}';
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
  String get failed => 'Impossible de démarrer l’installation';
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
  String get title => 'Vérification';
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
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'Démarrer automatiquement la flotte à l’ouverture de session';
  @override
  late final _Translations$setup$review$labels$fr labels = _Translations$setup$review$labels$fr._(_root);
  @override
  String get nothingChosen => 'pas encore choisi';
  @override
  String imageShort({required Object gb}) => 'encore en préparation (environ ${gb} Go)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, compte ${name}';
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
  String linuxHost({required Object linux}) => 'Jobs Linux (${linux})';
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
  String get subtitle => 'Répartissez votre capacité et découvrez comment fonctionnent les toolchains.';
  @override
  late final _Translations$setup$tune$single$fr single = _Translations$setup$tune$single$fr._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      'Les parts totalisent toujours 100 %. ${runtime} reçoit ce que les autres laissent : ${percent} %.';
  @override
  String share({required Object runtime}) => '${runtime}, part en %';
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
  @override
  String get textMachine =>
      'Planifiez un script ou une commande. Chaque exécution reçoit un conteneur neuf ou un bac à sable avec son propre dossier, supprimé ensuite, sauf les artefacts que vous conservez.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$fr extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'Galerie…';
  @override
  String get back => '‹ Tâches';
  @override
  String get title => 'Galerie de tâches';
  @override
  String get subtitle =>
      'Des tâches toutes prêtes. Personnalisez-en une, puis ajoutez-la à votre configuration. Vous pouvez ajouter la même à nouveau sous un autre nom.';
  @override
  String get customize => 'Personnaliser…';
  @override
  String from({required Object name}) => 'De la galerie · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$fr dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$fr._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$fr staleBranches =
      _Translations$tasks$gallery$staleBranches$fr._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$fr outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$fr._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$fr endpointUptime =
      _Translations$tasks$gallery$endpointUptime$fr._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$fr certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$fr._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$fr apiReport = _Translations$tasks$gallery$apiReport$fr._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$fr repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$fr._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$fr aiReview = _Translations$tasks$gallery$aiReview$fr._(_root);
  @override
  late final _Translations$tasks$gallery$fields$fr fields = _Translations$tasks$gallery$fields$fr._(_root);
  @override
  late final _Translations$tasks$gallery$levels$fr levels = _Translations$tasks$gallery$levels$fr._(_root);
  @override
  late final _Translations$tasks$gallery$problems$fr problems = _Translations$tasks$gallery$problems$fr._(_root);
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
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} en bac à sable · ${unisolated} non isolées';
  @override
  String docker({required Object n}) => '${n} dans Docker';
  @override
  String waiting({required Object n}) => '${n} en attente';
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
  String get lastRun => 'Dernière exécution';
  @override
  String get on => 'Oui';
  @override
  String get disabled => 'Désactivée';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · prochaine ${next} · dernière ${last}';
  @override
  String schedule({required Object name}) => 'Planifier ${name}';
  @override
  String unisolated({required Object name}) =>
      '${name} n’est pas isolée : elle s’exécute en tant qu’utilisateur sans bac à sable.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} ne peut pas s’exécuter : sur un Mac, isolation strict n’autorise pas Docker. Définissez runtime sur tart, container ou sandboxed, ou isolation sur shared, dans config.yaml.';
  @override
  String cannotRun({required Object name}) =>
      '${name} ne peut pas s’exécuter sur cette machine avec son isolation et son runtime. Modifiez-les dans config.yaml.';
}

// Path: tasks.running
class _Translations$tasks$running$fr extends Translations$tasks$running$en {
  _Translations$tasks$running$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => 'En cours · démarrée ${time}';
  @override
  String retries({required Object used, required Object all}) => '${used} nouvelles tentatives utilisées sur ${all}';
  @override
  String get note =>
      'La sortie affiche les 500 lignes les plus récentes. Le journal complet est enregistré à la fin de l’exécution.';
  @override
  String waiting({required Object time}) => 'En attente d’un emplacement libre · depuis ${time}';
  @override
  String slot({required Object reason}) =>
      'L’exécution démarre d’elle-même dès qu’un emplacement se libère : ${reason}';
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
  @override
  String get waiting => 'en attente';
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
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => 'Toutes les heures';
  @override
  String daily({required Object time}) => 'Tous les jours à ${time}';
  @override
  String weekdays({required Object time}) => 'Du lundi au vendredi à ${time}';
  @override
  String monthly({required Object time}) => 'Le premier du mois à ${time}';
  @override
  late final _Translations$tasks$schedule$days$fr days = _Translations$tasks$schedule$days$fr._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$fr extends Translations$tasks$time$en {
  _Translations$tasks$time$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get now => 'maintenant';
  @override
  String inMinutes({required Object n}) => 'dans ${n} min';
  @override
  String inHours({required Object n}) => 'dans ${n} h';
  @override
  String inDays({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'dans ${n} jour',
    many: 'dans ${n} jours',
    other: 'dans ${n} jours',
  );
  @override
  String today({required Object time}) => 'Aujourd’hui ${time}';
  @override
  String yesterday({required Object time}) => 'Hier ${time}';
  @override
  String dayAt({required Object day, required Object time}) => '${day} ${time}';
  @override
  String seconds({required Object s}) => '${s} s';
  @override
  String minutes({required Object m}) => '${m} min';
  @override
  String minutesSeconds({required Object m, required Object s}) => '${m} min ${s} s';
  @override
  String hours({required Object h}) => '${h} h';
  @override
  String hoursMinutes({required Object h, required Object m}) => '${h} h ${m} min';
}

// Path: tasks.bytes
class _Translations$tasks$bytes$fr extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String b({required Object n}) => '${n} B';
  @override
  String kb({required Object n}) => '${n} Ko';
  @override
  String mb({required Object n}) => '${n} Mo';
  @override
  String gb({required Object n}) => '${n} Go';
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
  String silent({required Object reason}) =>
      'Le daemon ne dit pas où en est la vérification, et elle est peut-être toujours en cours : ${reason}';
  @override
  String get cancel => 'Annuler la vérification';
  @override
  late final _Translations$tasks$check$close$fr close = _Translations$tasks$check$close$fr._(_root);
  @override
  String checked({required Object time}) => 'Vérifié à ${time}';
  @override
  String get never =>
      'Pas encore vérifié. Une vérification démarre une fois la VM, le conteneur ou le bac à sable de la tâche et exécute la commande telle qu’écrite.';
  @override
  String get neverMachine =>
      'Pas encore vérifié. Une vérification démarre une fois le conteneur ou le bac à sable de la tâche et exécute la commande telle qu’écrite.';
  @override
  String get needsNewer => 'Vérifier une tâche nécessite un daemon plus récent.';
  @override
  String failed({required Object reason}) => 'La vérification n’a pas fonctionné : ${reason}';
  @override
  String get found => 'trouvé';
  @override
  String foundVersion({required Object version}) => 'trouvé · ${version}';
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
  @override
  String get started => 'Début';
  @override
  String get trigger => 'Déclencheur';
  @override
  String get duration => 'Durée';
  @override
  String get exit => 'Sortie';
  @override
  String get result => 'Résultat';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => 'code ${code}';
  @override
  String get timeout => 'délai dépassé';
}

// Path: tasks.log
class _Translations$tasks$log$fr extends Translations$tasks$log$en {
  _Translations$tasks$log$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Journal';
  @override
  String get live => 'en direct';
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
  String get subtitle => 'Les modifications s’appliquent à la prochaine exécution.';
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
  String secret({required Object name}) => 'Secret ${name}';
  @override
  String get alsoEnv => 'Aussi en variable d’environnement';
  @override
  String get stored => 'enregistré';
  @override
  String get missing => 'manquant';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => 'Quelque chose ici ressemblait à un identifiant secret, le daemon le masque donc.';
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

// Path: tasks.failures
class _Translations$tasks$failures$fr extends Translations$tasks$failures$en {
  _Translations$tasks$failures$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => 'Impossible d’exécuter ${name}';
  @override
  String get cancel => 'Impossible d’annuler l’exécution';
  @override
  String enabled({required Object name}) => 'Impossible de modifier ${name}';
  @override
  String get command => 'Impossible d’exécuter la commande';
}

// Path: tasks.form
class _Translations$tasks$form$fr extends Translations$tasks$form$en {
  _Translations$tasks$form$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nouvelle tâche';
  @override
  String editTitle({required Object name}) => 'Modifier ${name}';
  @override
  String get add => 'Ajouter la tâche';
  @override
  late final _Translations$tasks$form$source$fr source = _Translations$tasks$form$source$fr._(_root);
  @override
  String get task => 'Tâche';
  @override
  String get masked =>
      'Ce qui ressemble à un identifiant secret est masqué ici par [REDACTED]. Ce que vous laissez tel quel garde sa valeur.';
  @override
  String cannotRunHere({required Object reason}) =>
      'Elle peut être enregistrée, mais pas exécutée sur cette machine : ${reason}';
  @override
  String get name => 'Nom';
  @override
  String get command => 'Commande ou script';
  @override
  String get schedule => 'Planification';
  @override
  String get everyInterval => 'Toutes les…';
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
  String get missed => 'Si cette machine était en veille à ce moment-là';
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
  String get noneWarningOther =>
      'Aucune s’exécute avec votre compte et un accès complet. Choisissez une autre isolation, sauf si la tâche a besoin de vos propres fichiers.';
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
  String get dockerHelpMachine =>
      'Un conteneur Docker neuf et verrouillé par exécution, supprimé ensuite. Il partage un noyau Linux avec vos autres conteneurs. Docker doit être lancé, et l’image doit contenir bash et les outils que la vérification liste. Laissez l’image vide pour utiliser celle de vos runners Docker.';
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
  String get sandboxYouHelp =>
      'S’exécute dans le bac à sable sous votre compte et peut donc lire vos autres processus. Elle n’a pas de réseau, sauf si des hôtes sont indiqués ici.';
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
  String get secretsHelp => 'Les valeurs vont dans le trousseau, jamais dans un fichier.';
  @override
  String get secretsHelpOther =>
      'Le daemon conserve les valeurs dans son propre fichier de secrets, jamais dans config.yaml.';
  @override
  String get item => 'Élément du trousseau';
  @override
  String get itemOther => 'Nom du secret';
  @override
  String get pasteValue => 'Coller la valeur';
  @override
  String get addSecret => 'Ajouter un secret';
  @override
  String get removeSecret => 'Retirer le secret';
  @override
  String get secretEnv => 'Définir aussi comme variable d’environnement';
  @override
  String get secretEnvDocker =>
      'Une tâche Docker reçoit ses secrets uniquement sous forme de fichiers. Pour Env, choisissez VM ou Bac à sable.';
  @override
  String get secretEnvNone =>
      'Env nécessite l’isolation VM ou Bac à sable (isolation strict). Avec Aucune, un autre job de votre utilisateur peut lire l’environnement.';
  @override
  String get secretEnvOther =>
      'Seul isolation strict peut aussi définir les secrets comme variables d’environnement. Sinon, un autre job de votre utilisateur pourrait les lire.';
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
  String get title => 'Exécuter une commande';
  @override
  String get subtitle =>
      'S’exécute une fois dans un bac à sable : dans un dossier vide, sans réseau ni accès à vos fichiers. Rien n’est planifié.';
  @override
  String get command => 'Commande';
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
  String get title => 'Fonctionnement des toolchains';
  @override
  String get subtitle => 'Rien ne se choisit dans cette app — les dépôts décrivent ce dont ils ont besoin.';
  @override
  String get collapse => 'Réduire';
  @override
  String get expand => 'Développer';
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
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} dépôt utilise des images dérivées',
    many: '${n} dépôts utilisent des images dérivées',
    other: '${n} dépôts utilisent des images dérivées',
  );
  @override
  String get unreadable => 'config.yaml n’a pas pu être lu ; voir le message ci-dessus.';
  @override
  String get others => 'Autres dépôts';
  @override
  String tools({required Object names}) => 'Outils ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'Stacks ${names}';
  @override
  String baseImage({required Object name}) => 'Image de base : ${name}';
  @override
  String derivedImage({required Object name}) => 'Image dérivée : ${name}';
  @override
  late final _Translations$toolchains$repos$source$fr source = _Translations$toolchains$repos$source$fr._(_root);
  @override
  late final _Translations$toolchains$repos$detail$fr detail = _Translations$toolchains$repos$detail$fr._(_root);
  @override
  String get noProjectImages =>
      'Aucun job ne s’exécute ici dans une VM Tart : aucune image n’est donc créée pour un dépôt particulier. Leurs jobs utilisent l’image de base.';
}

// Path: toolchains.images
class _Translations$toolchains$images$fr extends Translations$toolchains$images$en {
  _Translations$toolchains$images$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '${n} Go';
  @override
  String lastUsed({required Object when}) => 'dernière utilisation ${when}';
  @override
  String get justNow => 'à l’instant';
  @override
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'il y a ${n} minute',
    many: 'il y a ${n} minutes',
    other: 'il y a ${n} minutes',
  );
  @override
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'il y a ${n} heure',
    many: 'il y a ${n} heures',
    other: 'il y a ${n} heures',
  );
  @override
  String daysAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: 'il y a ${n} jour',
    many: 'il y a ${n} jours',
    other: 'il y a ${n} jours',
  );
  @override
  String get repoFileTitle => 'Images issues des fichiers .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Images dérivées qu’aucune liste de toolchains fixe ne couvre. Leurs versions proviennent de fichiers du dépôt au moment du job.';
  @override
  String get building => 'en cours de construction';
  @override
  String get missing => 'construite avant le premier job qui en a besoin';
  @override
  String failed({required Object reason}) => 'n’a pas pu être construite : ${reason}';
  @override
  String unclear({required Object reason}) => 'inconnu : ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$fr extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Inspecter les dépôts';
  @override
  String get subtitle => 'Ce dont chaque dépôt a besoin, et si sa config le déclare déjà.';
  @override
  String get start => 'Inspecter les dépôts';
  @override
  String get again => 'Inspecter à nouveau';
  @override
  String get failed => 'Impossible d’inspecter les dépôts';
  @override
  String get never => 'Pas encore inspecté.';
  @override
  String get running => 'Lecture des dépôts que config.yaml sélectionne…';
  @override
  String get filter => 'Filtrer les dépôts';
  @override
  String get noneSelected => 'Aucun dépôt sélectionné par config.yaml.';
  @override
  String get noneMatch => 'Aucun dépôt ne correspond au filtre.';
  @override
  String repos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} dépôt',
    many: '${n} dépôts',
    other: '${n} dépôts',
  );
  @override
  String owners({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(
    n,
    one: '${n} propriétaire',
    many: '${n} propriétaires',
    other: '${n} propriétaires',
  );
  @override
  String withRepoFile({required Object n}) => '${n} avec .kinhin/config.yml';
  @override
  String withRecommendations({required Object n}) => '${n} avec recommandations';
  @override
  String coveredCount({required Object n}) => '${n} couverts';
  @override
  String missingCount({required Object n}) => '${n} incomplets';
  @override
  String notInspectedCount({required Object n}) => '${n} non inspectés';
  @override
  String get covered => 'Couvert';
  @override
  String get missing => 'Incomplet';
  @override
  String get noRecommendations => 'Aucune recommandation';
  @override
  String get notInspected => 'Non inspecté';
  @override
  String get nothingFound => 'Aucun fichier de toolchain trouvé · image de base seule';
  @override
  String allDeclared({required Object names}) => 'Recommandé : ${names} · tout est déclaré';
  @override
  String someMissing({required Object names, required Object missing}) =>
      'Recommandé : ${names} · manquant : ${missing}';
  @override
  String get dependencies => 'Dépendances';
  @override
  String get dependenciesNote =>
      'Ce dont les fichiers du dépôt ont besoin, avec le fichier d’où provient chaque élément.';
  @override
  String get noDependencies => 'Aucun fichier de dépendances trouvé dans ce dépôt.';
  @override
  String get recommended => 'Recommandé';
  @override
  String get recommendedNote => 'Les toolchains que kinhin déclarerait pour ce dépôt.';
  @override
  String get nothingToRecommend =>
      'Rien à recommander : les fichiers du dépôt ne nomment aucune toolchain que kinhin peut installer.';
  @override
  String get declared => 'Déclaré';
  @override
  String get declaredInRepo => 'Les toolchains que lui donne le .kinhin/config.yml du dépôt.';
  @override
  String get declaredInConfig => 'Les toolchains que config.yaml donne à ce dépôt.';
  @override
  String get noneDeclared => 'Aucune déclarée.';
  @override
  String addMissing({required Object names}) => 'Manquant : ${names}. Ajoutez-les à l’entrée projects: de ce dépôt.';
  @override
  String get image => 'Image';
  @override
  String get imageNote => 'L’image dérivée qu’utilisent les jobs de ce dépôt.';
  @override
  String get noImage => 'Pas encore d’image dérivée. Le premier job de ce dépôt en construit une.';
  @override
  String unmatched({required Object names}) => 'kinhin ne connaît pas : ${names}';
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
  String get none => 'Aucun runtime n’est encore configuré. Configurez-en un dans Runtimes.';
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
  String get failed => 'Impossible de démarrer la reconstruction';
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
  String get title => 'Catalogue';
  @override
  String get subtitle => 'Ce que vous pouvez demander. Copiez une ligne dans le .kinhin/config.yml d’un dépôt.';
  @override
  String get group => 'Groupe';
  @override
  String get languages => 'Langages';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'Outils de build';
  @override
  String get cloud => 'Cloud';
  @override
  String get stacks => 'Stacks';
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
  String get title => 'Tester un workflow';
  @override
  String get subtitle => 'Exécutez un fichier de workflow en local avant de pousser';
  @override
  String get choose => 'Choisir un fichier de workflow…';
  @override
  String get name => 'Workflow';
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
  String get pending => 'en attente';
  @override
  String get running => 'en cours';
  @override
  String partial({required Object n}) => 'partiel — ${n} ignorés car non pris en charge';
  @override
  String failedJobs({required Object n}) => '${n} en échec';
  @override
  String reach({required Object folder}) =>
      'Les jobs s’exécutent dans des conteneurs Linux avec une copie de ${folder}, y compris .git et des fichiers comme .env. Leurs étapes peuvent tout y lire et accéder à Internet : ne testez que des fichiers de confiance.';
}

// Path: tools.video
class _Translations$tools$video$fr extends Translations$tools$video$en {
  _Translations$tools$video$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Créer une vidéo';
  @override
  String get subtitle => 'Des vidéos de lancement construites dans un conteneur';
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
  String get createFailed => 'Impossible de créer la vidéo';
  @override
  String get openFailed => 'Impossible de lire les vidéos';
  @override
  String get buildFailed => 'Impossible de démarrer le build';
  @override
  String get fast => 'Aperçu rapide';
  @override
  String get build => 'Construire';
  @override
  late final _Translations$tools$video$showWhenDone$fr showWhenDone = _Translations$tools$video$showWhenDone$fr._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$fr show = _Translations$tools$video$show$fr._(_root);
  @override
  String get showFailed => 'Impossible d’ouvrir le dossier';
  @override
  String get imageNote =>
      'Les builds s’exécutent dans un conteneur (conteneur Apple ou Docker) ; le premier build télécharge l’image vidéo.';
  @override
  String reach({required Object folder}) =>
      'Le build s’exécute dans un conteneur qui voit tout ${folder}, y compris .git et des fichiers comme .env. Il lance les scripts du projet et peut accéder à Internet : ne construisez que des vidéos de confiance.';
  @override
  String get make => 'Créer la vidéo';
  @override
  String get music => 'Musique';
  @override
  String get searchHint => 'Rechercher de la musique libre (CC0 et domaine public)';
  @override
  String get searchNote => 'Vos mots de recherche sont envoyés à Openverse.';
  @override
  String get search => 'Rechercher';
  @override
  String get addToVideo => 'Ajouter à la vidéo';
  @override
  String get builtIn => 'intégrée';
  @override
  String current({required Object track}) => 'Musique de cette vidéo : ${track}';
  @override
  String added({required Object title, required Object video}) => '« ${title} » ajouté à ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      '« ${title} » enregistré. Ajoutez ceci à la config de la vidéo :\n${lines}';
  @override
  String credit({required Object credit}) => 'Mentionnez ce morceau avec la vidéo : ${credit}';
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

// Path: tray.status
class _Translations$tray$status$fr extends Translations$tray$status$en {
  _Translations$tray$status$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — file ${queue} · souhaité ${desired} · cap ${cap}';
  @override
  String get autoResume => 'reprise automatique : libère la flotte lorsque la file est vide';
  @override
  String queueAge({required Object n}) => 'âge de la file : ${n} s';
  @override
  String queueAgeStale({required Object n}) =>
      'âge de la file : ${n} s (périmé — une interrogation de la forge a échoué ou le moteur est arrêté)';
  @override
  String slowed({required Object seconds, required Object reason}) =>
      'vérification toutes les ${seconds} s (${reason})';
  @override
  String apiBudget({required Object time}) =>
      'le budget d’API de la forge s’épuise ; les interrogations sont ralenties jusqu’à sa réinitialisation à ${time}';
  @override
  String retry({required Object time}) => 'réessaiera de lui-même à ${time}';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$fr extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Jeton enregistré dans votre trousseau ✓ — n’en collez un nouveau que pour le remplacer.';
  @override
  String get computer => 'Jeton enregistré sur cette machine ✓ — n’en collez un nouveau que pour le remplacer.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$fr extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Erreur du trousseau — ${reason}';
  @override
  String computer({required Object reason}) => 'Erreur du magasin d’identifiants — ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$fr extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) =>
      '${forge} est injoignable à cette adresse, le jeton n’a donc pas été vérifié. Vérifiez l’adresse du serveur et la connexion de cette machine.';
  @override
  String tokenRefused({required Object forge}) =>
      '${forge} répond, mais refuse ce jeton. Créez-en un nouveau et collez-le.';
  @override
  String missingPermission({required Object forge}) =>
      '${forge} reconnaît ce jeton, mais il lui manque une autorisation. Ajoutez l’autorisation ou créez-en un nouveau.';
  @override
  String notFound({required Object forge}) =>
      '${forge} ne trouve rien sous ce nom que le jeton puisse voir. Vérifiez le nom ou l’accès du jeton.';
  @override
  String rateLimited({required Object forge}) =>
      '${forge} n’accepte plus de requêtes pour l’instant. Patientez un peu et réessayez ; le jeton est peut-être bon.';
  @override
  String serverError({required Object forge}) =>
      '${forge} rencontre lui-même un problème en ce moment. Réessayez plus tard ; le jeton est peut-être bon.';
  @override
  String get insecureAddress =>
      'Le jeton n’a pas été envoyé, car cette adresse n’est pas chiffrée. Utilisez-en une qui commence par https://.';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$fr extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Utilisez owner/name pour un dépôt, ou simplement un nom d’organisation pour servir tous ses dépôts. Le jeton est conservé dans votre trousseau, jamais dans un fichier. GitHub est hébergé sur github.com par défaut. N’ajoutez un hôte d’entreprise que pour GHES (https://github.example.com) ou la résidence des données GHEC (https://acme.ghe.com).';
  @override
  String get computer =>
      'Utilisez owner/name pour un dépôt, ou simplement un nom d’organisation pour servir tous ses dépôts. Le jeton est conservé dans le magasin d’identifiants de cette machine, jamais dans config.yaml. GitHub est hébergé sur github.com par défaut. N’ajoutez un hôte d’entreprise que pour GHES (https://github.example.com) ou la résidence des données GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$fr extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Utilisez un chemin pour un dépôt (ou projet), ou un nom de groupe/organisation pour servir tout son contenu. Le jeton est conservé dans votre trousseau, jamais dans un fichier.';
  @override
  String get computer =>
      'Utilisez un chemin pour un dépôt (ou projet), ou un nom de groupe/organisation pour servir tout son contenu. Le jeton est conservé dans le magasin d’identifiants de cette machine, jamais dans config.yaml.';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$fr extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'Jeton « Fine-grained »';
  @override
  String get classic => 'Jeton « Classic »';
  @override
  String oneRepository({required Object kind}) => '${kind}, un seul dépôt';
  @override
  String organization({required Object kind}) => '${kind}, toute l’organisation';
  @override
  String get access => 'Jeton d’accès';
  @override
  String get personal => 'Jeton d’accès personnel';
  @override
  String get projectOrGroup => 'Jeton d’accès de projet ou de groupe';
  @override
  String get api => 'Jeton d’accès à l’API';
  @override
  String get repository => 'Jeton d’accès de dépôt';
  @override
  String get workspace => 'Jeton d’accès de workspace';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$fr extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access : uniquement « ${scope} »';
  @override
  String get administration =>
      'Repository permissions → Administration: Read and write (enregistrer et retirer des runners)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (voir les jobs en file et en cours)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (ajouté automatiquement)';
  @override
  String owner({required Object scope}) => 'Resource owner : l’organisation « ${scope} »';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (enregistrer et retirer des runners ; la seule autorisation « Fine-grained » que les endpoints d’organisation acceptent)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (voir les jobs en file et en cours — le seul accès « Fine-grained » aux exécutions ; GitHub n’a pas, pour les jetons, d’autorisation sur les exécutions au niveau de l’organisation)';
  @override
  String get classicRepository => 'Scope : repo';
  @override
  String get classicOrganization =>
      'Scopes : admin:org, repo — repo couvre les runners et les jobs de chaque dépôt ; admin:org gère les runners';
  @override
  String get note =>
      'Les jetons « Fine-grained » et « Classic » ne peuvent pas lire d’un coup les exécutions de toute l’organisation (GitHub ne documente aucun endpoint d’exécutions au niveau de l’organisation) — kinhin lit séparément celles de chaque dépôt.';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$fr extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository =>
      'Scope : write:repository (enregistrer et retirer des runners, lire les jobs en file, lister les dépôts)';
  @override
  String get organization => 'Scope : write:organization (enregistrer et retirer les runners de l’organisation)';
  @override
  String get read => 'Scope : read:repository (lister les dépôts, lire les jobs en file)';
  @override
  String onlyOrganization({required Object scope}) => 'Uniquement pour une organisation — ${scope}';
  @override
  String get repositoryNote =>
      'L’utilisateur du jeton doit être propriétaire du dépôt (ou administrateur) ; les scopes seuls ne suffisent pas.';
  @override
  String get organizationNote =>
      'L’utilisateur du jeton doit être propriétaire de l’organisation (ou administrateur) ; les scopes seuls ne suffisent pas.';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$fr extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'Scopes : create_runner, manage_runner, read_api (ou api)';
  @override
  String get role => 'Rôle : Maintainer (projet) ou Owner (groupe)';
  @override
  String get note =>
      'Créer des runners nécessite d’être Maintainer d’un projet ou Owner d’un groupe, et GitLab 16.0 ou ultérieur.';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$fr extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access : ${name}';
  @override
  String get anyOrganization => 'Organization access : l’organisation à servir';
  @override
  String scopes({required Object scopes}) => 'REST API scopes : ${scopes}';
  @override
  String get note =>
      'kinhin crée un jeton d’agent de cluster (« kinhin: <account> ») pour ses agents et le remplace à chaque démarrage.';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$fr extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'Scope : Agent Pools (Read & manage) — rien d’autre';
  @override
  String get role => 'Rôle : Administrator sur le pool d’agents';
  @override
  String get note =>
      'Les agents s’enregistrent avec ce jeton, qui est donc copié dans chaque instance de runner : utilisez un jeton dédié n’ayant que ce scope.';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$fr extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Scopes : runner:write, runner:read, pipeline:read (jetons de dépôt)';
  @override
  String get workspace => 'Scopes : runner (ou runner:write + runner:read), pipeline (ou pipeline:read)';
  @override
  String get note =>
      'Les mots de passe d’application ne couvrent pas les runners — utilisez un jeton d’accès de workspace ou de dépôt. kinhin crée un runner par instance et récupère son secret OAuth à la création.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$fr extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'Alertes';
  @override
  String get hostRuntime => 'Jobs sur la machine elle-même';
  @override
  String get install => 'Installation';
  @override
  String get sandboxUsers => 'Utilisateurs du bac à sable';
  @override
  String get storage => 'Stockage';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$fr extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'Rechercher dans le journal';
  @override
  String count({required Object n, required Object total}) => '${n} sur ${total}';
  @override
  String get none => 'Aucune correspondance';
  @override
  String get previous => 'Correspondance précédente';
  @override
  String get next => 'Correspondance suivante';
  @override
  String get close => 'Fermer la barre de recherche';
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

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$fr extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Ils s’exécutent sans isolation sur ce Mac. Ouvrez Isolation pour les détails.';
  @override
  String get other => 'Ils s’exécutent sans isolation sur cette machine. Ouvrez Isolation pour les détails.';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$fr extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get low => 'Fiabilité faible';
  @override
  String get medium => 'Fiabilité moyenne';
  @override
  String get high => 'Fiabilité élevée';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$fr extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Comment le délai est estimé';
  @override
  String get recording => 'kinhin enregistre la durée des jobs terminés et de leurs étapes.';
  @override
  String get mean =>
      'Le délai estimé utilise la moyenne des échantillons réussis de la période considérée, regroupés par runtime quand il y en a assez, et soustrait le temps déjà passé par les jobs en cours.';
  @override
  String get slots =>
      'Chaque job en file est placé dans le prochain emplacement de job libre de son runtime. Chaque job et étape en cours affiche le temps restant d’après sa durée habituelle.';
  @override
  String get steps =>
      'Les estimations des étapes s’appuient sur les étapes terminées du même nom, de préférence celles du runtime du job.';
  @override
  String get excluded =>
      'Les jobs en échec, annulés, ignorés ou ayant dépassé leur délai ne comptent pas comme échantillons.';
  @override
  String get confidence =>
      'La fiabilité reflète la dispersion et la fraîcheur des échantillons ainsi que les runtimes couverts.';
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
  String get softnet => 'Les VM Tart démarrent derrière Softnet';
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
  String get summary =>
      'Une tâche s’exécute sur ce Mac dans un bac à sable, avec ses propres dossiers personnel et temporaire.';
  @override
  String get summaryMachine =>
      'Une tâche s’exécute sur cette machine dans un bac à sable, avec ses propres dossiers personnel et temporaire.';
  @override
  String get writes => 'L’écriture est limitée aux dossiers indiqués';
  @override
  String get home => 'Ne peut pas lire votre dossier personnel ni les autres volumes';
  @override
  String get network => 'Pas de réseau, sauf si des hôtes sont indiqués';
  @override
  String get kernel => 'Partage le noyau du Mac : ce n’est pas une frontière de VM';
  @override
  String get kernelMachine => 'Partage le noyau de la machine : ce n’est pas une frontière de VM';
  @override
  String get simulator => 'Pas de simulateur iOS ni de signature avec le trousseau de session';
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
  @override
  String get summary => 'S’exécute avec votre compte et un accès complet.';
  @override
  String get xcode => 'Xcode, les simulateurs et le trousseau fonctionnent comme pour vous';
  @override
  String get files => 'Tout ce qui y est exécuté peut lire vos fichiers';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$fr extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'L’image de base ne doit pas être vide.';
  @override
  String get leadingDash => 'L’image de base ne doit pas commencer par « - ».';
  @override
  String get containsSpace => 'L’image de base ne doit pas contenir d’espaces.';
  @override
  String get badDigest =>
      'L’image de base doit se terminer par un digest sha256 de 64 caractères hexadécimaux en minuscules (sha256:<hex>).';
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
  String takenName({required Object name}) => 'Un pool nommé « ${name} » existe déjà.';
  @override
  String get badCpus => 'Les CPU doivent être un nombre entier, 1 ou plus.';
  @override
  String get badMemory => 'La mémoire doit être un nombre entier de Go, 1 ou plus.';
  @override
  String get badMax => '« Maximum simultané » doit être un nombre entier, 1 ou plus.';
  @override
  String get badIdle => '« Minimum inactif » doit être un nombre entier, 0 ou plus.';
  @override
  String idleOverMax({required Object n}) =>
      '« Minimum inactif » doit être au plus égal à « Maximum simultané » (${n}).';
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
  @override
  String get consentOther =>
      'Les routes hôte exécutent le code de ce dépôt directement sur cette machine avec vos privilèges. Cochez la case pour confirmer, ou choisissez un autre runtime.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$fr extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Fenêtre + barre des menus';
  @override
  String get windowAndMenuBarMachine => 'Fenêtre + zone de notification';
  @override
  String get windowOnly => 'Fenêtre uniquement';
  @override
  String get menuBarOnly => 'Barre des menus uniquement';
  @override
  String get menuBarOnlyMachine => 'Zone de notification uniquement';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$fr extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Ouvre une fenêtre de flotte et conserve le ○ dans la barre des menus.';
  @override
  String get windowAndMenuBarMachine => 'Ouvre une fenêtre de flotte et conserve le ○ dans la zone de notification.';
  @override
  String get windowOnly => 'Une app normale — pas d’élément dans la barre des menus ; fermer la fenêtre quitte kinhin.';
  @override
  String get windowOnlyMachine =>
      'Une app normale — pas d’icône dans la zone de notification ; fermer la fenêtre quitte kinhin.';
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
  String notAddedMachine({required Object reason}) =>
      'L’ouverture de kinhin à la connexion n’a pas pu être activée : ${reason}';
  @override
  String notRemoved({required Object reason}) =>
      'kinhin n’a pas pu être retiré de vos éléments d’ouverture : ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'kinhin s’ouvre toujours à la connexion : ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$fr extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Supprimer aussi les utilisateurs du bac à sable ?';
  @override
  String get message =>
      'L’étendue « Tout » supprime aussi les utilisateurs du bac à sable de kinhin (_kinhinsb*) et leurs dossiers personnels. Cette action est irréversible.';
  @override
  String get confirm => 'Les supprimer';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$fr extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get config => 'Config et identifiants';
  @override
  String get daemon => 'Daemon';
  @override
  String get sandbox => 'Utilisateurs du bac à sable';
  @override
  String get all => 'Tout';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$fr extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get config =>
      'Supprime le fichier de config, tous les jetons enregistrés, les journaux et l’état local. Les VM, les images, le cache des toolchains et le daemon sont conservés.';
  @override
  String get configMachine =>
      'Supprime le fichier de config, tous les jetons enregistrés, les journaux et l’état local. Les conteneurs, les images, le cache des toolchains et le daemon sont conservés.';
  @override
  String get daemon =>
      'Arrête la flotte et retire le daemon en arrière-plan. Tout le reste est conservé ; `kinhin daemon install` le réinstalle.';
  @override
  String get sandbox =>
      'Supprime les utilisateurs du bac à sable de kinhin (_kinhinsb*) et leurs dossiers personnels sous /private/var/kinhin-sandbox. Tout le reste est conservé ; `kinhin sandbox setup` les recrée.';
  @override
  String get allMac =>
      'Une remise à zéro complète : config, jetons, journaux, état, le daemon, toutes les VM et images, le cache des toolchains et les utilisateurs du bac à sable de kinhin.';
  @override
  String get all =>
      'Une remise à zéro complète : config, jetons, journaux, état, le daemon et le cache des toolchains.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$fr extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Préparer ce Mac';
  @override
  String get computer => 'Préparer cette machine';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$fr extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Choisissez chaque forge que kinhin doit servir et collez un jeton. Il reste dans votre trousseau.';
  @override
  String get computer =>
      'Choisissez chaque forge que kinhin doit servir et collez un jeton. Il reste dans le magasin d’identifiants de cette machine.';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$fr extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Activez-en un pour exécuter des workflows Linux. Sans tart, c’est tout ce qu’il vous faut.';
  @override
  String get computer => 'Activez-le pour exécuter des workflows Linux.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$fr extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart n’est pas installé, donc ${runtime} est activé pour les jobs Linux. Vous pouvez le changer ci-dessous à tout moment.';
  @override
  String computer({required Object runtime}) =>
      '${runtime} est installé, il est donc activé pour les jobs Linux. Vous pouvez changer cela à tout moment.';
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
  String get serving => 'Sert';
  @override
  String get runsOn => 'S’exécute sur';
  @override
  String get image => 'Image';
  @override
  String get capacity => 'Capacité';
  @override
  String get needed => 'Encore nécessaire';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$fr extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Un seul runtime est activé, il n’y a donc rien à répartir. Activez-en un autre à l’étape précédente (Docker, conteneur Apple ou tart) pour répartir la capacité de ce Mac.';
  @override
  String get computer => 'Un seul runtime est activé, il n’y a donc rien à répartir.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$fr extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Désactivé par défaut : un fichier du dépôt choisit ce qui est installé sur ce Mac.';
  @override
  String get computer => 'Désactivé par défaut : un fichier du dépôt choisit ce qui est installé sur cette machine.';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$fr extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Audit nocturne des dépendances';
  @override
  String get purpose =>
      'Clone le dépôt, exécute npm audit et enregistre audit.json comme artefact. L’exécution échoue si un avis de sécurité du niveau choisi ou supérieur est trouvé, ce qui déclenche une alerte.';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$fr extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Branches inactives';
  @override
  String get purpose =>
      'Liste les branches d’un dépôt sans commit depuis le nombre de jours indiqué, dans stale-branches.txt. Se contente de signaler et ne supprime rien.';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$fr extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Dépendances obsolètes';
  @override
  String get purpose =>
      'Installe les dépendances npm d’un dépôt et enregistre celles qui sont obsolètes dans outdated.json. N’échoue jamais pour des paquets obsolètes, seulement si la vérification elle-même échoue.';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$fr extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Disponibilité d’un endpoint';
  @override
  String get purpose =>
      'Interroge une URL toutes les 15 minutes et échoue, ce qui déclenche une alerte, si le statut n’est pas celui attendu ou si la requête expire.';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$fr extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Expiration d’un certificat';
  @override
  String get purpose => 'Avertit avant l’expiration du certificat TLS d’un hôte.';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$fr extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Rapport d’API';
  @override
  String get purpose => 'Récupère un rapport depuis une API avec un jeton conservé dans le trousseau.';
  @override
  String get purposeOther => 'Récupère un rapport depuis une API avec un jeton conservé par le daemon.';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$fr extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Miroir de dépôt';
  @override
  String get purpose => 'Conserve chaque semaine un git bundle d’un dépôt, copié comme artefact.';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$fr extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Revue par IA';
  @override
  String get purpose =>
      'Construit le programme ai-review depuis un dépôt, demande à un modèle Ollama local un verdict sur le dernier commit d’un autre dépôt (decision.json) et rédige une revue (review.md). À lancer à la main.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$fr extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Dépôt (HTTPS)';
  @override
  String get level => 'Échouer à partir de';
  @override
  String get staleDays => 'Inactive après (jours)';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => 'Statut attendu';
  @override
  String get host => 'Hôte';
  @override
  String get warnDays => 'Avertir à moins de (jours)';
  @override
  String get reportUrl => 'URL du rapport (HTTPS)';
  @override
  String get tokenItem => 'Élément du trousseau pour le jeton';
  @override
  String get tokenItemOther => 'Nom du secret du jeton';
  @override
  String get program => 'Dépôt du programme (HTTPS)';
  @override
  String get programRef => 'Branche ou tag du programme';
  @override
  String get ollama => 'Adresse d’Ollama (loopback)';
  @override
  String get decisionModel => 'Modèle de décision';
  @override
  String get reviewModel => 'Modèle de revue';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$fr extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => 'Modéré';
  @override
  String get high => 'Élevé';
  @override
  String get critical => 'Critique';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$fr extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Saisissez une URL de dépôt en https://, par exemple https://github.com/acme/web.git.';
  @override
  String get url => 'Saisissez une URL en https:// sans espaces ni syntaxe shell.';
  @override
  String days({required Object max}) => 'Saisissez un nombre entier de jours, de 1 à ${max}.';
  @override
  String get status => 'Saisissez un code de statut HTTP, par exemple 200.';
  @override
  String get host => 'Saisissez un nom d’hôte, par exemple example.com.';
  @override
  String get item => 'Utilisez uniquement des lettres, des chiffres, . _ + : et -.';
  @override
  String get ref => 'Saisissez un nom sans espaces qui ne commence pas par un tiret.';
  @override
  String get ollama => 'Saisissez 127.0.0.1 ou localhost avec un port, comme 127.0.0.1:11434.';
  @override
  String get model => 'Utilisez uniquement des lettres, des chiffres, . _ + : et -.';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$fr extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => 'Le dimanche à ${time}';
  @override
  String monday({required Object time}) => 'Le lundi à ${time}';
  @override
  String tuesday({required Object time}) => 'Le mardi à ${time}';
  @override
  String wednesday({required Object time}) => 'Le mercredi à ${time}';
  @override
  String thursday({required Object time}) => 'Le jeudi à ${time}';
  @override
  String friday({required Object time}) => 'Le vendredi à ${time}';
  @override
  String saturday({required Object time}) => 'Le samedi à ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$fr extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Arrêter la vérification ?';
  @override
  String get message =>
      'Fermer le formulaire arrête la vérification. C’est une exécution réelle : ce qu’elle a fait jusqu’ici reste fait.';
  @override
  String get confirm => 'Arrêter et fermer';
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
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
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
  String get file => 'Choisir un fichier…';
  @override
  String get folder => 'Choisir un dossier…';
  @override
  String get needsNewer =>
      'Lire un fichier ou un dossier nécessite un daemon plus récent. Remplissez la tâche vous-même.';
  @override
  String get help =>
      'kinhin lit les manifestes du dossier, ou le shebang et les commandes du script, puis remplit la tâche. Une VM de runner ne voit aucun dossier de ce Mac, donc un script est copié dans la tâche.';
  @override
  String get helpOther =>
      'kinhin lit les manifestes du dossier, ou le shebang et les commandes du script, puis remplit la tâche. Un runner ne voit aucun dossier de cette machine, donc un script est copié dans la tâche.';
  @override
  String get reading => 'Lecture de la source…';
  @override
  String get language => 'Langage';
  @override
  String get detected => 'détecté';
  @override
  String called({required Object command}) => 'le script appelle ${command}';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'Aucun outil n’a été détecté ; la commande ci-dessous est un point de départ.';
  @override
  String replaced({required Object fields}) => 'La source a remplacé ce que vous aviez réglé : ${fields}.';
  @override
  String get putBack => 'Rétablir mes valeurs';
  @override
  late final _Translations$tasks$form$source$warnings$fr warnings = _Translations$tasks$form$source$warnings$fr._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$fr extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Saisissez un nom.';
  @override
  String get noCommand => 'Saisissez une commande ou un script.';
  @override
  String get noInterval => 'Saisissez un nombre et une unité, comme 30m ou 6h.';
  @override
  String get envWithoutName => 'Chaque variable d’environnement doit avoir un nom.';
  @override
  String get secretWithoutName => 'Chaque secret doit avoir un nom.';
  @override
  String get noConsent => 'Confirmez que cette tâche n’est pas isolée.';
  @override
  String get changed =>
      'Cette tâche a changé dans config.yaml pendant que le formulaire était ouvert. Enregistrez de nouveau pour la remplacer par ce qui est ici, ou annulez pour la conserver.';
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
  @override
  String get noteMachine => 'Désactivé par défaut : un fichier du dépôt choisit ce qui est installé sur cette machine.';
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

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$fr extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Afficher dans le Finder à la fin';
  @override
  String get other => 'Ouvrir le dossier à la fin';
}

// Path: tools.video.show
class _Translations$tools$video$show$fr extends Translations$tools$video$show$en {
  _Translations$tools$video$show$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Afficher dans le Finder';
  @override
  String get other => 'Ouvrir le dossier';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$fr extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand =>
      'Aucune commande de compilation ou de test n’a été trouvée dans le dossier ; modifiez la commande avant d’ajouter la tâche.';
  @override
  String unknownTools({required Object names}) =>
      'Absents du catalogue, donc aucune tâche ne peut les installer : ${names}';
  @override
  String get noRemote =>
      'Une VM de runner ne voit aucun dossier de ce Mac, donc cette tâche s’exécute ici sans isolation. Ajoutez un dépôt git distant au dossier pour l’exécuter dans une VM de runner.';
  @override
  String get noRemoteOther =>
      'Un conteneur Docker ne voit aucun dossier de cette machine, donc cette tâche s’exécute ici sans isolation. Ajoutez un dépôt git distant au dossier pour l’exécuter dans un conteneur Docker.';
  @override
  String get nothingDetected =>
      'Aucun langage ni outil n’a été détecté dans le fichier ; modifiez la commande avant d’ajouter la tâche.';
  @override
  String notAShellScript({required Object language}) =>
      'Le fichier est en ${language}, mais une tâche est lue par un shell ; modifiez la commande pour qu’elle appelle le programme de ${language}.';
  @override
  String get configUnreadable =>
      'kinhin n’a pas pu lire config.yaml et ne sait donc pas ce que contient l’image. La vérification montre quels outils manquent.';
  @override
  String environmentVariables({required Object names}) =>
      'La commande utilise des variables d’environnement (${names}). Une VM de runner n’hérite pas de l’environnement de ce Mac : mettez les valeurs non sensibles dans env: et les secrets dans secrets:, lus via \$KINHIN_SECRETS_DIR/NAME ou, avec env: true, via \$NAME.';
  @override
  String environmentVariablesOther({required Object names}) =>
      'La commande utilise des variables d’environnement (${names}). Un conteneur Docker n’hérite pas de l’environnement de cette machine : mettez les valeurs non sensibles dans env: et les secrets dans secrets:, lus via \$KINHIN_SECRETS_DIR/NAME ou, avec env: true, via \$NAME.';
  @override
  String xcodeImage({required Object image}) =>
      'Xcode complet est nécessaire : préparez l’image à partir d’une base qui l’inclut, comme ${image}.';
  @override
  String xcodeBaseImage({required Object image}) =>
      'Xcode complet est nécessaire et ne peut pas être installé comme toolchain : définissez base_image: (ou `image prepare --source`) sur une image qui l’inclut, comme ${image}';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'Xcode complet est nécessaire (version fixée : Xcode ${version}) et ne peut pas être installé comme toolchain : définissez base_image: (ou `image prepare --source`) sur une image qui l’inclut, comme ${image}';
  @override
  String get xcodeNeedsMac =>
      'Xcode est nécessaire et ne fonctionne que sur un Mac, donc la tâche ne peut pas fonctionner sur cette machine.';
  @override
  String get hiddenCredential =>
      'Le script contient ce qui ressemble à un identifiant secret, masqué ici. Enregistrez-le comme secret de la tâche et mettez son nom dans la commande.';
}
