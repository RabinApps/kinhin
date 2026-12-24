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
  late final _Translations$pipeline$es pipeline = _Translations$pipeline$es._(_root);
  @override
  late final _Translations$tools$es tools = _Translations$tools$es._(_root);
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
  @override
  String get daemonBadge => 'daemon en segundo plano';
  @override
  late final _Translations$fleet$eta$es eta = _Translations$fleet$eta$es._(_root);
}

// Path: pipeline
class _Translations$pipeline$es extends Translations$pipeline$en {
  _Translations$pipeline$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  late final _Translations$pipeline$states$es states = _Translations$pipeline$states$es._(_root);
  @override
  String get thisVm => 'esta VM';
  @override
  String get loading => 'Cargando…';
  @override
  String get none => 'No se está ejecutando ningún trabajo en esta VM.';
  @override
  String get ended => 'Este trabajo ha terminado; se muestra su último estado conocido.';
  @override
  String jobsOnly({required Object forge}) => '${forge} informa de trabajos, no de pasos individuales.';
  @override
  String get wholeJob => 'Salida del trabajo completo';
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
  String get openInBrowser => 'Abrir en el navegador';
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
  String get requeue => 'No se pudieron reponer en cola los trabajos en cola';
  @override
  String get skip => 'No se pudieron omitir los trabajos en cola';
}

// Path: fleet.notes
class _Translations$fleet$notes$es extends Translations$fleet$notes$en {
  _Translations$fleet$notes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'Comprobando la flota…';
  @override
  String get autoResume =>
      'La reanudación automática está activada: la flota se libera sola cuando la cola está vacía.';
  @override
  String get startDaemon =>
      'Esta compilación de kinhin no puede instalar el daemon en segundo plano. Ejecuta `kinhin daemon` en Terminal para iniciarlo.';
  @override
  String configProblem({required Object reason}) =>
      'El cambio de configuración se guardó, pero no se pudo aplicar: ${reason}. La flota sigue usando la configuración anterior.';
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'El daemon en segundo plano ejecuta la versión ${daemon} y esta app es la ${app}.';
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
  @override
  String get noForges => 'No hay forjas conectadas: la cola siempre estará vacía.';
  @override
  String get pinnedNote =>
      'Los trabajos fijados tienen prioridad en el siguiente hueco de VM libre cuando su runtime puede asumirlo. La forja sigue decidiendo qué trabajo toma un runner.';
  @override
  String get dragNote =>
      'Arrastra los trabajos fijados para decidir qué runtime tiene prioridad en el siguiente hueco de VM libre. La forja sigue decidiendo qué trabajo toma un runner.';
}

// Path: fleet.eta
class _Translations$fleet$eta$es extends Translations$fleet$eta$en {
  _Translations$fleet$eta$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'Desactivado';
}

// Path: pipeline.states
class _Translations$pipeline$states$es extends Translations$pipeline$states$en {
  _Translations$pipeline$states$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'En ejecución';
  @override
  String get cancelled => 'Cancelado';
}

// Path: tools.workflow
class _Translations$tools$workflow$es extends Translations$tools$workflow$en {
  _Translations$tools$workflow$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'Elegir archivo de workflow…';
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
  String get running => 'en ejecución';
  @override
  String partial({required Object n}) => 'parcial: ${n} omitidos por no ser compatibles';
  @override
  String failedJobs({required Object n}) => '${n} fallidos';
}

// Path: tools.video
class _Translations$tools$video$es extends Translations$tools$video$en {
  _Translations$tools$video$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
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
  String get fast => 'Vista previa rápida';
  @override
  String get build => 'Compilar';
  @override
  String get imageNote =>
      'Las compilaciones se ejecutan en un contenedor (contenedor de Apple o Docker); la primera descarga la imagen de video.';
  @override
  String get searchHint => 'Buscar música libre (CC0 y dominio público)';
  @override
  String get search => 'Buscar';
  @override
  String get addToVideo => 'Agregar al video';
  @override
  String added({required Object title, required Object video}) => 'Se agregó “${title}” a ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'Se guardó “${title}”. Agrega esto a la configuración del video:\n${lines}';
  @override
  String get license =>
      'Las licencias son las declaradas por la fuente. Eres responsable del uso que hagas de una pista.';
}
