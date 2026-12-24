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
  late final _Translations$isolation$fr isolation = _Translations$isolation$fr._(_root);
  @override
  late final _Translations$toolchains$fr toolchains = _Translations$toolchains$fr._(_root);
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
  String get copied => 'Copié';
  @override
  String copyNamed({required Object name}) => 'Copier ${name}';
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
