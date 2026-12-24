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
  late final _Translations$jobs$fr jobs = _Translations$jobs$fr._(_root);
  @override
  late final _Translations$diagnostics$fr diagnostics = _Translations$diagnostics$fr._(_root);
  @override
  late final _Translations$fleet$fr fleet = _Translations$fleet$fr._(_root);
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

// Path: jobs
class _Translations$jobs$fr extends Translations$jobs$en {
  _Translations$jobs$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Terminé.';
  @override
  String get cancelled => 'Annulé.';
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
  @override
  late final _Translations$diagnostics$workflow$fr workflow = _Translations$diagnostics$workflow$fr._(_root);
  @override
  late final _Translations$diagnostics$video$fr video = _Translations$diagnostics$video$fr._(_root);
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

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$fr extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'Job';
  @override
  String get allJobs => 'Tous les jobs';
  @override
  String get run => 'Exécuter le workflow';
  @override
  String get runAgain => 'Relancer';
  @override
  String get done => 'OK';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$fr extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Choisir un dépôt…';
  @override
  String get changeRepository => 'Changer de dépôt…';
  @override
  String get pick => 'Choisissez le dépôt dont le dossier .kinhin/videos/ contient vos vidéos.';
  @override
  String get videos => 'Vidéos';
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
  String get showMac => 'Afficher dans le Finder';
  @override
  String get searchMusic => 'Rechercher de la musique libre (CC0 et domaine public)';
  @override
  String get search => 'Rechercher';
  @override
  String get add => 'Ajouter à la vidéo';
  @override
  String added({required Object title, required Object video}) => '« ${title} » ajouté à ${video}.';
  @override
  String saved({required Object title, required Object snippet}) =>
      '« ${title} » enregistré. Ajoutez ceci à la config de la vidéo :\n${snippet}';
  @override
  String get licenses =>
      'Les licences sont celles déclarées par la source. Vous êtes responsable de l’usage que vous faites d’un morceau.';
  @override
  String get hint =>
      'Les builds s’exécutent dans un conteneur (conteneur Apple ou Docker) ; le premier build télécharge l’image vidéo.';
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
}

// Path: fleet.notes
class _Translations$fleet$notes$fr extends Translations$fleet$notes$en {
  _Translations$fleet$notes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Vérification de la flotte…';
  @override
  String unreachable({required Object reason}) => 'La flotte ne répond pas — ${reason}';
  @override
  String get autoResume =>
      'La reprise automatique est activée — la flotte se libère d’elle-même lorsque la file est vide.';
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
}
