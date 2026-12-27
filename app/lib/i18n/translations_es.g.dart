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
  late final _Translations$time$es time = _Translations$time$es._(_root);
  @override
  late final _Translations$runtimes$es runtimes = _Translations$runtimes$es._(_root);
  @override
  late final _Translations$phases$es phases = _Translations$phases$es._(_root);
  @override
  late final _Translations$failures$es failures = _Translations$failures$es._(_root);
  @override
  late final _Translations$daemonStart$es daemonStart = _Translations$daemonStart$es._(_root);
  @override
  late final _Translations$jobs$es jobs = _Translations$jobs$es._(_root);
  @override
  late final _Translations$accounts$es accounts = _Translations$accounts$es._(_root);
  @override
  late final _Translations$diagnostics$es diagnostics = _Translations$diagnostics$es._(_root);
  @override
  late final _Translations$fleet$es fleet = _Translations$fleet$es._(_root);
  @override
  late final _Translations$intents$es intents = _Translations$intents$es._(_root);
  @override
  late final _Translations$isolation$es isolation = _Translations$isolation$es._(_root);
  @override
  late final _Translations$menu$es menu = _Translations$menu$es._(_root);
  @override
  late final _Translations$pipeline$es pipeline = _Translations$pipeline$es._(_root);
  @override
  late final _Translations$runtimesPage$es runtimesPage = _Translations$runtimesPage$es._(_root);
  @override
  late final _Translations$settings$es settings = _Translations$settings$es._(_root);
  @override
  late final _Translations$setup$es setup = _Translations$setup$es._(_root);
  @override
  late final _Translations$system$es system = _Translations$system$es._(_root);
  @override
  late final _Translations$tasks$es tasks = _Translations$tasks$es._(_root);
  @override
  late final _Translations$toolchains$es toolchains = _Translations$toolchains$es._(_root);
  @override
  late final _Translations$tools$es tools = _Translations$tools$es._(_root);
  @override
  late final _Translations$tray$es tray = _Translations$tray$es._(_root);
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
  String get diagnostics => 'Diagnóstico';
  @override
  String get settings => 'Ajustes';
}

// Path: shell
class _Translations$shell$es extends Translations$shell$en {
  _Translations$shell$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'Abrir navegación';
  @override
  String get showSidebar => 'Mostrar barra lateral';
  @override
  String get hideSidebar => 'Ocultar barra lateral';
  @override
  String get sidebarNeedsRoom => 'Ensancha la ventana para mostrar la barra lateral';
  @override
  String get updateDaemon => 'Esta página necesita un daemon más reciente. Actualiza el daemon para usarla.';
  @override
  String get connecting => 'Conectando…';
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
  String deleteNamed({required Object name}) => 'Eliminar ${name}';
  @override
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => 'En curso';
  @override
  String get openFailed => 'No se pudo abrir';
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
  String less({required Object name}) => '${name}: menos';
  @override
  String more({required Object name}) => '${name}: más';
  @override
  String get showValue => 'Mostrar valor';
  @override
  String get hideValue => 'Ocultar valor';
}

// Path: time
class _Translations$time$es extends Translations$time$en {
  _Translations$time$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} s';
  @override
  String minutes({required Object n}) => '${n} min';
  @override
  String hours({required Object h, required Object m}) => '${h} h ${m} min';
  @override
  String days({required Object d, required Object h}) => '${d} d ${h} h';
}

// Path: runtimes
class _Translations$runtimes$es extends Translations$runtimes$en {
  _Translations$runtimes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (contenedor de Apple)';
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
  String get cloning => 'clonando';
  @override
  String get booting => 'arrancando';
  @override
  String get registering => 'registrándose';
  @override
  String get warm => 'precalentada';
  @override
  String get ready => 'lista';
  @override
  String get busy => 'ocupada';
  @override
  String get deleting => 'eliminándose';
  @override
  String get failed => 'error';
}

// Path: failures
class _Translations$failures$es extends Translations$failures$en {
  _Translations$failures$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'el daemon no está en ejecución';
  @override
  String pathTooLong({required Object path}) => 'la ruta de su socket es demasiado larga: ${path}';
  @override
  String timedOut({required Object seconds}) => 'sin respuesta en ${seconds} s';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => 'no se pudo leer su respuesta (${detail})';
  @override
  String get tooOld => 'el daemon es más antiguo que esta app: actualízalo';
  @override
  String get configChanged => 'config.yaml cambió mientras tanto. Se volvió a leer; compruébalo e inténtalo de nuevo';
  @override
  String get cliMissing => 'esta compilación de kinhin no incluye la herramienta de línea de comandos';
  @override
  String get cliTooOld => 'la herramienta de línea de comandos de esta app aún no puede hacer eso';
  @override
  String get stopped => 'se canceló';
}

// Path: daemonStart
class _Translations$daemonStart$es extends Translations$daemonStart$en {
  _Translations$daemonStart$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Iniciar daemon';
  @override
  String get stillStarting => 'El daemon en segundo plano aún se está iniciando. Vuelve a abrir kinhin en un minuto.';
  @override
  String failed({required Object reason}) => 'kinhin no pudo iniciar su daemon en segundo plano: ${reason}';
  @override
  String get noAnswer => 'no responde';
  @override
  String get needsMove =>
      'kinhin no pudo iniciar su daemon en segundo plano: mueve kinhin a la carpeta Aplicaciones y vuelve a abrirlo.';
}

// Path: jobs
class _Translations$jobs$es extends Translations$jobs$en {
  _Translations$jobs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'En curso…';
  @override
  String get succeeded => 'Listo.';
  @override
  String failed({required Object reason}) => 'Falló: ${reason}';
  @override
  String byHand({required Object command}) => '\nTambién puedes ejecutar esto en Terminal: ${command}';
  @override
  String byHandMachine({required Object command}) => '\nTambién puedes ejecutar esto en un terminal: ${command}';
  @override
  String get cancelled => 'Cancelado.';
  @override
  String lost({required Object reason}) => 'Sin noticias por el momento: ${reason}';
  @override
  String get cancelFailed => 'No se pudo detener';
}

// Path: accounts
class _Translations$accounts$es extends Translations$accounts$en {
  _Translations$accounts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$es subtitle = _Translations$accounts$subtitle$es._(_root);
  @override
  String configProblem({required Object reason}) =>
      'config.yaml tiene un problema: ${reason}. Corrígelo en Entornos de ejecución → Editar YAML.';
  @override
  String get openConfig => 'Abrir configuración';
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

// Path: diagnostics
class _Translations$diagnostics$es extends Translations$diagnostics$en {
  _Translations$diagnostics$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Estado, registros, benchmarks y herramientas en un solo lugar.';
  @override
  String get sections => 'Secciones de Diagnóstico';
  @override
  String ago({required Object time}) => 'hace ${time}';
  @override
  late final _Translations$diagnostics$panes$es panes = _Translations$diagnostics$panes$es._(_root);
  @override
  late final _Translations$diagnostics$health$es health = _Translations$diagnostics$health$es._(_root);
  @override
  late final _Translations$diagnostics$checks$es checks = _Translations$diagnostics$checks$es._(_root);
  @override
  late final _Translations$diagnostics$posture$es posture = _Translations$diagnostics$posture$es._(_root);
  @override
  late final _Translations$diagnostics$healing$es healing = _Translations$diagnostics$healing$es._(_root);
  @override
  late final _Translations$diagnostics$outcomes$es outcomes = _Translations$diagnostics$outcomes$es._(_root);
  @override
  late final _Translations$diagnostics$keychain$es keychain = _Translations$diagnostics$keychain$es._(_root);
  @override
  late final _Translations$diagnostics$logs$es logs = _Translations$diagnostics$logs$es._(_root);
  @override
  late final _Translations$diagnostics$suites$es suites = _Translations$diagnostics$suites$es._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$es benchmarks = _Translations$diagnostics$benchmarks$es._(_root);
  @override
  late final _Translations$diagnostics$containers$es containers = _Translations$diagnostics$containers$es._(_root);
  @override
  late final _Translations$diagnostics$tools$es tools = _Translations$diagnostics$tools$es._(_root);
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
  late final _Translations$fleet$actionNamed$es actionNamed = _Translations$fleet$actionNamed$es._(_root);
  @override
  late final _Translations$fleet$actionFailed$es actionFailed = _Translations$fleet$actionFailed$es._(_root);
  @override
  late final _Translations$fleet$notes$es notes = _Translations$fleet$notes$es._(_root);
  @override
  late final _Translations$fleet$reloadConfig$es reloadConfig = _Translations$fleet$reloadConfig$es._(_root);
  @override
  late final _Translations$fleet$stopFleet$es stopFleet = _Translations$fleet$stopFleet$es._(_root);
  @override
  late final _Translations$fleet$pauseFleet$es pauseFleet = _Translations$fleet$pauseFleet$es._(_root);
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
  @override
  String get daemonBadge => 'daemon en segundo plano';
  @override
  late final _Translations$fleet$eta$es eta = _Translations$fleet$eta$es._(_root);
}

// Path: intents
class _Translations$intents$es extends Translations$intents$en {
  _Translations$intents$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$es status = _Translations$intents$status$es._(_root);
  @override
  late final _Translations$intents$pause$es pause = _Translations$intents$pause$es._(_root);
  @override
  late final _Translations$intents$resume$es resume = _Translations$intents$resume$es._(_root);
  @override
  late final _Translations$intents$start$es start = _Translations$intents$start$es._(_root);
  @override
  late final _Translations$intents$stop$es stop = _Translations$intents$stop$es._(_root);
  @override
  late final _Translations$intents$vm$es vm = _Translations$intents$vm$es._(_root);
  @override
  late final _Translations$intents$diagnosis$es diagnosis = _Translations$intents$diagnosis$es._(_root);
  @override
  late final _Translations$intents$autoResume$es autoResume = _Translations$intents$autoResume$es._(_root);
  @override
  late final _Translations$intents$doctor$es doctor = _Translations$intents$doctor$es._(_root);
  @override
  late final _Translations$intents$failed$es failed = _Translations$intents$failed$es._(_root);
}

// Path: isolation
class _Translations$isolation$es extends Translations$isolation$en {
  _Translations$isolation$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Cómo se mantienen separados los trabajos y las tareas de tu Mac y entre sí.';
  @override
  String get subtitleMachine => 'Cómo se mantienen separados los trabajos y las tareas de este equipo y entre sí.';
  @override
  String get openConfig => 'Abrir config.yaml';
  @override
  String get saveFailed => 'No se pudo guardar el ajuste';
  @override
  String get unchecked =>
      'El daemon no puede saber si las tareas en sandbox pueden ejecutarse aquí, así que nada de esta lista cuenta como listo.';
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

// Path: menu
class _Translations$menu$es extends Translations$menu$en {
  _Translations$menu$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$es app = _Translations$menu$app$es._(_root);
  @override
  late final _Translations$menu$edit$es edit = _Translations$menu$edit$es._(_root);
  @override
  late final _Translations$menu$window$es window = _Translations$menu$window$es._(_root);
  @override
  late final _Translations$menu$help$es help = _Translations$menu$help$es._(_root);
}

// Path: pipeline
class _Translations$pipeline$es extends Translations$pipeline$en {
  _Translations$pipeline$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job}: pasos';
  @override
  String minutes({required Object m, required Object s}) => '${m} min ${s} s';
  @override
  String timeLeft({required Object time}) => 'quedan ≈ ${time}';
  @override
  late final _Translations$pipeline$states$es states = _Translations$pipeline$states$es._(_root);
  @override
  String get waiting => 'pendiente';
  @override
  String runningFor({required Object time}) => 'En ejecución desde hace ${time}';
  @override
  String get finishedNow => 'terminó ahora mismo';
  @override
  String finishedAgo({required Object time}) => 'terminó hace ${time}';
  @override
  String get thisVm => 'esta VM';
  @override
  String get thisVmMachine => 'esta instancia';
  @override
  String runner({required Object name}) => 'Runner ${name}';
  @override
  String get loading => 'Cargando…';
  @override
  String get none => 'No se está ejecutando ningún trabajo en esta VM.';
  @override
  String get noneMachine => 'No se está ejecutando ningún trabajo en esta instancia.';
  @override
  String get ended => 'Este trabajo ha terminado; se muestra su último estado conocido.';
  @override
  String jobsOnly({required Object forge}) => '${forge} informa de trabajos, no de pasos individuales.';
  @override
  String noSteps({required Object forge}) => '${forge} no ofrece los pasos de este trabajo.';
  @override
  String get stepsNote =>
      'Los pasos se cargan desde la forja. Usa «Abrir en el navegador» para ver el registro completo.';
  @override
  String get wholeJob => 'Salida del trabajo completo';
  @override
  String get live => 'en directo';
  @override
  String get loadingOutput => 'Cargando salida…';
  @override
  String get notStarted => 'Aún no se ha iniciado.';
  @override
  String noJobOutput({required Object forge}) => '${forge} aún no tiene salida para este trabajo.';
  @override
  String noStepOutput({required Object forge}) => '${forge} aún no tiene salida para este paso.';
  @override
  String get noOutput => 'Aún no hay salida.';
  @override
  String get truncated => 'Se muestra solo la salida más reciente.';
  @override
  String get allJobs => 'Todos los trabajos';
  @override
  String get steps => 'Pasos';
  @override
  String get openInBrowser => 'Abrir en el navegador';
  @override
  String get openFailed => 'No se pudo abrir el navegador';
}

// Path: runtimesPage
class _Translations$runtimesPage$es extends Translations$runtimesPage$en {
  _Translations$runtimesPage$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Dónde se ejecutan los trabajos, cuántos y cómo se distribuyen.';
  @override
  late final _Translations$runtimesPage$configProblem$es configProblem = _Translations$runtimesPage$configProblem$es._(
    _root,
  );
  @override
  String get editYaml => 'Editar YAML…';
  @override
  String get updateFailed => 'No se pudo actualizar la configuración de enrutamiento';
  @override
  String labels({required Object labels}) => 'etiquetas: ${labels}';
  @override
  String get thisMachine => 'Host (este equipo)';
  @override
  String get thisMac => 'Host (este Mac)';
  @override
  String get appleContainer => 'Contenedor de Apple';
  @override
  late final _Translations$runtimesPage$capacity$es capacity = _Translations$runtimesPage$capacity$es._(_root);
  @override
  late final _Translations$runtimesPage$idle$es idle = _Translations$runtimesPage$idle$es._(_root);
  @override
  late final _Translations$runtimesPage$apply$es apply = _Translations$runtimesPage$apply$es._(_root);
  @override
  late final _Translations$runtimesPage$split$es split = _Translations$runtimesPage$split$es._(_root);
  @override
  late final _Translations$runtimesPage$card$es card = _Translations$runtimesPage$card$es._(_root);
  @override
  late final _Translations$runtimesPage$tool$es tool = _Translations$runtimesPage$tool$es._(_root);
  @override
  late final _Translations$runtimesPage$image$es image = _Translations$runtimesPage$image$es._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$es rebuild = _Translations$runtimesPage$rebuild$es._(_root);
  @override
  late final _Translations$runtimesPage$images$es images = _Translations$runtimesPage$images$es._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$es tartLinux = _Translations$runtimesPage$tartLinux$es._(_root);
  @override
  late final _Translations$runtimesPage$docker$es docker = _Translations$runtimesPage$docker$es._(_root);
  @override
  late final _Translations$runtimesPage$pools$es pools = _Translations$runtimesPage$pools$es._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$es poolSheet = _Translations$runtimesPage$poolSheet$es._(_root);
  @override
  late final _Translations$runtimesPage$host$es host = _Translations$runtimesPage$host$es._(_root);
  @override
  late final _Translations$runtimesPage$routes$es routes = _Translations$runtimesPage$routes$es._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$es addRoute = _Translations$runtimesPage$addRoute$es._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$es editConfig = _Translations$runtimesPage$editConfig$es._(_root);
  @override
  late final _Translations$runtimesPage$install$es install = _Translations$runtimesPage$install$es._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$es homebrew = _Translations$runtimesPage$homebrew$es._(_root);
  @override
  late final _Translations$runtimesPage$linux$es linux = _Translations$runtimesPage$linux$es._(_root);
}

// Path: settings
class _Translations$settings$es extends Translations$settings$en {
  _Translations$settings$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'No se guardó: ${reason}';
  @override
  String get notApplied => 'Cambio de configuración no aplicado';
  @override
  String unreadableConfig({required Object reason}) =>
      'config.yaml tiene un problema: ${reason}. Corrígelo en Entornos de ejecución → Editar YAML.';
  @override
  String get stillSaving => 'Todavía se está guardando otro cambio: inténtalo de nuevo en un momento.';
  @override
  late final _Translations$settings$language$es language = _Translations$settings$language$es._(_root);
  @override
  late final _Translations$settings$launch$es launch = _Translations$settings$launch$es._(_root);
  @override
  late final _Translations$settings$updates$es updates = _Translations$settings$updates$es._(_root);
  @override
  late final _Translations$settings$commandLine$es commandLine = _Translations$settings$commandLine$es._(_root);
  @override
  late final _Translations$settings$files$es files = _Translations$settings$files$es._(_root);
  @override
  late final _Translations$settings$telemetry$es telemetry = _Translations$settings$telemetry$es._(_root);
  @override
  late final _Translations$settings$alerts$es alerts = _Translations$settings$alerts$es._(_root);
  @override
  late final _Translations$settings$webhook$es webhook = _Translations$settings$webhook$es._(_root);
  @override
  late final _Translations$settings$daemon$es daemon = _Translations$settings$daemon$es._(_root);
  @override
  late final _Translations$settings$sandbox$es sandbox = _Translations$settings$sandbox$es._(_root);
  @override
  late final _Translations$settings$reset$es reset = _Translations$settings$reset$es._(_root);
  @override
  late final _Translations$settings$feedback$es feedback = _Translations$settings$feedback$es._(_root);
  @override
  late final _Translations$settings$support$es support = _Translations$settings$support$es._(_root);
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
  String badge({required Object n, required Object total}) => 'Paso ${n} de ${total}';
  @override
  late final _Translations$setup$steps$es steps = _Translations$setup$steps$es._(_root);
  @override
  late final _Translations$setup$subtitles$es subtitles = _Translations$setup$subtitles$es._(_root);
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
  String get buildFailed => 'No se pudo iniciar la compilación';
  @override
  String notSaved({required Object reason}) => 'No se guardó: ${reason}';
  @override
  late final _Translations$setup$review$es review = _Translations$setup$review$es._(_root);
  @override
  late final _Translations$setup$runsOn$es runsOn = _Translations$setup$runsOn$es._(_root);
  @override
  late final _Translations$setup$tune$es tune = _Translations$setup$tune$es._(_root);
}

// Path: system
class _Translations$system$es extends Translations$system$en {
  _Translations$system$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin requiere atención';
  @override
  String get notResponding => 'La flota de kinhin no responde';
  @override
  String get fixedProblem => 'kinhin corrigió un problema';
  @override
  String taskFailed({required Object name}) => 'La tarea ${name} falló';
  @override
  String taskMissed({required Object name}) => 'La tarea ${name} perdió una ejecución';
  @override
  String get servingJobs => 'kinhin está atendiendo trabajos de CI';
  @override
  late final _Translations$system$failure$es failure = _Translations$system$failure$es._(_root);
  @override
  String updateFound({required Object version}) => 'kinhin ${version} está disponible';
  @override
  String get updateHint => 'Abre Ajustes para instalarlo.';
}

// Path: tasks
class _Translations$tasks$es extends Translations$tasks$en {
  _Translations$tasks$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Trabajos Cron y tareas puntuales, cada una se ejecuta por separado.';
  @override
  String get newTask => 'Nueva tarea…';
  @override
  String get runCommand => 'Ejecutar un comando…';
  @override
  String get stopped =>
      'El daemon de kinhin no está en ejecución, así que no se iniciará ninguna tarea programada. Las ejecuciones omitidas siguen el ajuste de omisión de cada tarea cuando vuelve.';
  @override
  String get openDaemonSettings => 'Abrir ajustes del daemon';
  @override
  String get readOnly => 'Las tareas son de solo lectura hasta que vuelva el daemon.';
  @override
  String get openConfig => 'Abrir config.yaml';
  @override
  String get needsNewer =>
      'Las tareas se ejecutan en este daemon, pero para agregar, cambiar y comprobar una en la app se necesita uno más reciente. Hasta entonces, escribe las tareas en config.yaml.';
  @override
  late final _Translations$tasks$empty$es empty = _Translations$tasks$empty$es._(_root);
  @override
  String caughtUp({required Object name}) =>
      'Se omitió una ejecución programada. ${name} se ejecutó una vez para ponerse al día.';
  @override
  String missedRun({required Object name}) =>
      '${name} omitió una ejecución programada mientras kinhin no estaba en ejecución.';
  @override
  String get seeRun => 'Ver ejecución';
  @override
  late final _Translations$tasks$gallery$es gallery = _Translations$tasks$gallery$es._(_root);
  @override
  late final _Translations$tasks$tiles$es tiles = _Translations$tasks$tiles$es._(_root);
  @override
  late final _Translations$tasks$list$es list = _Translations$tasks$list$es._(_root);
  @override
  String get select => 'Selecciona una tarea';
  @override
  String get back => '‹ Todas las tareas';
  @override
  String get runNow => 'Ejecutar ahora';
  @override
  String runNamed({required Object name}) => 'Ejecutar ${name} ahora';
  @override
  String get edit => 'Editar…';
  @override
  String get cancelRun => 'Cancelar ejecución';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · próxima ejecución ${time}';
  @override
  late final _Translations$tasks$running$es running = _Translations$tasks$running$es._(_root);
  @override
  late final _Translations$tasks$places$es places = _Translations$tasks$places$es._(_root);
  @override
  late final _Translations$tasks$states$es states = _Translations$tasks$states$es._(_root);
  @override
  late final _Translations$tasks$triggers$es triggers = _Translations$tasks$triggers$es._(_root);
  @override
  late final _Translations$tasks$reasons$es reasons = _Translations$tasks$reasons$es._(_root);
  @override
  late final _Translations$tasks$schedule$es schedule = _Translations$tasks$schedule$es._(_root);
  @override
  late final _Translations$tasks$time$es time = _Translations$tasks$time$es._(_root);
  @override
  late final _Translations$tasks$bytes$es bytes = _Translations$tasks$bytes$es._(_root);
  @override
  late final _Translations$tasks$overlap$es overlap = _Translations$tasks$overlap$es._(_root);
  @override
  late final _Translations$tasks$whenMissed$es whenMissed = _Translations$tasks$whenMissed$es._(_root);
  @override
  late final _Translations$tasks$check$es check = _Translations$tasks$check$es._(_root);
  @override
  late final _Translations$tasks$history$es history = _Translations$tasks$history$es._(_root);
  @override
  late final _Translations$tasks$log$es log = _Translations$tasks$log$es._(_root);
  @override
  late final _Translations$tasks$artifacts$es artifacts = _Translations$tasks$artifacts$es._(_root);
  @override
  late final _Translations$tasks$settings$es settings = _Translations$tasks$settings$es._(_root);
  @override
  late final _Translations$tasks$isolationDetail$es isolationDetail = _Translations$tasks$isolationDetail$es._(_root);
  @override
  late final _Translations$tasks$failures$es failures = _Translations$tasks$failures$es._(_root);
  @override
  late final _Translations$tasks$form$es form = _Translations$tasks$form$es._(_root);
  @override
  late final _Translations$tasks$command$es command = _Translations$tasks$command$es._(_root);
}

// Path: toolchains
class _Translations$toolchains$es extends Translations$toolchains$en {
  _Translations$toolchains$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Lo que tiene instalado cada imagen de runner.';
  @override
  String configProblem({required Object reason}) =>
      'config.yaml tiene un problema: ${reason}. Corrígelo en Entornos de ejecución → Editar YAML.';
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

// Path: tools
class _Translations$tools$es extends Translations$tools$en {
  _Translations$tools$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$es workflow = _Translations$tools$workflow$es._(_root);
  @override
  late final _Translations$tools$video$es video = _Translations$tools$video$es._(_root);
}

// Path: tray
class _Translations$tray$es extends Translations$tray$en {
  _Translations$tray$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$es label = _Translations$tray$label$es._(_root);
  @override
  String get needsSetup => 'Falta configurar: abre la pestaña Configuración';
  @override
  late final _Translations$tray$status$es status = _Translations$tray$status$es._(_root);
  @override
  String get instances => 'VMs';
  @override
  String get instancesMachine => 'Instancias';
  @override
  String get noInstances => '  (sin VMs)';
  @override
  String get noInstancesMachine => '  (sin instancias)';
  @override
  String get deleteHint => '(haz clic en una VM para eliminarla: primero pide confirmación)';
  @override
  String get deleteHintMachine => '(haz clic en una instancia para eliminarla: primero pide confirmación)';
  @override
  String taskRunning({required Object name, required Object place}) => '  En ejecución: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  Siguiente: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  Último fallo: ${name} · ${time}';
  @override
  String get notScheduled => '  Sin programar: el daemon no está en ejecución';
  @override
  String get runTask => 'Ejecutar tarea';
  @override
  String get runFailed => 'No se pudo solicitar la ejecución';
  @override
  String get openTasks => 'Abrir tareas…';
  @override
  String get open => 'Abrir Kinhin';
  @override
  String get setup => 'Configuración…';
  @override
  String get settings => 'Ajustes…';
  @override
  String get start => 'Iniciar flota';
  @override
  String get stop => 'Detener flota';
  @override
  String get pause => 'Pausar flota';
  @override
  String get resume => 'Reanudar flota';
  @override
  String update({required Object version}) => 'Actualización disponible: kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (actualizado)';
  @override
  String get logs => 'Abrir registros';
  @override
  String get support => 'Apoyar a kinhin…';
  @override
  String get quit => 'Salir';
  @override
  String taskWaiting({required Object name, required Object place}) => '  En espera: ${name} · ${place}';
  @override
  String restart({required Object version}) => 'Reiniciar kinhin para usar ${version}…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$es extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'De dónde toma kinhin los trabajos. Los tokens se guardan en tu Llavero, nunca en un archivo.';
  @override
  String get computer =>
      'De dónde toma kinhin los trabajos. Los tokens se guardan en el almacén de credenciales de este equipo, nunca en config.yaml.';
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
  String needsScope({required Object field}) =>
      'Rellena primero “${field}”: kinhin solo puede comprobar este token junto con ese dato.';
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
  String notInUse({required Object reason}) => 'Token guardado ✓, pero la flota aún no lo usa: ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'No se pudo guardar el token: ${reason}';
  @override
  String notSaved({required Object reason}) => 'No se guardó: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'No se pudo eliminar: ${reason}';
  @override
  late final _Translations$accounts$status$probe$es probe = _Translations$accounts$status$probe$es._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$es extends Translations$accounts$card$en {
  _Translations$accounts$card$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'Dirección del servidor';
  @override
  String serverOf({required Object forge}) => 'Dirección del servidor de ${forge}';
  @override
  String get token => 'Token de acceso';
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
  String get showRepositories => 'Mostrar los repositorios que el token puede ver';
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
  String get gitea => 'https://gitea.example.com';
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
  String get hidden => 'El formulario para agregar está oculto hasta que se pueda cargar config.yaml.';
  @override
  String get add => 'Agregar una cuenta';
  @override
  String get forge => 'Forja';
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
  @override
  String nameTaken({required Object name}) => 'ya existe una cuenta llamada “${name}”';
}

// Path: accounts.needs
class _Translations$accounts$needs$es extends Translations$accounts$needs$en {
  _Translations$accounts$needs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Se necesitan permisos del token';
  @override
  String get create => 'Crear token…';
  @override
  String createFor({required Object kind}) => 'Crear token: ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$es kinds = _Translations$accounts$needs$kinds$es._(_root);
  @override
  late final _Translations$accounts$needs$github$es github = _Translations$accounts$needs$github$es._(_root);
  @override
  late final _Translations$accounts$needs$gitea$es gitea = _Translations$accounts$needs$gitea$es._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$es gitlab = _Translations$accounts$needs$gitlab$es._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$es buildkite = _Translations$accounts$needs$buildkite$es._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$es azuredevops = _Translations$accounts$needs$azuredevops$es._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$es bitbucket = _Translations$accounts$needs$bitbucket$es._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$es extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get health => 'Estado';
  @override
  String get logs => 'Registros';
  @override
  String get benchmarks => 'Benchmarks';
  @override
  String get containers => 'Contenedores';
  @override
  String get tools => 'Herramientas';
  @override
  String get isolation => 'Aislamiento';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$es extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Estado';
  @override
  String get posture => 'Situación del aislamiento';
  @override
  String get recheck => 'Volver a comprobar';
  @override
  String get probingMac => 'Examinando este Mac…';
  @override
  String get probingMachine => 'Examinando este equipo…';
  @override
  String checked({required Object time}) => 'Comprobado: ${time}';
  @override
  String get whenProbed => 'se examina al abrir Diagnóstico';
  @override
  String get none => 'ninguna';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$es extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} núcleos · ${memory} GB de RAM · ${disk} GB libres · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} núcleos · ${memory} GB de RAM · ${disk} GB libres · Intel';
  @override
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} núcleos · ${memory} GB de RAM · ${disk} GB libres';
  @override
  String get clt => 'Herramientas de línea de comandos';
  @override
  String get tart => 'Tart (VMs de macOS)';
  @override
  String get healthy => 'en buen estado';
  @override
  String fix({required Object command}) => 'Corrección: ${command}';
  @override
  String get baseImage => 'Imagen base (VMs de macOS)';
  @override
  String get container => 'Contenedor de Apple (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'listo — imagen ${image}';
  @override
  String containerImageMissing({required Object image}) => 'la imagen ${image} aún no está compilada';
  @override
  String dockerImageMissing({required Object image}) =>
      'la imagen ${image} aún no está compilada (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'no compatible con este Mac: ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'no compatible con este equipo: ${reason}';
  @override
  String get dockerNotEnabled => 'instalado, sin activar para trabajos de Linux (actívalo en Entornos de ejecución)';
  @override
  String get dockerNotInstalled =>
      'no instalado: opcional, ejecuta trabajos de Linux (instálalo desde Entornos de ejecución)';
  @override
  String get images => 'Uso de disco de imágenes';
  @override
  String get unusedImages => 'Imágenes sin usar';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count}, hasta ${size}';
  @override
  String get capacity => 'Capacidad';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} slots de trabajo — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '${vms} instancias · ${slots} slots de trabajo — ${limit}';
  @override
  String get diskPressure => 'Presión de disco';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) =>
      '${free} GB libres; una instancia nueva de ${runtime} necesita ${disk} GB + ${reserve} GB de reserva: la flota retiene los inicios';
  @override
  String get isolation => 'Aislamiento y transporte';
  @override
  String get isolationFine => 'No se encontró nada que lo debilite';
  @override
  String isolationRefused({required Object names}) => 'No se inicia ningún runner para: ${names}';
  @override
  String get blockedTasks => 'Tareas que no pueden ejecutarse';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
  @override
  String softnetMissing({required Object fix}) =>
      'Softnet es necesario pero no está instalado: ${fix}. Las VM de runners no arrancarán.';
  @override
  String get softnetOn => 'Softnet activado: las VMs de runner están aisladas entre sí y de la red local';
  @override
  String get softnetStrict => 'Softnet activado solo para VM strict: las demás VM de runners comparten red';
  @override
  String get softnetOff => 'Softnet desactivado: las VMs de runner comparten una red';
  @override
  String get toolchainCache => 'Caché de toolchains';
  @override
  String cached({required Object size}) => '${size} en caché';
  @override
  String cachedEmpty({required Object size}) =>
      '${size} en caché: compartida con los runners pero vacía (ejecuta image prepare)';
  @override
  String get projectImages => 'Imágenes de proyecto';
  @override
  String storage({required Object key}) => 'Almacenamiento · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · en ${mount} ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path}: ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path}: no se puede usar';
  @override
  String get hubCache => 'Caché de Docker Hub';
  @override
  String hubRunningAt({required Object address}) => 'en ejecución en ${address} ✓';
  @override
  String get hubRunning => 'en ejecución ✓';
  @override
  String hubProblem({required Object reason}) => 'no está en ejecución: ${reason}';
  @override
  String get hubIdle => 'no está en ejecución: se inicia con el primer runner de Docker';
  @override
  String hubCached({required Object size, required Object folder}) => '${size} en caché en ${folder}';
  @override
  String hubEmpty({required Object folder}) => 'nada en caché en ${folder}';
  @override
  String get hubTtlOff => 'TTL desactivado: nada caduca';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) =>
      'config.yaml indica ${time}; se aplica la próxima vez que se inicie la caché';
  @override
  String hubBroken({required Object count}) =>
      'EN MAL ESTADO: entradas dañadas: ${count}. Sus descargas fallan con unexpected EOF; el próximo runner de Docker las elimina para que se vuelvan a descargar.';
  @override
  String hubExamples({required Object names}) => 'p. ej. ${names}';
  @override
  String get hubIntact => 'entradas intactas ✓';
  @override
  String get notChecked => 'Sin comprobar';
  @override
  String notCheckedDetail({required Object names}) => 'Este daemon no comprueba: ${names}';
  @override
  late final _Translations$diagnostics$checks$parts$es parts = _Translations$diagnostics$checks$parts$es._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$es extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'necesario pero no instalado: las VM no arrancarán';
  @override
  String get softnetOn => 'activado: las VMs de runner no pueden acceder unas a otras ni a tu red local';
  @override
  String get softnetStrict => 'activado solo para VM strict: las demás VM de runners comparten red';
  @override
  String get softnetOff => 'desactivado: las VMs de runner pueden acceder unas a otras y a tu red local';
  @override
  String get notChecked => 'este daemon no lo comprueba';
  @override
  String get engine => 'Motor del sandbox';
  @override
  String get engineUnused => 'sin comprobar: nada en la configuración usa el sandbox';
  @override
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: '${n} instalado',
    many: '${n} instalados',
    other: '${n} instalados',
  );
  @override
  String get usersBroken => 'instalados, con problemas';
  @override
  String get usersNeeded => 'no instalados: una tarea los necesita';
  @override
  String get sharedGuests => 'Invitados compartidos';
  @override
  String sharedGuestsDetail({required Object names}) =>
      'los runners pueden leer las credenciales de los demás: ${names}';
  @override
  String get unisolated => 'Rutas y tareas sin aislamiento';
  @override
  String get sharedCache => 'Caché de toolchains compartida';
  @override
  String get sharedCacheWritable => 'los trabajos con isolation: none pueden escribir en ella';
  @override
  String get sharedCacheSafe => 'ningún trabajo escribe directamente en la caché compartida';
  @override
  String get runnerSandbox => 'Sandbox de runners';
  @override
  String get runnerSandboxOn => 'activado — cada runner de un invitado Linux no strict va en su sandbox';
  @override
  String get off => 'desactivado';
  @override
  String get hostileSuite => 'Batería de pruebas con trabajos hostiles';
  @override
  String get hostileSuiteDetail =>
      'ejecutada — una tarea en el sandbox que se ejecuta como tú puede leer las variables de tus otros programas (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun =>
      'resistió en Linux en un contenedor en la nube; aún sin probar en una máquina física (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$es extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Reparación';
  @override
  String get off => 'Desactivado: kinhin no corrige los problemas por sí solo (healing.enabled es false).';
  @override
  String get automatic => 'Las correcciones seguras se ejecutan automáticamente; las demás esperan tu aprobación.';
  @override
  String get approvalOnly => 'Solo con aprobación: cada corrección espera tu confirmación.';
  @override
  String advisor({required Object name}) => 'Asesor: ${name}';
  @override
  String get noAdvisor => 'Solo reglas: no hay asesor disponible.';
  @override
  String get waiting => 'Esperando tu aprobación';
  @override
  String get needsYou => 'Requiere tu intervención';
  @override
  String get fixing => 'Corrigiendo ahora';
  @override
  String get recent => 'Recientes';
  @override
  String get quiet => 'Por ahora no hay nada que corregir.';
  @override
  String get approve => 'Aprobar';
  @override
  String reasoning({required Object text}) => 'Razonamiento del asesor: ${text}';
  @override
  String approveFailed({required Object id}) => 'No se pudo aprobar la corrección ${id}';
  @override
  String dismissFailed({required Object id}) => 'No se pudo descartar ${id}';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$es extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'Requiere aprobación';
  @override
  String get running => 'En ejecución';
  @override
  String get succeeded => 'Corregido';
  @override
  String get failed => 'Falló la corrección';
  @override
  String get surfaced => 'Requiere tu intervención';
  @override
  String get dismissed => 'Descartado';
  @override
  String get resolved => 'Desapareció';
  @override
  String get expired => 'Caducado';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$es extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Acceso al Llavero';
  @override
  String get subtitle =>
      'Restaura el acceso de esta compilación a los tokens guardados por una compilación anterior. Haz clic en «Permitir siempre» en cada solicitud.';
  @override
  String get restore => 'Restaurar el acceso al Llavero';
  @override
  String get restoring => 'Restaurando…';
  @override
  String get failed => 'No se pudo restaurar el acceso al Llavero';
  @override
  String get environment => 'Modo de entorno: no hay acceso al Llavero que reparar.';
  @override
  String get empty => 'No se encontraron elementos en el Llavero.';
  @override
  String restored({required Object count, required Object total}) =>
      'Se restauró el acceso a ${count} de ${total} elementos. Verificado en un proceso nuevo.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      'Restaurados ${count} de ${total}; siguen bloqueados: ${names}. Haz clic en «Permitir siempre» en cada solicitud y vuelve a intentarlo.';
  @override
  String unverified({required Object count, required Object total}) =>
      'Leídos ${count} de ${total} elementos mediante la solicitud. No se pudo verificar en un proceso nuevo.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      'Leídos ${count} de ${total} elementos; la solicitud falló para: ${names}. No se pudo verificar en un proceso nuevo. Haz clic en «Permitir siempre» en cada solicitud y vuelve a intentarlo.';
  @override
  String gone({required Object names}) => 'Ya no están en el Llavero: ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$es extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$logs$find$es find = _Translations$diagnostics$logs$find$es._(_root);
  @override
  String get title => 'Registros';
  @override
  String get search => 'Buscar en los registros (mensaje, componente, nivel)';
  @override
  String get searchShort => 'Buscar en los registros';
  @override
  String get level => 'Filtrar por nivel de registro';
  @override
  String get all => 'Todo';
  @override
  String get info => 'Info+';
  @override
  String get warnings => 'Advertencias+';
  @override
  String get errors => 'Errores';
  @override
  String get follow => 'Seguir';
  @override
  String lines({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} líneas',
    one: '${n} línea',
    other: '${n} líneas',
  );
  @override
  String matching({required Object n, required Object total}) => 'Líneas que coinciden: ${n} de ${total}';
  @override
  String get empty => 'Aún no hay líneas de registro.';
  @override
  String get noMatch => 'Ninguna línea coincide.';
  @override
  String get output => 'Salida del registro';
  @override
  String get openFolder => 'Abrir carpeta de registros';
  @override
  String get openFailed => 'No se pudo abrir la carpeta de registros';
  @override
  String notOpened({required Object path}) => 'Ninguna app abrió ${path}';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$es extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'Arranque';
  @override
  String get bootDetail => 'Cuánto tarda en arrancar cada entorno de ejecución';
  @override
  String get casual => 'Informal';
  @override
  String get casualDetail => 'E/S de archivos, git y una compilación de Swift en un invitado';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'Compilaciones de xcodebuild limpias e incrementales';
  @override
  String get large => 'Grande';
  @override
  String get largeDetail => 'Rendimiento de disco de varios gigabytes y de CPU multinúcleo';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get toolchainsDetail => 'Instalar, verificar y compilar con cada toolchain del catálogo';
  @override
  String get video => 'Video';
  @override
  String get videoDetail => 'Descarga de imágenes y compilaciones de video limpias y en caché en un contenedor';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$es extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ejecutar un benchmark';
  @override
  String get subtitleMac =>
      'Mide la rapidez con que arrancan los entornos de ejecución, se ejecutan las cargas de trabajo y se instalan los toolchains en este Mac. Las VMs y contenedores temporales se eliminan después.';
  @override
  String get subtitleMachine =>
      'Mide la rapidez con que arrancan los entornos de ejecución, se ejecutan las cargas de trabajo y se instalan los toolchains en este equipo. Los contenedores temporales se eliminan después.';
  @override
  String lastRun({required Object when, required Object chip}) => 'Última ejecución ${when} en ${chip}';
  @override
  String get quick => 'Rápido';
  @override
  String get thorough => 'Exhaustivo';
  @override
  String get run => 'Ejecutar…';
  @override
  String get toolchainsWarning =>
      'Una ejecución exhaustiva de toolchains instala todas las herramientas del catálogo en un invitado nuevo y tarda de 15 a 30 minutos o más.';
  @override
  String get confirmTitle => '¿Ejecutar el benchmark?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many:
        'La flota tiene ${n} VMs activas. Se pausa mientras se ejecuta el benchmark y se reanuda después; las VMs ocupadas terminan antes sus trabajos.',
    one:
        'La flota tiene ${n} VM activa. Se pausa mientras se ejecuta el benchmark y se reanuda después; las VMs ocupadas terminan antes sus trabajos.',
    other:
        'La flota tiene ${n} VMs activas. Se pausa mientras se ejecuta el benchmark y se reanuda después; las VMs ocupadas terminan antes sus trabajos.',
  );
  @override
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many:
        'La flota tiene ${n} instancias activas. Se pausa mientras se ejecuta el benchmark y se reanuda después; las instancias ocupadas terminan antes sus trabajos.',
    one:
        'La flota tiene ${n} instancia activa. Se pausa mientras se ejecuta el benchmark y se reanuda después; las instancias ocupadas terminan antes sus trabajos.',
    other:
        'La flota tiene ${n} instancias activas. Se pausa mientras se ejecuta el benchmark y se reanuda después; las instancias ocupadas terminan antes sus trabajos.',
  );
  @override
  String get confirmIdle => 'El benchmark crea VMs y contenedores temporales y los elimina al terminar.';
  @override
  String get confirmIdleMachine => 'El benchmark crea contenedores temporales y los elimina al terminar.';
  @override
  String get confirm => 'Ejecutar';
  @override
  String get startFailed => 'No se pudo iniciar el benchmark';
  @override
  String get cancelFailed => 'No se pudo detener el benchmark';
  @override
  String get readFailed => 'No se pudo leer ese informe';
  @override
  String get finished => 'Benchmark finalizado.';
  @override
  String get cancelled => 'Benchmark cancelado.';
  @override
  String get running => 'En ejecución';
  @override
  String get comparison => 'Comparación de arranque';
  @override
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'Mediana de ${n} ejecución',
    many: 'Mediana de ${n} ejecuciones',
    other: 'Mediana de ${n} ejecuciones',
  );
  @override
  String get median => 'Mediana por fase';
  @override
  String skipped({required Object reason}) => 'Omitido: ${reason}';
  @override
  String failed({required Object reason}) => 'Error: ${reason}';
  @override
  String get stepSkipped => 'omitido';
  @override
  String throughput({required Object size}) => '${size}/s';
  @override
  String get tool => 'Herramienta';
  @override
  String get install => 'Instalar';
  @override
  String get verify => 'Verificar';
  @override
  String get workload => 'Carga de trabajo';
  @override
  String sortBy({required Object column}) => 'Ordenar por ${column}';
  @override
  String get history => 'Historial';
  @override
  String get historyHint => 'Se conservan los informes más recientes; haz clic en uno para verlo.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$es extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'Herramienta';
  @override
  String get title => 'Contenedores';
  @override
  String get volumes => 'Volúmenes';
  @override
  String get appleContainer => 'Contenedor de Apple';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'No hay contenedores.';
  @override
  String get noVolumes => 'No hay volúmenes.';
  @override
  String get managed => 'Lo creó kinhin, así que solo se puede eliminar.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} no está instalado en este Mac. Instala Docker Desktop, OrbStack o colima, o la CLI container de Apple.';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} no está instalado en este equipo.';
  @override
  String get start => 'Iniciar';
  @override
  String get stop => 'Detener';
  @override
  String get restart => 'Reiniciar';
  @override
  String get delete => 'Eliminar…';
  @override
  String startNamed({required Object name}) => 'Iniciar contenedor ${name}';
  @override
  String stopNamed({required Object name}) => 'Detener contenedor ${name}';
  @override
  String restartNamed({required Object name}) => 'Reiniciar contenedor ${name}';
  @override
  String deleteNamed({required Object name}) => 'Eliminar contenedor ${name}';
  @override
  String deleteVolumeNamed({required Object name}) => 'Eliminar volumen ${name}';
  @override
  String deleteTitle({required Object name}) => '¿Eliminar el contenedor “${name}”?';
  @override
  String deleteMessage({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Esta acción no se puede deshacer.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Está en ejecución y se detendrá primero. Esta acción no se puede deshacer.';
  @override
  String deleted({required Object name}) => 'Contenedor “${name}” eliminado.';
  @override
  String deleteVolumeTitle({required Object name}) => '¿Eliminar el volumen “${name}”?';
  @override
  String get deleteVolumeMessage =>
      'El volumen y todos los datos almacenados en él se eliminarán de forma permanente. Esta acción no se puede deshacer.';
  @override
  String deletedVolume({required Object name}) => 'Volumen “${name}” eliminado.';
  @override
  String actionFailed({required Object name}) => 'No se pudo hacer eso con “${name}”';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$es extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'Probar un workflow';
  @override
  String get workflowSubtitle => 'Ejecuta un archivo de workflow en local antes de hacer push';
  @override
  String get chooseWorkflow => 'Elegir archivo de workflow…';
  @override
  String get videoTitle => 'Crear un video';
  @override
  String get videoSubtitle => 'Videos de lanzamiento creados en un contenedor';
  @override
  String get makeVideo => 'Crear un video…';
  @override
  String get videoHint => 'La primera compilación descarga la imagen de video.';
  @override
  String get notInDaemon => 'Este daemon aún no puede hacer esto.';
}

// Path: fleet.state
class _Translations$fleet$state$es extends Translations$fleet$state$en {
  _Translations$fleet$state$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Comprobando…';
  @override
  String get unreachable => 'No responde';
  @override
  String get stopped => 'Detenida';
  @override
  String get running => 'En ejecución';
  @override
  String get paused => 'En pausa';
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
  @override
  String get pipeline => 'Pipeline';
  @override
  String get viewJob => 'Ver trabajo';
  @override
  String get requeue => 'Reponer en cola';
  @override
  String get skip => 'Omitir';
  @override
  String get moveUp => 'Subir';
  @override
  String get moveDown => 'Bajar';
  @override
  String get stopTrying => 'Dejar de intentarlo';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$es extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'Iniciar la flota';
  @override
  String get starting => 'Iniciando la flota';
  @override
  String get stop => 'Detener la flota';
  @override
  String get stopping => 'Deteniendo la flota';
  @override
  String get pause => 'Pausar la flota';
  @override
  String get resume => 'Reanudar la flota';
  @override
  String runNext({required Object name}) => 'Ejecutar ${name} a continuación';
  @override
  String clearNext({required Object name}) => 'Quitar «Ejecutar siguiente» de ${name}';
  @override
  String pipeline({required Object id}) => 'Mostrar el pipeline de ${id}';
  @override
  String viewJob({required Object name}) => 'Ver trabajo ${name}';
  @override
  String requeue({required Object account}) => 'Reponer en cola los trabajos en cola de ${account}';
  @override
  String skip({required Object account}) => 'Omitir los trabajos en cola de ${account}';
  @override
  String get dismissDisk => 'Descartar el aviso de presión de disco';
  @override
  String get stopTrying => 'Dejar de intentar iniciar la flota';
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
  @override
  String pinJob({required Object name}) => 'No se pudo fijar ${name}';
  @override
  String unpinJob({required Object name}) => 'No se pudo quitar «Ejecutar siguiente» de ${name}';
  @override
  String get requeue => 'No se pudieron reponer en cola los trabajos en cola';
  @override
  String get skip => 'No se pudieron omitir los trabajos en cola';
  @override
  String get useConfig => 'No se pudo usar la nueva configuración';
}

// Path: fleet.notes
class _Translations$fleet$notes$es extends Translations$fleet$notes$en {
  _Translations$fleet$notes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Comprobando la flota…';
  @override
  String get stopped => 'La flota está detenida. Iníciala para que tome los trabajos en cola.';
  @override
  String get autoResume =>
      'La reanudación automática está activada: la flota se libera sola cuando la cola está vacía.';
  @override
  String autoResumeEvery({required Object seconds}) =>
      'La reanudación automática está activada: el motor vuelve a comprobar la cola cada ${seconds} s y reanuda cuando está vacía.';
  @override
  String get starting => 'Iniciando la flota… (controles desactivados)';
  @override
  String get stopping => 'Deteniendo la flota… (controles desactivados)';
  @override
  String get startDaemon =>
      'Esta compilación de kinhin no puede instalar el daemon en segundo plano. Ejecuta `kinhin daemon` en Terminal para iniciarlo.';
  @override
  String get startDaemonMachine =>
      'Esta compilación de kinhin no puede instalar el daemon en segundo plano. Ejecuta `kinhin daemon` en un terminal para iniciarlo.';
  @override
  String configProblem({required Object reason}) =>
      'El cambio de configuración se guardó, pero no se pudo aplicar: ${reason}. La flota sigue usando la configuración anterior.';
  @override
  String get updateDaemon => 'Ejecuta `kinhin daemon install` en Terminal para usar la versión de esta app.';
  @override
  String get updateDaemonMachine => 'Ejecuta `kinhin daemon install` en un terminal para usar la versión de esta app.';
  @override
  String retry({required Object time}) =>
      'kinhin volverá a intentar iniciarse por sí solo a las ${time}. No tienes que hacer nada.';
  @override
  String get configChanged =>
      'config.yaml se cambió fuera de la app y aún no está en uso. La flota sigue usando la configuración anterior.';
  @override
  String get useConfig => 'Usar la nueva configuración';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$es extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Usar la nueva configuración ahora?';
  @override
  String get message => 'La flota está en marcha. Sus trabajos e instancias continúan; no se detiene nada.';
  @override
  String get confirm => 'Usar ahora';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$es extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Detener la flota?';
  @override
  String get message =>
      'Esto elimina todos los runners y cancela cualquier trabajo que se esté ejecutando en ellos. Para dejar que terminen los trabajos en curso, pausa la flota en su lugar.';
  @override
  String get confirm => 'Detener flota';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$es extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Pausar la flota?';
  @override
  String get message => 'Los trabajos en curso terminan, pero no empieza ninguno nuevo hasta que reanudes la flota.';
  @override
  String get confirm => 'Pausar flota';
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
  @override
  String get messageMachine =>
      'Esto detiene la instancia y la elimina. Se cancela cualquier trabajo que se esté ejecutando en ella.';
}

// Path: fleet.summary
class _Translations$fleet$summary$es extends Translations$fleet$summary$en {
  _Translations$fleet$summary$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'Cola ${queue} · Deseados ${desired} · Límite ${cap}';
  @override
  String jobSlots({required Object n}) => '${n} slots de trabajo';
  @override
  String queueAge({required Object age}) => 'Antigüedad de la cola ${age}';
  @override
  String checkingEvery({required Object seconds}) => 'comprobación cada ${seconds} s';
  @override
  String slowed({required Object seconds, required Object reason}) => 'comprobación cada ${seconds} s (${reason})';
  @override
  String get budgetLow => 'Presupuesto de API bajo';
  @override
  String rateLimit({required Object time}) =>
      'El presupuesto de API de la forja se está agotando; se consulta con menos frecuencia hasta que se restablezca a las ${time}.';
  @override
  String get host => 'Host';
  @override
  String queued({required Object repos}) => 'en cola: ${repos}';
  @override
  String running({required Object repos}) => 'en ejecución: ${repos}';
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
  @override
  String jobs({required Object n, required Object names}) => '${n} trabajos: ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent} %';
  @override
  String memory({required Object used}) => 'RAM ${used} GB';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
  @override
  String unisolated({required Object summary}) => '${summary} · sin aislamiento';
  @override
  late final _Translations$fleet$lane$isolation$es isolation = _Translations$fleet$lane$isolation$es._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$es hostWarning = _Translations$fleet$lane$hostWarning$es._(_root);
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
  @override
  String get unnamed => 'Ejecutando un trabajo';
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
  @override
  String waiting({required Object time}) => 'en espera ${time}';
  @override
  String more({required Object n}) => '${n} más';
  @override
  String get noForges => 'No hay forjas conectadas: la cola siempre estará vacía.';
  @override
  String get none => 'No hay trabajos en espera.';
  @override
  String get pinnedNote =>
      'Los trabajos fijados tienen prioridad en el siguiente hueco de VM libre cuando su runtime puede asumirlo. La forja sigue decidiendo qué trabajo toma un runner.';
  @override
  String get pinnedNoteMachine =>
      'Los trabajos fijados tienen prioridad en el siguiente hueco de instancia libre cuando su runtime puede asumirlo. La forja sigue decidiendo qué trabajo toma un runner.';
  @override
  String get dragNote =>
      'Arrastra los trabajos fijados para decidir qué runtime tiene prioridad en el siguiente hueco de VM libre. La forja sigue decidiendo qué trabajo toma un runner.';
  @override
  String get dragNoteMachine =>
      'Arrastra los trabajos fijados para decidir qué runtime tiene prioridad en el siguiente hueco de instancia libre. La forja sigue decidiendo qué trabajo toma un runner.';
  @override
  String move({required Object name}) => 'Mover ${name}';
}

// Path: fleet.eta
class _Translations$fleet$eta$es extends Translations$fleet$eta$en {
  _Translations$fleet$eta$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Tiempo estimado de la cola';
  @override
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'A partir de ${n} trabajo terminado',
    many: 'A partir de ${n} trabajos terminados',
    other: 'A partir de ${n} trabajos terminados',
  );
  @override
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'último ${n} día',
    many: 'últimos ${n} días',
    other: 'últimos ${n} días',
  );
  @override
  String get building => 'Reuniendo muestras';
  @override
  String get empty => 'Aún sin datos';
  @override
  String get off => 'Desactivado';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
        n,
        one: '≈ ${time} para completar ${n} trabajo en cola',
        many: '≈ ${time} para completar ${n} trabajos en cola',
        other: '≈ ${time} para completar ${n} trabajos en cola',
      );
  @override
  String get nothingToClear => 'La cola está vacía: no hay nada que completar';
  @override
  String get blocked => 'Sin estimación: un trabajo en cola no tiene dónde ejecutarse';
  @override
  String typical({required Object mean, required Object median}) => 'Media ${mean} · mediana ${median}';
  @override
  String recorded({required Object n, required Object needed}) => '${n} de ${needed} trabajos terminados registrados';
  @override
  String buildingHint({required Object needed}) =>
      'La estimación aparece cuando hay ${needed} trabajos terminados registrados.';
  @override
  String get emptyHint => 'Aún no hay trabajos terminados registrados. Los tiempos aparecen a medida que terminan.';
  @override
  String get offHint => 'Pon eta.enabled: true en config.yaml para registrar los tiempos de los trabajos terminados.';
  @override
  late final _Translations$fleet$eta$confidence$es confidence = _Translations$fleet$eta$confidence$es._(_root);
  @override
  late final _Translations$fleet$eta$help$es help = _Translations$fleet$eta$help$es._(_root);
}

// Path: intents.status
class _Translations$intents$status$es extends Translations$intents$status$en {
  _Translations$intents$status$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'La flota está detenida.';
  @override
  String get paused => 'La flota está en pausa.';
  @override
  String get running => 'La flota está en ejecución.';
  @override
  String get autoResume => 'La reanudación automática está activada: liberará la flota cuando la cola esté vacía.';
  @override
  String autoResumeCadence({required Object seconds}) =>
      'La reanudación automática está activada: vuelve a comprobar la cola cada ${seconds} s y reanuda cuando está vacía.';
  @override
  String active({required Object active, required Object capacity}) => '${active} de ${capacity} VMs activas.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} trabajos en cola.',
    one: '${n} trabajo en cola.',
    other: '${n} trabajos en cola.',
  );
  @override
  String lastError({required Object error}) => 'Último error: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$es extends Translations$intents$pause$en {
  _Translations$intents$pause$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flota no está en ejecución, así que no hay nada que pausar.';
  @override
  String get already => 'La flota ya está en pausa.';
  @override
  String get done => 'En pausa. Los trabajos en ejecución terminan, pero no se iniciarán VMs nuevas.';
}

// Path: intents.resume
class _Translations$intents$resume$es extends Translations$intents$resume$en {
  _Translations$intents$resume$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'La flota no está en ejecución, así que no hay nada que reanudar.';
  @override
  String get already => 'La flota no está en pausa.';
  @override
  String get done => 'Reanudada.';
}

// Path: intents.start
class _Translations$intents$start$es extends Translations$intents$start$en {
  _Translations$intents$start$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flota ya está en ejecución.';
  @override
  String get done => 'Iniciada. Los trabajos en cola pueden comenzar.';
  @override
  String get uncertain => 'El inicio está en curso: comprueba el estado de la flota en un momento.';
}

// Path: intents.stop
class _Translations$intents$stop$es extends Translations$intents$stop$en {
  _Translations$intents$stop$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'La flota ya está detenida.';
  @override
  String get done => 'Detenida. No se iniciarán VMs nuevas.';
  @override
  String get uncertain => 'La detención está en curso: comprueba el estado de la flota en un momento.';
}

// Path: intents.vm
class _Translations$intents$vm$es extends Translations$intents$vm$en {
  _Translations$intents$vm$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'No se eligió ninguna VM.';
  @override
  String unknown({required Object id}) => 'No hay ninguna VM llamada ${id} en la flota.';
  @override
  String deleted({required Object id}) => 'VM ${id} eliminada.';
  @override
  String deletedAutoResume({required Object id}) =>
      'VM ${id} eliminada. La flota está en pausa; la reanudación automática la liberará cuando la cola esté vacía.';
  @override
  String deletedPaused({required Object id}) =>
      'VM ${id} eliminada. La flota está en pausa, así que no se volverá a crear hasta que la reanudes.';
  @override
  String deleting({required Object id}) =>
      'La eliminación de ${id} está en curso: comprueba el estado de la flota en un momento.';
  @override
  String get stillPaused => 'La flota sigue en pausa; reanúdala cuando quieras que se ejecuten trabajos nuevos.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$es extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'La VM ${id} aún se está clonando.';
  @override
  String booting({required Object id}) => 'La VM ${id} se está iniciando.';
  @override
  String registering({required Object id}) => 'La VM ${id} se está registrando.';
  @override
  String warm({required Object id}) => 'La VM ${id} está precalentada y esperando que se le asigne un trabajo.';
  @override
  String ready({required Object id}) => 'La VM ${id} está lista y esperando un trabajo.';
  @override
  String busy({required Object id}) => 'La VM ${id} está ejecutando un trabajo.';
  @override
  String deleting({required Object id}) => 'La VM ${id} se está eliminando.';
  @override
  String failed({required Object id}) => 'La VM ${id} falló.';
  @override
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}.';
  @override
  String job({required Object job}) => 'Está trabajando en el trabajo ${job}.';
  @override
  String lastJob({required Object job}) => 'Su último trabajo fue ${job}.';
  @override
  String lastError({required Object error}) => 'Último error: ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$es extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'La reanudación automática ya está activada.';
  @override
  String get alreadyOff => 'La reanudación automática ya está desactivada.';
  @override
  String get on =>
      'La reanudación automática está activada. Una flota en pausa se libera sola cuando la cola está vacía.';
  @override
  String get off => 'La reanudación automática está desactivada. Una pausa se mantiene hasta que reanudes la flota.';
}

// Path: intents.doctor
class _Translations$intents$doctor$es extends Translations$intents$doctor$en {
  _Translations$intents$doctor$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'Todo parece estar bien.';
  @override
  String get readyInPart =>
      'Todo lo que se comprobó está bien. Abre Diagnóstico para ver lo que este daemon no comprueba.';
  @override
  String get notReady => 'kinhin no está completamente listo. Abre Diagnóstico para ver los detalles.';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (y ${more} más)';
}

// Path: intents.failed
class _Translations$intents$failed$es extends Translations$intents$failed$en {
  _Translations$intents$failed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'kinhin aún no está configurado. Abre kinhin para terminar la configuración.';
  @override
  String get busy => 'La flota ya se está iniciando o deteniendo. Inténtalo de nuevo en un momento.';
  @override
  String get tooOld => 'Esta acción necesita un daemon más reciente. Actualiza el daemon para usarla.';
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
  @override
  String get linux =>
      'En Linux, el sandbox resistió frente a tareas hostiles en un contenedor en la nube. Aún no se ha probado en ninguna máquina Linux física. Una tarea en sandbox se ejecuta como tu propio usuario y comparte el kernel del equipo, así que dale solo código en el que confíes.';
}

// Path: isolation.reach
class _Translations$isolation$reach$es extends Translations$isolation$reach$en {
  _Translations$isolation$reach$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lo que una tarea en el sandbox aún puede alcanzar';
  @override
  String get details => 'Detalles';
  @override
  String get ownUser => 'Como tu propio usuario (`isolation: shared`)';
  @override
  String get ownUserText =>
      'Las variables y los argumentos de tus otros programas, y archivos fuera de tu carpeta de inicio, como /Applications, /opt y /usr/local.';
  @override
  String get ownUserTextLinux =>
      'El resto del sistema, como /etc y /opt, donde tu usuario pueda leerlo. Las carpetas personales, /tmp, /run y otros discos están ocultos, salvo la carpeta de la propia tarea, sus herramientas y lo que indique `allow_read:`.';
  @override
  String get kernel => 'Kernel';
  @override
  String get kernelText =>
      'Comparte el kernel del equipo, como una tarea de Docker, así que un exploit del kernel logra salir.';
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
  String get closedTextLinux =>
      'Solo ve sus propios procesos, memoria compartida y red, y no puede abrir sockets Unix, incluido el de Docker.';
  @override
  String get guide => 'Leer la guía de aislamiento';
}

// Path: isolation.levels
class _Translations$isolation$levels$es extends Translations$isolation$levels$en {
  _Translations$isolation$levels$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Nivel de aislamiento';
  @override
  String get subtitle => 'Qué puede ver y tocar un trabajo o una tarea. Se define en config.yaml.';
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
  String get title => 'Trabajos de CI';
  @override
  String get fleet => '`isolation:` de toda la flota';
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
  String get gvisor => 'gVisor (runsc) para contenedores strict';
  @override
  String get gvisorDetail =>
      'Ejecuta cada trabajo de contenedor strict con gVisor, un kernel en espacio de usuario. Es más lento, pero expone menos superficie de ataque del kernel.';
  @override
  String get gvisorMissing =>
      'No disponible: no se encontró ningún runtime runsc en este Mac. Instala gVisor para activarlo.';
  @override
  String get gvisorMissingMachine =>
      'No disponible: no se encontró ningún runtime runsc en este equipo. Instala gVisor para activarlo.';
  @override
  String get gvisorOff => 'Se encontró runsc. `docker.runtime_sandbox: gvisor` en config.yaml lo activa.';
  @override
  String get gvisorNotChecked =>
      'Sin comprobar: el daemon no indica si hay un runtime runsc. `docker.runtime_sandbox: gvisor` en config.yaml lo activa.';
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
  String unreachable({required Object host}) =>
      '${host} está en este equipo o en una red privada a la que un runner strict no puede acceder, así que nunca podría registrarse.';
  @override
  String get overridden =>
      'Un proyecto o una ruta en config.yaml pide strict, así que otro nivel para esta cuenta no cambiaría nada.';
  @override
  String get trust => '`shared` o `none` significa que confías en todo lo que ejecuta esa cuenta.';
}

// Path: isolation.runners
class _Translations$isolation$runners$es extends Translations$isolation$runners$en {
  _Translations$isolation$runners$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Runners por VM strict';
  @override
  String get subtitle => 'runners_per_vm en config.yaml. Desactivado de forma predeterminada.';
  @override
  String get label => 'Runners por VM';
  @override
  String get help =>
      'De 1 a 8. Con 1, cada trabajo tiene una VM para él solo. Por encima de 1, los runners comparten una VM de Tart como usuarios invitados separados. No hay una barrera de VM entre esos trabajos.';
  @override
  String get held => 'Limitado a 1';
  @override
  String get shared =>
      'Los runners comparten cada VM. Esos trabajos comparten la red, el disco, la memoria y el kernel del invitado.';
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
  String get title => 'Perfil del sandbox';
  @override
  String get subtitle => 'Una tarea elige uno con `profile:` y añade hosts con `network:` y rutas con `allow_read:`.';
  @override
  String get canWrite => 'Puede escribir en';
  @override
  String get cannotRead => 'No puede leer';
  @override
  String get otherRuns => 'Carpetas de otras tareas';
  @override
  String get stillReadable =>
      'Se pueden seguir leyendo la carpeta de la ejecución, sus herramientas y lo que indique `allow_read:`.';
  @override
  String get sharedTemp =>
      'Este perfil abre la carpeta temporal que comparten tus apps: úsalo con código en el que confíes.';
  @override
  String get hosts => 'Hosts de red permitidos';
  @override
  String get noNetwork => 'Sin red.';
  @override
  String get noSimulator =>
      'El simulador de iOS y la firma de código con el llavero de inicio de sesión no están disponibles.';
}

// Path: isolation.cache
class _Translations$isolation$cache$es extends Translations$isolation$cache$en {
  _Translations$isolation$cache$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Caché de toolchains compartida';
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
  String get title => 'Motor del sandbox';
  @override
  String get subtitle =>
      'kinhin usa sandbox-runtime (srt), un proyecto de código abierto de Anthropic en fase beta, para crear el sandbox.';
  @override
  String get missing => 'Las tareas en sandbox no pueden iniciarse hasta que esté instalado todo lo siguiente.';
  @override
  String get notReady => 'Las tareas en sandbox no pueden iniciarse hasta que esté listo todo lo siguiente.';
  @override
  String get install => 'Instalar';
  @override
  String get installFailed => 'No se pudo iniciar la instalación';
  @override
  String get copyCommand => 'Copiar comando';
  @override
  String minimum({required Object version}) => 'Necesita ${version} o posterior';
  @override
  String get seatbelt => 'Los sandboxes usan Seatbelt de Apple, que Apple ha declarado obsoleto pero sigue incluyendo.';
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
  @override
  String get waiting =>
      'Esperando a un administrador: macOS pide un nombre y una contraseña. Mientras tanto puedes seguir usando kinhin.';
  @override
  String get fixed => 'Este daemon aún no puede cambiar este ajuste.';
  @override
  String get failed => 'El ajuste no se cambió';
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
  String get perTask => 'Usuarios efímeros por tarea';
  @override
  String get perTaskYes => 'Doctor: cada tarea obtiene un usuario nuevo de macOS, que se elimina cuando termina.';
  @override
  String get perTaskNo => 'Doctor: este Mac no puede crear usuarios por tarea.';
  @override
  String get perTaskUnknown => 'Doctor aún no lo ha comprobado. Ejecuta kinhin doctor para verlo.';
  @override
  String get available => 'Disponible';
  @override
  String get notAvailable => 'No disponible';
  @override
  String get notChecked => 'Sin comprobar';
  @override
  String get removeHint =>
      'La app no los instala ni los quita. Para quitarlos junto con sus directorios personales, ejecuta esto en Terminal:';
  @override
  String get installHint => 'La app no los instala. Ejecuta tú estos comandos.';
  @override
  String get ready => 'Los usuarios del sandbox están instalados.';
  @override
  String get checking => 'Comprobando los usuarios del sandbox…';
  @override
  String get unknown =>
      'Sin comprobar: el daemon no indica si los usuarios del sandbox están instalados. Las tareas estrictas en sandbox se rechazan hasta que lo estén.';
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
  String get titleMachine => 'Host (este equipo)';
  @override
  String get subtitle => 'Tareas y rutas que se ejecutan directamente en tu Mac.';
  @override
  String get subtitleMachine => 'Tareas y rutas que se ejecutan directamente en este equipo.';
  @override
  String get unisolated => 'Sin aislamiento';
  @override
  String refused({required Object route}) =>
      'kinhin aún no puede poner un runner de CI en un sandbox, así que no se inicia ningún runner de host (${route} pide aislamiento).';
  @override
  String refusedRoute({required Object pattern}) => 'la ruta de host ${pattern}';
  @override
  String get warning =>
      'Las rutas de host se ejecutan sin aislamiento. Una próxima versión las pondrá en un sandbox, lo que bloquearía:';
  @override
  String get blocksHooks =>
      'instalar hooks de git y escribir .gitconfig o archivos de inicio del shell en el directorio de trabajo del trabajo';
  @override
  String get blocksKeys =>
      'leer ~/.ssh y el llavero de inicio de sesión, así que no se podrá firmar código con una identidad guardada ahí';
  @override
  String get blocksKeysMachine => 'leer ~/.ssh y otras credenciales del usuario';
  @override
  String get blocksDocker => 'usar Docker';
  @override
  String get blocksSimulator => 'el simulador de iOS';
  @override
  String get blocksWrites => 'escribir fuera del directorio del propio trabajo';
  @override
  String get blocksNetwork => 'el acceso de red a hosts que no estén en una lista de permitidos';
  @override
  String get nothing => 'No hay nada configurado para ejecutarse sin aislamiento en este Mac.';
  @override
  String get nothingMachine => 'No hay nada configurado para ejecutarse sin aislamiento en este equipo.';
}

// Path: menu.app
class _Translations$menu$app$es extends Translations$menu$app$en {
  _Translations$menu$app$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'Acerca de Kinhin';
  @override
  String get hide => 'Ocultar Kinhin';
  @override
  String get hideOthers => 'Ocultar otros';
  @override
  String get showAll => 'Mostrar todo';
  @override
  String get quit => 'Salir de Kinhin';
}

// Path: menu.edit
class _Translations$menu$edit$es extends Translations$menu$edit$en {
  _Translations$menu$edit$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Edición';
  @override
  String get undo => 'Deshacer';
  @override
  String get redo => 'Rehacer';
  @override
  String get cut => 'Cortar';
  @override
  String get copy => 'Copiar';
  @override
  String get paste => 'Pegar';
  @override
  String get selectAll => 'Seleccionar todo';
}

// Path: menu.window
class _Translations$menu$window$es extends Translations$menu$window$en {
  _Translations$menu$window$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ventana';
  @override
  String get minimize => 'Minimizar';
  @override
  String get close => 'Cerrar';
}

// Path: menu.help
class _Translations$menu$help$es extends Translations$menu$help$en {
  _Translations$menu$help$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ayuda';
}

// Path: pipeline.states
class _Translations$pipeline$states$es extends Translations$pipeline$states$en {
  _Translations$pipeline$states$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'En cola';
  @override
  String get running => 'En ejecución';
  @override
  String get succeeded => 'Correcto';
  @override
  String get failed => 'Error';
  @override
  String get skipped => 'Omitido';
  @override
  String get cancelled => 'Cancelado';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$es extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Problema de configuración';
  @override
  String banner({required Object reason}) => 'config.yaml tiene un problema: ${reason}. Corrígelo con Editar YAML…';
  @override
  String get readOnly => 'La capacidad y el enrutamiento son de solo lectura hasta que se pueda cargar config.yaml.';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$es extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Capacidad de la flota';
  @override
  String get subtitle =>
      'Se aplica a todos los entornos de ejecución. Los cambios quedan pendientes hasta que pulses Aplicar.';
  @override
  String get maxRunners => 'Máximo de VMs a la vez';
  @override
  String get maxRunnersMachine => 'Máximo de instancias a la vez';
  @override
  String get minRunners => 'Menos mantenidos listos';
  @override
  String get runnersPerVm => 'Trabajos por VM';
  @override
  String get runnersPerVmMachine => 'Trabajos por instancia';
  @override
  String get pollInterval => 'Buscar trabajos cada (s)';
  @override
  String get autoResume => 'Reanudar sola cuando la cola esté vacía';
  @override
  String get ephemeral => 'VM nueva para cada trabajo (recomendado)';
  @override
  String get ephemeralMachine => 'Instancia nueva para cada trabajo (recomendado)';
  @override
  String get eachVm => 'Cada VM';
  @override
  String get eachVmMachine => 'Cada instancia';
  @override
  String get cpuCores => 'Núcleos de CPU';
  @override
  String get memory => 'Memoria (GB)';
  @override
  String get keepFreeMac => 'Reservar para tu Mac';
  @override
  String get keepFreeOther => 'Reservar para este equipo';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'Disco (GB)';
  @override
  String get sharesMacOs =>
      'Los trabajos comparten cada VM strict de macOS como usuarios invitados separados sin sudo, sin una barrera de VM entre ellos. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitado a 1: ${names} no puede compartir una VM strict, así que cada VM y cada contenedor acepta un solo trabajo.';
  @override
  String heldByAccountsMachine({required Object names}) =>
      'Limitado a 1: ${names} no puede compartir una instancia strict, así que cada contenedor acepta un solo trabajo.';
  @override
  String get noMacOsVm =>
      'Limitado a 1: strict solo comparte las VM de macOS. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
  @override
  String get noMacOsVmMachine => 'Limitado a 1: con strict, cada contenedor acepta un solo trabajo.';
  @override
  String get pollIntervalShort => 'Buscar cada (s)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$es extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => 'Mantener inactivos';
  @override
  String get warmVms => 'VMs precalentadas';
  @override
  String get warmHint => 'Arrancadas pero sin registrar; ≤ máximo de VMs a la vez';
  @override
  String get vmsKeptReady => 'VMs listas';
  @override
  String macOsLimit({required Object n}) => 'macOS permite ${n} VMs por Mac entre todas las imágenes';
  @override
  String get defaultPoolHint => 'Usado por el pool predeterminado';
  @override
  String get withoutRestart => 'Se aplica sin reiniciar';
  @override
  String exceedsMost({required Object n}) => 'Supera el «Máximo a la vez» (${n})';
  @override
  String exceedsFleet({required Object n}) => 'Supera el «Máximo de VMs a la vez» (${n})';
  @override
  String exceedsFleetMachine({required Object n}) => 'Supera el «Máximo de instancias a la vez» (${n})';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      '«Mantener inactivos» suma ${total}, más que el «Máximo de VMs a la vez» (${n})';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      '«Mantener inactivos» suma ${total}, más que el «Máximo de instancias a la vez» (${n})';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$es extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} cambios sin aplicar: Aplicar reinicia la flota si es necesario.',
    one: '${n} cambio sin aplicar: Aplicar reinicia la flota si es necesario.',
    other: '${n} cambios sin aplicar: Aplicar reinicia la flota si es necesario.',
  );
  @override
  String get none => 'No hay cambios sin aplicar';
  @override
  String get applied => 'Aplicado ✓';
  @override
  String notApplied({required Object reason}) => 'No se aplicó: ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$es extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Reparto entre entornos de ejecución';
  @override
  String get subtitle =>
      'Las partes siempre suman 100 %. Arrastra o escribe un número; bloquea un pool para conservar su parte.';
  @override
  String get single =>
      'Solo hay un entorno de ejecución activado, así que no hay nada que repartir. Activa otro para compartir la capacidad.';
  @override
  String get afterApply => 'El número de instancias se actualiza al pulsar Aplicar';
  @override
  String get lock => 'Bloquear';
  @override
  String get unlock => 'Desbloquear';
  @override
  String lockHint({required Object name}) =>
      'Bloquear la parte de ${name} para que los demás controles deslizantes no la modifiquen';
  @override
  String unlockHint({required Object name}) => 'Desbloquear ${name}';
  @override
  String lockShare({required Object name}) => 'Bloquear parte de ${name}';
  @override
  String unlockShare({required Object name}) => 'Desbloquear parte de ${name}';
  @override
  String share({required Object name}) => 'Parte del presupuesto de ${name}';
  @override
  String percent({required Object name}) => 'Porcentaje de presupuesto de ${name}';
  @override
  String cap({required Object n}) => 'límite ${n}';
  @override
  String get noCap => 'n/d';
  @override
  String summary({required Object parts}) => 'Distribución de capacidad: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Limitado a ${limit} — ${name} está bloqueado.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Limitado a ${limit} — ${names} están bloqueados.';
  @override
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
        n,
        one: '${name} tiene un límite de 0 con este reparto: ${n} ruta hacia él nunca recibirá un runner',
        many: '${name} tiene un límite de 0 con este reparto: ${n} rutas hacia él nunca recibirán un runner',
        other: '${name} tiene un límite de 0 con este reparto: ${n} rutas hacia él nunca recibirán un runner',
      );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$es extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'listo';
  @override
  String missing({required Object tool}) => 'falta ${tool}';
  @override
  String get needsAttention => 'requiere atención';
  @override
  String get kDefault => 'predeterminado';
  @override
  String get unisolated => 'sin aislamiento';
  @override
  String enable({required Object name}) => 'Activar el pool ${name}';
  @override
  String get staysOn => 'El entorno de ejecución predeterminado, o un entorno que usa una ruta, permanece activado.';
  @override
  String get installContainerFirst => 'Instala el contenedor de Apple para activarlo.';
  @override
  String get dockerOptional => 'Docker no está instalado: es opcional.';
  @override
  String get openDocker => 'Abrir Docker';
  @override
  String get openDockerFailed => 'No se pudo abrir Docker';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$es extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'Servicio de contenedores';
  @override
  String get installed => 'instalado ✓';
  @override
  String get serviceRunning => 'servicio en ejecución';
  @override
  String get serviceStopped => 'instalado, pero su servicio no está en ejecución';
  @override
  String get notInstalled => 'no instalado';
  @override
  String missingPath({required Object path}) => 'no instalado: tart_path: ${path} no existe';
  @override
  String unsupported({required Object reason}) => 'no compatible: ${reason}';
  @override
  String get install => 'Instalar…';
  @override
  String get startService => 'Iniciar servicio';
  @override
  String get startFailed => 'No se pudo iniciar el servicio de contenedores';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$es extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'Imagen base';
  @override
  String get needsTart => 'antes necesita tart';
  @override
  String get ready => 'listo ✓';
  @override
  String get notPrepared => 'aún no preparada';
  @override
  String get prepare => 'Preparar imagen';
  @override
  String get rebuild => 'Recompilar imagen…';
  @override
  String get build => 'Compilar imagen…';
  @override
  String cost({required Object gb, required Object time}) =>
      'Preparar la imagen de macOS descarga y almacena unos ${gb} GB y tarda aproximadamente ${time}, solo una vez. Puedes iniciar la flota mientras tanto: continúa en segundo plano y los trabajos de macOS comienzan al terminar. Los entornos de ejecución de Linux son mucho más pequeños.';
  @override
  String get other => 'Otro…';
  @override
  String usual({required Object title}) => '${title} (predeterminada)';
  @override
  String get custom => 'Imagen base personalizada';
  @override
  String get customHint => 'p. ej. debian:12 o ghcr.io/org/image:tag';
  @override
  String get pin => 'Fijar…';
  @override
  String get resolving => 'Resolviendo…';
  @override
  String get pinHelp =>
      'Consultar al registro qué digest sirve y guardar la referencia fijada, para que cada bake use exactamente los mismos bits';
  @override
  String get saved => 'Imagen base guardada. Recompila la imagen para que surta efecto.';
  @override
  String savedNamed({required Object name}) => 'Imagen base guardada. Recompila \'${name}\' para que surta efecto.';
  @override
  late final _Translations$runtimesPage$image$problem$es problem = _Translations$runtimesPage$image$problem$es._(_root);
  @override
  String get byHand =>
      'La app aún no puede compilar imágenes en este sistema. Este comando compila la imagen en un terminal.';
  @override
  String get missingByHand =>
      'La imagen del runner aún no existe, así que los trabajos no pueden iniciarse. Este comando la compila en un terminal; la app la detecta cuando está lista.';
  @override
  String get startFailed => 'No se pudo compilar la imagen';
  @override
  String get costTime => 'De 20 a 60 minutos';
  @override
  String get noTartImages =>
      'Esta versión de kinhin no puede crear imágenes de Tart. Puede usar una que ya esté en este Mac: escribe su nombre en config.yaml. Este comando las muestra.';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$es extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => '¿Recompilar la imagen del runner?';
  @override
  String get tartMessage =>
      'Esto reemplaza la imagen existente por una nueva preparada a partir de la imagen base seleccionada y tarda un rato. Las VMs en ejecución siguen funcionando; las nuevas usan la imagen recompilada.';
  @override
  String namedTitle({required Object name}) => '¿Recompilar la imagen “${name}”?';
  @override
  String get namedMessage =>
      'Esto reemplaza la imagen existente por una nueva preparada a partir de su imagen base y tarda un rato.';
  @override
  String get confirm => 'Recompilar';
  @override
  String get linuxTitle => '¿Recompilar la imagen de Linux?';
  @override
  String get linuxMessage => 'Tarda un rato y pausa los trabajos nuevos de Linux.';
  @override
  String get linuxConfirm => 'Recompilar imagen de Linux';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$es extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Más imágenes';
  @override
  String get labels => 'Ejecutar trabajos con etiquetas';
  @override
  String get labelsHint => 'p. ej. xcode';
  @override
  String get prepare => 'Preparar';
  @override
  String get rebuild => 'Recompilar…';
  @override
  String get newName => 'Nombre de la imagen nueva';
  @override
  String get add => 'Agregar imagen';
  @override
  String exists({required Object name}) => 'Ya existe una imagen llamada “${name}”.';
  @override
  String removed({required Object name}) =>
      'Se quitó \'${name}\' de la configuración. Su VM preparada sigue en el disco (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$es extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get toggle => 'Atender también trabajos de Linux con tart (VM de Linux)';
  @override
  String get hint => 'Tart Linux atiende los trabajos sin la etiqueta macos.';
  @override
  String get base => 'Imagen base de Linux';
  @override
  String get chosenBelow =>
      'tart está atendiendo trabajos de Linux: su imagen base se elige abajo. Agrega una imagen de macOS en Más imágenes para que los trabajos de macOS tengan dónde ejecutarse.';
  @override
  String get labelWarning =>
      'Las etiquetas de tu flota incluyen “macos”, por lo que los trabajos de macOS se enviarían a esta VM Linux. En config.yaml, quita “macos” de las etiquetas (agrega “linux” si los trabajos lo piden).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$es extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'Arquitectura';
  @override
  String get native => 'arm64 (nativo)';
  @override
  String get emulated => 'amd64 (emulado)';
  @override
  String get nativeAmd64 => 'amd64 (nativo)';
  @override
  String get emulatedArm64 => 'arm64 (emulado)';
  @override
  String get platform => 'Plataforma';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      'Cada trabajo recibe un contenedor de Windows en una pequeña VM propia (aislamiento de Hyper-V). Cambia antes Docker Desktop a contenedores de Windows: ejecuta los de Linux o los de Windows, no ambos. kinhin aún no tiene un cortafuegos para ellos, así que isolation: strict los rechaza; ponlo en shared. Cambiar entre Linux y Windows restablece la imagen y su imagen base.';
  @override
  String get mostAtOnce => 'Máximo a la vez';
  @override
  String get emulationNotice =>
      'linux/amd64 se ejecuta con emulación en Apple Silicon (Rosetta si está activada en Docker Desktop; si no, QEMU). Cuenta con trabajos más lentos (QEMU puede ser varias veces más lento) y con que parte del software falle con emulación: los JIT, algunas compilaciones de Go/Java/.NET y todo lo que use instrucciones de CPU no compatibles. Usa preferentemente linux/arm64, salvo que un trabajo necesite x86_64. La emulación la proporciona tu proveedor de Docker; kinhin no la configura.';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} se ejecuta con emulación (QEMU) en esta máquina. Cuenta con trabajos varias veces más lentos y con que parte del software falle con emulación: los JIT, algunas compilaciones de Go/Java/.NET y todo lo que use instrucciones de CPU no compatibles. Usa preferentemente linux/${native}, salvo que un trabajo necesite ${other}.';
  @override
  String get rebuildAfter => 'Recompila la imagen de Docker después de cambiar la arquitectura.';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$es extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pools';
  @override
  String get none =>
      'Sin pools con nombre: cada trabajo de contenedor se ejecuta en el único pool que describe container:.';
  @override
  String get add => 'Añadir pool de contenedores…';
  @override
  String get edit => 'Editar…';
  @override
  String editNamed({required Object name}) => 'Editar el pool de contenedores ${name}';
  @override
  String removeNamed({required Object name}) => 'Quitar el pool de contenedores ${name}';
  @override
  String get built => 'compilada';
  @override
  String get notBuilt => 'sin compilar';
  @override
  String get off => 'Desactivado';
  @override
  String get kDefault => 'Predeterminado';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
  @override
  String max({required Object n}) => 'como máximo ${n} a la vez';
  @override
  String minIdle({required Object n}) => 'mín. inactivos ${n}';
  @override
  String get dockerOn => 'Docker activado';
  @override
  String get dockerOff => 'Docker desactivado';
  @override
  String get takesUnmatched => 'recibe los trabajos sin coincidencia';
  @override
  String get takesUnmatchedFewest => 'recibe los trabajos sin coincidencia (menos etiquetas)';
  @override
  String image({required Object name}) => 'imagen: ${name}';
  @override
  String get takesNone => 'no toma trabajos, y sus runners se agotan.';
  @override
  String get takesNoneMarked => 'no toma trabajos, y la marca Predeterminado vuelve a aplicar cuando se reactiva.';
  @override
  String buildIt({required Object name}) =>
      'Aún no está construida, así que sus trabajos esperan. Esta versión de kinhin no puede construirla; la versión Swift para Mac sí: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => '¿Quitar el pool de contenedores “${name}”?';
  @override
  String get removeMessage =>
      'kinhin deja de iniciar runners para este pool, y los trabajos que piden sus etiquetas esperan. Su imagen se queda en el disco.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$es extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Añadir pool de contenedores';
  @override
  String get editTitle => 'Editar pool de contenedores';
  @override
  String get firstPool =>
      'Los pools con nombre reemplazan al pool único de contenedores: las claves de container: se convierten en los valores predeterminados de cada pool, y un trabajo que ningún pool reclama por sus etiquetas va al pool predeterminado — el marcado Predeterminado que esté activado y pueda ejecutar el trabajo (su arquitectura, x64 o arm64, y las etiquetas de herramientas que pide coinciden), o, en caso contrario, al pool activado con menos etiquetas que pueda ejecutarlo.';
  @override
  String get name => 'Nombre';
  @override
  String get nameHint => 'p. ej. big';
  @override
  String get labels => 'Etiquetas';
  @override
  String get labelsHint => 'p. ej. linux, big';
  @override
  String get cpus => 'CPU';
  @override
  String get most => 'Máximo a la vez';
  @override
  String get idleFloor => 'Mínimo de inactivos';
  @override
  String inherits({required Object value}) => 'hereda ${value}';
  @override
  String get noLimit => 'sin límite';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'Predeterminado (sí)';
  @override
  String get dockerDefaultOff => 'Predeterminado (no)';
  @override
  String get on => 'Sí';
  @override
  String get off => 'Desactivado';
  @override
  String get takesUnclaimed => 'Toma los trabajos que ningún pool reclama por sus etiquetas';
  @override
  String get defaultHelp =>
      'Un pool es el predeterminado: toma los trabajos de contenedor que ningún pool reclama por sus etiquetas y que puede ejecutar —la arquitectura del trabajo (x64 o arm64) y las etiquetas de herramientas que pide coinciden— y las instancias cuyo pool se desconoce. Marcar este pool borra la marca de otro. Si el pool marcado está desactivado o no puede ejecutar un trabajo, el pool activado con menos etiquetas que pueda ejecutarlo lo toma; sin marca, ese pool es el predeterminado.';
  @override
  String get image => 'Imagen';
  @override
  String get baseImage => 'Imagen base';
  @override
  String get flags => 'Opciones de ejecución (una por línea)';
  @override
  String get help =>
      'Deja un campo vacío para usar el valor de la sección container:. Las opciones de ejecución llevan un argumento por línea. Los runners del pool también llevan la etiqueta kinhin-container-<name>. Esta versión de kinhin no puede construir la imagen de un pool; la versión Swift para Mac sí: kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$es problem =
      _Translations$runtimesPage$poolSheet$problem$es._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$es extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac =>
      'Ejecuta trabajos directamente en tu Mac, sin aislamiento. Solo lo usan las rutas que agregues.';
  @override
  String get detailOther =>
      'Ejecuta trabajos directamente en este equipo, sin aislamiento. Solo lo usan las rutas que agregues.';
  @override
  String get noSwitch =>
      'No hay interruptor para activarlo: agrega una ruta a un repositorio en el que confíes. Cada ruta de host necesita un consentimiento explícito.';
  @override
  String get rights => 'Un trabajo así puede leer los tokens de kinhin y usar Docker si tu usuario puede.';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$es extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Rutas';
  @override
  String get subtitle => 'Envía un repositorio, o un solo workflow, a un entorno de ejecución.';
  @override
  String get add => 'Agregar ruta…';
  @override
  String get none => 'Sin rutas: cada trabajo usa el pool predeterminado.';
  @override
  String removeNamed({required Object pattern}) => 'Quitar ruta ${pattern}';
  @override
  String get workflow => '(workflow)';
  @override
  String get defaultRuntime => 'Los trabajos sin ruta se ejecutan en';
  @override
  String get defaultHelp => 'El pool predeterminado también conserva la parte que dejan los demás.';
  @override
  String unmatched({required Object name}) => 'Trabajos sin ruta → ${name}';
  @override
  String get fleetLabels => 'Etiquetas base de la flota (todos los runners)';
  @override
  String get containerLabels => 'Etiquetas adicionales de contenedores';
  @override
  String get labelsHelp => 'Los trabajos deben solicitar un subconjunto de estas mediante runs-on.';
  @override
  String get yamlHelp => 'Todos los ajustes sin control están en config.yaml.';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$es extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Agregar ruta';
  @override
  String get subtitle =>
      'Envía un repositorio, o un solo workflow, a un entorno de ejecución. Usa owner/repo u owner/repo@Workflow Name.';
  @override
  String get pattern => 'Patrón de repositorio o workflow';
  @override
  String get patternHint => 'acme/api  o  acme/api@Workflow Name';
  @override
  String get runtime => 'Entorno de ejecución';
  @override
  String get consentMac => 'Solo host: ejecutar el código de este repositorio directamente en mi Mac, sin aislar';
  @override
  String get consentOther =>
      'Solo host: ejecutar el código de este repositorio directamente en este equipo, sin aislar. Un trabajo así puede leer los tokens de kinhin y usar Docker si tu usuario puede.';
  @override
  late final _Translations$runtimesPage$addRoute$problem$es problem = _Translations$runtimesPage$addRoute$problem$es._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$es extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Editar config.yaml';
  @override
  String get openFailed => 'No se puede abrir config.yaml';
  @override
  String get editor => 'Editor de config.yaml';
  @override
  String get help => 'Solo se guarda si se puede cargar. La flota se reinicia si es necesario.';
  @override
  String get changed =>
      'No se ha guardado: config.yaml ha cambiado desde que lo abriste. Guarda otra vez para reemplazar ese cambio con este texto, o cancela y ábrelo de nuevo para verlo.';
  @override
  String masked({required Object mask}) =>
      '${mask} representa un valor oculto. Déjalo como está para conservar ese valor, o escribe uno nuevo.';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$es extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '¿Instalar ${tool}?';
  @override
  String get withHomebrew =>
      'kinhin ejecutará esto con Homebrew. Puede tardar varios minutos, y algunos instaladores piden tu contraseña o requieren un primer inicio después.';
  @override
  String byHand({required Object tool}) =>
      'kinhin aún no puede instalar ${tool} desde la app en este sistema. Instálalo tú: la app lo detecta en cuanto está disponible.';
  @override
  String get inTerminal => 'Esto necesita tu contraseña, así que ejecútalo tú en un terminal.';
  @override
  String get prepareImage => 'Descargar después la imagen base';
  @override
  String get prepareImageCost => 'Unos 60 GB; tarda de 20 a 60 minutos.';
  @override
  String get copyCommand => 'Copiar comando';
  @override
  String get copied => 'Copiado';
  @override
  String get openGuide => 'Abrir guía';
  @override
  String get install => 'Instalar';
  @override
  String get startFailed => 'No se pudo iniciar la instalación';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$es extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew no está instalado';
  @override
  String message({required Object tool}) =>
      'kinhin instala ${tool} con Homebrew. Instala Homebrew primero o descarga ${tool} por tu cuenta.';
  @override
  String download({required Object tool}) => 'Descargar ${tool}';
  @override
  String get get => 'Obtener Homebrew';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$es extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'Configurar trabajos de Linux…';
  @override
  String get title => 'Elegir un entorno de ejecución de Linux';
  @override
  String get subtitle =>
      'Elige cómo ejecuta este Mac los trabajos de Linux. Puedes cambiarlo más tarde en Entornos de ejecución.';
  @override
  String get tart => 'Tart (VM Linux)';
  @override
  String get containerSummary =>
      'Aislamiento de nivel VM, sin daemon, alta densidad, 8 GB por instancia: solo imagen basada en Debian/Ubuntu, sin amd64, beta.';
  @override
  String get dockerSummary =>
      'Máxima densidad si ya hay un proveedor de Docker en ejecución; amd64 mediante emulación con salvedades de JIT/Go/Java/.NET; kernel compartido.';
  @override
  String get tartSummary =>
      'Control total: tu distro, módulos del kernel, sudo prolongado; menor densidad, 50 GB por instancia, requiere una ISO o una imagen publicada.';
  @override
  String get containerNeeds => 'CLI de contenedores de Apple (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack o colima';
  @override
  String get tartNeeds => 'tart (también para VMs de macOS)';
  @override
  String get startInstall => 'Iniciar instalación';
  @override
  String get useIt => 'Usar';
}

// Path: settings.language
class _Translations$settings$language$es extends Translations$settings$language$en {
  _Translations$settings$language$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lenguaje';
  @override
  String get system => 'Igual que el sistema';
  @override
  String notKept({required Object reason}) =>
      'Se mantiene hasta que salgas de kinhin, pero no se pudo guardar: ${reason}';
}

// Path: settings.launch
class _Translations$settings$launch$es extends Translations$settings$launch$en {
  _Translations$settings$launch$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Iniciar';
  @override
  String get show => 'Mostrar al iniciar';
  @override
  String get shows => 'Qué muestra kinhin al iniciar';
  @override
  late final _Translations$settings$launch$modes$es modes = _Translations$settings$launch$modes$es._(_root);
  @override
  late final _Translations$settings$launch$effects$es effects = _Translations$settings$launch$effects$es._(_root);
  @override
  String get noMenuBar =>
      'Este escritorio no muestra ítems en la barra de menús. En GNOME, los añade la extensión AppIndicator.';
  @override
  String get noMenuBarMachine =>
      'Este escritorio no muestra iconos en la bandeja del sistema. En GNOME, los añade la extensión AppIndicator.';
  @override
  String get atLogin => 'Abrir kinhin al iniciar sesión';
  @override
  String get notInstalled => 'Se aplica a la app kinhin.app instalada.';
  @override
  String get notInstalledMachine => 'Se aplica a la app instalada.';
  @override
  String get startFleet => 'Iniciar la flota al iniciar sesión';
  @override
  late final _Translations$settings$launch$loginFailed$es loginFailed = _Translations$settings$launch$loginFailed$es._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$es extends Translations$settings$updates$en {
  _Translations$settings$updates$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Actualizaciones';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String get unversioned => 'compilación de desarrollo';
  @override
  String lastChecked({required Object current, required Object when}) =>
      'kinhin ${current} — última comprobación: ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — comprobando…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} está actualizado';
  @override
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} está actualizado — última comprobación: ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'Actualización disponible: kinhin ${version} (tienes ${current}).';
  @override
  String failed({required Object reason}) => 'Error al buscar actualizaciones: ${reason}';
  @override
  String get elsewhere => 'Esta copia no se actualiza sola. Actualízala de la misma forma en que la instalaste.';
  @override
  String get check => 'Buscar actualizaciones…';
  @override
  String get install => 'Instalar actualización…';
  @override
  String get badge => 'Actualización disponible';
  @override
  String badgeHint({required Object version}) => 'Actualización disponible: kinhin ${version}';
  @override
  String get automatic => 'Buscar actualizaciones automáticamente';
  @override
  String get byPackage =>
      'Descarga el paquete de la página de la versión. Luego ejecuta esto en un terminal, en la carpeta de la descarga.';
  @override
  String get byCommand => 'Ejecuta esto en un terminal para instalarla.';
  @override
  String get releasePage => 'Página de la versión';
  @override
  String downloading({required Object version}) => 'Descargando kinhin ${version}…';
  @override
  String installing({required Object version}) => 'Instalando kinhin ${version}…';
  @override
  String get cannotStop => 'Esto ya no se puede detener. Es posible que el sistema te pida permiso.';
  @override
  String installed({required Object version}) => 'kinhin ${version} está instalado. Reinicia kinhin para usarlo.';
  @override
  String daemonOld({required Object reason}) =>
      'El daemon sigue en la versión anterior porque no se reinició: ${reason}';
  @override
  String notInstalled({required Object reason}) => 'La actualización no se instaló: ${reason}';
  @override
  String get cancelled => 'La actualización se canceló. No se cambió nada.';
  @override
  String confirmTitle({required Object version}) => '¿Instalar kinhin ${version}?';
  @override
  String get confirmMessage => 'El daemon se reinicia con la nueva versión. Los trabajos de la flota continúan.';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'Hay ${n} ejecución de tarea en curso. El daemon espera a que termine antes de reiniciarse.',
    many: 'Hay ${n} ejecuciones de tareas en curso. El daemon espera a que terminen antes de reiniciarse.',
    other: 'Hay ${n} ejecuciones de tareas en curso. El daemon espera a que terminen antes de reiniciarse.',
  );
  @override
  String get restart => 'Reiniciar kinhin';
  @override
  String get restartTitle => '¿Reiniciar kinhin?';
  @override
  String get restartMessage =>
      'Aún hay un trabajo que hace la propia app, como instalar una herramienta. Se detendría.';
  @override
  String get restartFailed => 'No se pudo reiniciar kinhin';
  @override
  String restartByHand({required Object reason}) => 'Sal de kinhin y vuelve a abrirlo. ${reason}';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$es extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Herramienta de línea de comandos';
  @override
  String get subtitle => 'Usa `kinhin` en Terminal.';
  @override
  String get subtitleMachine => 'Usa `kinhin` en un terminal.';
  @override
  String get installed => 'Instalado';
  @override
  String get otherCopy => 'Apunta a otra copia de kinhin';
  @override
  String get foreign => 'Ya hay otro kinhin instalado';
  @override
  String get notInstalled => 'No instalada';
  @override
  String foreignFrom({required Object path, required Object source}) => '${path} (${source}). kinhin no lo modifica.';
  @override
  String foreignAt({required Object path}) => '${path}. kinhin no lo modifica.';
  @override
  String linksInto({required Object folder}) => 'Enlaza el comando en ${folder}.';
  @override
  String get noFolder => 'No se puede escribir en ninguna carpeta: /opt/homebrew/bin, /usr/local/bin ni ~/.local/bin.';
  @override
  String get noFolderMachine => 'No se puede escribir en ninguna carpeta: /usr/local/bin ni ~/.local/bin.';
  @override
  String get notBundled => 'Disponible en la app kinhin.app instalada.';
  @override
  String get notBundledMachine => 'Disponible en la app instalada.';
  @override
  String get needsMove => 'Primero mueve kinhin a la carpeta Aplicaciones.';
  @override
  String get install => 'Instalar herramienta de línea de comandos';
  @override
  String get useThisCopy => 'Usar esta copia';
  @override
  String get pathHint => 'Si Terminal no encuentra kinhin, añade ~/.local/bin a tu PATH.';
  @override
  String get pathHintMachine => 'Si tu terminal no encuentra kinhin, añade ~/.local/bin a tu PATH.';
  @override
  String get failed => 'No se pudo crear el enlace';
}

// Path: settings.files
class _Translations$settings$files$es extends Translations$settings$files$en {
  _Translations$settings$files$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Archivos';
  @override
  String get subtitle => 'Todo lo de aquí se guarda en config.yaml: ábrelo para los ajustes que no tienen control.';
  @override
  String get logs => 'Registros';
  @override
  String get openConfig => 'Abrir archivo de configuración';
  @override
  String get openLogs => 'Abrir carpeta de registros';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$es extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Telemetría';
  @override
  String get subtitle => 'Envía métricas y trazas a tu propio colector';
  @override
  String get send => 'Enviar telemetría';
  @override
  String on({required Object signals}) => 'La telemetría está activada y exporta ${signals}.';
  @override
  String get notRunning =>
      'La telemetría está activada en config.yaml pero no se está ejecutando. Puede que OTEL_SDK_DISABLED esté definida o que los exportadores no hayan podido iniciarse; consulta los registros.';
  @override
  String get waiting => 'La telemetría está activada en config.yaml y se inicia con la flota.';
  @override
  String get off => 'La telemetría está desactivada.';
  @override
  String unreachable({required Object reason}) => 'No se pudo leer el estado de telemetría del daemon: ${reason}';
  @override
  String get exportedBy => 'Exportado por el daemon.';
  @override
  String get prometheusUrl => 'URL de Prometheus';
  @override
  String get prometheusAddress => 'Dirección de Prometheus';
  @override
  String get noProblems => 'No se han notificado problemas de exportación.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'Problema de exportación ${when} (${count} hasta ahora): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'Último problema de exportación ${when} (${count} hasta ahora): ${message}';
  @override
  String ago({required Object time}) => 'hace ${time}';
  @override
  String get turnedOn => 'Telemetría activada en config.yaml.';
  @override
  String get turnedOff => 'Telemetría desactivada en config.yaml.';
  @override
  String get addressSaved => 'Dirección de Prometheus guardada en config.yaml.';
  @override
  String get addressRemoved => 'Endpoint de Prometheus eliminado de config.yaml.';
  @override
  String get hint =>
      'La dirección del colector, las señales y el resto se definen en config.yaml. Pon las credenciales del colector en la variable de entorno OTEL_EXPORTER_OTLP_HEADERS, nunca en el archivo.';
}

// Path: settings.alerts
class _Translations$settings$alerts$es extends Translations$settings$alerts$en {
  _Translations$settings$alerts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Alertas';
  @override
  String get subtitle => 'Webhooks para fallos y eventos de reparación';
  @override
  String get send => 'Enviar alertas';
  @override
  String get allEvents => 'todos los eventos';
  @override
  String get test => 'Probar';
  @override
  String get none => 'Aún no hay webhooks. Agrega uno para empezar a recibir alertas.';
  @override
  String get add => 'Agregar webhook…';
  @override
  String get turnedOn => 'Alertas activadas en config.yaml.';
  @override
  String get turnedOff => 'Alertas desactivadas en config.yaml.';
  @override
  String removed({required Object name}) => 'Se quitó el webhook ${name}.';
  @override
  String saved({required Object name}) => 'Se guardó el webhook ${name}.';
  @override
  String tested({required Object name}) => 'Alerta de prueba enviada a ${name}.';
  @override
  String testFailed({required Object name, required Object reason}) => 'La prueba a ${name} falló: ${reason}';
  @override
  String get hintMac =>
      'Las URL de los webhooks se guardan en config.yaml y aquí se muestran sin su ruta. Los tokens van al Llavero, nunca al archivo.';
  @override
  String get hint =>
      'Las URL de los webhooks se guardan en config.yaml y aquí se muestran sin su ruta. Los tokens van al almacén de credenciales del sistema, nunca al archivo.';
}

// Path: settings.webhook
class _Translations$settings$webhook$es extends Translations$settings$webhook$en {
  _Translations$settings$webhook$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Agregar webhook';
  @override
  String get editTitle => 'Editar webhook';
  @override
  String get name => 'Nombre';
  @override
  String get format => 'Formato';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => 'Déjalo vacío para conservar la URL guardada';
  @override
  String get token => 'Token';
  @override
  String get tokenHintMac => 'Token bearer opcional, guardado en el Llavero';
  @override
  String get tokenHint => 'Token bearer opcional, guardado fuera de config.yaml';
  @override
  String get minSeverity => 'Gravedad mínima';
  @override
  String get defaultSeverity => 'Predeterminado';
  @override
  String get events => 'Eventos';
  @override
  String get allEvents => 'Todos los tipos de evento';
  @override
  String get noEvents => 'Elige al menos un tipo de evento, o elígelos todos.';
  @override
  String tokenNotStored({required Object reason}) => 'Webhook guardado, pero no se pudo guardar el token: ${reason}';
}

// Path: settings.daemon
class _Translations$settings$daemon$es extends Translations$settings$daemon$en {
  _Translations$settings$daemon$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Modo del daemon';
  @override
  String get subtitleMac =>
      'La flota se ejecuta en un LaunchAgent en segundo plano que sigue activo al salir de kinhin.';
  @override
  String get subtitle => 'La flota se ejecuta en un servicio en segundo plano que sigue activo al salir de kinhin.';
  @override
  String get installed => 'Instalado';
  @override
  String get yes => 'Sí';
  @override
  String get no => 'No';
  @override
  String get running => 'En ejecución';
  @override
  String get serving => 'Atendiendo la flota';
  @override
  String get notServing => 'Sin servicio';
  @override
  String get restart => 'Reiniciar daemon';
  @override
  String get install => 'Instalar daemon…';
  @override
  String get uninstall => 'Desinstalar daemon…';
  @override
  String get restarting => 'Reiniciando el daemon…';
  @override
  String get installing => 'Instalando el daemon…';
  @override
  String get uninstalling => 'Desinstalando el daemon…';
  @override
  String get restartFailed => 'No se pudo reiniciar el daemon';
  @override
  String get installFailed => 'No se pudo instalar el daemon';
  @override
  String get uninstallFailed => 'No se pudo desinstalar el daemon';
  @override
  String get uninstallHint =>
      'Al desinstalar se detiene la flota. kinhin volverá a instalar el daemon la próxima vez que se abra.';
  @override
  String get confirmTitle => '¿Desinstalar el daemon?';
  @override
  String get confirmMessage =>
      'La flota se detiene, sus VM se eliminan y los trabajos en curso se cancelan. kinhin volverá a instalar el daemon la próxima vez que se abra.';
  @override
  String get confirmMessageMachine =>
      'La flota se detiene, sus instancias se eliminan y los trabajos en curso se cancelan. kinhin volverá a instalar el daemon la próxima vez que se abra.';
  @override
  String get confirm => 'Desinstalar';
  @override
  String get binaryMissing =>
      'el LaunchAgent del daemon está instalado, pero falta su binario: ejecuta `kinhin daemon uninstall` para quitarlo';
  @override
  String get binaryMissingMachine =>
      'el daemon en segundo plano está instalado, pero falta su binario: ejecuta `kinhin daemon uninstall` para quitarlo';
  @override
  String mismatch({required Object daemon, required Object app}) =>
      'El daemon en segundo plano ejecuta la versión ${daemon} y esta app es la ${app}.';
  @override
  String olderBuild({required Object app}) =>
      'El daemon en segundo plano ejecuta una versión anterior a la de esta app (${app}).';
  @override
  String get useThisCopy => 'Usar la copia de esta app';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$es extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Sandbox';
  @override
  String get users => 'Usuarios del sandbox';
  @override
  String get ready => 'Instalado';
  @override
  String get notInstalled => 'No instalada';
  @override
  String get needsAttention => 'Requiere atención';
  @override
  String get notChecked => 'Sin comprobar';
  @override
  String get unknown =>
      'Esta versión no puede comprobar los usuarios del sandbox, así que es posible que sigan en este Mac.';
  @override
  String get missing =>
      'Los usuarios del sandbox no están instalados. Hasta entonces se rechazan las tareas estrictas en sandbox.';
  @override
  String get broken => 'Los usuarios del sandbox no están listos. Las tareas estrictas en sandbox pueden rechazarse.';
  @override
  String get installWith => 'Instala los usuarios del sandbox y sus herramientas en Terminal (un comando):';
  @override
  String get repairWith => 'Repáralos en Terminal (un comando):';
  @override
  String get copyCommand => 'Copiar comando';
  @override
  String get removal => 'el comando que quita los usuarios del sandbox';
  @override
  String get removeWith =>
      'Para quitar los usuarios del sandbox (_kinhinsb*) y sus directorios personales, ejecuta esto en Terminal. Pide tu contraseña de administrador y no se puede deshacer. Las tareas estrictas en sandbox necesitan esos usuarios: no volverán a funcionar hasta que se ejecute de nuevo `kinhin sandbox setup`.';
}

// Path: settings.reset
class _Translations$settings$reset$es extends Translations$settings$reset$en {
  _Translations$settings$reset$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Restablecer';
  @override
  String get action => 'Restablecer kinhin…';
  @override
  String get detail => 'Borra las credenciales, el daemon o todo. Tres confirmaciones.';
  @override
  String get preparing => 'Preparando el restablecimiento…';
  @override
  String get failed => 'No se pudo restablecer kinhin';
  @override
  String get scopeTitle => 'Restablecer kinhin';
  @override
  String get scopeMessage =>
      'Elige qué borrar. La siguiente pantalla enumera exactamente lo que se eliminará; esta acción no se puede deshacer.';
  @override
  String get next => 'Continuar';
  @override
  String planTitle({required Object scope}) => '¿Restablecer kinhin — ${scope}?';
  @override
  String get planMessage => 'Esto se borrará. No se puede deshacer.';
  @override
  String get wordTitle => 'Escribe reset para confirmar';
  @override
  String get wordMessage =>
      'kinhin eliminará de forma permanente todo lo indicado arriba. No hay forma de deshacerlo y no se conserva nada.';
  @override
  String wordHint({required Object word}) => 'escribe ${word}';
  @override
  String get erase => 'Borrar';
  @override
  late final _Translations$settings$reset$sandboxToo$es sandboxToo = _Translations$settings$reset$sandboxToo$es._(
    _root,
  );
  @override
  String get sandboxByHand =>
      'Solo un administrador puede quitar los usuarios del sandbox. Si se quedan, ejecuta esto en Terminal:';
  @override
  late final _Translations$settings$reset$scopes$es scopes = _Translations$settings$reset$scopes$es._(_root);
  @override
  late final _Translations$settings$reset$summaries$es summaries = _Translations$settings$reset$summaries$es._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$es extends Translations$settings$feedback$en {
  _Translations$settings$feedback$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Comentarios';
  @override
  String get report => 'Informar de un problema';
  @override
  String get hint => 'Abre una issue de GitHub en tu navegador.';
  @override
  String get withSupport => 'Comentarios y apoyo';
}

// Path: settings.support
class _Translations$settings$support$es extends Translations$settings$support$en {
  _Translations$settings$support$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Apoyar a kinhin';
  @override
  String get subtitle => 'kinhin es gratuito y lo desarrolla una sola persona.';
  @override
  String get open => 'Apoyar a kinhin…';
  @override
  String get hint => 'Abre la misma ventana que la estrella de la barra lateral.';
  @override
  String get message =>
      'kinhin es gratuito y lo desarrolla una sola persona. Las donaciones y los patrocinadores lo mantienen en marcha.';
  @override
  String get gitHub => 'Patrocinio mensual o único, con niveles';
  @override
  String get payPal => 'Donación única';
  @override
  String get coffee => 'Única o 1 \$/mes';
  @override
  String get wantLogo => '¿Quieres tu logotipo aquí?';
  @override
  String get becomeSponsor => 'Hazte patrocinador';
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

// Path: setup.subtitles
class _Translations$setup$subtitles$es extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$es connect = _Translations$setup$subtitles$connect$es._(_root);
  @override
  String get machine =>
      'Instala lo que necesitas para ejecutar trabajos. Puedes agregar más después en Entornos de ejecución.';
  @override
  String get review =>
      'Revisa el resumen y luego inicia. Puedes cambiar cualquier cosa después en Cuentas y Entornos de ejecución.';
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
  String get runtimeDocker => 'Configura algo donde ejecutar los trabajos (paso 2): Docker.';
  @override
  String label({required Object reasons}) => 'Aún no se puede continuar: ${reasons}';
  @override
  String get none => 'Listo para iniciar.';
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
  String get imagesHint =>
      'Imágenes preparadas adicionales, por ejemplo una sobre una base de Xcode o de Linux. Cada una tiene su propia base y se recompila por separado. Una imagen con nombre de Linux quita automáticamente la etiqueta `macos` de la flota.';
  @override
  String get servesLinux =>
      'tart está atendiendo trabajos de Linux: su imagen base se elige abajo, en Trabajos de Linux. Agrega una imagen de macOS en Más imágenes para que los trabajos de macOS tengan dónde ejecutarse.';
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
  String get none => 'No hay ningún entorno de ejecución de Linux activo.';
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
  String get chooseHint =>
      'Elige cómo ejecuta este Mac los trabajos de Linux. Puedes cambiarlo más tarde en Entornos de ejecución.';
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
  String missingBecause({required Object reason}) => 'no instalado: ${reason}';
  @override
  String get stopped => 'instalado, pero su servicio no está en ejecución';
  @override
  String stoppedBecause({required Object reason}) => 'instalado, pero no funciona: ${reason}';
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
  String get failed => 'No se pudo iniciar la instalación';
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
  String get title => 'Revisión';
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
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'Iniciar la flota automáticamente al iniciar sesión';
  @override
  late final _Translations$setup$review$labels$es labels = _Translations$setup$review$labels$es._(_root);
  @override
  String get nothingChosen => 'aún sin elegir';
  @override
  String imageShort({required Object gb}) => 'aún se está preparando (unos ${gb} GB)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, cuenta ${name}';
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
  String linuxHost({required Object linux}) => 'Trabajos de Linux (${linux})';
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
  String get subtitle => 'Reparte tu capacidad y descubre cómo funcionan los toolchains.';
  @override
  late final _Translations$setup$tune$single$es single = _Translations$setup$tune$single$es._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      'Las partes siempre suman 100 %. ${runtime} recibe lo que dejan los demás: ${percent} %.';
  @override
  String share({required Object runtime}) => '${runtime}, parte en %';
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

// Path: system.failure
class _Translations$system$failure$es extends Translations$system$failure$en {
  _Translations$system$failure$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin tuvo un problema';
  @override
  String message({required Object reason}) =>
      'kinhin se cerró inesperadamente:\n\n${reason}\n\nRegistros: ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$es extends Translations$tasks$empty$en {
  _Translations$tasks$empty$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Aún no hay tareas';
  @override
  String get text =>
      'Programa un script o un comando. Cada ejecución obtiene una VM nueva o un sandbox con su propia carpeta, que se elimina después, salvo los artefactos que conserves.';
  @override
  String get textMachine =>
      'Programa un script o un comando. Cada ejecución obtiene un contenedor nuevo o un sandbox con su propia carpeta, que se elimina después, salvo los artefactos que conserves.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$es extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'Galería…';
  @override
  String get back => '‹ Tareas';
  @override
  String get title => 'Galería de tareas';
  @override
  String get subtitle =>
      'Tareas listas para usar. Personaliza una y agrégala a tu configuración. Puedes agregar la misma otra vez con un nombre nuevo.';
  @override
  String get customize => 'Personalizar…';
  @override
  String from({required Object name}) => 'De la galería · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$es dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$es._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$es staleBranches =
      _Translations$tasks$gallery$staleBranches$es._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$es outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$es._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$es endpointUptime =
      _Translations$tasks$gallery$endpointUptime$es._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$es certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$es._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$es apiReport = _Translations$tasks$gallery$apiReport$es._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$es repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$es._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$es aiReview = _Translations$tasks$gallery$aiReview$es._(_root);
  @override
  late final _Translations$tasks$gallery$fields$es fields = _Translations$tasks$gallery$fields$es._(_root);
  @override
  late final _Translations$tasks$gallery$levels$es levels = _Translations$tasks$gallery$levels$es._(_root);
  @override
  late final _Translations$tasks$gallery$problems$es problems = _Translations$tasks$gallery$problems$es._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$es extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'Próxima ejecución';
  @override
  String get lastDay => 'Últimas 24 horas';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} exitosas',
    one: '${n} exitosa',
    other: '${n} exitosas',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) => '${failed} fallidas · ${missed} omitidas';
  @override
  String get runningNow => 'En ejecución ahora';
  @override
  String tasks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} tareas',
    one: '${n} tarea',
    other: '${n} tareas',
  );
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} en sandbox · ${vm} en una VM · ${unisolated} sin aislamiento';
  @override
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} en sandbox · ${unisolated} sin aislamiento';
  @override
  String docker({required Object n}) => '${n} en Docker';
  @override
  String waiting({required Object n}) => '${n} en espera';
}

// Path: tasks.list
class _Translations$tasks$list$es extends Translations$tasks$list$en {
  _Translations$tasks$list$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Todas las tareas';
  @override
  String get subtitle =>
      'Los trabajos de CI se quedan en Fleet. Estas son ejecuciones que kinhin inicia por su cuenta.';
  @override
  String get task => 'Tarea';
  @override
  String get isolation => 'Aislamiento';
  @override
  String get nextRun => 'Próxima ejecución';
  @override
  String get lastRun => 'Última ejecución';
  @override
  String get on => 'Sí';
  @override
  String get disabled => 'Desactivada';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · próxima ${next} · última ${last}';
  @override
  String schedule({required Object name}) => 'Programar ${name}';
  @override
  String unisolated({required Object name}) => '${name} no está aislada: se ejecuta como tu usuario sin sandbox.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} no puede ejecutarse: en un Mac, isolation strict no permite Docker. Pon runtime en tart, container o sandboxed, o isolation en shared, en config.yaml.';
  @override
  String cannotRun({required Object name}) =>
      '${name} no puede ejecutarse en este equipo con su aislamiento y su entorno de ejecución. Cámbialos en config.yaml.';
}

// Path: tasks.running
class _Translations$tasks$running$es extends Translations$tasks$running$en {
  _Translations$tasks$running$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => 'En ejecución · iniciada ${time}';
  @override
  String retries({required Object used, required Object all}) => '${used} de ${all} reintentos usados';
  @override
  String get note =>
      'La salida muestra las 500 líneas más recientes. El registro completo se guarda cuando termina la ejecución.';
  @override
  String waiting({required Object time}) => 'Esperando un hueco libre · desde las ${time}';
  @override
  String slot({required Object reason}) => 'La ejecución se inicia sola en cuanto haya un hueco libre: ${reason}';
}

// Path: tasks.places
class _Translations$tasks$places$es extends Translations$tasks$places$en {
  _Translations$tasks$places$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'En sandbox';
  @override
  String get sandboxUser => 'Usuario aparte';
  @override
  String get sandboxYou => 'Sandbox (tú)';
  @override
  String get unisolated => 'Sin aislamiento';
  @override
  String get unavailable => 'No se puede ejecutar';
}

// Path: tasks.states
class _Translations$tasks$states$es extends Translations$tasks$states$en {
  _Translations$tasks$states$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'nunca ejecutada';
  @override
  String get running => 'en ejecución';
  @override
  String get succeeded => 'exitosa';
  @override
  String get failed => 'error';
  @override
  String get timedOut => 'tiempo agotado';
  @override
  String get cancelled => 'cancelada';
  @override
  String get skipped => 'omitido';
  @override
  String get missed => 'omitida';
  @override
  String get waiting => 'en espera';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$es extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'programación';
  @override
  String get manual => 'manual';
  @override
  String get catchUp => 'omitida → ejecutar una vez';
  @override
  String get check => 'comprobación';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$es extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'terminó con el código ${code}';
  @override
  String timedOut({required Object limit}) => 'superó el tiempo de espera de ${limit} y se detuvo';
  @override
  String get interrupted => 'interrumpido: el proceso que lo ejecutaba terminó';
  @override
  String get overlapped => 'omitida: una ejecución anterior sigue en curso (concurrency: forbid)';
  @override
  String get queueFull => 'omitida: la cola de ejecuciones en espera está llena';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
        n,
        many: 'se perdieron ${n} ejecuciones programadas desde ${time} mientras kinhin no estaba en ejecución',
        one: 'se perdió ${n} ejecución programada desde ${time} mientras kinhin no estaba en ejecución',
        other: 'se perdieron ${n} ejecuciones programadas desde ${time} mientras kinhin no estaba en ejecución',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$es extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'Ejecutar a mano';
  @override
  String every({required Object time}) => 'Cada ${time}';
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => 'Cada hora';
  @override
  String daily({required Object time}) => 'Todos los días a las ${time}';
  @override
  String weekdays({required Object time}) => 'De lunes a viernes a las ${time}';
  @override
  String monthly({required Object time}) => 'El primer día del mes a las ${time}';
  @override
  late final _Translations$tasks$schedule$days$es days = _Translations$tasks$schedule$days$es._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$es extends Translations$tasks$time$en {
  _Translations$tasks$time$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get now => 'ahora';
  @override
  String inMinutes({required Object n}) => 'en ${n} min';
  @override
  String inHours({required Object n}) => 'en ${n} h';
  @override
  String inDays({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'en ${n} día',
    many: 'en ${n} días',
    other: 'en ${n} días',
  );
  @override
  String today({required Object time}) => 'Hoy ${time}';
  @override
  String yesterday({required Object time}) => 'Ayer ${time}';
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
class _Translations$tasks$bytes$es extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String b({required Object n}) => '${n} B';
  @override
  String kb({required Object n}) => '${n} KB';
  @override
  String mb({required Object n}) => '${n} MB';
  @override
  String gb({required Object n}) => '${n} GB';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$es extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Omitir la nueva ejecución';
  @override
  String get queue => 'Poner la nueva ejecución en cola';
  @override
  String get both => 'Ejecutar ambos';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$es extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'Omitirla';
  @override
  String get runOnce => 'Ejecutar una vez al despertar';
}

// Path: tasks.check
class _Translations$tasks$check$es extends Translations$tasks$check$en {
  _Translations$tasks$check$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Comprobación';
  @override
  String get subtitle =>
      'Ejecuta la tarea una vez en su runner y enumera las herramientas que encuentra. Es una ejecución real, sin reintentos.';
  @override
  String get button => 'Comprobación';
  @override
  String get running => 'Comprobando en el runner…';
  @override
  String silent({required Object reason}) =>
      'El daemon no dice cómo va la comprobación, y puede que siga en curso: ${reason}';
  @override
  String get cancel => 'Cancelar comprobación';
  @override
  late final _Translations$tasks$check$close$es close = _Translations$tasks$check$close$es._(_root);
  @override
  String checked({required Object time}) => 'Comprobado: ${time}';
  @override
  String get never =>
      'Aún no se ha comprobado. Una comprobación inicia una vez la VM, el contenedor o el sandbox de la tarea y ejecuta el comando tal como está escrito.';
  @override
  String get neverMachine =>
      'Aún no se ha comprobado. Una comprobación inicia una vez el contenedor o el sandbox de la tarea y ejecuta el comando tal como está escrito.';
  @override
  String get needsNewer => 'Comprobar una tarea requiere un daemon más reciente.';
  @override
  String failed({required Object reason}) => 'La comprobación no funcionó: ${reason}';
  @override
  String get found => 'encontrado';
  @override
  String foundVersion({required Object version}) => 'encontrado · ${version}';
  @override
  String get missing => 'falta';
  @override
  String get unknown => 'desconocido';
  @override
  late final _Translations$tasks$check$summary$es summary = _Translations$tasks$check$summary$es._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$es extends Translations$tasks$history$en {
  _Translations$tasks$history$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Historial de ejecuciones';
  @override
  String get subtitle => 'Las últimas 50 ejecuciones, con sus registros y artefactos.';
  @override
  String get none => 'Aún no hay ejecuciones.';
  @override
  String get started => 'Inicio';
  @override
  String get trigger => 'Origen';
  @override
  String get duration => 'Duración';
  @override
  String get exit => 'Salida';
  @override
  String get result => 'Resultado';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => 'código ${code}';
  @override
  String get timeout => 'tiempo límite';
}

// Path: tasks.log
class _Translations$tasks$log$es extends Translations$tasks$log$en {
  _Translations$tasks$log$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Registro';
  @override
  String get live => 'en directo';
  @override
  String get finished => 'finalizado';
  @override
  String get none => 'Sin salida.';
  @override
  String get newest => 'La salida muestra las 500 líneas más recientes.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$es extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Artefactos';
  @override
  String get subtitle => 'Copiados antes de que se eliminara la carpeta de la ejecución.';
}

// Path: tasks.settings
class _Translations$tasks$settings$es extends Translations$tasks$settings$en {
  _Translations$tasks$settings$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ajustes';
  @override
  String get subtitle => 'Los cambios se aplican a la próxima ejecución.';
  @override
  String get schedule => 'Programación';
  @override
  String get command => 'Comando';
  @override
  String get isolation => 'Aislamiento';
  @override
  String get overlap => 'Cuando se solapan ejecuciones';
  @override
  String get missed => 'Cuando se omite una ejecución';
  @override
  String get timeout => 'Tiempo límite';
  @override
  String get network => 'Red';
  @override
  String get noNetwork => 'Sin red';
  @override
  String get artifacts => 'Conservar artefactos';
  @override
  String get environment => 'Entorno';
  @override
  String secret({required Object name}) => 'Secreto ${name}';
  @override
  String get alsoEnv => 'También como variable de entorno';
  @override
  String get stored => 'guardado';
  @override
  String get missing => 'falta';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => 'Algo de aquí parecía una credencial, así que el daemon lo oculta.';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$es extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'Una VM de Tart nueva en cada ejecución, que se elimina después';
  @override
  String get container => 'Un contenedor de Apple nuevo en cada ejecución, que se elimina después';
  @override
  String get docker => 'Un contenedor Docker nuevo en cada ejecución, que se elimina después · comparte su kernel';
  @override
  String sandboxUser({required Object profile}) => 'Perfil: ${profile} · se ejecuta como un usuario de sandbox aparte';
  @override
  String sandboxYou({required Object profile}) =>
      'Perfil: ${profile} · se ejecuta como tú, así que puede leer tus otros procesos';
}

// Path: tasks.failures
class _Translations$tasks$failures$es extends Translations$tasks$failures$en {
  _Translations$tasks$failures$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => 'No se pudo ejecutar ${name}';
  @override
  String get cancel => 'No se pudo cancelar la ejecución';
  @override
  String enabled({required Object name}) => 'No se pudo cambiar ${name}';
  @override
  String get command => 'No se pudo ejecutar el comando';
}

// Path: tasks.form
class _Translations$tasks$form$es extends Translations$tasks$form$en {
  _Translations$tasks$form$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nueva tarea';
  @override
  String editTitle({required Object name}) => 'Editar ${name}';
  @override
  String get add => 'Agregar tarea';
  @override
  late final _Translations$tasks$form$source$es source = _Translations$tasks$form$source$es._(_root);
  @override
  String get task => 'Tarea';
  @override
  String get masked =>
      'Lo que parece una credencial está oculto aquí como [REDACTED]. Lo que dejes como está conserva su valor.';
  @override
  String cannotRunHere({required Object reason}) => 'Se puede guardar, pero no ejecutar en este equipo: ${reason}';
  @override
  String get name => 'Nombre';
  @override
  String get command => 'Comando o script';
  @override
  String get schedule => 'Programación';
  @override
  String get everyInterval => 'Cada…';
  @override
  String get cronExpression => 'Expresión de Cron';
  @override
  String get byHand => 'A mano';
  @override
  String get timeZone => 'Zona horaria';
  @override
  String get interval => 'Intervalo (por ejemplo, 30m o 6h)';
  @override
  String next({required Object times}) => 'Siguiente: ${times}';
  @override
  String get overlap => 'Si la ejecución anterior sigue en curso';
  @override
  String get overlapSkip => 'Omitir';
  @override
  String get overlapQueue => 'Cola';
  @override
  String get overlapAllow => 'Permitir superposición';
  @override
  String get missedMac => 'Si el Mac estaba suspendido en ese momento';
  @override
  String get missed => 'Si este equipo estaba suspendido en ese momento';
  @override
  String get timeout => 'Tiempo límite (min)';
  @override
  String get retries => 'Reintentos';
  @override
  String get isolation => 'Aislamiento';
  @override
  String get modeNone => 'Ninguno';
  @override
  String get noneWarning =>
      'Ninguno se ejecuta como tu usuario con acceso total. Elige VM o En sandbox salvo que la tarea necesite tu llavero o tus archivos.';
  @override
  String get noneWarningOther =>
      'Ninguno se ejecuta como tu usuario con acceso total. Elige otro aislamiento salvo que la tarea necesite tus propios archivos.';
  @override
  String get consent => 'Entiendo que esta tarea no está aislada';
  @override
  String get runtime => 'Entorno de ejecución';
  @override
  String get tart => 'VM de Tart';
  @override
  String get container => 'Contenedor';
  @override
  String get image => 'Imagen (opcional)';
  @override
  String get vmHelp =>
      'Una VM nueva de Tart o un contenedor de Apple por ejecución, que se eliminan después. La imagen debe ser una creada con `kinhin image prepare` y ya tener las herramientas que enumera la comprobación.';
  @override
  String get dockerHelp =>
      'Un contenedor de Docker nuevo y restringido por ejecución, que se elimina después. Protege menos que una VM: comparte un kernel de Linux con tus otros contenedores. Docker debe estar en marcha, y la imagen necesita bash y las herramientas que enumera la comprobación. Deja la imagen vacía para usar la de tus runners de Docker.';
  @override
  String get dockerHelpMachine =>
      'Un contenedor de Docker nuevo y restringido por ejecución, que se elimina después. Comparte un kernel de Linux con tus otros contenedores. Docker debe estar en marcha, y la imagen necesita bash y las herramientas que enumera la comprobación. Deja la imagen vacía para usar la de tus runners de Docker.';
  @override
  String get profile => 'Perfil';
  @override
  String get generic => 'Genérico';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'Hosts de red (opcional)';
  @override
  String get inspect => 'Inspeccionar HTTPS';
  @override
  String get inspectHelp =>
      'El sandbox descifra HTTPS hacia estos hosts y rechaza una petición destinada a otro sitio. Los programas que fijan certificados dejan de funcionar.';
  @override
  String get inspectNeedsHost => 'Inspeccionar HTTPS necesita un host de red.';
  @override
  String get sandboxUserHelp =>
      'Se ejecuta como un usuario de sandbox aparte, no como tú, así que no puede leer tus procesos. Sin simulador de iOS ni firma con el llavero de inicio de sesión, y sin red salvo los hosts de config.yaml. Para ejecutarla como tú, define `isolation: shared` en config.yaml.';
  @override
  String get sandboxYouHelp =>
      'Se ejecuta en el sandbox como tú, así que puede leer tus otros procesos. No tiene red salvo que aquí se indiquen hosts.';
  @override
  String get environment => 'Entorno';
  @override
  String get environmentHelp => 'Variables simples. Los valores se guardan como texto en config.yaml.';
  @override
  String get value => 'Valor';
  @override
  String get addVariable => 'Agregar variable';
  @override
  String get removeVariable => 'Quitar variable';
  @override
  String get secrets => 'Secretos';
  @override
  String get secretsHelp => 'Los valores van al Llavero, nunca a un archivo.';
  @override
  String get secretsHelpOther => 'El daemon guarda los valores en su propio archivo de secretos, nunca en config.yaml.';
  @override
  String get item => 'Elemento del Llavero';
  @override
  String get itemOther => 'Nombre del secreto';
  @override
  String get pasteValue => 'Pegar valor';
  @override
  String get addSecret => 'Agregar secreto';
  @override
  String get removeSecret => 'Quitar secreto';
  @override
  String get secretEnv => 'Definir también como variable de entorno';
  @override
  String get secretEnvDocker =>
      'Una tarea de Docker recibe sus secretos solo como archivos. Para usar Env, elige VM o En sandbox.';
  @override
  String get secretEnvNone =>
      'Env necesita el aislamiento VM o En sandbox (isolation strict). Con Ninguno, otro trabajo de tu usuario puede leer el entorno.';
  @override
  String get secretEnvOther =>
      'Solo isolation strict puede definir los secretos también como variables de entorno. De lo contrario, otro trabajo de tu usuario podría leerlos.';
  @override
  String get checkSubtitle =>
      'Ejecuta la tarea una vez en su runner, con una sonda para cada herramienta que necesita.';
  @override
  String get checkNever =>
      'Aún no se ha comprobado. Una comprobación es una ejecución real, así que puede tener efectos secundarios.';
  @override
  late final _Translations$tasks$form$problems$es problems = _Translations$tasks$form$problems$es._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$es extends Translations$tasks$command$en {
  _Translations$tasks$command$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Ejecutar un comando';
  @override
  String get subtitle =>
      'Se ejecuta una vez en un sandbox: en una carpeta vacía, sin red ni acceso a tus archivos. No se programa nada.';
  @override
  String get command => 'Comando';
  @override
  String get timeout => 'Tiempo límite';
  @override
  String get run => 'Ejecutar';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$es extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cómo funcionan los toolchains';
  @override
  String get subtitle => 'En esta app no se elige nada: los repositorios describen lo que necesitan.';
  @override
  String get collapse => 'Contraer';
  @override
  String get expand => 'Expandir';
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
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: '${n} repositorio usa imágenes derivadas',
    many: '${n} repositorios usan imágenes derivadas',
    other: '${n} repositorios usan imágenes derivadas',
  );
  @override
  String get unreadable => 'No se pudo leer config.yaml; consulta el mensaje de arriba.';
  @override
  String get others => 'Otros repositorios';
  @override
  String tools({required Object names}) => 'Herramientas ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'Stacks ${names}';
  @override
  String baseImage({required Object name}) => 'Imagen base: ${name}';
  @override
  String derivedImage({required Object name}) => 'Imagen derivada: ${name}';
  @override
  late final _Translations$toolchains$repos$source$es source = _Translations$toolchains$repos$source$es._(_root);
  @override
  late final _Translations$toolchains$repos$detail$es detail = _Translations$toolchains$repos$detail$es._(_root);
  @override
  String get noProjectImages =>
      'Aquí ningún trabajo se ejecuta en una VM de Tart, así que no se crean imágenes para repositorios concretos. Sus trabajos usan la imagen base.';
}

// Path: toolchains.images
class _Translations$toolchains$images$es extends Translations$toolchains$images$en {
  _Translations$toolchains$images$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '${n} GB';
  @override
  String lastUsed({required Object when}) => 'último uso ${when}';
  @override
  String get justNow => 'ahora mismo';
  @override
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'hace ${n} minuto',
    many: 'hace ${n} minutos',
    other: 'hace ${n} minutos',
  );
  @override
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'hace ${n} hora',
    many: 'hace ${n} horas',
    other: 'hace ${n} horas',
  );
  @override
  String daysAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: 'hace ${n} día',
    many: 'hace ${n} días',
    other: 'hace ${n} días',
  );
  @override
  String get repoFileTitle => 'Imágenes de archivos .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'Imágenes derivadas que ninguna lista fija de toolchains contempla. Sus versiones provienen de archivos del repositorio en el momento del trabajo.';
  @override
  String get building => 'en creación';
  @override
  String get missing => 'se crea antes del primer trabajo que la necesite';
  @override
  String failed({required Object reason}) => 'no se pudo crear: ${reason}';
  @override
  String unclear({required Object reason}) => 'se desconoce: ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$es extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Inspeccionar repositorios';
  @override
  String get subtitle => 'Lo que necesita cada repositorio y si su configuración ya lo declara.';
  @override
  String get start => 'Inspeccionar repositorios';
  @override
  String get again => 'Inspeccionar de nuevo';
  @override
  String get failed => 'No se pudieron inspeccionar los repositorios';
  @override
  String get never => 'Aún sin inspeccionar.';
  @override
  String get running => 'Leyendo los repositorios que selecciona config.yaml…';
  @override
  String get filter => 'Filtrar repositorios';
  @override
  String get noneSelected => 'config.yaml no selecciona ningún repositorio.';
  @override
  String get noneMatch => 'Ningún repositorio coincide con el filtro.';
  @override
  String repos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: '${n} repositorio',
    many: '${n} repositorios',
    other: '${n} repositorios',
  );
  @override
  String owners({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    one: '${n} propietario',
    many: '${n} propietarios',
    other: '${n} propietarios',
  );
  @override
  String withRepoFile({required Object n}) => '${n} con .kinhin/config.yml';
  @override
  String withRecommendations({required Object n}) => '${n} con recomendaciones';
  @override
  String coveredCount({required Object n}) => '${n} cubiertos';
  @override
  String missingCount({required Object n}) => '${n} incompletos';
  @override
  String notInspectedCount({required Object n}) => '${n} sin inspeccionar';
  @override
  String get covered => 'Cubierto';
  @override
  String get missing => 'Incompleto';
  @override
  String get noRecommendations => 'Sin recomendaciones';
  @override
  String get notInspected => 'Sin inspeccionar';
  @override
  String get nothingFound => 'No se encontraron archivos de toolchain · solo la imagen base';
  @override
  String allDeclared({required Object names}) => 'Recomendado: ${names} · todo declarado';
  @override
  String someMissing({required Object names, required Object missing}) => 'Recomendado: ${names} · falta ${missing}';
  @override
  String get dependencies => 'Dependencias';
  @override
  String get dependenciesNote =>
      'Lo que necesitan los archivos del repositorio, con el archivo del que procede cada cosa.';
  @override
  String get noDependencies => 'No se encontraron archivos de dependencias en este repositorio.';
  @override
  String get recommended => 'Recomendado';
  @override
  String get recommendedNote => 'Los toolchains que kinhin declararía para este repositorio.';
  @override
  String get nothingToRecommend =>
      'Nada que recomendar: los archivos del repositorio no nombran ningún toolchain que kinhin pueda instalar.';
  @override
  String get declared => 'Declarado';
  @override
  String get declaredInRepo => 'Los toolchains que le da el .kinhin/config.yml del repositorio.';
  @override
  String get declaredInConfig => 'Los toolchains que config.yaml da a este repositorio.';
  @override
  String get noneDeclared => 'Ninguno declarado.';
  @override
  String addMissing({required Object names}) => 'Falta: ${names}. Agrégalo a la entrada projects: de este repositorio.';
  @override
  String get image => 'Imagen';
  @override
  String get imageNote => 'La imagen derivada que usan los trabajos de este repositorio.';
  @override
  String get noImage => 'Aún no hay imagen derivada. El primer trabajo de este repositorio crea una.';
  @override
  String unmatched({required Object names}) => 'kinhin no conoce: ${names}';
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
  String get none => 'Aún no hay ningún entorno de ejecución configurado. Configura uno en Entornos de ejecución.';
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
  String get failed => 'No se pudo iniciar la recompilación';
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
  String get title => 'Catálogo';
  @override
  String get subtitle => 'Lo que puedes pedir. Copia una línea en el .kinhin/config.yml de un repositorio.';
  @override
  String get group => 'Grupo';
  @override
  String get languages => 'Lenguajes';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'Herramientas de compilación';
  @override
  String get cloud => 'Nube';
  @override
  String get stacks => 'Stacks';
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

// Path: tools.workflow
class _Translations$tools$workflow$es extends Translations$tools$workflow$en {
  _Translations$tools$workflow$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Probar un workflow';
  @override
  String get subtitle => 'Ejecuta un archivo de workflow en local antes de hacer push';
  @override
  String get choose => 'Elegir archivo de workflow…';
  @override
  String get name => 'Workflow';
  @override
  String get job => 'Trabajo';
  @override
  String get jobLabel => 'Job de workflow';
  @override
  String get allJobs => 'Todos los trabajos';
  @override
  String get noJobs => 'No hay trabajos que ejecutar';
  @override
  String get run => 'Ejecutar workflow';
  @override
  String get runAgain => 'Ejecutar de nuevo';
  @override
  String get done => 'Listo';
  @override
  String get pending => 'pendiente';
  @override
  String get running => 'en ejecución';
  @override
  String partial({required Object n}) => 'parcial: ${n} omitidos por no ser compatibles';
  @override
  String failedJobs({required Object n}) => '${n} fallidos';
  @override
  String reach({required Object folder}) =>
      'Los trabajos se ejecutan en contenedores Linux con una copia de ${folder}, incluidos .git y archivos como .env. Sus pasos pueden leerla entera y acceder a internet, así que prueba solo archivos de confianza.';
}

// Path: tools.video
class _Translations$tools$video$es extends Translations$tools$video$en {
  _Translations$tools$video$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Crear un video';
  @override
  String get subtitle => 'Videos de lanzamiento creados en un contenedor';
  @override
  String get chooseRepository => 'Elegir repositorio…';
  @override
  String get changeRepository => 'Cambiar repositorio…';
  @override
  String get repositoryHint => 'Elige el repositorio cuya carpeta .kinhin/videos/ contiene tus videos.';
  @override
  String get video => 'Video';
  @override
  String get none => 'Aún no hay videos aquí. Crea uno abajo.';
  @override
  String get newName => 'Nombre del video nuevo (predeterminado: launch)';
  @override
  String get create => 'Video nuevo';
  @override
  String get createFailed => 'No se pudo crear el video';
  @override
  String get openFailed => 'No se pudieron leer los videos';
  @override
  String get buildFailed => 'No se pudo iniciar la compilación';
  @override
  String get fast => 'Vista previa rápida';
  @override
  String get build => 'Compilar';
  @override
  late final _Translations$tools$video$showWhenDone$es showWhenDone = _Translations$tools$video$showWhenDone$es._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$es show = _Translations$tools$video$show$es._(_root);
  @override
  String get showFailed => 'No se pudo abrir la carpeta';
  @override
  String get imageNote =>
      'Las compilaciones se ejecutan en un contenedor (contenedor de Apple o Docker); la primera descarga la imagen de video.';
  @override
  String reach({required Object folder}) =>
      'La compilación se ejecuta en un contenedor que ve todo ${folder}, también .git y archivos como .env. Ejecuta los scripts del proyecto y puede acceder a internet, así que compila solo videos de confianza.';
  @override
  String get make => 'Crear video';
  @override
  String get music => 'Música';
  @override
  String get searchHint => 'Buscar música libre (CC0 y dominio público)';
  @override
  String get searchNote => 'Las palabras de búsqueda se envían a Openverse.';
  @override
  String get search => 'Buscar';
  @override
  String get addToVideo => 'Agregar al video';
  @override
  String get builtIn => 'incluida';
  @override
  String current({required Object track}) => 'Música de este video: ${track}';
  @override
  String added({required Object title, required Object video}) => 'Se agregó “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'Se guardó “${title}”. Agrega esto a la configuración del video:\n${lines}';
  @override
  String credit({required Object credit}) => 'Menciona esta pista junto al video: ${credit}';
  @override
  String get license =>
      'Las licencias son las declaradas por la fuente. Eres responsable del uso que hagas de una pista.';
}

// Path: tray.label
class _Translations$tray$label$es extends Translations$tray$label$en {
  _Translations$tray$label$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin, no está en ejecución';
  @override
  String get starting => 'kinhin, iniciando';
  @override
  String get stopping => 'kinhin, deteniendo';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: 'kinhin, ${n} runners',
    one: 'kinhin, ${n} runner',
    other: 'kinhin, ${n} runners',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: 'kinhin, ${n} runners, en pausa',
    one: 'kinhin, ${n} runner, en pausa',
    other: 'kinhin, ${n} runners, en pausa',
  );
  @override
  String get updatingQueue => 'kinhin, actualizando la cola';
}

// Path: tray.status
class _Translations$tray$status$es extends Translations$tray$status$en {
  _Translations$tray$status$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — cola ${queue} · deseados ${desired} · límite ${cap}';
  @override
  String get autoResume => 'reanudación automática: libera la flota cuando la cola está vacía';
  @override
  String queueAge({required Object n}) => 'antigüedad de la cola: ${n} s';
  @override
  String queueAgeStale({required Object n}) =>
      'antigüedad de la cola: ${n} s (desactualizada: falló una consulta a la forja o el motor está detenido)';
  @override
  String slowed({required Object seconds, required Object reason}) => 'comprobación cada ${seconds} s (${reason})';
  @override
  String apiBudget({required Object time}) =>
      'el presupuesto de API de la forja se está agotando; se consulta con menos frecuencia hasta que se restablezca a las ${time}';
  @override
  String retry({required Object time}) => 'lo intentará de nuevo por sí solo a las ${time}';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$es extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Token guardado en tu Llavero ✓: pega uno nuevo solo para reemplazarlo.';
  @override
  String get computer => 'Token guardado en este equipo ✓: pega uno nuevo solo para reemplazarlo.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$es extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'Error de Llavero: ${reason}';
  @override
  String computer({required Object reason}) => 'Error del almacén de credenciales: ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$es extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) =>
      'No se puede acceder a ${forge} en esta dirección, así que no se comprobó el token. Revisa la dirección del servidor y la conexión de este equipo.';
  @override
  String tokenRefused({required Object forge}) =>
      '${forge} responde, pero rechaza este token. Crea uno nuevo y pégalo.';
  @override
  String missingPermission({required Object forge}) =>
      '${forge} reconoce este token, pero le falta un permiso. Añade el permiso o crea uno nuevo.';
  @override
  String notFound({required Object forge}) =>
      '${forge} no encuentra nada con este nombre que el token pueda ver. Revisa el nombre o el acceso del token.';
  @override
  String rateLimited({required Object forge}) =>
      '${forge} no admite más peticiones por ahora. Espera un rato y vuelve a intentarlo; puede que el token esté bien.';
  @override
  String serverError({required Object forge}) =>
      '${forge} tiene un problema propio en este momento. Inténtalo más tarde; puede que el token esté bien.';
  @override
  String get insecureAddress =>
      'El token no se envió porque esta dirección no está cifrada. Usa una que empiece por https://.';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$es extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usa owner/name para un repositorio, o solo el nombre de una organización para atender todos sus repositorios. El token se guarda en tu Llavero, nunca en un archivo. GitHub está alojado en github.com de forma predeterminada. Agrega un host de empresa solo para GHES (https://github.example.com) o para residencia de datos de GHEC (https://acme.ghe.com).';
  @override
  String get computer =>
      'Usa owner/name para un repositorio, o solo el nombre de una organización para atender todos sus repositorios. El token se guarda en el almacén de credenciales de este equipo, nunca en config.yaml. GitHub está alojado en github.com de forma predeterminada. Agrega un host de empresa solo para GHES (https://github.example.com) o para residencia de datos de GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$es extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Usa una ruta para un repositorio (o proyecto), o un nombre de grupo/organización para atender todo lo que contiene. El token se guarda en tu Llavero, nunca en un archivo.';
  @override
  String get computer =>
      'Usa una ruta para un repositorio (o proyecto), o un nombre de grupo/organización para atender todo lo que contiene. El token se guarda en el almacén de credenciales de este equipo, nunca en config.yaml.';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$es extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'Token «Fine-grained»';
  @override
  String get classic => 'Token «Classic»';
  @override
  String oneRepository({required Object kind}) => '${kind}, un repositorio';
  @override
  String organization({required Object kind}) => '${kind}, toda la organización';
  @override
  String get access => 'Token de acceso';
  @override
  String get personal => 'Token de acceso personal';
  @override
  String get projectOrGroup => 'Token de acceso de proyecto o grupo';
  @override
  String get api => 'Token de acceso a la API';
  @override
  String get repository => 'Token de acceso de repositorio';
  @override
  String get workspace => 'Token de acceso de workspace';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$es extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access: solo “${scope}”';
  @override
  String get administration => 'Repository permissions → Administration: Read and write (registrar y quitar runners)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (ver trabajos en cola y en ejecución)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (se agrega automáticamente)';
  @override
  String owner({required Object scope}) => 'Resource owner: la organización “${scope}”';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (registrar y quitar runners; el único permiso «Fine-grained» que aceptan los endpoints de organización)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (ver trabajos en cola y en ejecución: el único acceso «Fine-grained» a las ejecuciones; GitHub no ofrece para los tokens un permiso de ejecuciones a nivel de organización)';
  @override
  String get classicRepository => 'Scope: repo';
  @override
  String get classicOrganization =>
      'Scopes: admin:org, repo. repo cubre los runners y trabajos de cada repositorio; admin:org gestiona los runners';
  @override
  String get note =>
      'Los tokens «Fine-grained» y «Classic» no pueden leer de una vez las ejecuciones de toda la organización (GitHub no documenta ningún endpoint de ejecuciones a nivel de organización): kinhin lee las de cada repositorio por separado.';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$es extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository =>
      'Scope: write:repository (registrar y quitar runners, leer trabajos en cola, listar repositorios)';
  @override
  String get organization => 'Scope: write:organization (registrar y quitar los runners de la organización)';
  @override
  String get read => 'Scope: read:repository (listar repositorios, leer trabajos en cola)';
  @override
  String onlyOrganization({required Object scope}) => 'Solo para una organización: ${scope}';
  @override
  String get repositoryNote =>
      'El usuario del token debe ser propietario del repositorio (o administrador); los scopes por sí solos no bastan.';
  @override
  String get organizationNote =>
      'El usuario del token debe ser propietario de la organización (o administrador); los scopes por sí solos no bastan.';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$es extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'Scopes: create_runner, manage_runner, read_api (o api)';
  @override
  String get role => 'Rol: Maintainer (proyecto) u Owner (grupo)';
  @override
  String get note =>
      'Crear runners requiere ser Maintainer de un proyecto u Owner de un grupo, y GitLab 16.0 o posterior.';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$es extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access: ${name}';
  @override
  String get anyOrganization => 'Organization access: la organización que se va a atender';
  @override
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';
  @override
  String get note =>
      'kinhin crea un token de agente del clúster (“kinhin: <account>”) para sus agentes y lo reemplaza en cada inicio.';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$es extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'Scope: Agent Pools (Read & manage), nada más';
  @override
  String get role => 'Rol: Administrator en el pool de agentes';
  @override
  String get note =>
      'Los agentes se registran con este token, así que se copia en cada instancia de runner: usa un token dedicado que solo tenga este scope.';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$es extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Scopes: runner:write, runner:read, pipeline:read (tokens de repositorio)';
  @override
  String get workspace => 'Scopes: runner (o runner:write + runner:read), pipeline (o pipeline:read)';
  @override
  String get note =>
      'Las contraseñas de aplicación no cubren los runners: usa un token de acceso de workspace o de repositorio. kinhin crea un runner por instancia y captura su secreto de OAuth al crearlo.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$es extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'Alertas';
  @override
  String get hostRuntime => 'Trabajos en el propio equipo';
  @override
  String get install => 'Instalación';
  @override
  String get sandboxUsers => 'Usuarios del sandbox';
  @override
  String get storage => 'Almacenamiento';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$es extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'Buscar en el registro';
  @override
  String count({required Object n, required Object total}) => '${n} de ${total}';
  @override
  String get none => 'Sin coincidencias';
  @override
  String get previous => 'Coincidencia anterior';
  @override
  String get next => 'Coincidencia siguiente';
  @override
  String get close => 'Cerrar la barra de búsqueda';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$es extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'Contenedor';
  @override
  String get none => 'Sin aislamiento';
}

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$es extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Se ejecutan sin aislamiento en este Mac. Abre Aislamiento para ver los detalles.';
  @override
  String get other => 'Se ejecutan sin aislamiento en este equipo. Abre Aislamiento para ver los detalles.';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$es extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get low => 'Confianza baja';
  @override
  String get medium => 'Confianza media';
  @override
  String get high => 'Confianza alta';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$es extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Cómo se calcula el tiempo estimado';
  @override
  String get recording => 'kinhin registra cuánto tardan los trabajos terminados y sus pasos.';
  @override
  String get mean =>
      'El tiempo estimado usa la media de las muestras correctas del periodo considerado, agrupadas por entorno de ejecución cuando hay suficientes, y resta el tiempo que ya llevan los trabajos en ejecución.';
  @override
  String get slots =>
      'Cada trabajo en cola se asigna al siguiente slot de trabajo libre de su entorno de ejecución. Cada trabajo y paso en ejecución muestra el tiempo restante según su duración habitual.';
  @override
  String get steps =>
      'Las estimaciones de los pasos se basan en pasos terminados con el mismo nombre, con preferencia por el entorno de ejecución del trabajo.';
  @override
  String get excluded =>
      'Los trabajos fallidos, cancelados, omitidos o que agotaron el tiempo no cuentan como muestras.';
  @override
  String get confidence =>
      'La confianza refleja la dispersión y la antigüedad de las muestras y los entornos de ejecución que cubren.';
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
  String get softnet => 'Las VMs de Tart arrancan detrás de Softnet';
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
  String get summary => 'Una tarea se ejecuta en este Mac en un sandbox con sus propias carpetas personal y temporal.';
  @override
  String get summaryMachine =>
      'Una tarea se ejecuta en este equipo en un sandbox con sus propias carpetas personal y temporal.';
  @override
  String get writes => 'Solo puede escribir en las carpetas indicadas';
  @override
  String get home => 'No puede leer tu carpeta personal ni otros volúmenes';
  @override
  String get network => 'Sin red, salvo que se indiquen hosts';
  @override
  String get kernel => 'Comparte el kernel del Mac: no es una barrera de VM';
  @override
  String get kernelMachine => 'Comparte el kernel del equipo: no es una barrera de VM';
  @override
  String get simulator => 'Sin simulador de iOS ni firma con el llavero de inicio de sesión';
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
  @override
  String get summary => 'Se ejecuta como tu usuario con acceso total.';
  @override
  String get xcode => 'Xcode, los simuladores y el Llavero funcionan igual que para ti';
  @override
  String get files => 'Todo lo que ejecute puede leer tus archivos';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$es extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'La imagen base no debe estar vacía.';
  @override
  String get leadingDash => 'La imagen base no debe empezar por “-”.';
  @override
  String get containsSpace => 'La imagen base no debe contener espacios.';
  @override
  String get badDigest =>
      'La imagen base debe terminar con un digest sha256 de 64 caracteres hexadecimales en minúscula (sha256:<hex>).';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$es extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Escribe un nombre de pool.';
  @override
  String get badName =>
      'Un nombre de pool lleva minúsculas, dígitos y guiones internos, hasta 32 caracteres (forma parte de una etiqueta de runner).';
  @override
  String takenName({required Object name}) => 'Ya existe un pool llamado “${name}”.';
  @override
  String get badCpus => 'Las CPU deben ser un número entero, 1 o más.';
  @override
  String get badMemory => 'La memoria debe ser un número entero de GB, 1 o más.';
  @override
  String get badMax => '«Máximo a la vez» debe ser un número entero, 1 o más.';
  @override
  String get badIdle => '«Mínimo de inactivos» debe ser un número entero, 0 o más.';
  @override
  String idleOverMax({required Object n}) =>
      '«Mínimo de inactivos» debe ser como mucho igual a «Máximo a la vez» (${n}).';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$es extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'Primero indica un repositorio (owner/repo).';
  @override
  String exists({required Object pattern}) => 'Ya existe una ruta para \'${pattern}\'.';
  @override
  String get consentMac =>
      'Las rutas de host ejecutan el código de este repositorio directamente en tu Mac con tus privilegios. Marca la casilla para confirmar o elige otro entorno de ejecución.';
  @override
  String get consentOther =>
      'Las rutas de host ejecutan el código de este repositorio directamente en este equipo con tus privilegios. Marca la casilla para confirmar o elige otro entorno de ejecución.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$es extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Ventana + barra de menús';
  @override
  String get windowAndMenuBarMachine => 'Ventana + bandeja del sistema';
  @override
  String get windowOnly => 'Solo ventana';
  @override
  String get menuBarOnly => 'Solo barra de menús';
  @override
  String get menuBarOnlyMachine => 'Solo bandeja del sistema';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$es extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'Abre una ventana de la flota y mantiene el ○ en la barra de menús.';
  @override
  String get windowAndMenuBarMachine => 'Abre una ventana de la flota y mantiene el ○ en la bandeja del sistema.';
  @override
  String get windowOnly => 'Una app normal: sin ítem en la barra de menús; al cerrar la ventana se sale de kinhin.';
  @override
  String get windowOnlyMachine =>
      'Una app normal: sin icono en la bandeja del sistema; al cerrar la ventana se sale de kinhin.';
  @override
  String get menuBarOnly => 'La app clásica de barra de menús: abre la ventana cuando quieras desde el menú.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$es extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Abrir al iniciar sesión';
  @override
  String get needsApproval =>
      'kinhin necesita tu aprobación para abrirse al iniciar sesión. Apruébalo en Ajustes del Sistema → General → Ítems de inicio.';
  @override
  String notAdded({required Object reason}) => 'No se pudo agregar kinhin a tus ítems de inicio de sesión: ${reason}';
  @override
  String notAddedMachine({required Object reason}) =>
      'No se pudo configurar kinhin para que se abra al iniciar sesión: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'No se pudo quitar kinhin de tus ítems de inicio de sesión: ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'kinhin sigue abriéndose al iniciar sesión: ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$es extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Quitar también los usuarios del sandbox?';
  @override
  String get message =>
      'El alcance «Todo» también quita los usuarios del sandbox de kinhin (_kinhinsb*) y sus directorios personales. Esta acción no se puede deshacer.';
  @override
  String get confirm => 'Quitarlos';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$es extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get config => 'Configuración y credenciales';
  @override
  String get daemon => 'Daemon';
  @override
  String get sandbox => 'Usuarios del sandbox';
  @override
  String get all => 'Todo';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$es extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get config =>
      'Elimina el archivo de configuración, todos los tokens guardados, los registros y el estado local. Se conservan las VMs, las imágenes, la caché de toolchains y el daemon.';
  @override
  String get configMachine =>
      'Elimina el archivo de configuración, todos los tokens guardados, los registros y el estado local. Se conservan los contenedores, las imágenes, la caché de toolchains y el daemon.';
  @override
  String get daemon =>
      'Detiene la flota y quita el daemon en segundo plano. Todo lo demás se conserva; `kinhin daemon install` lo reinstala.';
  @override
  String get sandbox =>
      'Quita los usuarios del sandbox de kinhin (_kinhinsb*) y sus directorios personales en /private/var/kinhin-sandbox. Todo lo demás se conserva; `kinhin sandbox setup` los vuelve a crear.';
  @override
  String get allMac =>
      'Un restablecimiento de fábrica: configuración, tokens, registros, estado, el daemon, todas las VMs e imágenes, la caché de toolchains y los usuarios del sandbox de kinhin.';
  @override
  String get all =>
      'Un restablecimiento de fábrica: configuración, tokens, registros, estado, el daemon y la caché de toolchains.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$es extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Preparar este Mac';
  @override
  String get computer => 'Preparar este equipo';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$es extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Elige cada forja que kinhin deba atender y pega un token. Se queda en tu Llavero.';
  @override
  String get computer =>
      'Elige cada forja que kinhin deba atender y pega un token. Se queda en el almacén de credenciales de este equipo.';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$es extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Activa uno para ejecutar workflows de Linux. Sin tart, es todo lo que necesitas.';
  @override
  String get computer => 'Actívalo para ejecutar workflows de Linux.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$es extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart no está instalado, así que ${runtime} está activado para trabajos de Linux. Puedes cambiarlo abajo en cualquier momento.';
  @override
  String computer({required Object runtime}) =>
      '${runtime} está instalado, así que está activado para trabajos de Linux. Puedes cambiarlo cuando quieras.';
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
  String get serving => 'Atiende';
  @override
  String get runsOn => 'Se ejecuta en';
  @override
  String get image => 'Imagen';
  @override
  String get capacity => 'Capacidad';
  @override
  String get needed => 'Aún falta';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$es extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Solo hay un entorno de ejecución activado, así que no hay nada que repartir. Activa otro en el paso anterior (Docker, contenedor de Apple o tart) para dividir la capacidad de este Mac.';
  @override
  String get computer => 'Solo hay un entorno de ejecución activado, así que no hay nada que repartir.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$es extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'Desactivado de forma predeterminada: un archivo del repositorio elige lo que se instala en este Mac.';
  @override
  String get computer =>
      'Desactivado de forma predeterminada: un archivo del repositorio elige lo que se instala en este equipo.';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$es extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Auditoría nocturna de dependencias';
  @override
  String get purpose =>
      'Clona el repositorio, ejecuta npm audit y guarda audit.json como artefacto. La ejecución falla cuando se encuentra un aviso de seguridad del nivel elegido o superior, lo que genera una alerta.';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$es extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Ramas inactivas';
  @override
  String get purpose =>
      'Enumera las ramas de un repositorio sin commits en el número de días indicado, en stale-branches.txt. Solo informa y no elimina nada.';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$es extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Dependencias desactualizadas';
  @override
  String get purpose =>
      'Instala las dependencias npm de un repositorio y guarda las que están desactualizadas en outdated.json. Nunca falla por paquetes desactualizados, solo cuando falla la propia comprobación.';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$es extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Disponibilidad de un endpoint';
  @override
  String get purpose =>
      'Solicita una URL cada 15 minutos y falla, lo que genera una alerta, cuando el estado no es el esperado o la solicitud agota el tiempo de espera.';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$es extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Caducidad de un certificado';
  @override
  String get purpose => 'Avisa antes de que caduque el certificado TLS de un host.';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$es extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Informe de una API';
  @override
  String get purpose => 'Obtiene un informe de una API con un token guardado en el Llavero.';
  @override
  String get purposeOther => 'Obtiene un informe de una API con un token que guarda el daemon.';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$es extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Copia espejo de un repositorio';
  @override
  String get purpose => 'Conserva un git bundle semanal de un repositorio, copiado como artefacto.';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$es extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Revisión con IA';
  @override
  String get purpose =>
      'Compila el programa ai-review desde un repositorio, pide a un modelo local de Ollama un veredicto sobre el último commit de otro repositorio (decision.json) y redacta una revisión (review.md). Se ejecuta a mano.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$es extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Repositorio (HTTPS)';
  @override
  String get level => 'Fallar a partir de';
  @override
  String get staleDays => 'Inactiva después de (días)';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => 'Estado esperado';
  @override
  String get host => 'Host';
  @override
  String get warnDays => 'Avisar con antelación de (días)';
  @override
  String get reportUrl => 'URL del informe (HTTPS)';
  @override
  String get tokenItem => 'Elemento del Llavero para el token';
  @override
  String get tokenItemOther => 'Nombre del secreto del token';
  @override
  String get program => 'Repositorio del programa (HTTPS)';
  @override
  String get programRef => 'Rama o etiqueta del programa';
  @override
  String get ollama => 'Dirección de Ollama (loopback)';
  @override
  String get decisionModel => 'Modelo de decisión';
  @override
  String get reviewModel => 'Modelo de revisión';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$es extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => 'Moderado';
  @override
  String get high => 'Alto';
  @override
  String get critical => 'Crítico';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$es extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Indica una URL https:// de repositorio, por ejemplo https://github.com/acme/web.git.';
  @override
  String get url => 'Indica una URL https:// sin espacios ni sintaxis de shell.';
  @override
  String days({required Object max}) => 'Indica un número entero de días, de 1 a ${max}.';
  @override
  String get status => 'Indica un código de estado HTTP, por ejemplo 200.';
  @override
  String get host => 'Indica un nombre de host, por ejemplo example.com.';
  @override
  String get item => 'Usa solo letras, dígitos, . _ + : y -.';
  @override
  String get ref => 'Indica un nombre sin espacios que no empiece por un guion.';
  @override
  String get ollama => 'Indica 127.0.0.1 o localhost con un puerto, como 127.0.0.1:11434.';
  @override
  String get model => 'Usa solo letras, dígitos, . _ + : y -.';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$es extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => 'Los domingos a las ${time}';
  @override
  String monday({required Object time}) => 'Los lunes a las ${time}';
  @override
  String tuesday({required Object time}) => 'Los martes a las ${time}';
  @override
  String wednesday({required Object time}) => 'Los miércoles a las ${time}';
  @override
  String thursday({required Object time}) => 'Los jueves a las ${time}';
  @override
  String friday({required Object time}) => 'Los viernes a las ${time}';
  @override
  String saturday({required Object time}) => 'Los sábados a las ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$es extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => '¿Detener la comprobación?';
  @override
  String get message =>
      'Al cerrar el formulario se detiene la comprobación. Es una ejecución real, así que lo que ha hecho hasta ahora queda hecho.';
  @override
  String get confirm => 'Detener y cerrar';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$es extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'falta: ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: '${n} herramientas no sondeadas',
    one: '${n} herramienta no sondeada',
    other: '${n} herramientas no sondeadas',
  );
  @override
  String get noTools => 'no se indica ninguna herramienta';
  @override
  String get oneFound => 'se encontró 1 herramienta';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('es'))(
    n,
    many: 'se encontraron todas las ${n} herramientas',
    one: 'se encontró ${n} herramienta',
    other: 'se encontraron todas las ${n} herramientas',
  );
  @override
  String get succeeded => 'la ejecución se completó';
  @override
  String failed({required Object code}) => 'la ejecución falló (código de salida ${code})';
  @override
  String get timedOut => 'la ejecución agotó el tiempo de espera';
  @override
  String get cancelled => 'la ejecución se canceló';
  @override
  String get skipped => 'la ejecución se omitió';
  @override
  String get running => 'la ejecución sigue en curso';
  @override
  String get missed => 'la ejecución se perdió';
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$es extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Desde la fuente';
  @override
  String get choose => 'Elegir un archivo o carpeta…';
  @override
  String get file => 'Elegir un archivo…';
  @override
  String get folder => 'Elegir una carpeta…';
  @override
  String get needsNewer => 'Leer un archivo o una carpeta requiere un daemon más reciente. Completa tú la tarea.';
  @override
  String get help =>
      'kinhin lee los manifiestos de la carpeta, o el shebang y los comandos del script, y completa la tarea. Una VM del runner no ve ninguna carpeta de este Mac, así que el script se copia en la tarea.';
  @override
  String get helpOther =>
      'kinhin lee los manifiestos de la carpeta, o el shebang y los comandos del script, y completa la tarea. Un runner no ve ninguna carpeta de este equipo, así que el script se copia en la tarea.';
  @override
  String get reading => 'Leyendo la fuente…';
  @override
  String get language => 'Lenguaje';
  @override
  String get detected => 'detectado';
  @override
  String called({required Object command}) => 'el script llama a ${command}';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'No se detectó ninguna herramienta; el comando de abajo es un punto de partida.';
  @override
  String replaced({required Object fields}) => 'La fuente reemplazó lo que habías puesto: ${fields}.';
  @override
  String get putBack => 'Recuperar lo mío';
  @override
  late final _Translations$tasks$form$source$warnings$es warnings = _Translations$tasks$form$source$warnings$es._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$es extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'Indica un nombre.';
  @override
  String get noCommand => 'Indica un comando o script.';
  @override
  String get noInterval => 'Indica un número y una unidad, como 30m o 6h.';
  @override
  String get envWithoutName => 'Cada variable de entorno necesita un nombre.';
  @override
  String get secretWithoutName => 'Cada secreto necesita un nombre.';
  @override
  String get noConsent => 'Confirma que esta tarea no está aislada.';
  @override
  String get changed =>
      'Esta tarea cambió en config.yaml mientras el formulario estaba abierto. Guarda de nuevo para reemplazarla por lo que hay aquí, o cancela para conservarla.';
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
  @override
  String get noteMachine =>
      'Desactivado de forma predeterminada: un archivo del repositorio elige lo que se instala en este equipo.';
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

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$es extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Mostrar en el Finder al terminar';
  @override
  String get other => 'Abrir la carpeta al terminar';
}

// Path: tools.video.show
class _Translations$tools$video$show$es extends Translations$tools$video$show$en {
  _Translations$tools$video$show$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Mostrar en el Finder';
  @override
  String get other => 'Abrir carpeta';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$es extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand =>
      'No se encontró ningún comando de compilación o de prueba en la carpeta; edita el comando antes de añadir la tarea.';
  @override
  String unknownTools({required Object names}) =>
      'No están en el catálogo, así que ninguna tarea puede instalarlas: ${names}';
  @override
  String get noRemote =>
      'Una VM del runner no ve ninguna carpeta de este Mac, así que esta tarea se ejecuta aquí sin aislamiento. Añade un remoto de git a la carpeta para ejecutarla en una VM del runner.';
  @override
  String get noRemoteOther =>
      'Un contenedor de Docker no ve ninguna carpeta de este equipo, así que esta tarea se ejecuta aquí sin aislamiento. Añade un remoto de git a la carpeta para ejecutarla en un contenedor de Docker.';
  @override
  String get nothingDetected =>
      'No se detectó ningún lenguaje ni herramienta en el archivo; edita el comando antes de añadir la tarea.';
  @override
  String notAShellScript({required Object language}) =>
      'El archivo es de ${language}, pero una tarea la lee un shell; edita el comando para que llame al programa de ${language}.';
  @override
  String get configUnreadable =>
      'kinhin no pudo leer config.yaml, así que no sabe qué incluye la imagen. La comprobación muestra qué herramientas faltan.';
  @override
  String environmentVariables({required Object names}) =>
      'El comando usa variables de entorno (${names}). Una VM del runner no hereda el entorno de este Mac: pon los valores no confidenciales en env: y los secretos en secrets:, que se leen como \$KINHIN_SECRETS_DIR/NAME o, con env: true, como \$NAME.';
  @override
  String environmentVariablesOther({required Object names}) =>
      'El comando usa variables de entorno (${names}). Un contenedor de Docker no hereda el entorno de este equipo: pon los valores no confidenciales en env: y los secretos en secrets:, que se leen como \$KINHIN_SECRETS_DIR/NAME o, con env: true, como \$NAME.';
  @override
  String xcodeImage({required Object image}) =>
      'Esto necesita Xcode completo: prepara la imagen a partir de una base que lo incluya, como ${image}.';
  @override
  String xcodeBaseImage({required Object image}) =>
      'Se necesita Xcode completo y no se puede instalar como toolchain: define base_image: (o `image prepare --source`) con una imagen que lo incluya, como ${image}';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'Se necesita Xcode completo (fija Xcode ${version}) y no se puede instalar como toolchain: define base_image: (o `image prepare --source`) con una imagen que lo incluya, como ${image}';
  @override
  String get xcodeNeedsMac =>
      'Esto necesita Xcode, que solo funciona en un Mac, así que la tarea no puede funcionar en este equipo.';
  @override
  String get hiddenCredential =>
      'El script contiene algo que parece una credencial y aquí está oculto. Guárdalo como secreto de la tarea y pon su nombre en el comando.';
}
