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
  late final _Translations$tasks$fr tasks = _Translations$tasks$fr._(_root);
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
  late final _Translations$tasks$tiles$fr tiles = _Translations$tasks$tiles$fr._(_root);
  @override
  late final _Translations$tasks$list$fr list = _Translations$tasks$list$fr._(_root);
  @override
  String get back => '‹ Toutes les tâches';
  @override
  String get runNow => 'Exécuter maintenant';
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
