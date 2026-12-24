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
class TranslationsAr extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsAr({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.ar,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <ar>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsAr _root = this; // ignore: unused_field

  @override
  TranslationsAr $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsAr(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$ar sections = _Translations$sections$ar._(_root);
  @override
  late final _Translations$shell$ar shell = _Translations$shell$ar._(_root);
  @override
  late final _Translations$common$ar common = _Translations$common$ar._(_root);
  @override
  late final _Translations$runtimes$ar runtimes = _Translations$runtimes$ar._(_root);
  @override
  late final _Translations$phases$ar phases = _Translations$phases$ar._(_root);
  @override
  late final _Translations$daemonStart$ar daemonStart = _Translations$daemonStart$ar._(_root);
  @override
  late final _Translations$jobs$ar jobs = _Translations$jobs$ar._(_root);
  @override
  late final _Translations$accounts$ar accounts = _Translations$accounts$ar._(_root);
  @override
  late final _Translations$diagnostics$ar diagnostics = _Translations$diagnostics$ar._(_root);
  @override
  late final _Translations$fleet$ar fleet = _Translations$fleet$ar._(_root);
  @override
  late final _Translations$intents$ar intents = _Translations$intents$ar._(_root);
  @override
  late final _Translations$isolation$ar isolation = _Translations$isolation$ar._(_root);
  @override
  late final _Translations$menu$ar menu = _Translations$menu$ar._(_root);
  @override
  late final _Translations$pipeline$ar pipeline = _Translations$pipeline$ar._(_root);
  @override
  late final _Translations$runtimesPage$ar runtimesPage = _Translations$runtimesPage$ar._(_root);
  @override
  late final _Translations$settings$ar settings = _Translations$settings$ar._(_root);
  @override
  late final _Translations$setup$ar setup = _Translations$setup$ar._(_root);
  @override
  late final _Translations$system$ar system = _Translations$system$ar._(_root);
  @override
  late final _Translations$tasks$ar tasks = _Translations$tasks$ar._(_root);
  @override
  late final _Translations$toolchains$ar toolchains = _Translations$toolchains$ar._(_root);
  @override
  late final _Translations$tools$ar tools = _Translations$tools$ar._(_root);
  @override
  late final _Translations$tray$ar tray = _Translations$tray$ar._(_root);
}

// Path: sections
class _Translations$sections$ar extends Translations$sections$en {
  _Translations$sections$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'الأسطول';
  @override
  String get tasks => 'المهام';
  @override
  String get runtimes => 'بيئات التشغيل';
  @override
  String get accounts => 'الحسابات';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get isolation => 'العزل';
  @override
  String get settings => 'الإعدادات';
}

// Path: shell
class _Translations$shell$ar extends Translations$shell$en {
  _Translations$shell$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get showSidebar => 'إظهار الشريط الجانبي';
  @override
  String get hideSidebar => 'إخفاء الشريط الجانبي';
  @override
  String get sidebarNeedsRoom => 'وسّع النافذة لإظهار الشريط الجانبي';
  @override
  String notResponding({required Object reason}) => 'الأسطول لا يستجيب — ${reason}';
}

// Path: common
class _Translations$common$ar extends Translations$common$en {
  _Translations$common$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'إلغاء';
  @override
  String get ok => 'موافق';
  @override
  String get dismiss => 'تجاهل';
  @override
  String get delete => 'حذف';
  @override
  String get save => 'حفظ';
  @override
  String get back => 'رجوع';
  @override
  String get close => 'إغلاق';
  @override
  String get copy => 'نسخ';
  @override
  String get copied => 'تم النسخ';
  @override
  String copyNamed({required Object name}) => 'نسخ ${name}';
  @override
  String deleteNamed({required Object name}) => 'حذف ${name}';
  @override
  String get working => 'قيد العمل';
  @override
  String get add => 'إضافة';
  @override
  String get remove => 'إزالة';
  @override
  String get edit => 'تحرير';
  @override
  String get retry => 'إعادة المحاولة';
  @override
  String get refresh => 'تحديث';
  @override
  String get apply => 'تطبيق';
  @override
  String get revert => 'تراجع';
  @override
  String get showValue => 'إظهار القيمة';
  @override
  String get hideValue => 'إخفاء القيمة';
}

// Path: runtimes
class _Translations$runtimes$ar extends Translations$runtimes$en {
  _Translations$runtimes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'المضيف';
}

// Path: phases
class _Translations$phases$ar extends Translations$phases$en {
  _Translations$phases$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get failed => 'فشل';
}

// Path: daemonStart
class _Translations$daemonStart$ar extends Translations$daemonStart$en {
  _Translations$daemonStart$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get stillStarting => 'لا يزال daemon الخلفية قيد البدء. أعد فتح kinhin بعد دقيقة.';
  @override
  String failed({required Object reason}) => 'تعذّر على kinhin تشغيل daemon الخلفية: ${reason}';
  @override
  String get noAnswer => 'لا يستجيب';
  @override
  String get needsMove => 'تعذّر على kinhin تشغيل daemon الخلفية: انقل kinhin إلى مجلد التطبيقات ثم أعد فتحه.';
}

// Path: jobs
class _Translations$jobs$ar extends Translations$jobs$en {
  _Translations$jobs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'تم.';
  @override
  String byHand({required Object command}) => '\nيمكنك أيضًا تشغيل هذا في الطرفية: ${command}';
  @override
  String get cancelled => 'أُلغي.';
}

// Path: accounts
class _Translations$accounts$ar extends Translations$accounts$en {
  _Translations$accounts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$ar picker = _Translations$accounts$picker$ar._(_root);
  @override
  late final _Translations$accounts$status$ar status = _Translations$accounts$status$ar._(_root);
  @override
  late final _Translations$accounts$card$ar card = _Translations$accounts$card$ar._(_root);
  @override
  late final _Translations$accounts$scopeLabel$ar scopeLabel = _Translations$accounts$scopeLabel$ar._(_root);
  @override
  late final _Translations$accounts$scopeHint$ar scopeHint = _Translations$accounts$scopeHint$ar._(_root);
  @override
  late final _Translations$accounts$serverHint$ar serverHint = _Translations$accounts$serverHint$ar._(_root);
  @override
  late final _Translations$accounts$removal$ar removal = _Translations$accounts$removal$ar._(_root);
  @override
  late final _Translations$accounts$more$ar more = _Translations$accounts$more$ar._(_root);
  @override
  late final _Translations$accounts$needs$ar needs = _Translations$accounts$needs$ar._(_root);
}

// Path: diagnostics
class _Translations$diagnostics$ar extends Translations$diagnostics$en {
  _Translations$diagnostics$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$panes$ar panes = _Translations$diagnostics$panes$ar._(_root);
  @override
  late final _Translations$diagnostics$health$ar health = _Translations$diagnostics$health$ar._(_root);
  @override
  late final _Translations$diagnostics$checks$ar checks = _Translations$diagnostics$checks$ar._(_root);
  @override
  late final _Translations$diagnostics$posture$ar posture = _Translations$diagnostics$posture$ar._(_root);
  @override
  late final _Translations$diagnostics$healing$ar healing = _Translations$diagnostics$healing$ar._(_root);
  @override
  late final _Translations$diagnostics$outcomes$ar outcomes = _Translations$diagnostics$outcomes$ar._(_root);
  @override
  late final _Translations$diagnostics$keychain$ar keychain = _Translations$diagnostics$keychain$ar._(_root);
  @override
  late final _Translations$diagnostics$logs$ar logs = _Translations$diagnostics$logs$ar._(_root);
  @override
  late final _Translations$diagnostics$suites$ar suites = _Translations$diagnostics$suites$ar._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$ar benchmarks = _Translations$diagnostics$benchmarks$ar._(_root);
  @override
  late final _Translations$diagnostics$containers$ar containers = _Translations$diagnostics$containers$ar._(_root);
  @override
  late final _Translations$diagnostics$tools$ar tools = _Translations$diagnostics$tools$ar._(_root);
}

// Path: fleet
class _Translations$fleet$ar extends Translations$fleet$en {
  _Translations$fleet$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$ar state = _Translations$fleet$state$ar._(_root);
  @override
  late final _Translations$fleet$actions$ar actions = _Translations$fleet$actions$ar._(_root);
  @override
  late final _Translations$fleet$actionNamed$ar actionNamed = _Translations$fleet$actionNamed$ar._(_root);
  @override
  late final _Translations$fleet$actionFailed$ar actionFailed = _Translations$fleet$actionFailed$ar._(_root);
  @override
  late final _Translations$fleet$notes$ar notes = _Translations$fleet$notes$ar._(_root);
  @override
  late final _Translations$fleet$deleteInstance$ar deleteInstance = _Translations$fleet$deleteInstance$ar._(_root);
  @override
  late final _Translations$fleet$summary$ar summary = _Translations$fleet$summary$ar._(_root);
  @override
  late final _Translations$fleet$lane$ar lane = _Translations$fleet$lane$ar._(_root);
  @override
  late final _Translations$fleet$jobs$ar jobs = _Translations$fleet$jobs$ar._(_root);
  @override
  late final _Translations$fleet$queue$ar queue = _Translations$fleet$queue$ar._(_root);
  @override
  String get daemonBadge => 'daemon الخلفية';
  @override
  late final _Translations$fleet$eta$ar eta = _Translations$fleet$eta$ar._(_root);
}

// Path: intents
class _Translations$intents$ar extends Translations$intents$en {
  _Translations$intents$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$ar status = _Translations$intents$status$ar._(_root);
  @override
  late final _Translations$intents$pause$ar pause = _Translations$intents$pause$ar._(_root);
  @override
  late final _Translations$intents$resume$ar resume = _Translations$intents$resume$ar._(_root);
  @override
  late final _Translations$intents$start$ar start = _Translations$intents$start$ar._(_root);
  @override
  late final _Translations$intents$stop$ar stop = _Translations$intents$stop$ar._(_root);
  @override
  late final _Translations$intents$vm$ar vm = _Translations$intents$vm$ar._(_root);
  @override
  late final _Translations$intents$diagnosis$ar diagnosis = _Translations$intents$diagnosis$ar._(_root);
  @override
  late final _Translations$intents$autoResume$ar autoResume = _Translations$intents$autoResume$ar._(_root);
  @override
  late final _Translations$intents$doctor$ar doctor = _Translations$intents$doctor$ar._(_root);
}

// Path: isolation
class _Translations$isolation$ar extends Translations$isolation$en {
  _Translations$isolation$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'فتح config.yaml';
  @override
  late final _Translations$isolation$banner$ar banner = _Translations$isolation$banner$ar._(_root);
  @override
  late final _Translations$isolation$reach$ar reach = _Translations$isolation$reach$ar._(_root);
  @override
  late final _Translations$isolation$levels$ar levels = _Translations$isolation$levels$ar._(_root);
  @override
  late final _Translations$isolation$jobs$ar jobs = _Translations$isolation$jobs$ar._(_root);
  @override
  late final _Translations$isolation$accounts$ar accounts = _Translations$isolation$accounts$ar._(_root);
  @override
  late final _Translations$isolation$runners$ar runners = _Translations$isolation$runners$ar._(_root);
  @override
  late final _Translations$isolation$profile$ar profile = _Translations$isolation$profile$ar._(_root);
  @override
  late final _Translations$isolation$cache$ar cache = _Translations$isolation$cache$ar._(_root);
  @override
  late final _Translations$isolation$engine$ar engine = _Translations$isolation$engine$ar._(_root);
  @override
  late final _Translations$isolation$ownUser$ar ownUser = _Translations$isolation$ownUser$ar._(_root);
  @override
  late final _Translations$isolation$users$ar users = _Translations$isolation$users$ar._(_root);
  @override
  late final _Translations$isolation$host$ar host = _Translations$isolation$host$ar._(_root);
}

// Path: menu
class _Translations$menu$ar extends Translations$menu$en {
  _Translations$menu$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$ar app = _Translations$menu$app$ar._(_root);
  @override
  late final _Translations$menu$edit$ar edit = _Translations$menu$edit$ar._(_root);
  @override
  late final _Translations$menu$window$ar window = _Translations$menu$window$ar._(_root);
  @override
  late final _Translations$menu$help$ar help = _Translations$menu$help$ar._(_root);
}

// Path: pipeline
class _Translations$pipeline$ar extends Translations$pipeline$en {
  _Translations$pipeline$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'خط المعالجة';
  @override
  late final _Translations$pipeline$states$ar states = _Translations$pipeline$states$ar._(_root);
  @override
  String get thisVm => 'هذا الـ VM';
  @override
  String get loading => 'جارٍ التحميل…';
  @override
  String get none => 'لا توجد مهمة قيد التشغيل على هذا الـ VM.';
  @override
  String get ended => 'انتهت هذه المهمة؛ يُعرض آخر وضع معروف لها.';
  @override
  String jobsOnly({required Object forge}) => '${forge} يعرض المهام وليس الخطوات الفردية.';
  @override
  String get wholeJob => 'خرج المهمة كاملة';
  @override
  String get loadingOutput => 'جارٍ تحميل الخرج…';
  @override
  String get notStarted => 'لم يبدأ بعد.';
  @override
  String noJobOutput({required Object forge}) => 'لا يوجد خرج لـ ${forge} لهذه المهمة (بعد).';
  @override
  String noStepOutput({required Object forge}) => 'لا يوجد خرج لـ ${forge} لهذه الخطوة (بعد).';
  @override
  String get noOutput => 'لا يوجد خرج بعد.';
  @override
  String get truncated => 'يُعرض أحدث خرج فقط.';
  @override
  String get allJobs => 'كل المهام';
  @override
  String get openInBrowser => 'فتح في المتصفح';
}

// Path: runtimesPage
class _Translations$runtimesPage$ar extends Translations$runtimesPage$en {
  _Translations$runtimesPage$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$runtimesPage$configProblem$ar configProblem = _Translations$runtimesPage$configProblem$ar._(
    _root,
  );
  @override
  String get editYaml => 'تحرير YAML…';
  @override
  String get updateFailed => 'تعذّر تحديث إعدادات التوجيه';
  @override
  String labels({required Object labels}) => 'الوسوم: ${labels}';
  @override
  String get thisMac => 'Host (هذا الـ Mac)';
  @override
  String get appleContainer => 'حاوية Apple';
  @override
  late final _Translations$runtimesPage$capacity$ar capacity = _Translations$runtimesPage$capacity$ar._(_root);
  @override
  late final _Translations$runtimesPage$idle$ar idle = _Translations$runtimesPage$idle$ar._(_root);
  @override
  late final _Translations$runtimesPage$apply$ar apply = _Translations$runtimesPage$apply$ar._(_root);
  @override
  late final _Translations$runtimesPage$split$ar split = _Translations$runtimesPage$split$ar._(_root);
  @override
  late final _Translations$runtimesPage$card$ar card = _Translations$runtimesPage$card$ar._(_root);
  @override
  late final _Translations$runtimesPage$tool$ar tool = _Translations$runtimesPage$tool$ar._(_root);
  @override
  late final _Translations$runtimesPage$image$ar image = _Translations$runtimesPage$image$ar._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$ar rebuild = _Translations$runtimesPage$rebuild$ar._(_root);
  @override
  late final _Translations$runtimesPage$images$ar images = _Translations$runtimesPage$images$ar._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$ar tartLinux = _Translations$runtimesPage$tartLinux$ar._(_root);
  @override
  late final _Translations$runtimesPage$docker$ar docker = _Translations$runtimesPage$docker$ar._(_root);
  @override
  late final _Translations$runtimesPage$pools$ar pools = _Translations$runtimesPage$pools$ar._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$ar poolSheet = _Translations$runtimesPage$poolSheet$ar._(_root);
  @override
  late final _Translations$runtimesPage$routes$ar routes = _Translations$runtimesPage$routes$ar._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$ar addRoute = _Translations$runtimesPage$addRoute$ar._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$ar editConfig = _Translations$runtimesPage$editConfig$ar._(_root);
  @override
  late final _Translations$runtimesPage$install$ar install = _Translations$runtimesPage$install$ar._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$ar homebrew = _Translations$runtimesPage$homebrew$ar._(_root);
  @override
  late final _Translations$runtimesPage$linux$ar linux = _Translations$runtimesPage$linux$ar._(_root);
}

// Path: settings
class _Translations$settings$ar extends Translations$settings$en {
  _Translations$settings$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'لم يُحفظ — ${reason}';
  @override
  String get notApplied => 'لم يُطبَّق تغيير الإعدادات';
  @override
  late final _Translations$settings$language$ar language = _Translations$settings$language$ar._(_root);
  @override
  late final _Translations$settings$launch$ar launch = _Translations$settings$launch$ar._(_root);
  @override
  late final _Translations$settings$updates$ar updates = _Translations$settings$updates$ar._(_root);
  @override
  late final _Translations$settings$commandLine$ar commandLine = _Translations$settings$commandLine$ar._(_root);
  @override
  late final _Translations$settings$files$ar files = _Translations$settings$files$ar._(_root);
  @override
  late final _Translations$settings$telemetry$ar telemetry = _Translations$settings$telemetry$ar._(_root);
  @override
  late final _Translations$settings$webhook$ar webhook = _Translations$settings$webhook$ar._(_root);
  @override
  late final _Translations$settings$daemon$ar daemon = _Translations$settings$daemon$ar._(_root);
  @override
  late final _Translations$settings$sandbox$ar sandbox = _Translations$settings$sandbox$ar._(_root);
  @override
  late final _Translations$settings$reset$ar reset = _Translations$settings$reset$ar._(_root);
  @override
  late final _Translations$settings$feedback$ar feedback = _Translations$settings$feedback$ar._(_root);
  @override
  late final _Translations$settings$support$ar support = _Translations$settings$support$ar._(_root);
}

// Path: setup
class _Translations$setup$ar extends Translations$setup$en {
  _Translations$setup$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'الخطوة ${n} من ${total} — ${title}';
  @override
  late final _Translations$setup$steps$ar steps = _Translations$setup$steps$ar._(_root);
  @override
  late final _Translations$setup$buttons$ar buttons = _Translations$setup$buttons$ar._(_root);
  @override
  String get startFailed => 'تعذّر بدء الأسطول';
  @override
  late final _Translations$setup$blockers$ar blockers = _Translations$setup$blockers$ar._(_root);
  @override
  late final _Translations$setup$mac$ar mac = _Translations$setup$mac$ar._(_root);
  @override
  late final _Translations$setup$linux$ar linux = _Translations$setup$linux$ar._(_root);
  @override
  late final _Translations$setup$tools$ar tools = _Translations$setup$tools$ar._(_root);
  @override
  late final _Translations$setup$install$ar install = _Translations$setup$install$ar._(_root);
  @override
  String notSaved({required Object reason}) => 'لم يُحفظ — ${reason}';
  @override
  late final _Translations$setup$review$ar review = _Translations$setup$review$ar._(_root);
  @override
  late final _Translations$setup$runsOn$ar runsOn = _Translations$setup$runsOn$ar._(_root);
  @override
  late final _Translations$setup$tune$ar tune = _Translations$setup$tune$ar._(_root);
}

// Path: system
class _Translations$system$ar extends Translations$system$en {
  _Translations$system$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin يحتاج إلى انتباهك';
  @override
  String get notResponding => 'أسطول kinhin لا يستجيب';
  @override
  String get fixedProblem => 'أصلح kinhin مشكلة';
  @override
  String get servingJobs => 'kinhin يخدم مهام CI';
  @override
  late final _Translations$system$failure$ar failure = _Translations$system$failure$ar._(_root);
}

// Path: tasks
class _Translations$tasks$ar extends Translations$tasks$en {
  _Translations$tasks$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'مهام Cron ومهام لمرة واحدة، كل منها يعمل بشكل مستقل.';
  @override
  String get newTask => 'مهمة جديدة…';
  @override
  String get stopped =>
      'لا تعمل خدمة kinhin، لذا لن تبدأ أي مهمة مجدولة. عند عودتها، تتبع عمليات التشغيل الفائتة إعداد التفويت الخاص بكل مهمة.';
  @override
  String get openDaemonSettings => 'فتح إعدادات الخدمة';
  @override
  String get readOnly => 'المهام للقراءة فقط حتى تعود الخدمة.';
  @override
  String get openConfig => 'فتح config.yaml';
  @override
  late final _Translations$tasks$empty$ar empty = _Translations$tasks$empty$ar._(_root);
  @override
  String caughtUp({required Object name}) => 'فوتت عملية تشغيل مجدولة. عملت ${name} مرة واحدة للتعويض.';
  @override
  String missedRun({required Object name}) => 'فوتت ${name} عملية تشغيل مجدولة أثناء عدم تشغيل kinhin.';
  @override
  String get seeRun => 'عرض التشغيل';
  @override
  late final _Translations$tasks$gallery$ar gallery = _Translations$tasks$gallery$ar._(_root);
  @override
  late final _Translations$tasks$tiles$ar tiles = _Translations$tasks$tiles$ar._(_root);
  @override
  late final _Translations$tasks$list$ar list = _Translations$tasks$list$ar._(_root);
  @override
  String get back => '‹ كل المهام';
  @override
  String get runNow => 'تشغيل الآن';
  @override
  String runNamed({required Object name}) => 'تشغيل ${name} الآن';
  @override
  String get edit => 'تعديل…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · التشغيل التالي ${time}';
  @override
  late final _Translations$tasks$places$ar places = _Translations$tasks$places$ar._(_root);
  @override
  late final _Translations$tasks$states$ar states = _Translations$tasks$states$ar._(_root);
  @override
  late final _Translations$tasks$triggers$ar triggers = _Translations$tasks$triggers$ar._(_root);
  @override
  late final _Translations$tasks$reasons$ar reasons = _Translations$tasks$reasons$ar._(_root);
  @override
  late final _Translations$tasks$schedule$ar schedule = _Translations$tasks$schedule$ar._(_root);
  @override
  late final _Translations$tasks$overlap$ar overlap = _Translations$tasks$overlap$ar._(_root);
  @override
  late final _Translations$tasks$whenMissed$ar whenMissed = _Translations$tasks$whenMissed$ar._(_root);
  @override
  late final _Translations$tasks$check$ar check = _Translations$tasks$check$ar._(_root);
  @override
  late final _Translations$tasks$history$ar history = _Translations$tasks$history$ar._(_root);
  @override
  late final _Translations$tasks$log$ar log = _Translations$tasks$log$ar._(_root);
  @override
  late final _Translations$tasks$artifacts$ar artifacts = _Translations$tasks$artifacts$ar._(_root);
  @override
  late final _Translations$tasks$settings$ar settings = _Translations$tasks$settings$ar._(_root);
  @override
  late final _Translations$tasks$isolationDetail$ar isolationDetail = _Translations$tasks$isolationDetail$ar._(_root);
  @override
  late final _Translations$tasks$form$ar form = _Translations$tasks$form$ar._(_root);
  @override
  late final _Translations$tasks$command$ar command = _Translations$tasks$command$ar._(_root);
}

// Path: toolchains
class _Translations$toolchains$ar extends Translations$toolchains$en {
  _Translations$toolchains$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$ar guide = _Translations$toolchains$guide$ar._(_root);
  @override
  late final _Translations$toolchains$repos$ar repos = _Translations$toolchains$repos$ar._(_root);
  @override
  late final _Translations$toolchains$images$ar images = _Translations$toolchains$images$ar._(_root);
  @override
  late final _Translations$toolchains$inspect$ar inspect = _Translations$toolchains$inspect$ar._(_root);
  @override
  late final _Translations$toolchains$base$ar base = _Translations$toolchains$base$ar._(_root);
  @override
  late final _Translations$toolchains$catalog$ar catalog = _Translations$toolchains$catalog$ar._(_root);
}

// Path: tools
class _Translations$tools$ar extends Translations$tools$en {
  _Translations$tools$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$ar workflow = _Translations$tools$workflow$ar._(_root);
  @override
  late final _Translations$tools$video$ar video = _Translations$tools$video$ar._(_root);
}

// Path: tray
class _Translations$tray$ar extends Translations$tray$en {
  _Translations$tray$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$ar label = _Translations$tray$label$ar._(_root);
  @override
  String get instances => 'VMs';
  @override
  String get noInstances => '  (لا توجد VMs)';
  @override
  String taskRunning({required Object name, required Object place}) => '  قيد التشغيل: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  التالي: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  آخر فشل: ${name} · ${time}';
  @override
  String get notScheduled => '  لم تتم الجدولة — الخدمة لا تعمل';
  @override
  String get runTask => 'تشغيل مهمة';
  @override
  String get runFailed => 'تعذّر طلب التشغيل';
  @override
  String get openTasks => 'فتح المهام…';
  @override
  String get open => 'فتح kinhin';
  @override
  String get setup => 'الإعداد…';
  @override
  String get settings => 'الإعدادات…';
  @override
  String get start => 'بدء الأسطول';
  @override
  String get stop => 'إيقاف الأسطول';
  @override
  String get pause => 'إيقاف الأسطول مؤقتًا';
  @override
  String get resume => 'استئناف الأسطول';
  @override
  String update({required Object version}) => 'يتوفر تحديث — kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (محدّث)';
  @override
  String get logs => 'فتح السجلات';
  @override
  String get support => 'ادعم kinhin…';
  @override
  String get quit => 'إنهاء';
}

// Path: accounts.picker
class _Translations$accounts$picker$ar extends Translations$accounts$picker$en {
  _Translations$accounts$picker$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'أين توجد شيفرتك؟';
  @override
  String get hint => 'حدّد كل forge يجب أن يخدمه kinhin؛ يحصل كل منها على بطاقته أدناه.';
  @override
  String get experimental => 'تجريبي';
}

// Path: accounts.status
class _Translations$accounts$status$ar extends Translations$accounts$status$en {
  _Translations$accounts$status$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'غير متصل بعد.';
  @override
  String get noToken => 'لا يوجد رمز بعد — الصق واحدًا للاتصال.';
  @override
  late final _Translations$accounts$status$stored$ar stored = _Translations$accounts$status$stored$ar._(_root);
  @override
  late final _Translations$accounts$status$locked$ar locked = _Translations$accounts$status$locked$ar._(_root);
  @override
  String needsServer({required Object forge}) => 'أدخل عنوان خادم ${forge} أولًا.';
  @override
  String get needsToken => 'الصق رمزًا أولًا.';
  @override
  String get checking => 'جارٍ التحقق من الرمز…';
  @override
  String refused({required Object reason, required Object needs}) => 'لم يعمل ذلك الرمز — ${reason}\nيحتاج — ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: 'تم الاتصال ✓ — ${n} مستودعات ظاهرة. اختر واحدًا أدناه.',
    many: 'تم الاتصال ✓ — ${n} مستودعًا ظاهرًا. اختر واحدًا أدناه.',
    one: 'تم الاتصال ✓ — مستودع واحد ظاهر. اختر واحدًا أدناه.',
    other: 'تم الاتصال ✓ — ${n} مستودع ظاهر. اختر واحدًا أدناه.',
    two: 'تم الاتصال ✓ — مستودعان ظاهران. اختر واحدًا أدناه.',
    zero: 'تم الاتصال ✓ — ${n} مستودع ظاهر. اختر واحدًا أدناه.',
  );
  @override
  String serving({required Object scope}) => 'يخدم الآن ${scope} ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => 'يخدم الآن ${scope} على ${forge} ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'تعذّر حفظ الرمز — ${reason}';
  @override
  String notSaved({required Object reason}) => 'لم يُحفظ — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'تعذّرت الإزالة — ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$ar extends Translations$accounts$card$en {
  _Translations$accounts$card$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => 'عنوان خادم ${forge}';
  @override
  String tokenOf({required Object name}) => 'رمز وصول ${name}';
  @override
  String pasteToken({required Object forge}) => 'الصق رمز وصول ${forge}';
  @override
  String get connect => 'اتصال';
  @override
  String get replace => 'استبدال';
  @override
  String get connectFirst => 'اتصل أولًا لاختيار مستودع';
  @override
  String scopeOf({required Object forge}) => 'مستودع ${forge} أو المؤسسة المراد خدمتها';
  @override
  late final _Translations$accounts$card$gitHubHint$ar gitHubHint = _Translations$accounts$card$gitHubHint$ar._(_root);
  @override
  late final _Translations$accounts$card$hint$ar hint = _Translations$accounts$card$hint$ar._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$ar extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'مستودع أو مؤسسة';
  @override
  String get gitlab => 'مجموعة أو مشروع';
  @override
  String get buildkite => 'المؤسسة والمجموعة';
  @override
  String get azuredevops => 'Agent pool';
  @override
  String get bitbucket => 'Workspace أو workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$ar extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name، أو اسم مؤسسة';
  @override
  String get gitlab => 'group/subgroup أو group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'agent pool name';
  @override
  String get bitbucket => 'workspace، أو workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$ar extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'مثال: https://github.example.com أو https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (اختياري)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$ar extends Translations$accounts$removal$en {
  _Translations$accounts$removal$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => 'إيقاف خدمة ${name}؟';
  @override
  String get message => 'سيؤدي هذا إلى إزالة حسابه ورمزه.';
  @override
  String get confirm => 'إزالة الحساب والرمز';
}

// Path: accounts.more
class _Translations$accounts$more$ar extends Translations$accounts$more$en {
  _Translations$accounts$more$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'حسابات أخرى…';
  @override
  String get subtitle => 'اخدم حسابات إضافية (مؤسسة أخرى أو خادمًا ثانيًا أو مجموعة GitLab) برموزها الخاصة.';
  @override
  String get add => 'إضافة حساب';
  @override
  String get name => 'الاسم';
  @override
  String get nameHint => 'الاسم، مثل work';
  @override
  String get addButton => 'إضافة حساب';
  @override
  String added({required Object name}) => 'تمت إضافة \'${name}\' — الصق رمزه أدناه.';
  @override
  String removed({required Object name}) => 'تمت إزالة \'${name}\'.';
  @override
  String notAdded({required Object reason}) => 'لم تتم الإضافة — ${reason}';
  @override
  String needsServer({required Object forge}) => 'لم تتم الإضافة — أدخل عنوان خادم ${forge}.';
}

// Path: accounts.needs
class _Translations$accounts$needs$ar extends Translations$accounts$needs$en {
  _Translations$accounts$needs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'أذونات الرمز المطلوبة';
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$ar extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get benchmarks => 'اختبارات الأداء';
  @override
  String get containers => 'الحاويات';
  @override
  String get tools => 'الأدوات';
  @override
  String get isolation => 'العزل';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$ar extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get probingMac => 'جارٍ فحص هذا الـ Mac…';
  @override
  String checked({required Object time}) => 'تم الفحص ${time}';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$ar extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'المضيف';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} نواة · ${memory} GB RAM · ${disk} GB متاحة · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} نواة · ${memory} GB RAM · ${disk} GB متاحة · Intel';
  @override
  String get clt => 'Command Line Tools';
  @override
  String get tart => 'Tart (VMs بنظام macOS)';
  @override
  String get healthy => 'سليم';
  @override
  String fix({required Object command}) => 'الإصلاح: ${command}';
  @override
  String get baseImage => 'الصورة الأساسية (VMs بنظام macOS)';
  @override
  String get container => 'حاوية Apple (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'جاهز — الصورة ${image}';
  @override
  String containerImageMissing({required Object image}) =>
      'الصورة ${image} لم تُبنَ بعد (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) => 'الصورة ${image} لم تُبنَ بعد (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'غير مدعوم على هذا الـ Mac — ${reason}';
  @override
  String get images => 'استخدام قرص الصور';
  @override
  String get unusedImages => 'الصور غير المستخدمة';
  @override
  String get capacity => 'السعة';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VMs · ${slots} خانة مهام — ${limit}';
  @override
  String get diskPressure => 'ضغط القرص';
  @override
  String get isolation => 'العزل والنقل';
  @override
  String softnetMissing({required Object fix}) => '‏Softnet مطلوب لكنه غير مثبّت — ${fix}. لن تُقلِع أجهزة المشغّلات.';
  @override
  String get softnetOn => 'Softnet مفعّل — VMs المشغّلات معزولة عن بعضها وعن الشبكة المحلية';
  @override
  String get softnetStrict => '‏Softnet مُفعَّل لأجهزة strict فقط — بقية أجهزة المشغّلات تتشارك شبكة واحدة';
  @override
  String get softnetOff => 'Softnet متوقف — تتشارك VMs المشغّلات شبكة واحدة';
  @override
  String get toolchainCache => 'ذاكرة toolchains المؤقتة';
  @override
  String cached({required Object size}) => '${size} مخزّنة مؤقتًا';
  @override
  String cachedEmpty({required Object size}) =>
      '${size} مخزّنة مؤقتًا — مشتركة مع المشغّلات لكنها فارغة (شغّل image prepare)';
  @override
  String get projectImages => 'صور المشاريع';
  @override
  late final _Translations$diagnostics$checks$parts$ar parts = _Translations$diagnostics$checks$parts$ar._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$ar extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'مطلوب لكنه غير مثبّت — لن تبدأ الأجهزة الافتراضية';
  @override
  String get softnetStrict => 'مُفعَّل لأجهزة strict فقط — بقية أجهزة المشغّلات تتشارك شبكة واحدة';
  @override
  String get runnerSandbox => 'عزل المشغّلات';
  @override
  String get runnerSandboxOn => 'مُفعَّل — يُعزل كل مشغّل في ضيف Linux غير strict';
  @override
  String get off => 'متوقف';
  @override
  String get hostileSuiteDetail =>
      'نُفِّذ — المهمة المعزولة التي تعمل بصفتك تستطيع قراءة متغيرات برامجك الأخرى (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$ar extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الإصلاح التلقائي';
  @override
  String get off => 'متوقف — لا يصلح kinhin المشكلات من تلقاء نفسه (healing.enabled هو false).';
  @override
  String get automatic => 'تُنفَّذ الإصلاحات الآمنة تلقائيًا؛ والبقية تنتظر موافقتك.';
  @override
  String get approvalOnly => 'موافقة فقط: كل إصلاح ينتظر موافقتك.';
  @override
  String advisor({required Object name}) => 'المستشار: ${name}';
  @override
  String get noAdvisor => 'قواعد فقط — لا يوجد مستشار متاح.';
  @override
  String get waiting => 'بانتظار موافقتك';
  @override
  String get needsYou => 'يحتاجك';
  @override
  String get fixing => 'قيد الإصلاح الآن';
  @override
  String get recent => 'الأحدث';
  @override
  String get quiet => 'لا شيء لإصلاحه حتى الآن.';
  @override
  String get approve => 'موافقة';
  @override
  String reasoning({required Object text}) => 'تعليل المستشار: ${text}';
  @override
  String approveFailed({required Object id}) => 'تعذّرت الموافقة على الإصلاح ${id}';
  @override
  String dismissFailed({required Object id}) => 'تعذّر تجاهل ${id}';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$ar extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'يحتاج موافقة';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get succeeded => 'تم الإصلاح';
  @override
  String get failed => 'فشل الإصلاح';
  @override
  String get surfaced => 'يحتاجك';
  @override
  String get dismissed => 'تم التجاهل';
  @override
  String get resolved => 'زالت المشكلة';
  @override
  String get expired => 'منتهي الصلاحية';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$ar extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الوصول إلى Keychain';
  @override
  String get subtitle =>
      'استعد وصول هذا الإصدار إلى الرموز المحفوظة بواسطة إصدار سابق. انقر على «السماح دائمًا» في كل مطالبة.';
  @override
  String get restore => 'استعادة الوصول إلى Keychain';
  @override
  String get restoring => 'جارٍ الاستعادة…';
  @override
  String get environment => 'وضع متغيرات البيئة: لا يوجد وصول إلى Keychain لإصلاحه.';
  @override
  String get empty => 'لم يتم العثور على عناصر في Keychain.';
  @override
  String restored({required Object count, required Object total}) =>
      'تمت استعادة الوصول إلى ${count} من ${total} من العناصر. تم التحقق في عملية جديدة.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      'تمت استعادة ${count} من ${total}؛ لا يزال محظورًا: ${names}. انقر على «السماح دائمًا» في كل مطالبة ثم أعد المحاولة.';
  @override
  String unverified({required Object count, required Object total}) =>
      'تمت قراءة ${count} من ${total} من العناصر عبر مطالبة الوصول. تعذّر التحقق في عملية جديدة.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      'تمت قراءة ${count} من ${total} من العناصر؛ فشلت المطالبة لـ: ${names}. تعذّر التحقق في عملية جديدة. انقر على «السماح دائمًا» في كل مطالبة ثم أعد المحاولة.';
  @override
  String gone({required Object names}) => 'لم يعد موجودًا في Keychain: ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$ar extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get search => 'بحث في السجلات (الرسالة، المكوّن، المستوى)';
  @override
  String get searchShort => 'بحث في السجلات';
  @override
  String get level => 'التصفية حسب مستوى السجل';
  @override
  String get all => 'الكل';
  @override
  String get info => 'Info+';
  @override
  String get warnings => 'Warnings+';
  @override
  String get errors => 'الأخطاء';
  @override
  String get follow => 'متابعة';
  @override
  String lines({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} أسطر',
    many: '${n} سطرًا',
    one: 'سطر واحد',
    other: '${n} سطر',
    two: 'سطران',
    zero: '${n} سطر',
  );
  @override
  String get empty => 'لا توجد أسطر في السجل بعد.';
  @override
  String get noMatch => 'لا توجد أسطر مطابقة.';
  @override
  String get output => 'خرج السجل';
  @override
  String get openFolder => 'فتح مجلد السجلات';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$ar extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'Boot';
  @override
  String get bootDetail => 'المدة التي تستغرقها كل بيئة تشغيل للإقلاع';
  @override
  String get casual => 'عادي';
  @override
  String get casualDetail => 'إدخال/إخراج الملفات وgit وبناء Swift في guest واحد';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'عمليات بناء xcodebuild النظيفة والتزايدية';
  @override
  String get large => 'كبير';
  @override
  String get largeDetail => 'إنتاجية قرص بحجم عدة غيغابايت ومعالج متعدد النوى';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get toolchainsDetail => 'تثبيت والتحقق والبناء بكل toolchain في الفهرس';
  @override
  String get video => 'الفيديو';
  @override
  String get videoDetail => 'سحب الصور وبناء الفيديو النظيف والمخزّن مؤقتًا في حاوية';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$ar extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitleMac =>
      'قِس سرعة إقلاع بيئات التشغيل وتنفيذ أحمال العمل وتثبيت toolchains على هذا الـ Mac. تُزال VMs والحاويات المؤقتة بعد ذلك.';
  @override
  String lastRun({required Object when, required Object chip}) => 'آخر تشغيل ${when} على ${chip}';
  @override
  String get quick => 'سريع';
  @override
  String get thorough => 'شامل';
  @override
  String get run => 'تشغيل…';
  @override
  String get toolchainsWarning =>
      'تشغيل شامل للـ toolchains يثبّت كل أداة في الفهرس على guest جديد ويستغرق من 15 إلى 30 دقيقة أو أكثر.';
  @override
  String get confirmTitle => 'تشغيل اختبار الأداء؟';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few:
        'يضم الأسطول ${n} VMs نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    many:
        'يضم الأسطول ${n} VM نشطًا. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    one: 'يضم الأسطول VM واحد نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    other:
        'يضم الأسطول ${n} VM نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    two:
        'يضم الأسطول VMان نشطان. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    zero:
        'يضم الأسطول ${n} VM نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
  );
  @override
  String get confirmIdle => 'ينشئ اختبار الأداء VMs وحاويات مؤقتة ويزيلها عند انتهائه.';
  @override
  String get confirm => 'تشغيل';
  @override
  String get finished => 'انتهى اختبار الأداء.';
  @override
  String get cancelled => 'أُلغي اختبار الأداء.';
  @override
  String get running => 'قيد التشغيل';
  @override
  String skipped({required Object reason}) => 'تم التخطي — ${reason}';
  @override
  String failed({required Object reason}) => 'فشل — ${reason}';
  @override
  String get stepSkipped => 'تم التخطي';
  @override
  String get tool => 'الأداة';
  @override
  String get install => 'تثبيت';
  @override
  String get verify => 'تحقق';
  @override
  String get workload => 'حِمل العمل';
  @override
  String sortBy({required Object column}) => 'فرز حسب ${column}';
  @override
  String get history => 'السجل';
  @override
  String get historyHint => 'تُحفظ أحدث التقارير؛ انقر على أحدها لعرضه.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$ar extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'الأداة';
  @override
  String get title => 'الحاويات';
  @override
  String get volumes => 'المجلدات';
  @override
  String get appleContainer => 'حاوية Apple';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'لا توجد حاويات.';
  @override
  String get noVolumes => 'لا توجد مجلدات.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} غير مثبّت على هذا الـ Mac. ثبّت Docker Desktop أو OrbStack أو colima، أو أداة container من Apple.';
  @override
  String get start => 'تشغيل';
  @override
  String get stop => 'إيقاف';
  @override
  String get restart => 'إعادة التشغيل';
  @override
  String get delete => 'حذف…';
  @override
  String startNamed({required Object name}) => 'تشغيل الحاوية ${name}';
  @override
  String stopNamed({required Object name}) => 'إيقاف الحاوية ${name}';
  @override
  String restartNamed({required Object name}) => 'إعادة تشغيل الحاوية ${name}';
  @override
  String deleteNamed({required Object name}) => 'حذف الحاوية ${name}';
  @override
  String deleteVolumeNamed({required Object name}) => 'حذف المجلد ${name}';
  @override
  String stopTitle({required Object name}) => 'إيقاف الحاوية “${name}”؟';
  @override
  String get stopMessage => 'يبدو أنه مشغّل CI من kinhin — إيقافه يلغي أي مهمة يشغّلها.';
  @override
  String restartTitle({required Object name}) => 'إعادة تشغيل الحاوية “${name}”؟';
  @override
  String get restartMessage => 'يبدو أنه مشغّل CI من kinhin — إعادة تشغيله تلغي أي مهمة يشغّلها.';
  @override
  String deleteTitle({required Object name}) => 'حذف الحاوية “${name}”؟';
  @override
  String deleteMessage({required Object name}) => 'سيتم حذف “${name}” نهائيًا. لا يمكن التراجع عن هذا.';
  @override
  String deleteRunning({required Object name}) =>
      'سيتم حذف “${name}” نهائيًا. إنه قيد التشغيل وسيتم إيقافه أولًا. لا يمكن التراجع عن هذا.';
  @override
  String deleteRunner({required Object name}) =>
      'سيتم حذف “${name}” نهائيًا. يبدو أنه مشغّل CI من kinhin — حذفه يلغي أي مهمة يشغّلها. لا يمكن التراجع عن هذا.';
  @override
  String deleteRunningRunner({required Object name}) =>
      'سيتم حذف “${name}” نهائيًا. إنه قيد التشغيل وسيتم إيقافه أولًا. يبدو أنه مشغّل CI من kinhin — حذفه يلغي أي مهمة يشغّلها. لا يمكن التراجع عن هذا.';
  @override
  String deleted({required Object name}) => 'تم حذف الحاوية “${name}”.';
  @override
  String deleteVolumeTitle({required Object name}) => 'حذف المجلد “${name}”؟';
  @override
  String get deleteVolumeMessage => 'سيُحذف المجلد وكل البيانات المخزنة فيه نهائيًا. لا يمكن التراجع عن هذا.';
  @override
  String deletedVolume({required Object name}) => 'تم حذف المجلد “${name}”.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$ar extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'اختيار ملف سير العمل…';
  @override
  String get makeVideo => 'إنشاء فيديو…';
}

// Path: fleet.state
class _Translations$fleet$state$ar extends Translations$fleet$state$en {
  _Translations$fleet$state$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'جارٍ الفحص…';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get starting => 'جارٍ البدء…';
  @override
  String get stopping => 'جارٍ الإيقاف…';
}

// Path: fleet.actions
class _Translations$fleet$actions$ar extends Translations$fleet$actions$en {
  _Translations$fleet$actions$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'تشغيل';
  @override
  String get stop => 'إيقاف';
  @override
  String get pause => 'إيقاف مؤقت';
  @override
  String get resume => 'استئناف';
  @override
  String get runNext => 'تشغيل التالي';
  @override
  String get clearNext => 'إزالة';
  @override
  String get pipeline => 'خط المعالجة';
  @override
  String get viewJob => 'عرض المهمة';
  @override
  String get requeue => 'إعادة إلى الطابور';
  @override
  String get skip => 'تخطي';
  @override
  String get moveUp => 'نقل لأعلى';
  @override
  String get moveDown => 'نقل لأسفل';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$ar extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'بدء الأسطول';
  @override
  String get starting => 'جارٍ بدء الأسطول';
  @override
  String get stop => 'إيقاف الأسطول';
  @override
  String get stopping => 'جارٍ إيقاف الأسطول';
  @override
  String runNext({required Object name}) => 'تشغيل ${name} التالي';
  @override
  String clearNext({required Object name}) => 'إزالة «تشغيل التالي» عن ${name}';
  @override
  String pipeline({required Object id}) => 'عرض خط معالجة ${id}';
  @override
  String viewJob({required Object name}) => 'عرض المهمة ${name}';
  @override
  String requeue({required Object account}) => 'إعادة المهام المنتظرة إلى الطابور على ${account}';
  @override
  String skip({required Object account}) => 'تخطي المهام المنتظرة على ${account}';
  @override
  String get dismissDisk => 'تجاهل تحذير ضغط القرص';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$ar extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'تعذّر بدء الأسطول';
  @override
  String get stop => 'تعذّر إيقاف الأسطول';
  @override
  String get pause => 'تعذّر إيقاف الأسطول مؤقتًا';
  @override
  String get resume => 'تعذّر استئناف الأسطول';
  @override
  String deleteInstance({required Object id}) => 'تعذّر حذف ${id}';
  @override
  String get requeue => 'تعذّرت إعادة المهام المنتظرة إلى الطابور';
  @override
  String get skip => 'تعذّر تخطي المهام المنتظرة';
}

// Path: fleet.notes
class _Translations$fleet$notes$ar extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'جارٍ فحص الأسطول…';
  @override
  String get autoResume => 'الاستئناف التلقائي قيد التشغيل — يحرّر الأسطول نفسه عندما يصبح الطابور فارغًا.';
  @override
  String get startDaemon =>
      'لا يمكن لهذه النسخة من kinhin تثبيت daemon الخلفية. شغّل `kinhin daemon` في Terminal لبدئه.';
  @override
  String configProblem({required Object reason}) =>
      'تم حفظ تغيير إعداداتك لكن تعذّر تطبيقه: ${reason}. لا يزال الأسطول يستخدم الإعدادات السابقة.';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$ar extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => 'حذف ${id}؟';
  @override
  String get message => 'يوقف هذا الـ VM ويزيله. تُلغى أي مهمة تعمل عليه.';
}

// Path: fleet.summary
class _Translations$fleet$summary$ar extends Translations$fleet$summary$en {
  _Translations$fleet$summary$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'المضيف';
}

// Path: fleet.lane
class _Translations$fleet$lane$ar extends Translations$fleet$lane$en {
  _Translations$fleet$lane$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'خامل';
  @override
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} نسخ',
    many: '${n} نسخة',
    one: 'نسخة واحدة',
    other: '${n} نسخة',
    two: 'نسختان',
    zero: '${n} نسخة',
  );
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
        n,
        few: '${n} نسخ · الحد ${cap}',
        many: '${n} نسخة · الحد ${cap}',
        one: 'نسخة واحدة · الحد ${cap}',
        other: '${n} نسخة · الحد ${cap}',
        two: 'نسختان · الحد ${cap}',
        zero: '${n} نسخة · الحد ${cap}',
      );
  @override
  String pool({required Object name}) => 'المجمّع ${name}';
  @override
  late final _Translations$fleet$lane$isolation$ar isolation = _Translations$fleet$lane$isolation$ar._(_root);
}

// Path: fleet.jobs
class _Translations$fleet$jobs$ar extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المهام الحالية';
  @override
  String get none => 'لا توجد مهام قيد التشغيل.';
}

// Path: fleet.queue
class _Translations$fleet$queue$ar extends Translations$fleet$queue$en {
  _Translations$fleet$queue$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'العمل المنتظر';
  @override
  String get empty => 'الأقدم أولاً';
  @override
  String total({required Object total}) => 'الأقدم أولاً · ${total} في الطابور';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'الأقدم أولاً · ${pinned} مثبّتة · ${total} في الطابور';
  @override
  String get next => 'التالي';
  @override
  String get noForges => 'لا توجد forges مرتبطة — الطابور سيبقى فارغًا دائمًا.';
  @override
  String get pinnedNote =>
      'تحصل المهام المثبّتة على الأولوية في خانة الـVM الحرة التالية عندما تستطيع بيئة تشغيلها استقبالها. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
  @override
  String get dragNote =>
      'اسحب المهام المثبّتة لتحديد أي بيئة تشغيل لها الأولوية على خانة الـVM الحرة التالية. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
}

// Path: fleet.eta
class _Translations$fleet$eta$ar extends Translations$fleet$eta$en {
  _Translations$fleet$eta$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'متوقف';
}

// Path: intents.status
class _Translations$intents$status$ar extends Translations$intents$status$en {
  _Translations$intents$status$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'الأسطول متوقف.';
  @override
  String get paused => 'الأسطول متوقف مؤقتًا.';
  @override
  String get running => 'الأسطول قيد التشغيل.';
  @override
  String get autoResume => 'الاستئناف التلقائي قيد التشغيل — سيحرّر الأسطول عندما يصبح الطابور فارغًا.';
  @override
  String active({required Object active, required Object capacity}) => '${active} من ${capacity} VMs نشطة.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} مهام في الطابور.',
    many: '${n} مهمة في الطابور.',
    one: 'مهمة واحدة في الطابور.',
    other: '${n} مهمة في الطابور.',
    two: 'مهمتان في الطابور.',
    zero: '${n} مهمة في الطابور.',
  );
  @override
  String lastError({required Object error}) => 'آخر خطأ: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$ar extends Translations$intents$pause$en {
  _Translations$intents$pause$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'الأسطول لا يعمل، فلا شيء لإيقافه مؤقتًا.';
  @override
  String get already => 'الأسطول متوقف مؤقتًا بالفعل.';
  @override
  String get done => 'تم الإيقاف المؤقت. تنتهي المهام الجارية، لكن لن تبدأ VMs جديدة.';
}

// Path: intents.resume
class _Translations$intents$resume$ar extends Translations$intents$resume$en {
  _Translations$intents$resume$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'الأسطول لا يعمل، فلا شيء لاستئنافه.';
  @override
  String get already => 'الأسطول ليس متوقفًا مؤقتًا.';
  @override
  String get done => 'تم الاستئناف.';
}

// Path: intents.start
class _Translations$intents$start$ar extends Translations$intents$start$en {
  _Translations$intents$start$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'الأسطول قيد التشغيل بالفعل.';
  @override
  String get done => 'تم البدء. يمكن للمهام المنتظرة أن تبدأ.';
  @override
  String get uncertain => 'البدء قيد التنفيذ — تحقق من حالة الأسطول بعد قليل.';
}

// Path: intents.stop
class _Translations$intents$stop$ar extends Translations$intents$stop$en {
  _Translations$intents$stop$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'الأسطول متوقف بالفعل.';
  @override
  String get done => 'تم الإيقاف. لن تبدأ VMs جديدة.';
  @override
  String get uncertain => 'الإيقاف قيد التنفيذ — تحقق من حالة الأسطول بعد قليل.';
}

// Path: intents.vm
class _Translations$intents$vm$ar extends Translations$intents$vm$en {
  _Translations$intents$vm$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'لم يُختر أي VM.';
  @override
  String unknown({required Object id}) => 'لا يوجد VM باسم ${id} في الأسطول.';
  @override
  String deleted({required Object id}) => 'تم حذف VM ${id}.';
  @override
  String deletedAutoResume({required Object id}) =>
      'تم حذف VM ${id}. الأسطول متوقف مؤقتًا؛ سيحرّره الاستئناف التلقائي عندما يصبح الطابور فارغًا.';
  @override
  String deletedPaused({required Object id}) =>
      'تم حذف VM ${id}. الأسطول متوقف مؤقتًا، لذا لن يُعاد إنشاؤه حتى تستأنفه.';
  @override
  String deleting({required Object id}) => 'جارٍ حذف ${id} — تحقق من حالة الأسطول بعد قليل.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$ar extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'VM ${id} لا يزال قيد الاستنساخ.';
  @override
  String booting({required Object id}) => 'VM ${id} قيد الإقلاع.';
  @override
  String registering({required Object id}) => 'VM ${id} قيد التسجيل.';
  @override
  String warm({required Object id}) => 'VM ${id} جاهز ومهيّأ وينتظر أن تُسند إليه مهمة.';
  @override
  String ready({required Object id}) => 'VM ${id} جاهز وينتظر مهمة.';
  @override
  String busy({required Object id}) => 'VM ${id} يشغّل مهمة.';
  @override
  String deleting({required Object id}) => 'VM ${id} قيد الحذف.';
  @override
  String failed({required Object id}) => 'فشل VM ${id}.';
  @override
  String job({required Object job}) => 'إنها تعمل على المهمة ${job}.';
  @override
  String lastJob({required Object job}) => 'كانت مهمتها الأخيرة ${job}.';
  @override
  String lastError({required Object error}) => 'آخر خطأ: ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$ar extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'الاستئناف التلقائي قيد التشغيل بالفعل.';
  @override
  String get alreadyOff => 'الاستئناف التلقائي متوقف بالفعل.';
  @override
  String get on => 'الاستئناف التلقائي قيد التشغيل. الأسطول الموقوف مؤقتًا يحرّر نفسه عندما يصبح الطابور فارغًا.';
  @override
  String get off => 'الاستئناف التلقائي متوقف. يبقى الإيقاف المؤقت قائمًا حتى تستأنف الأسطول.';
}

// Path: intents.doctor
class _Translations$intents$doctor$ar extends Translations$intents$doctor$en {
  _Translations$intents$doctor$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'كل شيء يبدو جيدًا.';
  @override
  String get notReady => 'kinhin ليس جاهزًا تمامًا. افتح التشخيص للتفاصيل.';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (و${more} أخرى)';
}

// Path: isolation.banner
class _Translations$isolation$banner$ar extends Translations$isolation$banner$en {
  _Translations$isolation$banner$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'اختُبر فعليًا أمام المهام العدائية. المهمة المعزولة التي تعمل بصفتك المستخدم نفسه تستطيع قراءة متغيرات برامجك الأخرى، وملف التعريف xcode يصل أيضًا إلى launchd وإلى مجلدك المؤقت.';
  @override
  String get ownUserOff =>
      'اختُبر فعليًا أمام المهام العدائية. المهام المعزولة بصفتك المستخدم نفسه متوقفة، لذا تعمل المهمة المعزولة كمستخدم منفصل ولا تقرأ إلا ما يستطيع أي مستخدم لهذا الـ Mac قراءته.';
}

// Path: isolation.reach
class _Translations$isolation$reach$ar extends Translations$isolation$reach$en {
  _Translations$isolation$reach$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ما الذي يمكن أن تصل إليه مهمة معزولة';
  @override
  String get ownUser => 'بصفتك المستخدم نفسه (`isolation: shared`)';
  @override
  String get ownUserText =>
      'متغيرات برامجك الأخرى ووسائطها، والملفات خارج مجلدك الرئيسي مثل /Applications و /opt و /usr/local.';
  @override
  String get xcode => 'مع ملف التعريف xcode، بصفتك المستخدم نفسه';
  @override
  String get xcodeText =>
      'وكذلك مجلدك المؤقت و launchd: يمكنها قراءة المتغيرات المضبوطة في launchd وتشغيل المهام المحمّلة أو تعطيلها أو إزالتها. يعيد kinhin ما يستطيع إعادته.';
  @override
  String get sandboxUser => 'بصفة مستخدم معزول (`isolation: strict`)';
  @override
  String get sandboxUserText => 'فقط ما يستطيع أي مستخدم لهذا الـ Mac قراءته. لم تجد اختبارات الهجوم شيئًا آخر.';
  @override
  String get network => 'الشبكة';
  @override
  String get networkText =>
      'فقط المضيفات المذكورة في `network:`. يمكن أن يُطلب من مضيف مسموح به مواقع أخرى يقدّمها، إلا إذا ضبطت المهمة `inspect_tls: true`.';
  @override
  String get closed => 'مغلق';
  @override
  String get closedText => 'الذاكرة المشتركة مرفوضة، وخطاف git الذي تزرعه مهمة يبقى داخل تشغيلها.';
  @override
  String get guide => 'اقرأ دليل العزل';
}

// Path: isolation.levels
class _Translations$isolation$levels$ar extends Translations$isolation$levels$en {
  _Translations$isolation$levels$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$ar vm = _Translations$isolation$levels$vm$ar._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$ar sandboxed = _Translations$isolation$levels$sandboxed$ar._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$ar none = _Translations$isolation$levels$none$ar._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$ar extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get unset => 'غير مضبوط (strict)';
  @override
  String project({required Object pattern}) => 'المشروع ${pattern}';
  @override
  String route({required Object pattern}) => 'المسار ${pattern}';
  @override
  String get runnerSandbox => 'يعزل كل مشغّل في ضيف Linux ليس strict. وتتشارك المشغّلات نواة الضيف.';
  @override
  String get runnerSandboxIdle => 'بلا تأثير: كل المشغّلات هنا strict.';
  @override
  String get on => 'مفعّل';
  @override
  String get off => 'متوقف';
  @override
  String get unsetMeans =>
      'عدم الضبط يعني strict: ينفّذ كل مشغّل مهمة واحدة أيًّا كان مصدرها. وفي حساب يضم مستودعات كثيرة، لا يخففه إلا `isolation:` الخاص بالحساب أو الذي في المستوى الأعلى.';
  @override
  String get olderServers => 'قد تأخذ مشغّلات Gitea أو Forgejo على الخوادم الأقدم مهمة ثانية قبل حذفها.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$ar extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الحسابات';
  @override
  String get subtitle => 'يمكن لكل حساب اختيار مستوى خاص به لمشغّلاته. وإن لم يُضبط، يتبع الأسطول.';
  @override
  String level({required Object name}) => 'مستوى العزل للحساب ${name}';
  @override
  String followsFleet({required Object mode}) => 'الأسطول (${mode})';
  @override
  String get refused => 'لا يشغّل strict أي مشغّل لهذا الحساب، لذا تنتظر مهامه.';
  @override
  String get trust => 'اختيار `shared` أو `none` يعني أنك تثق بكل ما يشغّله هذا الحساب.';
}

// Path: isolation.runners
class _Translations$isolation$runners$ar extends Translations$isolation$runners$en {
  _Translations$isolation$runners$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'تتشارك المهام كل VM من macOS في وضع strict كمستخدمين ضيوف منفصلين بدون sudo، ولا توجد حدود VM بينها. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
  @override
  String heldByAccounts({required Object names}) =>
      'مثبّت على 1: لا يمكن لـ ${names} مشاركة VM في وضع strict، لذلك تنفّذ كل VM وكل حاوية مهمة واحدة.';
  @override
  String get heldWithoutMacVm =>
      'مثبّت على 1: لا يشارك وضع strict إلا أجهزة VM من macOS. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
}

// Path: isolation.profile
class _Translations$isolation$profile$ar extends Translations$isolation$profile$en {
  _Translations$isolation$profile$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle =>
      'تختار المهمة واحدًا باستخدام `profile:`، وتضيف المضيفين باستخدام `network:` والمسارات باستخدام `allow_read:`.';
  @override
  String get stillReadable => 'يظل بالإمكان قراءة مجلد التشغيل نفسه وأدواته وما يسميه `allow_read:`.';
  @override
  String get sharedTemp => 'يفتح هذا الملف الشخصي المجلد المؤقت الذي تتشاركه تطبيقاتك: استخدمه للشيفرة التي تثق بها.';
}

// Path: isolation.cache
class _Translations$isolation$cache$ar extends Translations$isolation$cache$en {
  _Translations$isolation$cache$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get text =>
      'فقط للمشاريع التي تُفعّل `share_cache`. لا تُركّبه مثيلات strict، أما مثيلات shared فتحصل على نسخة خاصة مُهيأة للقراءة فقط.';
}

// Path: isolation.engine
class _Translations$isolation$engine$ar extends Translations$isolation$engine$en {
  _Translations$isolation$engine$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'نسخ الأمر';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$ar extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'العزل بصفتك المستخدم نفسه';
  @override
  String get allow => 'السماح بالمهام المعزولة بصفتك';
  @override
  String get keys => '`isolation: shared` مع `runtime: sandboxed`';
  @override
  String get text =>
      'متوقف إلى أن يشغّله مسؤول، لأن مهمة كهذه تستطيع قراءة متغيرات برامجك الأخرى. تغييره يطلب اسم مسؤول وكلمة مروره. ما دام متوقفًا تُرفض هذه المهام، و`isolation: strict` يشغّلها كمستخدم معزول.';
}

// Path: isolation.users
class _Translations$isolation$users$ar extends Translations$isolation$users$en {
  _Translations$isolation$users$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'مستخدمو صندوق الحماية';
  @override
  String get text =>
      'تعمل المهام ذات `isolation: strict` و`runtime: sandboxed` باسم أحد مستخدمي macOS هؤلاء، لا باسمك، فلا يمكنها قراءة عملياتك.';
  @override
  String get status => 'الحالة';
  @override
  String get installed => 'مثبّت';
  @override
  String get notInstalled => 'غير مثبّتة';
  @override
  String get needsAttention => 'يحتاج إلى انتباه';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'مشغول';
  @override
  String get idle => 'خامل';
  @override
  String get ready => 'مستخدمو صندوق الحماية مثبّتون.';
  @override
  String get checking => 'جارٍ التحقق من مستخدمي صندوق الحماية…';
  @override
  String get missingBanner =>
      'مستخدمو صندوق الحماية غير مثبّتين. تُرفض المهام الصارمة في صندوق الحماية إلى أن يتم تثبيتهم.';
  @override
  String get brokenBanner => 'مستخدمو صندوق الحماية غير جاهزين. قد تُرفض المهام الصارمة في صندوق الحماية.';
  @override
  String get installCommand => 'ثبّت مستخدمي صندوق الحماية وأدواتهم في الطرفية (أمر واحد):';
  @override
  String get repairCommand => 'أصلحها في الطرفية (أمر واحد):';
}

// Path: isolation.host
class _Translations$isolation$host$ar extends Translations$isolation$host$en {
  _Translations$isolation$host$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Host (هذا الـ Mac)';
  @override
  String get unisolated => 'غير معزول';
  @override
  String get blocksSimulator => 'محاكي iOS';
}

// Path: menu.app
class _Translations$menu$app$ar extends Translations$menu$app$en {
  _Translations$menu$app$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'حول kinhin';
  @override
  String get hide => 'إخفاء kinhin';
  @override
  String get hideOthers => 'إخفاء الآخرين';
  @override
  String get showAll => 'إظهار الكل';
  @override
  String get quit => 'إنهاء kinhin';
}

// Path: menu.edit
class _Translations$menu$edit$ar extends Translations$menu$edit$en {
  _Translations$menu$edit$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'تحرير';
  @override
  String get undo => 'تراجع';
  @override
  String get redo => 'إعادة';
  @override
  String get cut => 'قص';
  @override
  String get copy => 'نسخ';
  @override
  String get paste => 'لصق';
  @override
  String get selectAll => 'تحديد الكل';
}

// Path: menu.window
class _Translations$menu$window$ar extends Translations$menu$window$en {
  _Translations$menu$window$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'نافذة';
  @override
  String get minimize => 'تصغير';
  @override
  String get close => 'إغلاق';
}

// Path: menu.help
class _Translations$menu$help$ar extends Translations$menu$help$en {
  _Translations$menu$help$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'مساعدة';
}

// Path: pipeline.states
class _Translations$pipeline$states$ar extends Translations$pipeline$states$en {
  _Translations$pipeline$states$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'قيد التشغيل';
  @override
  String get cancelled => 'أُلغي';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$ar extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'في config.yaml مشكلة — ${reason}. أصلحها عبر تحرير YAML…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$ar extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'أكبر عدد من VMs في وقت واحد';
  @override
  String get minRunners => 'أقل عدد مُبقى جاهزًا';
  @override
  String get runnersPerVm => 'المهام لكل VM';
  @override
  String get autoResume => 'الاستئناف من تلقاء نفسه عندما يصبح الطابور فارغًا';
  @override
  String get ephemeral => 'VM جديدة لكل مهمة (موصى به)';
  @override
  String get cpuCores => 'أنوية CPU';
  @override
  String get memory => 'الذاكرة (GB)';
  @override
  String get sharesMacOs =>
      'تتشارك المهام كل VM من macOS في وضع strict كمستخدمين ضيوف منفصلين بدون sudo، ولا توجد حدود VM بينها. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
  @override
  String heldByAccounts({required Object names}) =>
      'مثبّت على 1: لا يمكن لـ ${names} مشاركة VM في وضع strict، لذلك تنفّذ كل VM وكل حاوية مهمة واحدة.';
  @override
  String get noMacOsVm =>
      'مثبّت على 1: لا يشارك وضع strict إلا أجهزة VM من macOS. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$ar extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'VMs جاهزة';
  @override
  String get defaultPoolHint => 'يستخدمه المجمّع الافتراضي';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$ar extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} تغييرات غير مطبّقة — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
    many: '${n} تغييرًا غير مطبّق — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
    one: 'تغيير واحد غير مطبّق — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
    other: '${n} تغيير غير مطبّق — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
    two: 'تغييران غير مطبّقين — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
    zero: '${n} تغيير غير مطبّق — يعيد «تطبيق» تشغيل الأسطول عند الحاجة.',
  );
  @override
  String get applied => 'تم التطبيق ✓';
  @override
  String notApplied({required Object reason}) => 'لم يُطبَّق — ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$ar extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'التقسيم بين بيئات التشغيل';
  @override
  String lockHint({required Object name}) => 'اقفل حصة ${name} حتى تتركها المنزلقات الأخرى كما هي';
  @override
  String unlockHint({required Object name}) => 'فتح قفل ${name}';
  @override
  String lockShare({required Object name}) => 'قفل حصة ${name}';
  @override
  String unlockShare({required Object name}) => 'فتح قفل حصة ${name}';
  @override
  String share({required Object name}) => 'حصة الميزانية ${name}';
  @override
  String percent({required Object name}) => 'النسبة المئوية للميزانية ${name}';
  @override
  String summary({required Object parts}) => 'توزيع السعة: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'الحد الأقصى ${limit} — ${name} مقفل.';
  @override
  String cappedMany({required Object limit, required Object names}) => 'الحد الأقصى ${limit} — ${names} مقفلة.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$ar extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'افتراضي';
  @override
  String enable({required Object name}) => 'تفعيل مجمّع ${name}';
  @override
  String get staysOn => 'تبقى بيئة التشغيل الافتراضية، أو بيئة تشغيل يستخدمها مسار، مفعّلة.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$ar extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'مثبّت ✓';
  @override
  String get serviceStopped => 'مثبّت، لكن خدمته لا تعمل';
  @override
  String get notInstalled => 'غير مثبّت';
  @override
  String missingPath({required Object path}) => 'غير مثبّت — tart_path: ${path} غير موجود';
  @override
  String unsupported({required Object reason}) => 'غير مدعوم — ${reason}';
  @override
  String get install => 'تثبيت…';
  @override
  String get startService => 'بدء الخدمة';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$ar extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'الصورة الأساسية';
  @override
  String get needsTart => 'يحتاج tart أولًا';
  @override
  String get ready => 'جاهز ✓';
  @override
  String get notPrepared => 'لم يُجهَّز بعد';
  @override
  String get prepare => 'تجهيز الصورة';
  @override
  String get rebuild => 'إعادة بناء الصورة…';
  @override
  String get build => 'بناء الصورة…';
  @override
  String cost({required Object gb, required Object time}) =>
      'يُنزّل تجهيز صورة macOS ويخزّن حوالي ${gb} GB ويستغرق نحو ${time}، مرة واحدة. يمكنك بدء الأسطول أثناء ذلك: يستمر في الخلفية وتبدأ مهام macOS عند انتهائه. بيئات Linux أصغر بكثير.';
  @override
  String get other => 'أخرى…';
  @override
  String usual({required Object title}) => '${title} (افتراضي)';
  @override
  String get custom => 'صورة أساسية مخصصة';
  @override
  String get customHint => 'مثال: debian:12 أو ghcr.io/org/image:tag';
  @override
  String get pin => 'تثبيت…';
  @override
  String get resolving => 'جارٍ الحل…';
  @override
  String get pinHelp => 'اسأل السجل عن الـ digest الذي يقدّمه وخزّن المرجع المثبّت، ليستخدم كل bake البتات نفسها';
  @override
  String get saved => 'تم حفظ الصورة الأساسية. أعد بناء الصورة ليسري التغيير.';
  @override
  String savedNamed({required Object name}) => 'تم حفظ الصورة الأساسية. أعد بناء \'${name}\' ليسري التغيير.';
  @override
  String get costTime => 'من 20 إلى 60 دقيقة';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$ar extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'إعادة بناء صورة المشغّل؟';
  @override
  String get tartMessage =>
      'يستبدل هذا الصورة الحالية بصورة مخبوزة حديثًا من الصورة الأساسية المحددة ويستغرق وقتًا. تستمر VMs العاملة في العمل؛ وتستخدم الجديدة الصورة المعاد بناؤها.';
  @override
  String namedTitle({required Object name}) => 'إعادة بناء الصورة “${name}”؟';
  @override
  String get namedMessage => 'يستبدل هذا الصورة الحالية بصورة مخبوزة حديثًا من صورتها الأساسية ويستغرق وقتًا.';
  @override
  String get confirm => 'إعادة البناء';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$ar extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المزيد من الصور';
  @override
  String get labels => 'شغّل المهام ذات الوسوم';
  @override
  String get labelsHint => 'مثال: xcode';
  @override
  String get prepare => 'تجهيز';
  @override
  String get rebuild => 'إعادة البناء…';
  @override
  String get newName => 'اسم الصورة الجديدة';
  @override
  String get add => 'إضافة صورة';
  @override
  String removed({required Object name}) =>
      'تمت إزالة \'${name}\' من الإعدادات. لا يزال VM المُجهَّز الخاص به على القرص (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$ar extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get labelWarning =>
      'وسوم أسطولك تتضمن “macos”، لذا سترسل مهام macOS إلى هذا الـ VM بنظام Linux. في config.yaml، أزل “macos” من labels (وأضف “linux” إذا طلبته المهام).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$ar extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'البنية';
  @override
  String get native => 'arm64 (أصلي)';
  @override
  String get emulated => 'amd64 (محاكاة)';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$ar extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المجموعات';
  @override
  String get none => 'لا توجد مجمّعات مسمّاة — تعمل كل مهمة حاويات في المجمّع الواحد الذي يصفه container:.';
  @override
  String get add => 'إضافة مجمّع حاويات…';
  @override
  String get edit => 'تعديل…';
  @override
  String editNamed({required Object name}) => 'تعديل مجمّع الحاويات ${name}';
  @override
  String removeNamed({required Object name}) => 'إزالة مجمّع الحاويات ${name}';
  @override
  String get off => 'متوقف';
  @override
  String get kDefault => 'الافتراضي';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
  @override
  String max({required Object n}) => '${n} كحد أقصى في وقت واحد';
  @override
  String minIdle({required Object n}) => 'الحد الأدنى للخامل ${n}';
  @override
  String get dockerOn => 'Docker مفعّل';
  @override
  String get dockerOff => 'Docker معطّل';
  @override
  String get takesUnmatched => 'يستقبل المهام غير المطابقة';
  @override
  String get takesUnmatchedFewest => 'يستقبل المهام غير المطابقة (أقل عدد من التسميات)';
  @override
  String image({required Object name}) => 'الصورة: ${name}';
  @override
  String get takesNone => 'لا يستقبل مهام، وتنتهي عمّاله تدريجيًا.';
  @override
  String get takesNoneMarked => 'لا يستقبل مهام، وتعود علامة «افتراضي» للتطبيق عند عودته.';
  @override
  String buildIt({required Object name}) =>
      'لم تُبنَ بعد، لذا تنتظر مهامه. ابنِها: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'إزالة مجمّع الحاويات “${name}”؟';
  @override
  String get removeMessage =>
      'يتوقف kinhin عن تشغيل مشغّلات لهذا المجمّع، وتنتظر المهام التي تطلب وسومه. تبقى صورته على القرص.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$ar extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'إضافة مجمّع حاويات';
  @override
  String get editTitle => 'تعديل مجمّع حاويات';
  @override
  String get firstPool =>
      'تحل المجمّعات المسمّاة محل مجمّع الحاويات الواحد: تصبح المفاتيح تحت container: هي القيم الافتراضية لكل مجمّع، وتذهب المهمة التي لا يطالب بها أي مجمّع عبر تسمياته إلى المجمّع الافتراضي — المجمّع المُعلَّم «افتراضي» والمفعّل والقادر على تشغيل المهمة (تطابق بنيته x64 أو arm64 وتسميات الأدوات المطلوبة) — وإلا إلى المجمّع المفعّل ذي أقل عدد من التسميات القادر على تشغيلها.';
  @override
  String get name => 'الاسم';
  @override
  String get nameHint => 'مثلًا big';
  @override
  String get labelsHint => 'مثلًا linux, big';
  @override
  String inherits({required Object value}) => 'يرث ${value}';
  @override
  String get noLimit => 'بلا حد';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'الافتراضي (مفعّل)';
  @override
  String get dockerDefaultOff => 'الافتراضي (معطّل)';
  @override
  String get on => 'مفعّل';
  @override
  String get off => 'متوقف';
  @override
  String get takesUnclaimed => 'يستقبل المهام التي لا يطالب بها أي مجمّع عبر تسمياته';
  @override
  String get defaultHelp =>
      'أحد المجمّعات هو الافتراضي: يستقبل مهام الحاويات التي لا يطالب بها أي مجمّع عبر تسمياته والتي يمكنه تشغيلها — تطابق بنية المهمة (x64 أو arm64) وتسميات الأدوات التي تطلبها — والنسخ التي لا يُعرف مجمّعها. تعليم هذا المجمّع يزيل علامة مجمّع آخر. إذا كان المجمّع المُعلَّم متوقفًا أو لا يستطيع تشغيل مهمة، يتولاها المجمّع المفعّل ذو أقل عدد من التسميات القادر على تشغيلها؛ وبدون علامة، يكون ذلك المجمّع هو الافتراضي.';
  @override
  String get image => 'الصورة';
  @override
  String get baseImage => 'الصورة الأساسية';
  @override
  String get help =>
      'اترك الحقل فارغًا لاستخدام قيمة القسم container:. تأخذ خيارات التشغيل وسيطة واحدة في كل سطر. تحمل مشغّلات المجمّع أيضًا الوسم kinhin-container-<name>؛ ابنِ صورته باستخدام kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$ar problem =
      _Translations$runtimesPage$poolSheet$problem$ar._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$ar extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المسارات';
  @override
  String get add => 'إضافة مسار…';
  @override
  String get none => 'لا توجد مسارات — تستخدم كل مهمة المجمّع الافتراضي.';
  @override
  String removeNamed({required Object pattern}) => 'إزالة المسار ${pattern}';
  @override
  String get defaultHelp => 'يُبقي المجمّع الافتراضي أيضًا على الحصة التي تتركها المجمّعات الأخرى.';
  @override
  String unmatched({required Object name}) => 'المهام غير المطابقة ← ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$ar extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  أو  acme/api@Workflow Name';
  @override
  String get runtime => 'بيئة التشغيل';
  @override
  String get consentMac => 'Host فقط: شغّل شيفرة هذا المستودع مباشرة على Mac الخاص بي، دون عزل';
  @override
  late final _Translations$runtimesPage$addRoute$problem$ar problem = _Translations$runtimesPage$addRoute$problem$ar._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$ar extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'تحرير config.yaml';
  @override
  String get openFailed => 'تعذّر فتح config.yaml';
  @override
  String get editor => 'محرر config.yaml';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$ar extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'تثبيت ${tool}؟';
  @override
  String get withHomebrew =>
      'سيشغّل kinhin هذا عبر Homebrew. قد يستغرق عدة دقائق، وبعض المثبّتات تطلب كلمة مرورك أو تحتاج إلى تشغيل أول بعد ذلك.';
  @override
  String get copyCommand => 'نسخ الأمر';
  @override
  String get copied => 'تم النسخ';
  @override
  String get install => 'تثبيت';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$ar extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew غير مثبّت';
  @override
  String message({required Object tool}) =>
      'يثبّت kinhin ‏${tool} عبر Homebrew. ثبّت Homebrew أولًا، أو نزّل ${tool} بنفسك.';
  @override
  String download({required Object tool}) => 'تنزيل ${tool}';
  @override
  String get get => 'احصل على Homebrew';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$ar extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'إعداد مهام Linux…';
  @override
  String get title => 'اختر بيئة تشغيل Linux';
  @override
  String get tart => 'Tart (VM بنظام Linux)';
  @override
  String get containerSummary =>
      'عزل بمستوى VM، بدون daemon، كثافة عالية، 8 GB لكل instance — صورة مبنية على Debian/Ubuntu فقط، بدون amd64، تجريبي.';
  @override
  String get dockerSummary =>
      'أعلى كثافة إذا كان مزوّد Docker يعمل بالفعل؛ amd64 عبر المحاكاة مع تحفظات JIT/Go/Java/.NET؛ نواة مشتركة.';
  @override
  String get tartSummary =>
      'تحكم كامل: توزيعتك ووحدات النواة وsudo طويل؛ أقل كثافة، 50 GB لكل instance، يحتاج إلى ISO أو صورة منشورة.';
  @override
  String get containerNeeds => 'أداة container من Apple (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop أو OrbStack أو colima';
  @override
  String get tartNeeds => 'tart (لـ VMs بنظام macOS أيضًا)';
  @override
  String get useIt => 'استخدمه';
}

// Path: settings.language
class _Translations$settings$language$ar extends Translations$settings$language$en {
  _Translations$settings$language$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'اللغة';
}

// Path: settings.launch
class _Translations$settings$launch$ar extends Translations$settings$launch$en {
  _Translations$settings$launch$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'تشغيل';
  @override
  String get show => 'العرض عند التشغيل';
  @override
  String get shows => 'ما يعرضه kinhin عند التشغيل';
  @override
  late final _Translations$settings$launch$modes$ar modes = _Translations$settings$launch$modes$ar._(_root);
  @override
  late final _Translations$settings$launch$effects$ar effects = _Translations$settings$launch$effects$ar._(_root);
  @override
  String get noMenuBar => 'سطح المكتب هذا لا يعرض عناصر في شريط القوائم. في GNOME يضيفها ملحق AppIndicator.';
  @override
  String get atLogin => 'تشغيل kinhin عند تسجيل الدخول';
  @override
  String get notInstalled => 'ينطبق على تطبيق kinhin.app المثبّت.';
  @override
  String get startFleet => 'بدء الأسطول عند تسجيل الدخول';
  @override
  late final _Translations$settings$launch$loginFailed$ar loginFailed = _Translations$settings$launch$loginFailed$ar._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$ar extends Translations$settings$updates$en {
  _Translations$settings$updates$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'التحديثات';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — آخر فحص ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — جارٍ الفحص…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} محدّث';
  @override
  String upToDateSince({required Object current, required Object when}) => 'kinhin ${current} محدّث — آخر فحص ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'يتوفر تحديث — kinhin ${version} (لديك ${current}).';
  @override
  String failed({required Object reason}) => 'فشل التحقق من التحديثات: ${reason}';
  @override
  String get check => 'التحقق من وجود تحديثات…';
  @override
  String get install => 'تثبيت التحديث…';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$ar extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'أداة سطر الأوامر';
  @override
  String get subtitle => 'استخدم `kinhin` في الطرفية.';
  @override
  String get installed => 'مثبّت';
  @override
  String get otherCopy => 'يشير إلى نسخة أخرى من kinhin';
  @override
  String get foreign => 'يوجد kinhin آخر مثبّت بالفعل';
  @override
  String get notInstalled => 'غير مثبّتة';
  @override
  String foreignFrom({required Object path, required Object source}) =>
      '${path} (${source}). يترك kinhin الملف كما هو.';
  @override
  String foreignAt({required Object path}) => '${path}. يترك kinhin الملف كما هو.';
  @override
  String linksInto({required Object folder}) => 'يربط الأمر في ${folder}.';
  @override
  String get noFolder => 'لا يوجد مجلد قابل للكتابة: ‎/opt/homebrew/bin أو ‎/usr/local/bin أو ‎~/.local/bin.';
  @override
  String get notBundled => 'متاح في تطبيق kinhin.app المثبّت.';
  @override
  String get needsMove => 'انقل kinhin إلى مجلد التطبيقات أولاً.';
  @override
  String get install => 'تثبيت أداة سطر الأوامر';
  @override
  String get useThisCopy => 'استخدام هذه النسخة';
  @override
  String get pathHint => 'إذا لم يعثر الطرفية على kinhin، فأضف ~/.local/bin إلى PATH.';
}

// Path: settings.files
class _Translations$settings$files$ar extends Translations$settings$files$en {
  _Translations$settings$files$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الملفات';
  @override
  String get openConfig => 'فتح ملف الإعدادات';
  @override
  String get openLogs => 'فتح مجلد السجلات';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$ar extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'القياس عن بُعد';
  @override
  String get send => 'إرسال القياس عن بُعد';
  @override
  String on({required Object signals}) => 'القياس عن بُعد قيد التشغيل ويُصدِّر: ${signals}.';
  @override
  String get notRunning =>
      'القياس عن بُعد مفعّل في config.yaml لكنه لا يعمل. قد يكون OTEL_SDK_DISABLED مضبوطًا، أو تعذّر بدء المُصدِّرات؛ راجع السجلات.';
  @override
  String get waiting => 'القياس عن بُعد مفعّل في config.yaml ويبدأ مع الأسطول.';
  @override
  String get off => 'القياس عن بُعد متوقف.';
  @override
  String unreachable({required Object reason}) => 'تعذّرت قراءة حالة القياس عن بُعد من daemon: ${reason}';
  @override
  String get exportedBy => 'يُصدَّر بواسطة daemon.';
  @override
  String get prometheusAddress => 'عنوان Prometheus';
  @override
  String get noProblems => 'لم تُبلَّغ أي مشكلات في التصدير.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'مشكلة في التصدير ${when} (${count} حتى الآن): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'آخر مشكلة في التصدير ${when} (${count} حتى الآن): ${message}';
  @override
  String get turnedOn => 'تم تشغيل القياس عن بُعد في config.yaml.';
  @override
  String get turnedOff => 'تم إيقاف القياس عن بُعد في config.yaml.';
  @override
  String get addressSaved => 'تم حفظ عنوان Prometheus في config.yaml.';
  @override
  String get addressRemoved => 'تمت إزالة نقطة Prometheus من config.yaml.';
  @override
  String get hint =>
      'يُحدَّد عنوان المُجمِّع والإشارات وبقية الإعدادات في config.yaml. ضع بيانات اعتماد المُجمِّع في متغير البيئة OTEL_EXPORTER_OTLP_HEADERS ولا تضعها في الملف أبدًا.';
}

// Path: settings.webhook
class _Translations$settings$webhook$ar extends Translations$settings$webhook$en {
  _Translations$settings$webhook$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'الاسم';
  @override
  String get defaultSeverity => 'الافتراضي';
}

// Path: settings.daemon
class _Translations$settings$daemon$ar extends Translations$settings$daemon$en {
  _Translations$settings$daemon$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'وضع Daemon';
  @override
  String get subtitleMac => 'يعمل الأسطول في LaunchAgent في الخلفية يستمر بعد إنهاء kinhin.';
  @override
  String get installed => 'مثبّت';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get serving => 'خدمة الأسطول';
  @override
  String get notServing => 'لا يخدم';
  @override
  String get restart => 'إعادة تشغيل الخدمة';
  @override
  String get install => 'تثبيت daemon…';
  @override
  String get uninstall => 'إلغاء تثبيت daemon…';
  @override
  String get restarting => 'جارٍ إعادة تشغيل الخدمة…';
  @override
  String get installing => 'جارٍ تثبيت daemon…';
  @override
  String get uninstalling => 'جارٍ إلغاء تثبيت daemon…';
  @override
  String get uninstallHint =>
      'يؤدي إلغاء التثبيت إلى إيقاف الأسطول. سيثبّت kinhin الـ daemon مجددًا عند فتحه في المرة القادمة.';
  @override
  String get confirmTitle => 'إلغاء تثبيت الـ daemon؟';
  @override
  String get confirmMessage =>
      'يتوقف الأسطول وتُحذف أجهزته الافتراضية وتُلغى المهام الجارية. سيثبّت kinhin الـ daemon مجددًا عند فتحه في المرة القادمة.';
  @override
  String get confirm => 'إلغاء التثبيت';
  @override
  String get binaryMissing =>
      'تم تثبيت LaunchAgent لـ daemon لكن ملفه التنفيذي مفقود — شغّل `kinhin daemon uninstall` لإزالته';
  @override
  String mismatch({required Object daemon, required Object app}) =>
      'تعمل خدمة الخلفية بالإصدار ${daemon}، وهذا التطبيق بالإصدار ${app}.';
  @override
  String olderBuild({required Object app}) => 'تعمل خدمة الخلفية بإصدار أقدم من هذا التطبيق (${app}).';
  @override
  String get useThisCopy => 'استخدام نسخة هذا التطبيق';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$ar extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get users => 'مستخدمو صندوق الحماية';
  @override
  String get ready => 'مثبّت';
  @override
  String get notInstalled => 'غير مثبّتة';
  @override
  String get needsAttention => 'يحتاج إلى انتباه';
  @override
  String get missing => 'مستخدمو صندوق الحماية غير مثبّتين. تُرفض المهام الصارمة في صندوق الحماية إلى أن يتم تثبيتهم.';
  @override
  String get broken => 'مستخدمو صندوق الحماية غير جاهزين. قد تُرفض المهام الصارمة في صندوق الحماية.';
  @override
  String get installWith => 'ثبّت مستخدمي صندوق الحماية وأدواتهم في الطرفية (أمر واحد):';
  @override
  String get repairWith => 'أصلحها في الطرفية (أمر واحد):';
  @override
  String get copyCommand => 'نسخ الأمر';
}

// Path: settings.reset
class _Translations$settings$reset$ar extends Translations$settings$reset$en {
  _Translations$settings$reset$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إعادة الضبط';
  @override
  String get action => 'إعادة ضبط kinhin…';
  @override
  String get preparing => 'جارٍ تجهيز إعادة الضبط…';
  @override
  String get scopeTitle => 'إعادة ضبط kinhin';
  @override
  String get scopeMessage => 'اختر ما تريد محوه. تعرض الشاشة التالية بالضبط ما سيُحذف — لا يمكن التراجع عن هذا.';
  @override
  String get next => 'متابعة';
  @override
  String planTitle({required Object scope}) => 'إعادة ضبط kinhin — ${scope}؟';
  @override
  String get wordTitle => 'اكتب reset للتأكيد';
  @override
  String get wordMessage => 'سيحذف kinhin كل ما هو مدرج أعلاه نهائيًا. لا تراجع ولا يُحتفظ بشيء.';
  @override
  String wordHint({required Object word}) => 'اكتب ${word}';
  @override
  String get erase => 'محو';
  @override
  late final _Translations$settings$reset$scopes$ar scopes = _Translations$settings$reset$scopes$ar._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$ar extends Translations$settings$feedback$en {
  _Translations$settings$feedback$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ملاحظات';
}

// Path: settings.support
class _Translations$settings$support$ar extends Translations$settings$support$en {
  _Translations$settings$support$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ادعم kinhin';
  @override
  String get open => 'ادعم kinhin…';
  @override
  String get message => 'kinhin مجاني ويطوّره مطوّر واحد. التبرعات والرعاة تُبقيه مستمرًا.';
  @override
  String get wantLogo => 'تريد شعارك هنا؟';
  @override
  String get becomeSponsor => 'كن راعيًا';
}

// Path: setup.steps
class _Translations$setup$steps$ar extends Translations$setup$steps$en {
  _Translations$setup$steps$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'اربط الشيفرة';
  @override
  late final _Translations$setup$steps$machine$ar machine = _Translations$setup$steps$machine$ar._(_root);
  @override
  String get review => 'مراجعة وبدء';
}

// Path: setup.buttons
class _Translations$setup$buttons$ar extends Translations$setup$buttons$en {
  _Translations$setup$buttons$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'تخطي الآن';
  @override
  String get openConfig => 'فتح config.yaml';
  @override
  String get next => 'متابعة';
  @override
  String get start => 'بدء الأسطول';
}

// Path: setup.blockers
class _Translations$setup$blockers$ar extends Translations$setup$blockers$en {
  _Translations$setup$blockers$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) => 'اتصل بـ ${forges} واختر مستودعًا أو مشروعًا أو مجموعة (الخطوة 1).';
  @override
  String get runtime =>
      'أعدّ شيئًا لتشغيل المهام عليه (الخطوة 2): بيئة Linux (Docker أو حاوية Apple)، أو tart لمهام macOS.';
  @override
  String label({required Object reasons}) => 'لا يمكن المتابعة بعد: ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$ar extends Translations$setup$mac$en {
  _Translations$setup$mac$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'مهام macOS (اختياري)';
  @override
  String get subtitle =>
      'شغّل سير عمل macOS في آلات افتراضية مؤقتة تعمل بـ tart. تخطَّ هذا إذا كنت تحتاج إلى مهام Linux فقط.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'الصورة الأساسية';
  @override
  String get prepare => 'تجهيز الصورة';
  @override
  String get rebuild => 'إعادة بناء الصورة…';
  @override
  String get needsTart => 'يحتاج tart أولًا';
  @override
  String imageReady({required Object image}) => '${image} جاهزة ✓';
  @override
  String imageMissing({required Object image}) => '${image} لم تُجهَّز بعد — يستغرق وقتًا، مرة واحدة';
  @override
  String get imageBuilding => 'جارٍ تجهيز صورة المشغّل — يستغرق وقتًا…';
  @override
  String cost({required Object gb, required Object time}) =>
      'يُنزّل تجهيز صورة macOS ويخزّن حوالي ${gb} GB ويستغرق نحو ${time}، مرة واحدة. يمكنك بدء الأسطول أثناء ذلك: يستمر في الخلفية وتبدأ مهام macOS عند انتهائه. بيئات Linux أصغر بكثير.';
  @override
  String get imagesHint =>
      'صور إضافية مُجهَّزة، مثل صورة على قاعدة Xcode أو قاعدة Linux. لكل منها قاعدتها الخاصة وتُعاد بناؤها بشكل منفصل. الصورة التي يحتوي اسمها على Linux تزيل تلقائيًا وسم `macos` من الأسطول.';
  @override
  String get servesLinux =>
      'يخدم tart مهام Linux — تُختار صورته الأساسية ضمن مهام Linux أدناه. أضف صورة macOS ضمن المزيد من الصور ليبقى لمهام macOS مكان تعمل فيه.';
  @override
  String get costTime => 'من 20 إلى 60 دقيقة';
  @override
  String get rebuildTitle => 'إعادة بناء صورة المشغّل؟';
  @override
  String get rebuildMessage =>
      'يستبدل هذا الصورة الحالية بصورة مخبوزة حديثًا من الصورة الأساسية المحددة ويستغرق وقتًا. تستمر VMs العاملة في العمل؛ وتستخدم الجديدة الصورة المعاد بناؤها.';
  @override
  String get rebuildConfirm => 'إعادة البناء';
}

// Path: setup.linux
class _Translations$setup$linux$ar extends Translations$setup$linux$en {
  _Translations$setup$linux$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'مهام Linux (اختياري)';
  @override
  late final _Translations$setup$linux$subtitle$ar subtitle = _Translations$setup$linux$subtitle$ar._(_root);
  @override
  String get setUp => 'إعداد مهام Linux…';
  @override
  String get appleContainer => 'حاوية Apple';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (VM بنظام Linux)';
  @override
  String get buildImage => 'بناء الصورة…';
  @override
  String get macosLabel =>
      'وسوم أسطولك تتضمن “macos”، لذا سترسل مهام macOS إلى هذا الـ VM بنظام Linux. في config.yaml، أزل “macos” من labels (وأضف “linux” إذا طلبته المهام).';
  @override
  String get tartImage => 'تم حفظ الصورة الأساسية. أعد بناء الصورة ليسري التغيير.';
  @override
  late final _Translations$setup$linux$switchedOn$ar switchedOn = _Translations$setup$linux$switchedOn$ar._(_root);
  @override
  String get chooseTitle => 'اختر بيئة تشغيل Linux';
  @override
  late final _Translations$setup$linux$summaries$ar summaries = _Translations$setup$linux$summaries$ar._(_root);
  @override
  late final _Translations$setup$linux$needs$ar needs = _Translations$setup$linux$needs$ar._(_root);
  @override
  String get use => 'استخدمه';
  @override
  String get installAndUse => 'ثبّت واستخدمه';
  @override
  String get startAndUse => 'ابدأ الخدمة واستخدمها';
  @override
  String get unavailable => 'يحتاج tart أولًا';
}

// Path: setup.tools
class _Translations$setup$tools$ar extends Translations$setup$tools$en {
  _Translations$setup$tools$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'مثبّت ✓';
  @override
  String get missing => 'غير مثبّت';
  @override
  String get stopped => 'مثبّت، لكن خدمته لا تعمل';
  @override
  String unsupported({required Object reason}) => 'غير مدعوم — ${reason}';
  @override
  String get install => 'تثبيت…';
  @override
  String get startService => 'بدء الخدمة';
}

// Path: setup.install
class _Translations$setup$install$ar extends Translations$setup$install$en {
  _Translations$setup$install$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'تثبيت ${tool}؟';
  @override
  String get hint =>
      'سيشغّل kinhin هذا عبر Homebrew. قد يستغرق عدة دقائق، وبعض المثبّتات تطلب كلمة مرورك أو تحتاج إلى تشغيل أول بعد ذلك.';
  @override
  String get confirm => 'تثبيت';
  @override
  String get copy => 'نسخ الأمر';
  @override
  String get copied => 'تم النسخ';
  @override
  String download({required Object tool}) => 'تنزيل ${tool}';
  @override
  String get brewTitle => 'Homebrew غير مثبّت';
  @override
  String brewHint({required Object tool}) =>
      'يثبّت kinhin ‏${tool} عبر Homebrew. ثبّت Homebrew أولًا، أو نزّل ${tool} بنفسك.';
  @override
  String get getBrew => 'احصل على Homebrew';
}

// Path: setup.review
class _Translations$setup$review$ar extends Translations$setup$review$en {
  _Translations$setup$review$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'يخدم:';
  @override
  String get servingNothing => 'يخدم:  — لم يُختر بعد';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}، الحساب ${name}';
  @override
  String runsOn({required Object runtimes}) => 'يعمل على:  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'الصورة:  لا تزال قيد التجهيز (حوالي ${gb} GB). تستمر في الخلفية؛ تبدأ مهام macOS بمجرد انتهائها.';
  @override
  String capacity({required Object shares}) => 'السعة:  ${shares}';
  @override
  String get needed => 'لا يزال مطلوبًا:';
  @override
  String get autostart => 'بدء الأسطول تلقائيًا عند تسجيل الدخول';
  @override
  late final _Translations$setup$review$labels$ar labels = _Translations$setup$review$labels$ar._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$ar extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'مهام macOS (tart)';
  @override
  String both({required Object linux}) => 'مهام macOS (tart) ومهام Linux (${linux})';
  @override
  String linux({required Object linux}) => 'مهام Linux فقط (${linux}) — مهام macOS تحتاج إلى tart غير المُعدّ';
  @override
  String get nothing => 'لا شيء بعد';
}

// Path: setup.tune
class _Translations$setup$tune$ar extends Translations$setup$tune$en {
  _Translations$setup$tune$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'اضبطها (اختياري)';
  @override
  late final _Translations$setup$tune$single$ar single = _Translations$setup$tune$single$ar._(_root);
  @override
  String get toolchains => 'Toolchains';
  @override
  String get intro =>
      'يحتاج كل مستودع إلى toolchains الخاصة به، ولا يُختار شيء في هذا التطبيق. صرّح بها في .kinhin/config.yml في المستودع (أو .kinhin.yml الأقدم؛ يُفعَّل بإدخال projects: مع repo_file: true في config.yaml)، أو اسردها مباشرة ضمن projects[].toolchains في config.yaml.';
  @override
  String get repoTitle => 'في المستودع: .kinhin/config.yml';
  @override
  String get repoNote =>
      'احفظ هذا باسم .kinhin/config.yml في المستودع، ثم فعّله في config.yaml باستخدام المقتطف الثاني.';
  @override
  String get honorTitle => 'في config.yaml: اعتماد ملف المستودع';
  @override
  late final _Translations$setup$tune$honorNote$ar honorNote = _Translations$setup$tune$honorNote$ar._(_root);
  @override
  String get directTitle => 'في config.yaml: toolchains مدرجة مباشرة';
  @override
  String get directNote => 'لا حاجة إلى ملف مستودع. تنطبق هذه الإصدارات على كل مستودع مطابق.';
  @override
  String get none =>
      'المستودعات التي لا تملك أيًّا منهما تحصل على الصورة الأساسية العادية بدون toolchains مخبوزة. ويمكن لمهامها مع ذلك تشغيل `kinhin-toolchain install` لكل مهمة.';
  @override
  String get docs => 'اقرأ الوثائق: toolchains لكل مشروع';
}

// Path: system.failure
class _Translations$system$failure$ar extends Translations$system$failure$en {
  _Translations$system$failure$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'واجه kinhin مشكلة';
  @override
  String message({required Object reason}) =>
      'تعطّل kinhin بشكل غير متوقع:\n\n${reason}\n\nالسجلات: ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$ar extends Translations$tasks$empty$en {
  _Translations$tasks$empty$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'لا توجد مهام بعد';
  @override
  String get text =>
      'جدوِل سكربتًا أو أمرًا. يحصل كل تشغيل على جهاز افتراضي جديد أو بيئة معزولة بمجلد خاص، يُحذف بعده، باستثناء المخرجات التي تحتفظ بها.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$ar extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tasks$gallery$fields$ar fields = _Translations$tasks$gallery$fields$ar._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$ar extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'التشغيل التالي';
  @override
  String get lastDay => 'آخر 24 ساعة';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: 'نجحت ${n} عمليات تشغيل',
    many: 'نجحت ${n} عملية تشغيل',
    one: 'نجح تشغيل واحد',
    other: 'نجحت ${n} عملية تشغيل',
    two: 'نجح تشغيلان',
    zero: 'نجح ${n}',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) => 'فشل ${failed} · فات ${missed}';
  @override
  String get runningNow => 'قيد التشغيل الآن';
  @override
  String tasks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} مهام',
    many: '${n} مهمة',
    one: 'مهمة واحدة',
    other: '${n} مهمة',
    two: 'مهمتان',
    zero: '${n} مهمة',
  );
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} في بيئة معزولة · ${vm} في جهاز افتراضي · ${unisolated} بلا عزل';
  @override
  String docker({required Object n}) => '${n} في Docker';
}

// Path: tasks.list
class _Translations$tasks$list$ar extends Translations$tasks$list$en {
  _Translations$tasks$list$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'كل المهام';
  @override
  String get subtitle => 'تبقى مهام CI في Fleet. هذه عمليات تشغيل تبدأها kinhin بنفسها.';
  @override
  String get task => 'المهمة';
  @override
  String get isolation => 'العزل';
  @override
  String get nextRun => 'التشغيل التالي';
  @override
  String get on => 'مفعّل';
  @override
  String schedule({required Object name}) => 'جدولة ${name}';
  @override
  String unisolated({required Object name}) => '${name} غير معزولة: تعمل باسم مستخدمك بلا صندوق حماية.';
  @override
  String cannotRunMac({required Object name}) =>
      'لا يمكن تشغيل ${name}: على Mac لا يسمح isolation strict باستخدام Docker. اضبط runtime على tart أو container أو sandboxed، أو اضبط isolation على shared، في config.yaml.';
}

// Path: tasks.places
class _Translations$tasks$places$ar extends Translations$tasks$places$en {
  _Translations$tasks$places$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'معزولة';
  @override
  String get sandboxUser => 'مستخدم منفصل';
  @override
  String get sandboxYou => 'صندوق حماية (أنت)';
  @override
  String get unisolated => 'غير معزول';
  @override
  String get unavailable => 'لا يمكن التشغيل';
}

// Path: tasks.states
class _Translations$tasks$states$ar extends Translations$tasks$states$en {
  _Translations$tasks$states$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'لم يعمل بعد';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get succeeded => 'نجحت';
  @override
  String get failed => 'فشل';
  @override
  String get timedOut => 'انتهت المهلة';
  @override
  String get cancelled => 'أُلغي';
  @override
  String get skipped => 'تم التخطي';
  @override
  String get missed => 'فائتة';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$ar extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'الجدولة';
  @override
  String get manual => 'يدوي';
  @override
  String get catchUp => 'فائتة → تشغيل مرة واحدة';
  @override
  String get check => 'فحص';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$ar extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'انتهى بالرمز ${code}';
  @override
  String timedOut({required Object limit}) => 'تجاوز مهلة ${limit} وأوقِف';
  @override
  String get interrupted => 'قُوطع: انتهت العملية التي كانت تشغّله';
  @override
  String get overlapped => 'تم التخطي: تشغيل سابق ما زال جاريًا (concurrency: forbid)';
  @override
  String get queueFull => 'تم التخطي: قائمة انتظار التشغيلات ممتلئة';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
        n,
        few: 'فقدت ${n} عمليات تشغيل مجدولة منذ ${time} بينما لم يكن kinhin قيد التشغيل',
        many: 'فقدت ${n} عملية تشغيل مجدولة منذ ${time} بينما لم يكن kinhin قيد التشغيل',
        one: 'فقدت تشغيلًا مجدولًا واحدًا منذ ${n} بينما لم يكن kinhin قيد التشغيل',
        other: 'فقدت ${n} عملية تشغيل مجدولة منذ ${time} بينما لم يكن kinhin قيد التشغيل',
        two: 'فقدت تشغيلين مجدولين منذ ${n} بينما لم يكن kinhin قيد التشغيل',
        zero: 'فقدت ${n} تشغيل مجدول منذ ${time} بينما لم يكن kinhin قيد التشغيل',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$ar extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'التشغيل يدويًا';
  @override
  String every({required Object time}) => 'كل ${time}';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$ar extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'تخطي التشغيل الجديد';
  @override
  String get queue => 'إدراج التشغيل الجديد في الطابور';
  @override
  String get both => 'تشغيل الاثنين';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$ar extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'تخطيها';
  @override
  String get runOnce => 'التشغيل مرة واحدة عند الاستيقاظ';
}

// Path: tasks.check
class _Translations$tasks$check$ar extends Translations$tasks$check$en {
  _Translations$tasks$check$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'فحص';
  @override
  String get subtitle =>
      'يشغّل المهمة مرة واحدة على المشغّل ويسرد الأدوات التي يجدها. هذا تشغيل حقيقي بلا محاولات إضافية.';
  @override
  String get button => 'فحص';
  @override
  String get running => 'جارٍ الفحص على المشغّل…';
  @override
  String checked({required Object time}) => 'تم الفحص ${time}';
  @override
  String get never =>
      'لم يُفحص بعد. يبدأ الفحص VM المهمة أو حاويتها أو صندوق حمايتها مرة واحدة ويشغّل الأمر كما هو مكتوب.';
  @override
  String get found => 'موجود';
  @override
  String get missing => 'مفقود';
  @override
  String get unknown => 'غير معروف';
  @override
  late final _Translations$tasks$check$summary$ar summary = _Translations$tasks$check$summary$ar._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$ar extends Translations$tasks$history$en {
  _Translations$tasks$history$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'سجل التشغيل';
  @override
  String get subtitle => 'آخر 50 تشغيلًا، مع سجلاتها ومخرجاتها.';
  @override
  String get none => 'لا توجد عمليات تشغيل بعد.';
}

// Path: tasks.log
class _Translations$tasks$log$ar extends Translations$tasks$log$en {
  _Translations$tasks$log$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'السجل';
  @override
  String get finished => 'انتهى';
  @override
  String get none => 'لا مخرجات.';
  @override
  String get newest => 'يعرض المخرجات أحدث 500 سطر.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$ar extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المخرجات';
  @override
  String get subtitle => 'نُسخت قبل حذف مجلد التشغيل.';
}

// Path: tasks.settings
class _Translations$tasks$settings$ar extends Translations$tasks$settings$en {
  _Translations$tasks$settings$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الإعدادات';
  @override
  String get schedule => 'الجدولة';
  @override
  String get command => 'الأمر';
  @override
  String get isolation => 'العزل';
  @override
  String get overlap => 'عند تداخل التشغيل';
  @override
  String get missed => 'عند تفويت التشغيل';
  @override
  String get timeout => 'المهلة';
  @override
  String get network => 'الشبكة';
  @override
  String get noNetwork => 'لا شبكة';
  @override
  String get artifacts => 'الاحتفاظ بالمخرجات';
  @override
  String get environment => 'متغيرات البيئة';
  @override
  String get stored => 'مخزّن';
  @override
  String get missing => 'مفقود';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$ar extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'جهاز Tart افتراضي جديد لكل تشغيل، يُحذف بعده';
  @override
  String get container => 'حاوية Apple جديدة لكل تشغيل، تُحذف بعده';
  @override
  String get docker => 'حاوية Docker جديدة لكل تشغيل، تُحذف بعده · تتشارك نواتها';
  @override
  String sandboxUser({required Object profile}) => 'ملف التعريف: ${profile} · تعمل باسم مستخدم منفصل لصندوق الحماية';
  @override
  String sandboxYou({required Object profile}) => 'ملف التعريف: ${profile} · تعمل باسمك، فيمكنها قراءة عملياتك الأخرى';
}

// Path: tasks.form
class _Translations$tasks$form$ar extends Translations$tasks$form$en {
  _Translations$tasks$form$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'مهمة جديدة';
  @override
  String get add => 'إضافة مهمة';
  @override
  late final _Translations$tasks$form$source$ar source = _Translations$tasks$form$source$ar._(_root);
  @override
  String get task => 'المهمة';
  @override
  String get name => 'الاسم';
  @override
  String get command => 'أمر أو سكربت';
  @override
  String get schedule => 'الجدولة';
  @override
  String get cronExpression => 'تعبير Cron';
  @override
  String get byHand => 'يدويًا';
  @override
  String get timeZone => 'المنطقة الزمنية';
  @override
  String get interval => 'الفترة (مثال: 30m أو 6h)';
  @override
  String next({required Object times}) => 'التالي: ${times}';
  @override
  String get overlap => 'إذا كان التشغيل السابق لا يزال جاريًا';
  @override
  String get overlapSkip => 'تخطي';
  @override
  String get overlapQueue => 'طابور';
  @override
  String get overlapAllow => 'السماح بالتداخل';
  @override
  String get missedMac => 'إذا كان Mac نائمًا في ذلك الوقت';
  @override
  String get timeout => 'المهلة (دقيقة)';
  @override
  String get retries => 'المحاولات الإضافية';
  @override
  String get isolation => 'العزل';
  @override
  String get modeNone => 'بلا';
  @override
  String get noneWarning =>
      'يعمل «بلا» بصلاحيات مستخدمك كاملة. اختر «VM» أو «معزولة» ما لم تحتج هذه المهمة إلى سلسلة مفاتيحك أو ملفاتك.';
  @override
  String get consent => 'أفهم أن هذه المهمة غير معزولة';
  @override
  String get runtime => 'بيئة التشغيل';
  @override
  String get tart => 'Tart VM';
  @override
  String get container => 'حاوية';
  @override
  String get image => 'الصورة (اختياري)';
  @override
  String get vmHelp =>
      'VM جديدة من Tart أو حاوية Apple لكل تشغيل، تُحذف بعد ذلك. يجب أن تكون الصورة من صورة بناها `kinhin image prepare`، وأن تحتوي مسبقًا على الأدوات التي يسردها الفحص.';
  @override
  String get dockerHelp =>
      'حاوية Docker جديدة ومقيّدة لكل تشغيل، تُحذف بعد ذلك. وهي أضعف من VM لأنها تشارك حاوياتك الأخرى نواة Linux واحدة. يجب أن يكون Docker قيد التشغيل، وأن تحتوي الصورة على bash والأدوات التي يسردها الفحص. اترك الصورة فارغة لاستخدام صورة مشغّلات Docker لديك.';
  @override
  String get profile => 'ملف التعريف';
  @override
  String get generic => 'عام';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'مضيفات الشبكة (اختياري)';
  @override
  String get inspect => 'فحص HTTPS';
  @override
  String get inspectHelp =>
      'تفك البيئة المعزولة تشفير HTTPS إلى هذه المضيفات وترفض أي طلب موجّه إلى موقع آخر. البرامج التي تثبّت الشهادات تتوقف عن العمل.';
  @override
  String get inspectNeedsHost => 'فحص HTTPS يحتاج إلى مضيف شبكة.';
  @override
  String get sandboxUserHelp =>
      'تعمل باسم مستخدم منفصل لصندوق الحماية، لا باسمك، فلا يمكنها قراءة عملياتك. لا يتوفر iOS Simulator ولا التوقيع بسلسلة مفاتيح تسجيل الدخول، ولا شبكة ما لم تُذكر المضيفات في config.yaml. لتشغيلها باسمك، اضبط `isolation: shared` في config.yaml.';
  @override
  String get environment => 'متغيرات البيئة';
  @override
  String get environmentHelp => 'متغيرات عادية. تُحفظ القيم كنص في config.yaml.';
  @override
  String get value => 'القيمة';
  @override
  String get addVariable => 'إضافة متغير';
  @override
  String get removeVariable => 'إزالة المتغير';
  @override
  String get secrets => 'الأسرار';
  @override
  String get item => 'عنصر Keychain';
  @override
  String get addSecret => 'إضافة سر';
  @override
  String get removeSecret => 'إزالة السر';
  @override
  String get secretEnvDocker => 'تتلقى مهمة Docker أسرارها كملفات فقط. لاستخدام Env، اختر «VM» أو «معزولة».';
  @override
  String get checkSubtitle => 'يشغّل المهمة مرة واحدة على المشغّل، مع فحص لكل أداة تحتاجها.';
  @override
  String get checkNever => 'لم يُفحص بعد. الفحص تشغيل حقيقي، لذا قد تكون له آثار جانبية.';
  @override
  late final _Translations$tasks$form$problems$ar problems = _Translations$tasks$form$problems$ar._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$ar extends Translations$tasks$command$en {
  _Translations$tasks$command$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get command => 'الأمر';
  @override
  String get isolation => 'العزل';
  @override
  String get timeout => 'المهلة';
  @override
  String get run => 'تشغيل';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$ar extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'يحتاج كل مستودع إلى toolchains الخاصة به، ولا يُختار شيء في هذا التطبيق. صرّح بها في .kinhin/config.yml في المستودع (أو .kinhin.yml الأقدم؛ يُفعَّل بإدخال projects: مع repo_file: true في config.yaml)، أو اسردها مباشرة ضمن projects[].toolchains في config.yaml.';
  @override
  String get neither =>
      'المستودعات التي لا تملك أيًّا منهما تحصل على الصورة الأساسية العادية بدون toolchains مخبوزة. ويمكن لمهامها مع ذلك تشغيل `kinhin-toolchain install` لكل مهمة.';
  @override
  String get docs => 'اقرأ الوثائق: toolchains لكل مشروع';
  @override
  late final _Translations$toolchains$guide$repoFile$ar repoFile = _Translations$toolchains$guide$repoFile$ar._(_root);
  @override
  late final _Translations$toolchains$guide$honor$ar honor = _Translations$toolchains$guide$honor$ar._(_root);
  @override
  late final _Translations$toolchains$guide$direct$ar direct = _Translations$toolchains$guide$direct$ar._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$ar extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المستودعات';
  @override
  String baseImage({required Object name}) => 'الصورة الأساسية: ${name}';
  @override
  late final _Translations$toolchains$repos$source$ar source = _Translations$toolchains$repos$source$ar._(_root);
  @override
  late final _Translations$toolchains$repos$detail$ar detail = _Translations$toolchains$repos$detail$ar._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$ar extends Translations$toolchains$images$en {
  _Translations$toolchains$images$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'آخر استخدام ${when}';
  @override
  String get repoFileTitle => 'صور من ملفات .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'صور مشتقة لا تُفسّرها أي قائمة toolchains ثابتة. جاءت إصداراتها من ملفات المستودع وقت المهمة.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$ar extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'الصورة';
}

// Path: toolchains.base
class _Translations$toolchains$base$ar extends Translations$toolchains$base$en {
  _Translations$toolchains$base$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الصور الأساسية';
  @override
  String get subtitle => 'الصورة التي تبدأ منها كل مهمة. تُستنسخ منها صور كل مستودع مع toolchains.';
  @override
  String get defaultImage => 'افتراضي';
  @override
  String get macos => 'صورة macOS (tart)';
  @override
  String get appleContainer => 'صورة Linux (حاوية Apple)';
  @override
  String get docker => 'صورة Linux (Docker)';
  @override
  String get rebuild => 'إعادة بناء الصورة الأساسية…';
  @override
  String confirmTitle({required Object image}) => 'إعادة بناء ${image}؟';
  @override
  String get confirmMessage =>
      'يستبدل هذا الصورة الأساسية بصورة جديدة تحتوي على وكلاء المشغّلات فقط. قد يستغرق من 10 إلى 30 دقيقة وينزّل الكثير. تُخبَز صور كل مستودع مع toolchains بشكل منفصل عندما تحتاج إليها مهمة.';
  @override
  String get confirm => 'إعادة بناء الصورة';
  @override
  String running({required Object image}) => 'جارٍ إعادة بناء ${image}… قد يستغرق هذا وقتًا.';
  @override
  String succeeded({required Object image}) => 'تمت إعادة بناء ${image} ✓';
  @override
  String get cancelled => 'أُلغي — الصورة السابقة لم تتغير';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$ar extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get examples => 'أمثلة';
  @override
  String get stacksNote => 'وصفات مضمّنة: عدة أدوات تُثبَّت معًا.';
  @override
  String get examplesNote => 'انسخ إلى .kinhin/config.yml في مستودع (أو إلى config.yaml).';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'macOS فقط';
  @override
  String get linuxOnly => 'Linux فقط';
  @override
  String get latest => 'الأحدث';
  @override
  String get noVersion => 'بدون @version';
  @override
  String requires({required Object names}) => 'يحتاج ${names} في specs (لا يُثبَّت ضمنيًا أبدًا)';
  @override
  String get bakeTitle => 'كيف تُخبَز الصور';
  @override
  String get bake =>
      'تُخبَز toolchains كل مشروع مرة واحدة في صورة مستنسخة من الصورة الأساسية، لذا تتشارك المستودعات ذات المجموعات المتطابقة صورة واحدة. تحدد المهمة المنتظرة مجموعتها من .kinhin/config.yml (أو .kinhin.yml) في المستودع عند فرع المهمة أو وسمها (فقط عندما يحتوي إدخال المشروع على repo_file: true)، ثم من toolchains الخاصة بإدخال المشروع. المستودعات التي لا تملك أيًّا منهما تحصل على الصورة الأساسية العادية ويمكنها مع ذلك تشغيل kinhin-toolchain install لكل مهمة. إذا لم تُخبَز الصورة بعد، يبدأ الخبز في الخلفية وتعمل المهمة على الصورة الأساسية في الأثناء؛ وتستخدم المهام اللاحقة الصورة المخبوزة. لا تستخدم طلبات السحب من fork ملف المستودع نفسه أبدًا. تُقلَّم الصور المشتقة غير المستخدمة أو التي تتجاوز حد الصور.';
  @override
  String get platforms =>
      'تُتخطى المدخلات الخاصة بـ macOS فقط (مثل react-native) في صور Linux. الأدوات بدون @version (php وdotnet وyamllint وcomposer) تثبّت الإصدار الحالي للمنصة.';
  @override
  late final _Translations$toolchains$catalog$goNode$ar goNode = _Translations$toolchains$catalog$goNode$ar._(_root);
  @override
  late final _Translations$toolchains$catalog$web$ar web = _Translations$toolchains$catalog$web$ar._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$ar flutter = _Translations$toolchains$catalog$flutter$ar._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$ar expo = _Translations$toolchains$catalog$expo$ar._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$ar jvm = _Translations$toolchains$catalog$jvm$ar._(_root);
}

// Path: tools.workflow
class _Translations$tools$workflow$ar extends Translations$tools$workflow$en {
  _Translations$tools$workflow$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'اختيار ملف سير العمل…';
  @override
  String get job => 'مهمة';
  @override
  String get jobLabel => 'مهمة سير العمل';
  @override
  String get allJobs => 'كل المهام';
  @override
  String get noJobs => 'لا توجد مهام للتشغيل';
  @override
  String get run => 'تشغيل سير العمل';
  @override
  String get runAgain => 'تشغيل مجددًا';
  @override
  String get done => 'تم';
  @override
  String get running => 'قيد التشغيل';
  @override
  String partial({required Object n}) => 'جزئي — تم تخطي ${n} لعدم الدعم';
  @override
  String failedJobs({required Object n}) => 'فشل ${n}';
}

// Path: tools.video
class _Translations$tools$video$ar extends Translations$tools$video$en {
  _Translations$tools$video$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'اختيار مستودع…';
  @override
  String get changeRepository => 'تغيير المستودع…';
  @override
  String get repositoryHint => 'اختر المستودع الذي يحتوي مجلد .kinhin/videos/ فيه على فيديوهاتك.';
  @override
  String get video => 'الفيديو';
  @override
  String get none => 'لا توجد فيديوهات هنا بعد. أنشئ واحدًا أدناه.';
  @override
  String get newName => 'اسم الفيديو الجديد (الافتراضي: launch)';
  @override
  String get create => 'فيديو جديد';
  @override
  String get fast => 'معاينة سريعة';
  @override
  String get build => 'بناء';
  @override
  late final _Translations$tools$video$show$ar show = _Translations$tools$video$show$ar._(_root);
  @override
  String get imageNote => 'تعمل عمليات البناء في حاوية (حاوية Apple أو Docker)؛ يُنزّل أول بناء صورة الفيديو.';
  @override
  String get searchHint => 'ابحث عن موسيقى مجانية (CC0 والملك العام)';
  @override
  String get search => 'بحث';
  @override
  String get addToVideo => 'إضافة إلى الفيديو';
  @override
  String added({required Object title, required Object video}) => 'تمت إضافة “${title}” إلى ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'تم حفظ “${title}”. أضف هذا إلى إعدادات الفيديو:\n${lines}';
  @override
  String get license => 'التراخيص كما صرّح بها المصدر. أنت مسؤول عن كيفية استخدامك للمقطوعة.';
}

// Path: tray.label
class _Translations$tray$label$ar extends Translations$tray$label$en {
  _Translations$tray$label$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin، لا يعمل';
  @override
  String get starting => 'kinhin، قيد البدء';
  @override
  String get stopping => 'kinhin، قيد الإيقاف';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: 'kinhin، ${n} مشغّلات',
    many: 'kinhin، ${n} مشغّلًا',
    one: 'kinhin، مشغّل واحد',
    other: 'kinhin، ${n} مشغّل',
    two: 'kinhin، مشغّلان',
    zero: 'kinhin، ${n} مشغّل',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: 'kinhin، ${n} مشغّلات، متوقف مؤقتًا',
    many: 'kinhin، ${n} مشغّلًا، متوقف مؤقتًا',
    one: 'kinhin، مشغّل واحد، متوقف مؤقتًا',
    other: 'kinhin، ${n} مشغّل، متوقف مؤقتًا',
    two: 'kinhin، مشغّلان، متوقف مؤقتًا',
    zero: 'kinhin، ${n} مشغّل، متوقف مؤقتًا',
  );
  @override
  String get updatingQueue => 'kinhin، يحدّث الطابور';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$ar extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'الرمز مخزّن في Keychain ✓ — الصق رمزًا جديدًا فقط لاستبداله.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$ar extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'خطأ Keychain — ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$ar extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'استخدم owner/name لمستودع واحد، أو اسم مؤسسة فقط لخدمة كل مستودعاتها. يُحفظ الرمز في Keychain، وليس في ملف أبدًا. تُستضاف GitHub افتراضيًا على github.com. أضف مضيف enterprise فقط لـ GHES (https://github.example.com) أو إقامة بيانات GHEC (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$ar extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'استخدم مسارًا لمستودع واحد (أو مشروع)، أو اسم مجموعة/مؤسسة لخدمة كل ما تحتها. يُحفظ الرمز في Keychain، وليس في ملف أبدًا.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$ar extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get sandboxUsers => 'مستخدمو صندوق الحماية';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$ar extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'حاوية';
  @override
  String get none => 'غير معزول';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$ar extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'جهاز افتراضي';
  @override
  String get badge => 'الافتراضي';
  @override
  String get summary => 'جهاز Tart افتراضي أو حاوية Apple جديدة. الإعداد الافتراضي `isolation: strict`.';
  @override
  String get ownKernel => 'نواة وقرص وعمليات خاصة به';
  @override
  String get oneRunner => 'مشغّل واحد لكل جهاز افتراضي تلقائيًا';
  @override
  String get lan => 'يمكن لحاويات Apple الوصول إلى شبكتك المحلية';
  @override
  String get twoVms => 'يعمل جهازا macOS افتراضيان فقط في الوقت نفسه';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$ar extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'معزولة';
  @override
  String get badge => 'المهام';
  @override
  String get home => 'لا يمكنه قراءة مجلد المنزل أو وحدات التخزين الأخرى';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$ar extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'بلا';
  @override
  String get badge => 'غير معزول';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$ar extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'أدخل اسم المجمّع.';
  @override
  String get badName => 'اسم المجمّع أحرف صغيرة وأرقام وشرطات داخلية، حتى 32 حرفًا (يصبح جزءًا من وسم المشغّل).';
  @override
  String get badCpus => 'يجب أن يكون عدد المعالجات عددًا صحيحًا، 1 أو أكثر.';
  @override
  String get badMemory => 'يجب أن تكون الذاكرة عددًا صحيحًا بالغيغابايت، 1 أو أكثر.';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$ar extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'أدخل مستودعًا (owner/repo) أولًا.';
  @override
  String exists({required Object pattern}) => 'يوجد مسار لـ \'${pattern}\' بالفعل.';
  @override
  String get consentMac =>
      'تشغّل مسارات Host شيفرة هذا المستودع مباشرة على Mac بصلاحياتك. حدّد المربع للتأكيد، أو اختر بيئة تشغيل أخرى.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$ar extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'النافذة + شريط القوائم';
  @override
  String get windowOnly => 'النافذة فقط';
  @override
  String get menuBarOnly => 'شريط القوائم فقط';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$ar extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'يفتح نافذة الأسطول ويُبقي ○ في شريط القوائم.';
  @override
  String get windowOnly => 'تطبيق عادي — بلا عنصر في شريط القوائم؛ إغلاق النافذة ينهي kinhin.';
  @override
  String get menuBarOnly => 'تطبيق الشريط الكلاسيكي — افتح النافذة في أي وقت من القائمة.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$ar extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'التشغيل عند تسجيل الدخول';
  @override
  String get needsApproval =>
      'يحتاج kinhin إلى موافقتك ليفتح عند تسجيل الدخول. وافق عليه في System Settings → General → Login Items.';
  @override
  String notAdded({required Object reason}) => 'تعذّرت إضافة kinhin إلى عناصر تسجيل الدخول: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'تعذّرت إزالة kinhin من عناصر تسجيل الدخول: ${reason}';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ar extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'مستخدمو صندوق الحماية';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$ar extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'جهّز هذا الـ Mac';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$ar extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'فعّل واحدًا لتشغيل سير عمل Linux. بدون tart، هذا كل ما تحتاج إليه.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$ar extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) => 'tart غير مثبّت، لذا ${runtime} مفعّل لمهام Linux. غيّره أدناه في أي وقت.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$ar extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'عزل بمستوى VM، بدون daemon، كثافة عالية، 8 GB لكل instance — صورة مبنية على Debian/Ubuntu فقط، بدون amd64، تجريبي.';
  @override
  String get docker =>
      'أعلى كثافة إذا كان مزوّد Docker يعمل بالفعل؛ amd64 عبر المحاكاة مع تحفظات JIT/Go/Java/.NET؛ نواة مشتركة.';
  @override
  String get tart =>
      'تحكم كامل: توزيعتك ووحدات النواة وsudo طويل؛ أقل كثافة، 50 GB لكل instance، يحتاج إلى ISO أو صورة منشورة.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$ar extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'أداة container من Apple (brew install container)';
  @override
  String get docker => 'Docker Desktop أو OrbStack أو colima';
  @override
  String get tart => 'tart (لـ VMs بنظام macOS أيضًا)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$ar extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'الصورة';
  @override
  String get capacity => 'السعة';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$ar extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'مُفعّل runtime واحد فقط، فلا شيء للتقسيم. فعّل آخر في الخطوة السابقة (Docker أو حاوية Apple أو tart) لتقسيم سعة هذا الـ Mac.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$ar extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'متوقف افتراضيًا: يحدد ملف المستودع ما يُثبَّت على هذا الـ Mac.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$ar extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'المضيف';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$ar extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'مفقود: ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: '${n} أدوات لم تُفحص',
    many: '${n} أداة لم تُفحص',
    one: 'أداة واحدة لم تُفحص',
    other: '${n} أداة لم تُفحص',
    two: 'أداتان لم تُفحصا',
    zero: '${n} أداة لم تُفحص',
  );
  @override
  String get noTools => 'لم تُسمَّ أدوات';
  @override
  String get oneFound => 'وُجدت أداة واحدة';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few: 'عُثر على جميع الأدوات الـ ${n}',
    many: 'عُثر على جميع الأدوات الـ ${n}',
    one: 'عُثر على الأداة الوحيدة',
    other: 'عُثر على جميع الأدوات الـ ${n}',
    two: 'عُثر على الأداتين',
    zero: 'لم يُعثر على أي أداة',
  );
  @override
  String get succeeded => 'نجح التشغيل';
  @override
  String failed({required Object code}) => 'فشل التشغيل (رمز الخروج ${code})';
  @override
  String get timedOut => 'انتهت مهلة التشغيل';
  @override
  String get cancelled => 'أُلغي التشغيل';
  @override
  String get skipped => 'تم تخطي التشغيل';
  @override
  String get running => 'ما زال التشغيل جاريًا';
  @override
  String get missed => 'فُوّت التشغيل';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$ar extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'من المصدر';
  @override
  String get choose => 'اختيار ملف أو مجلد…';
  @override
  String get help =>
      'تقرأ kinhin ملفات البيان في المجلد، أو سطر shebang والأوامر في السكربت، وتملأ المهمة. لا ترى VM المشغّل أي مجلد من هذا الـ Mac، لذا يُنسخ السكربت إلى المهمة.';
  @override
  String get reading => 'جارٍ قراءة المصدر…';
  @override
  String get language => 'اللغة';
  @override
  String get detected => 'مُكتشَف';
  @override
  String called({required Object command}) => 'يستدعي السكربت ${command}';
  @override
  String get noTools => 'لم يتم اكتشاف أي أداة؛ الأمر أدناه نقطة بداية.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$ar extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'يحتاج كل متغير بيئة إلى اسم.';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$ar extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'في المستودع: .kinhin/config.yml';
  @override
  String get note => 'احفظ هذا باسم .kinhin/config.yml في المستودع، ثم فعّله في config.yaml باستخدام المقتطف الثاني.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$ar extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'في config.yaml: اعتماد ملف المستودع';
  @override
  String get note => 'متوقف افتراضيًا: يحدد ملف المستودع ما يُثبَّت على هذا الـ Mac.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$ar extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'في config.yaml: toolchains مدرجة مباشرة';
  @override
  String get note => 'لا حاجة إلى ملف مستودع. تنطبق هذه الإصدارات على كل مستودع مطابق.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$ar extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => 'تم اعتماد .kinhin/config.yml';
  @override
  String get project => 'toolchains المشروع';
  @override
  String get none => 'لا toolchains';
  @override
  String get others => 'لم تُخبَز أي toolchains';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$ar extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'تأتي الإصدارات من .kinhin/config.yml (أو .kinhin.yml الأقدم) في المستودع عند فرع/وسم كل مهمة. تُستخدم عندما لا يملك المستودع ملفًا صالحًا: toolchains المشروع أدناه.';
  @override
  String get repoFile =>
      'تأتي الإصدارات من .kinhin/config.yml (أو .kinhin.yml الأقدم) في المستودع عند فرع/وسم كل مهمة. بدون ملف صالح، تستخدم المهام الصورة الأساسية.';
  @override
  String get project => 'يتم تجاهل .kinhin/config.yml في المستودع (repo_file متوقف)؛ تنطبق هذه الإصدارات.';
  @override
  String get none => 'لا توجد toolchains في إدخال هذا المشروع وrepo_file متوقف: تستخدم المهام الصورة الأساسية.';
  @override
  String get others =>
      'لم تُخبَز أي toolchains: تستخدم المهام الصورة الأساسية (ويمكنها مع ذلك تشغيل `kinhin-toolchain install` لكل مهمة).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$ar extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'لغتان مثبّتتان. المستودعات التي تُحل إلى المجموعة نفسها تتشارك صورة واحدة.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$ar extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'تطبيق ويب مع pnpm وPlaywright';
  @override
  String get note => 'يحتاج pnpm وPlaywright إلى Node، لذا node مدرج أيضًا.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$ar extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'حزمة Flutter';
  @override
  String get note => 'macOS وLinux. الإصدار بعد @ هو إصدار Flutter SDK.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$ar extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native مع Node)';
  @override
  String get note => 'تحتاج حزمة expo إلى Node، لذا node موجود في specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$ar extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM مع Gradle';
  @override
  String get note => 'يحتاج gradle إلى JDK، لذا java مدرج أيضًا.';
}

// Path: tools.video.show
class _Translations$tools$video$show$ar extends Translations$tools$video$show$en {
  _Translations$tools$video$show$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'إظهار في Finder';
}
