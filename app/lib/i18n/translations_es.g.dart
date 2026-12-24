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
class TranslationsEs extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsEs({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.es,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <es>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsEs _root = this; // ignore: unused_field

  @override
  TranslationsEs $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsEs(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$es sections = _Translations$sections$es._(_root);
  @override
  late final _Translations$shell$es shell = _Translations$shell$es._(_root);
  @override
  late final _Translations$common$es common = _Translations$common$es._(_root);
  @override
  late final _Translations$runtimes$es runtimes = _Translations$runtimes$es._(_root);
  @override
  late final _Translations$phases$es phases = _Translations$phases$es._(_root);
  @override
  late final _Translations$jobs$es jobs = _Translations$jobs$es._(_root);
  @override
  late final _Translations$accounts$es accounts = _Translations$accounts$es._(_root);
  @override
  late final _Translations$fleet$es fleet = _Translations$fleet$es._(_root);
  @override
  late final _Translations$setup$es setup = _Translations$setup$es._(_root);
}

// Path: sections
class _Translations$sections$es extends Translations$sections$en {
  _Translations$sections$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'Flota';
  @override
  String get tasks => 'Tareas';
  @override
  String get runtimes => 'Entornos de ejecución';
  @override
  String get accounts => 'Cuentas';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get isolation => 'Aislamiento';
  @override
  String get settings => 'Ajustes';
}

// Path: shell
class _Translations$shell$es extends Translations$shell$en {
  _Translations$shell$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String notResponding({required Object reason}) => 'La flota no responde: ${reason}';
}

// Path: common
class _Translations$common$es extends Translations$common$en {
  _Translations$common$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'Cancelar';
  @override
  String get ok => 'OK';
  @override
  String get dismiss => 'Descartar';
  @override
  String get delete => 'Eliminar';
  @override
  String get save => 'Guardar';
  @override
  String get back => 'Atrás';
  @override
  String get close => 'Cerrar';
  @override
  String get copy => 'Copiar';
  @override
  String get add => 'Agregar';
  @override
  String get remove => 'Quitar';
  @override
  String get edit => 'Edición';
  @override
  String get retry => 'Reintentar';
  @override
  String get refresh => 'Actualizar';
  @override
  String get apply => 'Aplicar';
  @override
  String get revert => 'Revertir';
  @override
  String get showValue => 'Mostrar valor';
  @override
  String get hideValue => 'Ocultar valor';
}

// Path: runtimes
class _Translations$runtimes$es extends Translations$runtimes$en {
  _Translations$runtimes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'Host';
}

// Path: phases
class _Translations$phases$es extends Translations$phases$en {
  _Translations$phases$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get failed => 'error';
}

// Path: jobs
class _Translations$jobs$es extends Translations$jobs$en {
  _Translations$jobs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'Listo.';
  @override
  String get cancelled => 'Cancelado.';
}

// Path: accounts
class _Translations$accounts$es extends Translations$accounts$en {
  _Translations$accounts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$es picker = _Translations$accounts$picker$es._(_root);
  @override
  late final _Translations$accounts$status$es status = _Translations$accounts$status$es._(_root);
  @override
  late final _Translations$accounts$card$es card = _Translations$accounts$card$es._(_root);
  @override
  late final _Translations$accounts$scopeLabel$es scopeLabel = _Translations$accounts$scopeLabel$es._(_root);
  @override
  late final _Translations$accounts$scopeHint$es scopeHint = _Translations$accounts$scopeHint$es._(_root);
  @override
  late final _Translations$accounts$serverHint$es serverHint = _Translations$accounts$serverHint$es._(_root);
  @override
  late final _Translations$accounts$removal$es removal = _Translations$accounts$removal$es._(_root);
  @override
  late final _Translations$accounts$more$es more = _Translations$accounts$more$es._(_root);
  @override
  late final _Translations$accounts$needs$es needs = _Translations$accounts$needs$es._(_root);
}

// Path: fleet
class _Translations$fleet$es extends Translations$fleet$en {
  _Translations$fleet$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$es state = _Translations$fleet$state$es._(_root);
  @override
  late final _Translations$fleet$actions$es actions = _Translations$fleet$actions$es._(_root);
  @override
  late final _Translations$fleet$actionFailed$es actionFailed = _Translations$fleet$actionFailed$es._(_root);
  @override
  late final _Translations$fleet$notes$es notes = _Translations$fleet$notes$es._(_root);
  @override
  late final _Translations$fleet$deleteInstance$es deleteInstance = _Translations$fleet$deleteInstance$es._(_root);
  @override
  late final _Translations$fleet$summary$es summary = _Translations$fleet$summary$es._(_root);
  @override
  late final _Translations$fleet$lane$es lane = _Translations$fleet$lane$es._(_root);
  @override
  late final _Translations$fleet$jobs$es jobs = _Translations$fleet$jobs$es._(_root);
  @override
  late final _Translations$fleet$queue$es queue = _Translations$fleet$queue$es._(_root);
}

// Path: setup
class _Translations$setup$es extends Translations$setup$en {
  _Translations$setup$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'Paso ${n} de ${total} — ${title}';
  @override
  late final _Translations$setup$steps$es steps = _Translations$setup$steps$es._(_root);
  @override
  late final _Translations$setup$buttons$es buttons = _Translations$setup$buttons$es._(_root);
  @override
  String get startFailed => 'No se pudo iniciar la flota';
  @override
  late final _Translations$setup$blockers$es blockers = _Translations$setup$blockers$es._(_root);
  @override
  late final _Translations$setup$mac$es mac = _Translations$setup$mac$es._(_root);
  @override
  late final _Translations$setup$linux$es linux = _Translations$setup$linux$es._(_root);
  @override
  late final _Translations$setup$tools$es tools = _Translations$setup$tools$es._(_root);
  @override
  late final _Translations$setup$install$es install = _Translations$setup$install$es._(_root);
  @override
  String notSaved({required Object reason}) => 'No se guardó: ${reason}';
  @override
  late final _Translations$setup$review$es review = _Translations$setup$review$es._(_root);
  @override
  late final _Translations$setup$runsOn$es runsOn = _Translations$setup$runsOn$es._(_root);
  @override
  late final _Translations$setup$tune$es tune = _Translations$setup$tune$es._(_root);
}

// Path: accounts.picker
class _Translations$accounts$picker$es extends Translations$accounts$picker$en {
  _Translations$accounts$picker$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Dónde está tu código?';
  @override
  String get hint => 'Selecciona todas las forjas que kinhin debe atender; cada una tiene su propia tarjeta abajo.';
  @override
  String get experimental => 'Experimental';
}

// Path: accounts.status
class _Translations$accounts$status$es extends Translations$accounts$status$en {
  _Translations$accounts$status$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'Aún no está conectado.';
  @override
  String get noToken => 'Aún no hay token: pega uno para conectar.';
  @override
  late final _Translations$accounts$status$stored$es stored = _Translations$accounts$status$stored$es._(_root);
  @override
  late final _Translations$accounts$status$locked$es locked = _Translations$accounts$status$locked$es._(_root);
  @override
  String needsServer({required Object forge}) => 'Primero indica la dirección de tu servidor de ${forge}.';
  @override
  String get needsToken => 'Pega primero un token.';
  @override
  String get checking => 'Comprobando el token…';
  @override
  String refused({required Object reason, required Object needs}) =>
      'Ese token no funcionó: ${reason}\nNecesita: ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: 'Conectado ✓: ${n} repositorios visibles. Elige uno abajo.',
    one: 'Conectado ✓: ${n} repositorio visible. Elige uno abajo.',
    other: 'Conectado ✓: ${n} repositorios visibles. Elige uno abajo.',
  );
  @override
  String serving({required Object scope}) => 'Atendiendo ${scope} ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => 'Atendiendo ${scope} en ${forge} ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'No se pudo guardar el token: ${reason}';
  @override
  String notSaved({required Object reason}) => 'No se guardó: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'No se pudo eliminar: ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$es extends Translations$accounts$card$en {
  _Translations$accounts$card$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => 'Dirección del servidor de ${forge}';
  @override
  String tokenOf({required Object name}) => 'Token de acceso de ${name}';
  @override
  String pasteToken({required Object forge}) => 'Pega un token de acceso de ${forge}';
  @override
  String get connect => 'Conectar';
  @override
  String get replace => 'Reemplazar';
  @override
  String get connectFirst => 'Conéctate primero para elegir un repositorio';
  @override
  String scopeOf({required Object forge}) => 'Repositorio u organización de ${forge} que se atenderá';
  @override
  late final _Translations$accounts$card$gitHubHint$es gitHubHint = _Translations$accounts$card$gitHubHint$es._(_root);
  @override
  late final _Translations$accounts$card$hint$es hint = _Translations$accounts$card$hint$es._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$es extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Repositorio u organización';
  @override
  String get gitlab => 'Grupo o proyecto';
  @override
  String get buildkite => 'Organización y clúster';
  @override
  String get azuredevops => 'Pool de agentes';
  @override
  String get bitbucket => 'Workspace o workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$es extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name, o el nombre de una organización';
  @override
  String get gitlab => 'group/subgroup o group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'nombre del pool de agentes';
  @override
  String get bitbucket => 'workspace, o workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$es extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'p. ej. https://github.example.com o https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (opcional)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$es extends Translations$accounts$removal$en {
  _Translations$accounts$removal$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => '¿Dejar de atender ${name}?';
  @override
  String get message => 'Esto elimina su cuenta y su token.';
  @override
  String get confirm => 'Quitar cuenta y token';
}

// Path: accounts.more
class _Translations$accounts$more$es extends Translations$accounts$more$en {
  _Translations$accounts$more$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Más cuentas…';
  @override
  String get subtitle =>
      'Atiende cuentas adicionales (otra organización, un segundo servidor, un grupo de GitLab) con sus propios tokens.';
  @override
  String get pastePersonal => 'Pega un token de acceso personal';
  @override
  String get add => 'Agregar una cuenta';
  @override
  String get name => 'Nombre';
  @override
  String get nameHint => 'nombre, p. ej. trabajo';
  @override
  String get addButton => 'Agregar cuenta';
  @override
  String added({required Object name}) => 'Se agregó \'${name}\': pega su token abajo.';
  @override
  String removed({required Object name}) => 'Se quitó \'${name}\'.';
  @override
  String notAdded({required Object reason}) => 'No se agregó: ${reason}';
  @override
  String needsServer({required Object forge}) => 'No se agregó: indica la dirección del servidor de ${forge}.';
}

// Path: accounts.needs
class _Translations$accounts$needs$es extends Translations$accounts$needs$en {
  _Translations$accounts$needs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Se necesitan permisos del token';
}

// Path: fleet.state
class _Translations$fleet$state$es extends Translations$fleet$state$en {
  _Translations$fleet$state$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Comprobando…';
  @override
  String get running => 'En ejecución';
  @override
  String get starting => 'Iniciando…';
  @override
  String get stopping => 'Deteniendo…';
}

// Path: fleet.actions
class _Translations$fleet$actions$es extends Translations$fleet$actions$en {
  _Translations$fleet$actions$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Iniciar';
  @override
  String get stop => 'Detener';
  @override
  String get pause => 'Pausar';
  @override
  String get resume => 'Reanudar';
  @override
  String get runNext => 'Ejecutar siguiente';
  @override
  String get clearNext => 'Quitar';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$es extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'No se pudo iniciar la flota';
  @override
  String get stop => 'No se pudo detener la flota';
  @override
  String get pause => 'No se pudo pausar la flota';
  @override
  String get resume => 'No se pudo reanudar la flota';
  @override
  String deleteInstance({required Object id}) => 'No se pudo eliminar ${id}';
}

// Path: fleet.notes
class _Translations$fleet$notes$es extends Translations$fleet$notes$en {
  _Translations$fleet$notes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Comprobando la flota…';
  @override
  String unreachable({required Object reason}) => 'La flota no responde: ${reason}';
  @override
  String get autoResume =>
      'La reanudación automática está activada: la flota se libera sola cuando la cola está vacía.';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$es extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => '¿Eliminar ${id}?';
  @override
  String get message => 'Esto detiene la VM y la elimina. Se cancela cualquier trabajo que se esté ejecutando en ella.';
}

// Path: fleet.summary
class _Translations$fleet$summary$es extends Translations$fleet$summary$en {
  _Translations$fleet$summary$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
}

// Path: fleet.lane
class _Translations$fleet$lane$es extends Translations$fleet$lane$en {
  _Translations$fleet$lane$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'inactivo';
  @override
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} instancias',
    one: '${n} instancia',
    other: '${n} instancias',
  );
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
        n,
        many: '${n} instancias · límite ${cap}',
        one: '${n} instancia · límite ${cap}',
        other: '${n} instancias · límite ${cap}',
      );
  @override
  String pool({required Object name}) => 'pool ${name}';
}

// Path: fleet.jobs
class _Translations$fleet$jobs$es extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Trabajos actuales';
  @override
  String get none => 'No hay trabajos en ejecución.';
}

// Path: fleet.queue
class _Translations$fleet$queue$es extends Translations$fleet$queue$en {
  _Translations$fleet$queue$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Trabajo en cola';
  @override
  String get empty => 'Las más antiguas primero';
  @override
  String total({required Object total}) => 'Las más antiguas primero · ${total} en cola';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'Las más antiguas primero · ${pinned} fijados · ${total} en cola';
  @override
  String get next => 'Siguiente';
}

// Path: setup.steps
class _Translations$setup$steps$es extends Translations$setup$steps$en {
  _Translations$setup$steps$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'Conecta tu código';
  @override
  late final _Translations$setup$steps$machine$es machine = _Translations$setup$steps$machine$es._(_root);
  @override
  String get review => 'Revisar e iniciar';
}

// Path: setup.buttons
class _Translations$setup$buttons$es extends Translations$setup$buttons$en {
  _Translations$setup$buttons$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Omitir por ahora';
  @override
  String get openConfig => 'Abrir config.yaml';
  @override
  String get next => 'Continuar';
  @override
  String get start => 'Iniciar flota';
}

// Path: setup.blockers
class _Translations$setup$blockers$es extends Translations$setup$blockers$en {
  _Translations$setup$blockers$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) => 'Conecta ${forges} y elige un repositorio, proyecto o grupo (paso 1).';
  @override
  String get runtime =>
      'Configura algo donde ejecutar los trabajos (paso 2): un entorno de ejecución de Linux (Docker o contenedor de Apple), o tart para trabajos de macOS.';
  @override
  String label({required Object reasons}) => 'Aún no se puede continuar: ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$es extends Translations$setup$mac$en {
  _Translations$setup$mac$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Trabajos de macOS (opcional)';
  @override
  String get subtitle =>
      'Ejecuta workflows de macOS en máquinas virtuales desechables con tart. Omite esto si solo necesitas trabajos de Linux.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'Imagen base';
  @override
  String get prepare => 'Preparar imagen';
  @override
  String get rebuild => 'Recompilar imagen…';
  @override
  String get needsTart => 'antes necesita tart';
  @override
  String imageReady({required Object image}) => '${image} lista ✓';
  @override
  String imageMissing({required Object image}) => '${image} aún no está preparada: tarda un rato, solo una vez';
  @override
  String get imageBuilding => 'Preparando la imagen del runner: tarda un rato…';
  @override
  String cost({required Object gb, required Object time}) =>
      'Preparar la imagen de macOS descarga y almacena unos ${gb} GB y tarda aproximadamente ${time}, solo una vez. Puedes iniciar la flota mientras tanto: continúa en segundo plano y los trabajos de macOS comienzan al terminar. Los entornos de ejecución de Linux son mucho más pequeños.';
  @override
  String get costTime => 'De 20 a 60 minutos';
  @override
  String get rebuildTitle => '¿Recompilar la imagen del runner?';
  @override
  String get rebuildMessage =>
      'Esto reemplaza la imagen existente por una nueva preparada a partir de la imagen base seleccionada y tarda un rato. Las VMs en ejecución siguen funcionando; las nuevas usan la imagen recompilada.';
  @override
  String get rebuildConfirm => 'Recompilar';
}

// Path: setup.linux
class _Translations$setup$linux$es extends Translations$setup$linux$en {
  _Translations$setup$linux$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Trabajos de Linux (opcional)';
  @override
  late final _Translations$setup$linux$subtitle$es subtitle = _Translations$setup$linux$subtitle$es._(_root);
  @override
  String get setUp => 'Configurar trabajos de Linux…';
  @override
  String get appleContainer => 'Contenedor de Apple';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get buildImage => 'Compilar imagen…';
  @override
  String get macosLabel =>
      'Las etiquetas de tu flota incluyen “macos”, por lo que los trabajos de macOS se enviarían a esta VM Linux. En config.yaml, quita “macos” de las etiquetas (agrega “linux” si los trabajos lo piden).';
  @override
  String get tartImage => 'Imagen base guardada. Recompila la imagen para que surta efecto.';
  @override
  late final _Translations$setup$linux$switchedOn$es switchedOn = _Translations$setup$linux$switchedOn$es._(_root);
  @override
  String get chooseTitle => 'Elegir un entorno de ejecución de Linux';
  @override
  late final _Translations$setup$linux$summaries$es summaries = _Translations$setup$linux$summaries$es._(_root);
  @override
  late final _Translations$setup$linux$needs$es needs = _Translations$setup$linux$needs$es._(_root);
  @override
  String get use => 'Usar';
  @override
  String get installAndUse => 'Instalar y usar';
  @override
  String get startAndUse => 'Iniciar servicio y usarlo';
  @override
  String get unavailable => 'antes necesita tart';
}

// Path: setup.tools
class _Translations$setup$tools$es extends Translations$setup$tools$en {
  _Translations$setup$tools$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'instalado ✓';
  @override
  String get missing => 'no instalado';
  @override
  String get stopped => 'instalado, pero su servicio no está en ejecución';
  @override
  String unsupported({required Object reason}) => 'no compatible: ${reason}';
  @override
  String get install => 'Instalar…';
  @override
  String get startService => 'Iniciar servicio';
}

// Path: setup.install
class _Translations$setup$install$es extends Translations$setup$install$en {
  _Translations$setup$install$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '¿Instalar ${tool}?';
  @override
  String get hint =>
      'kinhin ejecutará esto con Homebrew. Puede tardar varios minutos, y algunos instaladores piden tu contraseña o requieren un primer inicio después.';
  @override
  String get confirm => 'Instalar';
  @override
  String get copy => 'Copiar comando';
  @override
  String get copied => 'Copiado';
  @override
  String download({required Object tool}) => 'Descargar ${tool}';
  @override
  String get brewTitle => 'Homebrew no está instalado';
  @override
  String brewHint({required Object tool}) =>
      'kinhin instala ${tool} con Homebrew. Instala Homebrew primero o descarga ${tool} por tu cuenta.';
  @override
  String get getBrew => 'Obtener Homebrew';
}

// Path: setup.review
class _Translations$setup$review$es extends Translations$setup$review$en {
  _Translations$setup$review$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'Atendiendo:';
  @override
  String get servingNothing => 'Atendiendo:  — aún sin elegir';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, cuenta ${name}';
  @override
  String runsOn({required Object runtimes}) => 'Se ejecuta en:  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'Imagen:  aún se está preparando (unos ${gb} GB). Continúa en segundo plano; los trabajos de macOS comenzarán al terminar.';
  @override
  String capacity({required Object shares}) => 'Capacidad:  ${shares}';
  @override
  String get needed => 'Aún falta:';
  @override
  String get autostart => 'Iniciar la flota automáticamente al iniciar sesión';
  @override
  late final _Translations$setup$review$labels$es labels = _Translations$setup$review$labels$es._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$es extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Trabajos de macOS (tart)';
  @override
  String both({required Object linux}) => 'Trabajos de macOS (tart) y trabajos de Linux (${linux})';
  @override
  String linux({required Object linux}) =>
      'Solo trabajos de Linux (${linux}): los trabajos de macOS necesitan tart, que no está configurado';
  @override
  String get nothing => 'nada por ahora';
}

// Path: setup.tune
class _Translations$setup$tune$es extends Translations$setup$tune$en {
  _Translations$setup$tune$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ajústalo (opcional)';
  @override
  late final _Translations$setup$tune$single$es single = _Translations$setup$tune$single$es._(_root);
  @override
  String get toolchains => 'Toolchains';
  @override
  String get intro =>
      'Cada repositorio necesita sus propios toolchains, y en esta app no se elige nada. Decláralos en el .kinhin/config.yml del repositorio (o en el antiguo .kinhin.yml; se activa con una entrada projects: con repo_file: true en config.yaml), o enuméralos directamente en projects[].toolchains en config.yaml.';
  @override
  String get repoTitle => 'En el repositorio: .kinhin/config.yml';
  @override
  String get repoNote =>
      'Haz commit de esto como .kinhin/config.yml en el repositorio y luego actívalo en config.yaml con el segundo fragmento.';
  @override
  String get honorTitle => 'En config.yaml: respetar el archivo del repositorio';
  @override
  late final _Translations$setup$tune$honorNote$es honorNote = _Translations$setup$tune$honorNote$es._(_root);
  @override
  String get directTitle => 'En config.yaml: toolchains enumerados directamente';
  @override
  String get directNote =>
      'No se necesita archivo en el repositorio. Estas versiones se aplican a todos los repositorios coincidentes.';
  @override
  String get none =>
      'Los repositorios sin ninguno de los dos usan la imagen base sin más, sin toolchains preparados. Sus trabajos aún pueden ejecutar `kinhin-toolchain install` en cada trabajo.';
  @override
  String get docs => 'Consulta la documentación: toolchains por proyecto';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$es extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Token guardado en tu Llavero ✓: pega uno nuevo solo para reemplazarlo.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$es extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Error de Llavero: ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$es extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usa owner/name para un repositorio, o solo el nombre de una organización para atender todos sus repositorios. El token se guarda en tu Llavero, nunca en un archivo. GitHub está alojado en github.com de forma predeterminada. Agrega un host de empresa solo para GHES (https://github.example.com) o para residencia de datos de GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$es extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usa una ruta para un repositorio (o proyecto), o un nombre de grupo/organización para atender todo lo que contiene. El token se guarda en tu Llavero, nunca en un archivo.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$es extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Preparar este Mac';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$es extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Activa uno para ejecutar workflows de Linux. Sin tart, es todo lo que necesitas.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$es extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart no está instalado, así que ${runtime} está activado para trabajos de Linux. Puedes cambiarlo abajo en cualquier momento.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$es extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'Aislamiento de nivel VM, sin daemon, alta densidad, 8 GB por instancia: solo imagen basada en Debian/Ubuntu, sin amd64, beta.';
  @override
  String get docker =>
      'Máxima densidad si ya hay un proveedor de Docker en ejecución; amd64 mediante emulación con salvedades de JIT/Go/Java/.NET; kernel compartido.';
  @override
  String get tart =>
      'Control total: tu distro, módulos del kernel, sudo prolongado; menor densidad, 50 GB por instancia, requiere una ISO o una imagen publicada.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$es extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'CLI de contenedores de Apple (brew install container)';
  @override
  String get docker => 'Docker Desktop, OrbStack o colima';
  @override
  String get tart => 'tart (también para VMs de macOS)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$es extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Imagen';
  @override
  String get capacity => 'Capacidad';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$es extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Solo hay un entorno de ejecución activado, así que no hay nada que repartir. Activa otro en el paso anterior (Docker, contenedor de Apple o tart) para dividir la capacidad de este Mac.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$es extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Desactivado de forma predeterminada: un archivo del repositorio elige lo que se instala en este Mac.';
}
