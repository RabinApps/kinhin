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
  late final _Translations$settings$es settings = _Translations$settings$es._(_root);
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
  late final _Translations$settings$language$es language = _Translations$settings$language$es._(_root);
  @override
  late final _Translations$settings$launch$es launch = _Translations$settings$launch$es._(_root);
  @override
  late final _Translations$settings$commandLine$es commandLine = _Translations$settings$commandLine$es._(_root);
  @override
  late final _Translations$settings$files$es files = _Translations$settings$files$es._(_root);
  @override
  late final _Translations$settings$telemetry$es telemetry = _Translations$settings$telemetry$es._(_root);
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

// Path: settings.language
class _Translations$settings$language$es extends Translations$settings$language$en {
  _Translations$settings$language$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Lenguaje';
}

// Path: settings.launch
class _Translations$settings$launch$es extends Translations$settings$launch$en {
  _Translations$settings$launch$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Iniciar';
  @override
  String get startFleet => 'Iniciar la flota al iniciar sesión';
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
  String get notBundled => 'Disponible en la app kinhin.app instalada.';
  @override
  String get needsMove => 'Primero mueve kinhin a la carpeta Aplicaciones.';
  @override
  String get install => 'Instalar herramienta de línea de comandos';
  @override
  String get useThisCopy => 'Usar esta copia';
  @override
  String get pathHint => 'Si Terminal no encuentra kinhin, añade ~/.local/bin a tu PATH.';
}

// Path: settings.files
class _Translations$settings$files$es extends Translations$settings$files$en {
  _Translations$settings$files$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Archivos';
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

// Path: settings.webhook
class _Translations$settings$webhook$es extends Translations$settings$webhook$en {
  _Translations$settings$webhook$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'Nombre';
  @override
  String get defaultSeverity => 'Predeterminado';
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
  String get installed => 'Instalado';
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
  String get uninstallHint =>
      'Al desinstalar se detiene la flota. kinhin volverá a instalar el daemon la próxima vez que se abra.';
  @override
  String get confirmTitle => '¿Desinstalar el daemon?';
  @override
  String get confirmMessage =>
      'La flota se detiene, sus VM se eliminan y los trabajos en curso se cancelan. kinhin volverá a instalar el daemon la próxima vez que se abra.';
  @override
  String get confirm => 'Desinstalar';
  @override
  String get binaryMissing =>
      'el LaunchAgent del daemon está instalado, pero falta su binario: ejecuta `kinhin daemon uninstall` para quitarlo';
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
  String get users => 'Usuarios del sandbox';
  @override
  String get ready => 'Instalado';
  @override
  String get notInstalled => 'No instalada';
  @override
  String get needsAttention => 'Requiere atención';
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
  String get preparing => 'Preparando el restablecimiento…';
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
  String get wordTitle => 'Escribe reset para confirmar';
  @override
  String get wordMessage =>
      'kinhin eliminará de forma permanente todo lo indicado arriba. No hay forma de deshacerlo y no se conserva nada.';
  @override
  String wordHint({required Object word}) => 'escribe ${word}';
  @override
  String get erase => 'Borrar';
  @override
  late final _Translations$settings$reset$scopes$es scopes = _Translations$settings$reset$scopes$es._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$es extends Translations$settings$feedback$en {
  _Translations$settings$feedback$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Comentarios';
}

// Path: settings.support
class _Translations$settings$support$es extends Translations$settings$support$en {
  _Translations$settings$support$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Apoyar a kinhin';
  @override
  String get open => 'Apoyar a kinhin…';
  @override
  String get message =>
      'kinhin es gratuito y lo desarrolla una sola persona. Las donaciones y los patrocinadores lo mantienen en marcha.';
  @override
  String get wantLogo => '¿Quieres tu logotipo aquí?';
  @override
  String get becomeSponsor => 'Hazte patrocinador';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$es extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$es._(TranslationsEs root) : this._root = root, super.internal(root);

  final TranslationsEs _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'Usuarios del sandbox';
}
