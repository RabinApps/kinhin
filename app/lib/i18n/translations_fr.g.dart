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
  late final _Translations$settings$fr settings = _Translations$settings$fr._(_root);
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
  String get startFleet => 'Démarrer la flotte à l’ouverture de session';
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

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$fr extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$fr._(TranslationsFr root) : this._root = root, super.internal(root);

  final TranslationsFr _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Utilisateurs du bac à sable';
}
