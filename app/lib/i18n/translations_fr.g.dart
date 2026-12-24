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
  late final _Translations$accounts$fr accounts = _Translations$accounts$fr._(_root);
  @override
  late final _Translations$fleet$fr fleet = _Translations$fleet$fr._(_root);
  @override
  late final _Translations$setup$fr setup = _Translations$setup$fr._(_root);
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
  String get pastePersonal => 'Collez un jeton d’accès personnel';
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
