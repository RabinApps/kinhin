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
  late final _Translations$runtimesPage$es runtimesPage = _Translations$runtimesPage$es._(_root);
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

// Path: runtimesPage
class _Translations$runtimesPage$es extends Translations$runtimesPage$en {
  _Translations$runtimesPage$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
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

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$es extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'config.yaml tiene un problema: ${reason}. Corrígelo con Editar YAML…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$es extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'Máximo de VMs a la vez';
  @override
  String get minRunners => 'Menos mantenidos listos';
  @override
  String get runnersPerVm => 'Trabajos por VM';
  @override
  String get autoResume => 'Reanudar sola cuando la cola esté vacía';
  @override
  String get ephemeral => 'VM nueva para cada trabajo (recomendado)';
  @override
  String get cpuCores => 'Núcleos de CPU';
  @override
  String get memory => 'Memoria (GB)';
  @override
  String get sharesMacOs =>
      'Los trabajos comparten cada VM strict de macOS como usuarios invitados separados sin sudo, sin una barrera de VM entre ellos. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
  @override
  String heldByAccounts({required Object names}) =>
      'Limitado a 1: ${names} no puede compartir una VM strict, así que cada VM y cada contenedor acepta un solo trabajo.';
  @override
  String get noMacOsVm =>
      'Limitado a 1: strict solo comparte las VM de macOS. Cada VM de Linux y cada contenedor acepta un solo trabajo.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$es extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'VMs listas';
  @override
  String get defaultPoolHint => 'Usado por el pool predeterminado';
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
  String lockShare({required Object name}) => 'Bloquear parte de ${name}';
  @override
  String unlockShare({required Object name}) => 'Desbloquear parte de ${name}';
  @override
  String share({required Object name}) => 'Parte del presupuesto de ${name}';
  @override
  String percent({required Object name}) => 'Porcentaje de presupuesto de ${name}';
  @override
  String summary({required Object parts}) => 'Distribución de capacidad: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'Limitado a ${limit} — ${name} está bloqueado.';
  @override
  String cappedMany({required Object limit, required Object names}) =>
      'Limitado a ${limit} — ${names} están bloqueados.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$es extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'predeterminado';
  @override
  String enable({required Object name}) => 'Activar el pool ${name}';
  @override
  String get staysOn => 'El entorno de ejecución predeterminado, o un entorno que usa una ruta, permanece activado.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$es extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'instalado ✓';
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
  String removed({required Object name}) =>
      'Se quitó \'${name}\' de la configuración. Su VM preparada sigue en el disco (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$es extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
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
  String get off => 'Desactivado';
  @override
  String get kDefault => 'Predeterminado';
  @override
  String defaultNamed({required Object name}) => 'Pool predeterminado ${name}';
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
      'Aún no está construida, así que sus trabajos esperan. Constrúyela: kinhin image prepare --container --pool ${name}';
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
  String get labelsHint => 'p. ej. linux, big';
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
  String get help =>
      'Deja un campo vacío para usar el valor de la sección container:. Las opciones de ejecución llevan un argumento por línea. Los runners del pool también llevan la etiqueta kinhin-container-<name>; construye su imagen con kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$es problem =
      _Translations$runtimesPage$poolSheet$problem$es._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$es extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Rutas';
  @override
  String get add => 'Agregar ruta…';
  @override
  String get none => 'Sin rutas: cada trabajo usa el pool predeterminado.';
  @override
  String removeNamed({required Object pattern}) => 'Quitar ruta ${pattern}';
  @override
  String get defaultHelp => 'El pool predeterminado también conserva la parte que dejan los demás.';
  @override
  String unmatched({required Object name}) => 'Trabajos sin ruta → ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$es extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  o  acme/api@Workflow Name';
  @override
  String get runtime => 'Entorno de ejecución';
  @override
  String get consentMac => 'Solo host: ejecutar el código de este repositorio directamente en mi Mac, sin aislar';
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
  String get copyCommand => 'Copiar comando';
  @override
  String get copied => 'Copiado';
  @override
  String get install => 'Instalar';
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
  String get useIt => 'Usar';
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
  String get badCpus => 'Las CPU deben ser un número entero, 1 o más.';
  @override
  String get badMemory => 'La memoria debe ser un número entero de GB, 1 o más.';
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
}
