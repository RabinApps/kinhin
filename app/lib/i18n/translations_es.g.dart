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
  late final _Translations$diagnostics$es diagnostics = _Translations$diagnostics$es._(_root);
  @override
  late final _Translations$fleet$es fleet = _Translations$fleet$es._(_root);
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

// Path: diagnostics
class _Translations$diagnostics$es extends Translations$diagnostics$en {
  _Translations$diagnostics$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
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
  @override
  late final _Translations$diagnostics$workflow$es workflow = _Translations$diagnostics$workflow$es._(_root);
  @override
  late final _Translations$diagnostics$video$es video = _Translations$diagnostics$video$es._(_root);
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

// Path: diagnostics.panes
class _Translations$diagnostics$panes$es extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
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
  String get probingMac => 'Examinando este Mac…';
  @override
  String checked({required Object time}) => 'Comprobado: ${time}';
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
  String containerImageMissing({required Object image}) =>
      'la imagen ${image} aún no está compilada (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) =>
      'la imagen ${image} aún no está compilada (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'no compatible con este Mac: ${reason}';
  @override
  String get images => 'Uso de disco de imágenes';
  @override
  String get unusedImages => 'Imágenes sin usar';
  @override
  String get capacity => 'Capacidad';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} slots de trabajo — ${limit}';
  @override
  String get diskPressure => 'Presión de disco';
  @override
  String get isolation => 'Aislamiento y transporte';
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
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$es extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'necesario pero no instalado: las VM no arrancarán';
  @override
  String get softnetStrict => 'activado solo para VM strict: las demás VM de runners comparten red';
  @override
  String get runnerSandbox => 'Sandbox de runners';
  @override
  String get runnerSandboxOn => 'activado — cada runner de un invitado Linux no strict va en su sandbox';
  @override
  String get off => 'desactivado';
  @override
  String get hostileSuiteDetail =>
      'ejecutada — una tarea en el sandbox que se ejecuta como tú puede leer las variables de tus otros programas (docs/isolation.md)';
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
  String get empty => 'Aún no hay líneas de registro.';
  @override
  String get noMatch => 'Ninguna línea coincide.';
  @override
  String get output => 'Salida del registro';
  @override
  String get openFolder => 'Abrir carpeta de registros';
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
  String get subtitleMac =>
      'Mide la rapidez con que arrancan los entornos de ejecución, se ejecutan las cargas de trabajo y se instalan los toolchains en este Mac. Las VMs y contenedores temporales se eliminan después.';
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
  String get confirmIdle => 'El benchmark crea VMs y contenedores temporales y los elimina al terminar.';
  @override
  String get confirm => 'Ejecutar';
  @override
  String get finished => 'Benchmark finalizado.';
  @override
  String get cancelled => 'Benchmark cancelado.';
  @override
  String get running => 'En ejecución';
  @override
  String skipped({required Object reason}) => 'Omitido: ${reason}';
  @override
  String failed({required Object reason}) => 'Error: ${reason}';
  @override
  String get stepSkipped => 'omitido';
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
  String notInstalledMac({required Object tool}) =>
      '${tool} no está instalado en este Mac. Instala Docker Desktop, OrbStack o colima, o la CLI container de Apple.';
  @override
  String get start => 'Iniciar';
  @override
  String get stop => 'Detener';
  @override
  String get restart => 'Reiniciar';
  @override
  String get delete => 'Eliminar…';
  @override
  String stopTitle({required Object name}) => '¿Detener el contenedor “${name}”?';
  @override
  String get stopMessage => 'Parece un runner de CI de kinhin: al detenerlo se cancela el trabajo que esté ejecutando.';
  @override
  String restartTitle({required Object name}) => '¿Reiniciar el contenedor “${name}”?';
  @override
  String get restartMessage =>
      'Parece un runner de CI de kinhin: al reiniciarlo se cancela el trabajo que esté ejecutando.';
  @override
  String deleteTitle({required Object name}) => '¿Eliminar el contenedor “${name}”?';
  @override
  String deleteMessage({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Esta acción no se puede deshacer.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Está en ejecución y se detendrá primero. Esta acción no se puede deshacer.';
  @override
  String deleteRunner({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Parece un runner de CI de kinhin: al eliminarlo se cancela el trabajo que esté ejecutando. Esta acción no se puede deshacer.';
  @override
  String deleteRunningRunner({required Object name}) =>
      '“${name}” se eliminará de forma permanente. Está en ejecución y se detendrá primero. Parece un runner de CI de kinhin: al eliminarlo se cancela el trabajo que esté ejecutando. Esta acción no se puede deshacer.';
  @override
  String deleted({required Object name}) => 'Contenedor “${name}” eliminado.';
  @override
  String deleteVolumeTitle({required Object name}) => '¿Eliminar el volumen “${name}”?';
  @override
  String get deleteVolumeMessage =>
      'El volumen y todos los datos almacenados en él se eliminarán de forma permanente. Esta acción no se puede deshacer.';
  @override
  String deletedVolume({required Object name}) => 'Volumen “${name}” eliminado.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$es extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'Elegir archivo de workflow…';
  @override
  String get makeVideo => 'Crear un video…';
}

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$es extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'Trabajo';
  @override
  String get allJobs => 'Todos los trabajos';
  @override
  String get run => 'Ejecutar workflow';
  @override
  String get runAgain => 'Ejecutar de nuevo';
  @override
  String get done => 'Listo';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$es extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'Elegir repositorio…';
  @override
  String get changeRepository => 'Cambiar repositorio…';
  @override
  String get pick => 'Elige el repositorio cuya carpeta .kinhin/videos/ contiene tus videos.';
  @override
  String get videos => 'Videos';
  @override
  String get none => 'Aún no hay videos aquí. Crea uno abajo.';
  @override
  String get newName => 'Nombre del video nuevo (predeterminado: launch)';
  @override
  String get create => 'Video nuevo';
  @override
  String get fast => 'Vista previa rápida';
  @override
  String get build => 'Compilar';
  @override
  String get showMac => 'Mostrar en el Finder';
  @override
  String get searchMusic => 'Buscar música libre (CC0 y dominio público)';
  @override
  String get search => 'Buscar';
  @override
  String get add => 'Agregar al video';
  @override
  String added({required Object title, required Object video}) => 'Se agregó “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object snippet}) =>
      'Se guardó “${title}”. Agrega esto a la configuración del video:\n${snippet}';
  @override
  String get licenses =>
      'Las licencias son las declaradas por la fuente. Eres responsable del uso que hagas de una pista.';
  @override
  String get hint =>
      'Las compilaciones se ejecutan en un contenedor (contenedor de Apple o Docker); la primera descarga la imagen de video.';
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
