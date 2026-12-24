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
  late final _Translations$fleet$fr fleet = _Translations$fleet$fr._(_root);
  @override
  late final _Translations$runtimesPage$fr runtimesPage = _Translations$runtimesPage$fr._(_root);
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
  String defaultNamed({required Object name}) => 'Pool par défaut ${name}';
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
