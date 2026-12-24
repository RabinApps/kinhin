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
  late final _Translations$fleet$es fleet = _Translations$fleet$es._(_root);
  @override
  late final _Translations$isolation$es isolation = _Translations$isolation$es._(_root);
  @override
  late final _Translations$toolchains$es toolchains = _Translations$toolchains$es._(_root);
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
  String get copied => 'Copiado';
  @override
  String copyNamed({required Object name}) => 'Copiar ${name}';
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

// Path: isolation
class _Translations$isolation$es extends Translations$isolation$en {
  _Translations$isolation$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'Abrir config.yaml';
  @override
  late final _Translations$isolation$banner$es banner = _Translations$isolation$banner$es._(_root);
  @override
  late final _Translations$isolation$reach$es reach = _Translations$isolation$reach$es._(_root);
  @override
  late final _Translations$isolation$levels$es levels = _Translations$isolation$levels$es._(_root);
  @override
  late final _Translations$isolation$jobs$es jobs = _Translations$isolation$jobs$es._(_root);
  @override
  late final _Translations$isolation$accounts$es accounts = _Translations$isolation$accounts$es._(_root);
  @override
  late final _Translations$isolation$runners$es runners = _Translations$isolation$runners$es._(_root);
  @override
  late final _Translations$isolation$profile$es profile = _Translations$isolation$profile$es._(_root);
  @override
  late final _Translations$isolation$cache$es cache = _Translations$isolation$cache$es._(_root);
  @override
  late final _Translations$isolation$engine$es engine = _Translations$isolation$engine$es._(_root);
  @override
  late final _Translations$isolation$ownUser$es ownUser = _Translations$isolation$ownUser$es._(_root);
  @override
  late final _Translations$isolation$users$es users = _Translations$isolation$users$es._(_root);
  @override
  late final _Translations$isolation$host$es host = _Translations$isolation$host$es._(_root);
}

// Path: toolchains
class _Translations$toolchains$es extends Translations$toolchains$en {
  _Translations$toolchains$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$es guide = _Translations$toolchains$guide$es._(_root);
  @override
  late final _Translations$toolchains$repos$es repos = _Translations$toolchains$repos$es._(_root);
  @override
  late final _Translations$toolchains$images$es images = _Translations$toolchains$images$es._(_root);
  @override
  late final _Translations$toolchains$inspect$es inspect = _Translations$toolchains$inspect$es._(_root);
  @override
  late final _Translations$toolchains$base$es base = _Translations$toolchains$base$es._(_root);
  @override
  late final _Translations$toolchains$catalog$es catalog = _Translations$toolchains$catalog$es._(_root);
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

// Path: isolation.banner
class _Translations$isolation$banner$es extends Translations$isolation$banner$en {
  _Translations$isolation$banner$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'Probado en vivo contra trabajos hostiles. Una tarea en el sandbox que se ejecuta como tu propio usuario puede leer las variables de tus otros programas, y el perfil xcode también llega a launchd y a tu carpeta temporal.';
  @override
  String get ownUserOff =>
      'Probado en vivo contra trabajos hostiles. Las tareas en el sandbox como tu propio usuario están desactivadas, así que una tarea en el sandbox se ejecuta como un usuario aparte y solo lee lo que cualquier usuario de este Mac puede leer.';
}

// Path: isolation.reach
class _Translations$isolation$reach$es extends Translations$isolation$reach$en {
  _Translations$isolation$reach$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lo que una tarea en el sandbox aún puede alcanzar';
  @override
  String get ownUser => 'Como tu propio usuario (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Las variables y los argumentos de tus otros programas, y archivos fuera de tu carpeta de inicio, como /Applications, /opt y /usr/local.';
  @override
  String get xcode => 'Con el perfil xcode, como tu propio usuario';
  @override
  String get xcodeText =>
      'También tu carpeta temporal y launchd: puede leer las variables definidas en launchd e iniciar, desactivar o eliminar trabajos cargados. kinhin restaura lo que puede.';
  @override
  String get sandboxUser => 'Como usuario del sandbox (`isolation: strict`)';
  @override
  String get sandboxUserText =>
      'Solo lo que cualquier usuario de este Mac puede leer. Las pruebas hostiles no encontraron nada más.';
  @override
  String get network => 'Red';
  @override
  String get networkText =>
      'Solo los hosts de `network:`. A un host permitido se le pueden pedir otros sitios que sirve, salvo que la tarea defina `inspect_tls: true`.';
  @override
  String get closed => 'Cerrado';
  @override
  String get closedText =>
      'La memoria compartida se rechaza, y un hook de git que una tarea coloca se queda en su ejecución.';
  @override
  String get guide => 'Leer la guía de aislamiento';
}

// Path: isolation.levels
class _Translations$isolation$levels$es extends Translations$isolation$levels$en {
  _Translations$isolation$levels$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$es vm = _Translations$isolation$levels$vm$es._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$es sandboxed = _Translations$isolation$levels$sandboxed$es._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$es none = _Translations$isolation$levels$none$es._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$es extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get unset => 'sin definir (strict)';
  @override
  String project({required Object pattern}) => 'Proyecto ${pattern}';
  @override
  String route({required Object pattern}) => 'Ruta ${pattern}';
  @override
  String get runnerSandbox =>
      'Aísla en un sandbox cada runner de un invitado Linux que no sea strict. Comparten el kernel del invitado.';
  @override
  String get runnerSandboxIdle => 'Sin efecto: aquí todos los runners son strict.';
  @override
  String get on => 'Sí';
  @override
  String get off => 'Desactivado';
  @override
  String get unsetMeans =>
      'Sin definir significa strict: cada runner atiende un solo trabajo, sea cual sea su origen. En una cuenta con muchos repositorios, solo su propio `isolation:` o el de nivel superior puede relajarlo.';
  @override
  String get olderServers =>
      'Los runners de Gitea o Forgejo en servidores antiguos pueden aceptar un segundo trabajo antes de eliminarse.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$es extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cuentas';
  @override
  String get subtitle => 'Una cuenta puede elegir su propio nivel para sus runners. Sin definir, sigue el de la flota.';
  @override
  String level({required Object name}) => 'Nivel de aislamiento de ${name}';
  @override
  String followsFleet({required Object mode}) => 'Flota (${mode})';
  @override
  String get refused => 'Strict no inicia ningún runner para esta cuenta, así que sus trabajos esperan.';
  @override
  String get trust => '`shared` o `none` significa que confías en todo lo que ejecuta esa cuenta.';
}

// Path: isolation.runners
class _Translations$isolation$runners$es extends Translations$isolation$runners$en {
  _Translations$isolation$runners$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'Los trabajos comparten cada VM strict de macOS como usuarios invitados separados sin sudo, sin una barrera de VM entre ellos. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitado a 1: ${names} no puede compartir una VM strict, así que cada VM y cada contenedor acepta un solo trabajo.';
  @override
  String get heldWithoutMacVm =>
      'Limitado a 1: strict solo comparte las VM de macOS. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
}

// Path: isolation.profile
class _Translations$isolation$profile$es extends Translations$isolation$profile$en {
  _Translations$isolation$profile$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Una tarea elige uno con `profile:` y añade hosts con `network:` y rutas con `allow_read:`.';
  @override
  String get stillReadable =>
      'Se pueden seguir leyendo la carpeta de la ejecución, sus herramientas y lo que indique `allow_read:`.';
  @override
  String get sharedTemp =>
      'Este perfil abre la carpeta temporal que comparten tus apps: úsalo con código en el que confíes.';
}

// Path: isolation.cache
class _Translations$isolation$cache$es extends Translations$isolation$cache$en {
  _Translations$isolation$cache$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get text =>
      'Solo para proyectos con `share_cache` activado. Las instancias strict no la montan; las shared reciben una copia privada creada desde una base de solo lectura.';
}

// Path: isolation.engine
class _Translations$isolation$engine$es extends Translations$isolation$engine$en {
  _Translations$isolation$engine$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'Copiar comando';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$es extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sandbox como tu propio usuario';
  @override
  String get allow => 'Permitir tareas en el sandbox como tú';
  @override
  String get keys => '`isolation: shared` con `runtime: sandboxed`';
  @override
  String get text =>
      'Desactivado hasta que un administrador lo active, porque una tarea así puede leer las variables de tus otros programas. Cambiarlo pide el nombre y la contraseña de un administrador. Mientras está desactivado estas tareas se rechazan, y `isolation: strict` las ejecuta como usuario del sandbox.';
}

// Path: isolation.users
class _Translations$isolation$users$es extends Translations$isolation$users$en {
  _Translations$isolation$users$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Usuarios del sandbox';
  @override
  String get text =>
      'Las tareas con `isolation: strict` y `runtime: sandboxed` se ejecutan como uno de estos usuarios de macOS, no como tú, así que no pueden leer tus procesos.';
  @override
  String get status => 'Estado';
  @override
  String get installed => 'Instalado';
  @override
  String get notInstalled => 'No instalada';
  @override
  String get needsAttention => 'Requiere atención';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'Ocupado';
  @override
  String get idle => 'Libre';
  @override
  String get missingBanner =>
      'Los usuarios del sandbox no están instalados. Hasta entonces se rechazan las tareas estrictas en sandbox.';
  @override
  String get brokenBanner =>
      'Los usuarios del sandbox no están listos. Las tareas estrictas en sandbox pueden rechazarse.';
  @override
  String get installCommand => 'Instala los usuarios del sandbox y sus herramientas en Terminal (un comando):';
  @override
  String get repairCommand => 'Repáralos en Terminal (un comando):';
}

// Path: isolation.host
class _Translations$isolation$host$es extends Translations$isolation$host$en {
  _Translations$isolation$host$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Host (este Mac)';
  @override
  String get unisolated => 'Sin aislamiento';
  @override
  String get blocksSimulator => 'el simulador de iOS';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$es extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'Cada repositorio necesita sus propios toolchains, y en esta app no se elige nada. Decláralos en el .kinhin/config.yml del repositorio (o en el antiguo .kinhin.yml; se activa con una entrada projects: con repo_file: true en config.yaml), o enuméralos directamente en projects[].toolchains en config.yaml.';
  @override
  String get neither =>
      'Los repositorios sin ninguno de los dos usan la imagen base sin más, sin toolchains preparados. Sus trabajos aún pueden ejecutar `kinhin-toolchain install` en cada trabajo.';
  @override
  String get docs => 'Consulta la documentación: toolchains por proyecto';
  @override
  late final _Translations$toolchains$guide$repoFile$es repoFile = _Translations$toolchains$guide$repoFile$es._(_root);
  @override
  late final _Translations$toolchains$guide$honor$es honor = _Translations$toolchains$guide$honor$es._(_root);
  @override
  late final _Translations$toolchains$guide$direct$es direct = _Translations$toolchains$guide$direct$es._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$es extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Repositorios';
  @override
  String baseImage({required Object name}) => 'Imagen base: ${name}';
  @override
  late final _Translations$toolchains$repos$source$es source = _Translations$toolchains$repos$source$es._(_root);
  @override
  late final _Translations$toolchains$repos$detail$es detail = _Translations$toolchains$repos$detail$es._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$es extends Translations$toolchains$images$en {
  _Translations$toolchains$images$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'último uso ${when}';
  @override
  String get repoFileTitle => 'Imágenes de archivos .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Imágenes derivadas que ninguna lista fija de toolchains contempla. Sus versiones provienen de archivos del repositorio en el momento del trabajo.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$es extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'Imagen';
}

// Path: toolchains.base
class _Translations$toolchains$base$es extends Translations$toolchains$base$en {
  _Translations$toolchains$base$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Imágenes base';
  @override
  String get subtitle =>
      'La imagen de la que parte cada trabajo. Las imágenes por repositorio con toolchains se clonan a partir de ella.';
  @override
  String get defaultImage => 'predeterminado';
  @override
  String get macos => 'Imagen de macOS (tart)';
  @override
  String get appleContainer => 'Imagen de Linux (contenedor de Apple)';
  @override
  String get docker => 'Imagen de Linux (Docker)';
  @override
  String get rebuild => 'Recompilar imagen base…';
  @override
  String confirmTitle({required Object image}) => '¿Recompilar ${image}?';
  @override
  String get confirmMessage =>
      'Esto reemplaza la imagen base por una nueva que solo tiene los agentes de runner. Puede tardar de 10 a 30 minutos y descarga mucho. Las imágenes por repositorio con toolchains se preparan por separado, cuando un trabajo las necesita.';
  @override
  String get confirm => 'Recompilar imagen';
  @override
  String running({required Object image}) => 'Recompilando ${image}… puede tardar un rato.';
  @override
  String succeeded({required Object image}) => '${image} recompilada ✓';
  @override
  String get cancelled => 'Cancelado: la imagen anterior no se ha modificado';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$es extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get examples => 'Ejemplos';
  @override
  String get stacksNote => 'Recetas incluidas: varias herramientas instaladas juntas.';
  @override
  String get examplesNote => 'Copia esto en .kinhin/config.yml de un repositorio (o en config.yaml).';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'Solo macOS';
  @override
  String get linuxOnly => 'Solo Linux';
  @override
  String get latest => 'latest';
  @override
  String get noVersion => 'sin @version';
  @override
  String requires({required Object names}) =>
      'requiere ${names} en las especificaciones (nunca se instala implícitamente)';
  @override
  String get bakeTitle => 'Cómo se preparan las imágenes';
  @override
  String get bake =>
      'Los toolchains de cada proyecto se preparan una sola vez en una imagen clonada de la imagen base, de modo que los conjuntos idénticos entre repositorios comparten imagen. Un trabajo en cola resuelve su conjunto a partir del .kinhin/config.yml (o .kinhin.yml) del repositorio en la rama o etiqueta del trabajo (solo cuando la entrada del proyecto tiene repo_file: true), y después de los toolchains de la propia entrada del proyecto. Los repositorios sin ninguno de los dos usan la imagen base sin más y aún pueden ejecutar kinhin-toolchain install en cada trabajo. Si la imagen aún no está preparada, la preparación comienza en segundo plano y el trabajo se ejecuta mientras tanto en la imagen base; los trabajos posteriores usan la imagen preparada. Los pull requests de forks nunca usan el archivo del propio repositorio. Las imágenes derivadas que no se usan, o que superan el límite de imágenes, se eliminan.';
  @override
  String get platforms =>
      'Las entradas solo para macOS (por ejemplo react-native) se omiten en las imágenes de Linux. Las herramientas sin @version (php, dotnet, yamllint, composer) instalan la versión actual de la plataforma.';
  @override
  late final _Translations$toolchains$catalog$goNode$es goNode = _Translations$toolchains$catalog$goNode$es._(_root);
  @override
  late final _Translations$toolchains$catalog$web$es web = _Translations$toolchains$catalog$web$es._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$es flutter = _Translations$toolchains$catalog$flutter$es._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$es expo = _Translations$toolchains$catalog$expo$es._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$es jvm = _Translations$toolchains$catalog$jvm$es._(_root);
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$es extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Máquina virtual';
  @override
  String get badge => 'Predeterminado';
  @override
  String get summary => 'Una VM de Tart o un contenedor de Apple nuevos. Es lo predeterminado, `isolation: strict`.';
  @override
  String get ownKernel => 'Kernel, disco y procesos propios';
  @override
  String get oneRunner => 'Un runner por VM de forma predeterminada';
  @override
  String get lan => 'Los contenedores de Apple pueden acceder a tu red local';
  @override
  String get twoVms => 'Solo se ejecutan dos VM de macOS a la vez';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$es extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'En sandbox';
  @override
  String get badge => 'Tareas';
  @override
  String get home => 'No puede leer tu carpeta personal ni otros volúmenes';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$es extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Ninguno';
  @override
  String get badge => 'Sin aislamiento';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$es extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'En el repositorio: .kinhin/config.yml';
  @override
  String get note =>
      'Haz commit de esto como .kinhin/config.yml en el repositorio y luego actívalo en config.yaml con el segundo fragmento.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$es extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'En config.yaml: respetar el archivo del repositorio';
  @override
  String get note =>
      'Desactivado de forma predeterminada: un archivo del repositorio elige lo que se instala en este Mac.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$es extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'En config.yaml: toolchains enumerados directamente';
  @override
  String get note =>
      'No se necesita archivo en el repositorio. Estas versiones se aplican a todos los repositorios coincidentes.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$es extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml aplicado';
  @override
  String get project => 'Toolchains del proyecto';
  @override
  String get none => 'Sin toolchains';
  @override
  String get others => 'Sin toolchains preparados';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$es extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'Las versiones provienen de .kinhin/config.yml (o del antiguo .kinhin.yml) en el repositorio, en la rama/etiqueta de cada trabajo. Se usan los toolchains del proyecto de abajo cuando un repositorio no tiene un archivo utilizable.';
  @override
  String get repoFile =>
      'Las versiones provienen de .kinhin/config.yml (o del antiguo .kinhin.yml) en el repositorio, en la rama/etiqueta de cada trabajo. Sin un archivo utilizable, los trabajos usan la imagen base.';
  @override
  String get project =>
      'Se ignora el .kinhin/config.yml del repositorio (repo_file está desactivado); se aplican estas versiones.';
  @override
  String get none =>
      'Esta entrada de proyecto no tiene toolchains y repo_file está desactivado: los trabajos usan la imagen base.';
  @override
  String get others =>
      'Sin toolchains preparados: los trabajos usan la imagen base (aún pueden ejecutar `kinhin-toolchain install` en cada trabajo).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$es extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'Dos lenguajes fijados. Los repositorios que resuelven al mismo conjunto comparten una imagen.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$es extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'App web con pnpm y Playwright';
  @override
  String get note => 'pnpm y Playwright necesitan Node, por eso también se incluye node.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$es extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Stack de Flutter';
  @override
  String get note => 'macOS y Linux. La versión después de @ es la versión del SDK de Flutter.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$es extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native con Node)';
  @override
  String get note => 'El stack de expo necesita Node, por eso node está en specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$es extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM con Gradle';
  @override
  String get note => 'gradle necesita un JDK, por eso también se incluye java.';
}
