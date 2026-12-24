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
  late final _Translations$pipeline$fr pipeline = _Translations$pipeline$fr._(_root);
  @override
  late final _Translations$tools$fr tools = _Translations$tools$fr._(_root);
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
  @override
  String get daemonBadge => 'daemon en arrière-plan';
  @override
  late final _Translations$fleet$eta$fr eta = _Translations$fleet$eta$fr._(_root);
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
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'Le démon en arrière-plan exécute la version ${daemon}, cette app est en ${app}.';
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
