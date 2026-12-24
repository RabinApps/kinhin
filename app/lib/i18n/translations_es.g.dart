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
  late final _Translations$tasks$es tasks = _Translations$tasks$es._(_root);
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
  String get stopped =>
      'El daemon de kinhin no está en ejecución, así que no se iniciará ninguna tarea programada. Las ejecuciones omitidas siguen el ajuste de omisión de cada tarea cuando vuelve.';
  @override
  String get openDaemonSettings => 'Abrir ajustes del daemon';
  @override
  String get readOnly => 'Las tareas son de solo lectura hasta que vuelva el daemon.';
  @override
  String get openConfig => 'Abrir config.yaml';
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
  late final _Translations$tasks$tiles$es tiles = _Translations$tasks$tiles$es._(_root);
  @override
  late final _Translations$tasks$list$es list = _Translations$tasks$list$es._(_root);
  @override
  String get back => '‹ Todas las tareas';
  @override
  String get runNow => 'Ejecutar ahora';
  @override
  String get edit => 'Editar…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · próxima ejecución ${time}';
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
  late final _Translations$tasks$form$es form = _Translations$tasks$form$es._(_root);
  @override
  late final _Translations$tasks$command$es command = _Translations$tasks$command$es._(_root);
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
  String docker({required Object n}) => '${n} en Docker';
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
  String get on => 'Sí';
  @override
  String schedule({required Object name}) => 'Programar ${name}';
  @override
  String unisolated({required Object name}) => '${name} no está aislada: se ejecuta como tu usuario sin sandbox.';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} no puede ejecutarse: en un Mac, isolation strict no permite Docker. Pon runtime en tart, container o sandboxed, o isolation en shared, en config.yaml.';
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
  String get never =>
      'Aún no se ha comprobado. Una comprobación inicia una vez la VM, el contenedor o el sandbox de la tarea y ejecuta el comando tal como está escrito.';
  @override
  String get found => 'encontrado';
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
}

// Path: tasks.log
class _Translations$tasks$log$es extends Translations$tasks$log$en {
  _Translations$tasks$log$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Registro';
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
  String get stored => 'guardado';
  @override
  String get missing => 'falta';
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

// Path: tasks.form
class _Translations$tasks$form$es extends Translations$tasks$form$en {
  _Translations$tasks$form$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'Nueva tarea';
  @override
  String get add => 'Agregar tarea';
  @override
  late final _Translations$tasks$form$source$es source = _Translations$tasks$form$source$es._(_root);
  @override
  String get task => 'Tarea';
  @override
  String get name => 'Nombre';
  @override
  String get command => 'Comando o script';
  @override
  String get schedule => 'Programación';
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
  String get item => 'Elemento del Llavero';
  @override
  String get addSecret => 'Agregar secreto';
  @override
  String get removeSecret => 'Quitar secreto';
  @override
  String get secretEnvDocker =>
      'Una tarea de Docker recibe sus secretos solo como archivos. Para usar Env, elige VM o En sandbox.';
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
  String get command => 'Comando';
  @override
  String get isolation => 'Aislamiento';
  @override
  String get timeout => 'Tiempo límite';
  @override
  String get run => 'Ejecutar';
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
  String get help =>
      'kinhin lee los manifiestos de la carpeta, o el shebang y los comandos del script, y completa la tarea. Una VM del runner no ve ninguna carpeta de este Mac, así que el script se copia en la tarea.';
  @override
  String get reading => 'Leyendo la fuente…';
  @override
  String get language => 'Lenguaje';
  @override
  String get detected => 'detectado';
  @override
  String called({required Object command}) => 'el script llama a ${command}';
  @override
  String get noTools => 'No se detectó ninguna herramienta; el comando de abajo es un punto de partida.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$es extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'Cada variable de entorno necesita un nombre.';
}
