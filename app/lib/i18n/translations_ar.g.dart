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
  late final _Translations$time$ar time = _Translations$time$ar._(_root);
  @override
  late final _Translations$runtimes$ar runtimes = _Translations$runtimes$ar._(_root);
  @override
  late final _Translations$phases$ar phases = _Translations$phases$ar._(_root);
  @override
  late final _Translations$failures$ar failures = _Translations$failures$ar._(_root);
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
  String get diagnostics => 'التشخيص';
  @override
  String get settings => 'الإعدادات';
}

// Path: shell
class _Translations$shell$ar extends Translations$shell$en {
  _Translations$shell$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'فتح التنقل';
  @override
  String get showSidebar => 'إظهار الشريط الجانبي';
  @override
  String get hideSidebar => 'إخفاء الشريط الجانبي';
  @override
  String get sidebarNeedsRoom => 'وسّع النافذة لإظهار الشريط الجانبي';
  @override
  String get updateDaemon => 'تحتاج هذه الصفحة إلى daemon أحدث. حدّث الـ daemon لاستخدامها.';
  @override
  String get connecting => 'جارٍ الاتصال…';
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
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => 'قيد العمل';
  @override
  String get openFailed => 'تعذّر الفتح';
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
  String less({required Object name}) => '${name}: أقل';
  @override
  String more({required Object name}) => '${name}: أكثر';
  @override
  String get showValue => 'إظهار القيمة';
  @override
  String get hideValue => 'إخفاء القيمة';
}

// Path: time
class _Translations$time$ar extends Translations$time$en {
  _Translations$time$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} ث';
  @override
  String minutes({required Object n}) => '${n} د';
  @override
  String hours({required Object h, required Object m}) => '${h} س ${m} د';
  @override
  String days({required Object d, required Object h}) => '${d} ي ${h} س';
}

// Path: runtimes
class _Translations$runtimes$ar extends Translations$runtimes$en {
  _Translations$runtimes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (حاوية Apple)';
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
  String get cloning => 'يُستنسخ';
  @override
  String get booting => 'يُقلع';
  @override
  String get registering => 'يُسجَّل';
  @override
  String get warm => 'مهيّأ';
  @override
  String get ready => 'جاهز';
  @override
  String get busy => 'مشغول';
  @override
  String get deleting => 'يُحذف';
  @override
  String get failed => 'فشل';
}

// Path: failures
class _Translations$failures$ar extends Translations$failures$en {
  _Translations$failures$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'الـ daemon لا يعمل';
  @override
  String pathTooLong({required Object path}) => 'مسار الـ socket الخاص به طويل جدًا: ${path}';
  @override
  String timedOut({required Object seconds}) => 'لا إجابة خلال ${seconds} ث';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => 'تعذّرت قراءة إجابته (${detail})';
  @override
  String get tooOld => 'الـ daemon أقدم من هذا التطبيق — حدّثه';
  @override
  String get configChanged => 'تغيّر config.yaml في هذه الأثناء. أُعيدت قراءته؛ راجعه وحاول مرة أخرى';
  @override
  String get cliMissing => 'لا تحتوي هذه النسخة من kinhin على أداة سطر الأوامر';
  @override
  String get cliTooOld => 'لا تستطيع أداة سطر الأوامر في هذا التطبيق فعل ذلك بعد';
  @override
  String get stopped => 'أُلغيت العملية';
}

// Path: daemonStart
class _Translations$daemonStart$ar extends Translations$daemonStart$en {
  _Translations$daemonStart$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'تشغيل الـ daemon';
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
  String get running => 'جارٍ العمل…';
  @override
  String get succeeded => 'تم.';
  @override
  String failed({required Object reason}) => 'فشلت العملية: ${reason}';
  @override
  String byHand({required Object command}) => '\nيمكنك أيضًا تشغيل هذا في الطرفية: ${command}';
  @override
  String byHandMachine({required Object command}) => '\nيمكنك أيضًا تشغيل هذا في نافذة طرفية: ${command}';
  @override
  String get cancelled => 'أُلغي.';
  @override
  String lost({required Object reason}) => 'لا أخبار عنها في الوقت الحالي: ${reason}';
  @override
  String get cancelFailed => 'تعذّر الإيقاف';
}

// Path: accounts
class _Translations$accounts$ar extends Translations$accounts$en {
  _Translations$accounts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$ar subtitle = _Translations$accounts$subtitle$ar._(_root);
  @override
  String configProblem({required Object reason}) =>
      'توجد مشكلة في config.yaml — ${reason}. أصلحها في بيئات التشغيل ← تحرير YAML.';
  @override
  String get openConfig => 'فتح الإعداد';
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
  String get subtitle => 'الصحة والسجلات واختبارات الأداء والأدوات في مكان واحد.';
  @override
  String get sections => 'أقسام التشخيص';
  @override
  String ago({required Object time}) => 'قبل ${time}';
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
  late final _Translations$fleet$reloadConfig$ar reloadConfig = _Translations$fleet$reloadConfig$ar._(_root);
  @override
  late final _Translations$fleet$stopFleet$ar stopFleet = _Translations$fleet$stopFleet$ar._(_root);
  @override
  late final _Translations$fleet$pauseFleet$ar pauseFleet = _Translations$fleet$pauseFleet$ar._(_root);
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
  @override
  late final _Translations$intents$failed$ar failed = _Translations$intents$failed$ar._(_root);
}

// Path: isolation
class _Translations$isolation$ar extends Translations$isolation$en {
  _Translations$isolation$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'كيف تُفصل المهام عن جهاز Mac الخاص بك وعن بعضها.';
  @override
  String get subtitleMachine => 'كيف تُفصل المهام عن هذا الجهاز وعن بعضها.';
  @override
  String get openConfig => 'فتح config.yaml';
  @override
  String get saveFailed => 'تعذّر حفظ الإعداد';
  @override
  String get unchecked =>
      'لا يستطيع الـ daemon تحديد ما إذا كانت المهام المعزولة تستطيع العمل هنا، لذا لا يُعدّ أي شيء في هذه القائمة جاهزًا.';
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
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job} — الخطوات';
  @override
  String minutes({required Object m, required Object s}) => '${m} د ${s} ث';
  @override
  String timeLeft({required Object time}) => '≈ ${time} متبقية';
  @override
  late final _Translations$pipeline$states$ar states = _Translations$pipeline$states$ar._(_root);
  @override
  String get waiting => 'قيد الانتظار';
  @override
  String runningFor({required Object time}) => 'تعمل منذ ${time}';
  @override
  String get finishedNow => 'انتهت للتو';
  @override
  String finishedAgo({required Object time}) => 'انتهت قبل ${time}';
  @override
  String get thisVm => 'هذا الـ VM';
  @override
  String get thisVmMachine => 'هذه النسخة';
  @override
  String runner({required Object name}) => 'المشغّل ${name}';
  @override
  String get loading => 'جارٍ التحميل…';
  @override
  String get none => 'لا توجد مهمة قيد التشغيل على هذا الـ VM.';
  @override
  String get noneMachine => 'لا توجد مهمة قيد التشغيل على هذه النسخة.';
  @override
  String get ended => 'انتهت هذه المهمة؛ يُعرض آخر وضع معروف لها.';
  @override
  String jobsOnly({required Object forge}) => '${forge} يعرض المهام وليس الخطوات الفردية.';
  @override
  String noSteps({required Object forge}) => 'لا تعرض ${forge} خطوات لهذه المهمة.';
  @override
  String get stepsNote => 'تُحمَّل الخطوات من المنصّة. استخدم «فتح في المتصفح» للسجل الكامل.';
  @override
  String get wholeJob => 'خرج المهمة كاملة';
  @override
  String get live => 'مباشر';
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
  String get steps => 'الخطوات';
  @override
  String get openInBrowser => 'فتح في المتصفح';
  @override
  String get openFailed => 'تعذّر فتح المتصفح';
}

// Path: runtimesPage
class _Translations$runtimesPage$ar extends Translations$runtimesPage$en {
  _Translations$runtimesPage$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'أين تعمل المهام، وكم عددها، وكيف تُوجَّه.';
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
  String get thisMachine => 'Host (هذا الجهاز)';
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
  late final _Translations$runtimesPage$host$ar host = _Translations$runtimesPage$host$ar._(_root);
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
  String unreadableConfig({required Object reason}) =>
      'توجد مشكلة في config.yaml — ${reason}. أصلحها في بيئات التشغيل ← تحرير YAML.';
  @override
  String get stillSaving => 'لا يزال تغيير آخر قيد الحفظ — حاول مرة أخرى بعد لحظات.';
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
  late final _Translations$settings$alerts$ar alerts = _Translations$settings$alerts$ar._(_root);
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
  String badge({required Object n, required Object total}) => 'الخطوة ${n} من ${total}';
  @override
  late final _Translations$setup$steps$ar steps = _Translations$setup$steps$ar._(_root);
  @override
  late final _Translations$setup$subtitles$ar subtitles = _Translations$setup$subtitles$ar._(_root);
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
  String get buildFailed => 'تعذّر بدء البناء';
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
  String taskFailed({required Object name}) => 'فشلت المهمة ${name}';
  @override
  String taskMissed({required Object name}) => 'فوّتت المهمة ${name} عملية تشغيل';
  @override
  String get servingJobs => 'kinhin يخدم مهام CI';
  @override
  late final _Translations$system$failure$ar failure = _Translations$system$failure$ar._(_root);
  @override
  String updateFound({required Object version}) => 'يتوفر kinhin ${version}';
  @override
  String get updateHint => 'افتح الإعدادات لتثبيته.';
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
  String get runCommand => 'تشغيل أمر…';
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
  String get needsNewer =>
      'تعمل المهام على هذا الـ daemon، لكن إضافتها وتغييرها والتحقق منها في التطبيق يحتاج إلى daemon أحدث. حتى ذلك الحين، اكتب المهام في config.yaml.';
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
  String get select => 'اختر مهمة';
  @override
  String get back => '‹ كل المهام';
  @override
  String get runNow => 'تشغيل الآن';
  @override
  String runNamed({required Object name}) => 'تشغيل ${name} الآن';
  @override
  String get edit => 'تعديل…';
  @override
  String get cancelRun => 'إلغاء التشغيل';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · التشغيل التالي ${time}';
  @override
  late final _Translations$tasks$running$ar running = _Translations$tasks$running$ar._(_root);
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
  late final _Translations$tasks$time$ar time = _Translations$tasks$time$ar._(_root);
  @override
  late final _Translations$tasks$bytes$ar bytes = _Translations$tasks$bytes$ar._(_root);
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
  late final _Translations$tasks$failures$ar failures = _Translations$tasks$failures$ar._(_root);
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
  String get subtitle => 'ما هو مثبّت في كل صورة مشغّل.';
  @override
  String configProblem({required Object reason}) =>
      'توجد مشكلة في config.yaml — ${reason}. أصلحها في بيئات التشغيل ← تحرير YAML.';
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
  String get needsSetup => 'يحتاج إلى إعداد — افتح تبويب الإعداد';
  @override
  late final _Translations$tray$status$ar status = _Translations$tray$status$ar._(_root);
  @override
  String get instances => 'VMs';
  @override
  String get instancesMachine => 'النسخ';
  @override
  String get noInstances => '  (لا توجد VMs)';
  @override
  String get noInstancesMachine => '  (لا توجد نسخ)';
  @override
  String get deleteHint => '(انقر على VM لحذفه — مع طلب التأكيد أولًا)';
  @override
  String get deleteHintMachine => '(انقر على نسخة لحذفها — مع طلب التأكيد أولًا)';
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
  String get open => 'فتح Kinhin';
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
  @override
  String taskWaiting({required Object name, required Object place}) => '  في الانتظار: ${name} · ${place}';
  @override
  String restart({required Object version}) => 'إعادة تشغيل kinhin لاستخدام ${version}…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$ar extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'من أين يلتقط kinhin المهام. تُحفظ الرموز في Keychain، وليس في ملف أبدًا.';
  @override
  String get computer =>
      'من أين يلتقط kinhin المهام. تُحفظ الرموز في مخزن بيانات الاعتماد على هذا الجهاز، وليس في config.yaml أبدًا.';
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
  String needsScope({required Object field}) => 'املأ “${field}” أولًا — لا يستطيع kinhin التحقق من هذا الرمز إلا معه.';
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
  String notInUse({required Object reason}) => 'الرمز محفوظ ✓، لكن الأسطول لا يستخدمه بعد — ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'تعذّر حفظ الرمز — ${reason}';
  @override
  String notSaved({required Object reason}) => 'لم يُحفظ — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'تعذّرت الإزالة — ${reason}';
  @override
  late final _Translations$accounts$status$probe$ar probe = _Translations$accounts$status$probe$ar._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$ar extends Translations$accounts$card$en {
  _Translations$accounts$card$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'عنوان الخادم';
  @override
  String serverOf({required Object forge}) => 'عنوان خادم ${forge}';
  @override
  String get token => 'رمز الوصول';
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
  String get showRepositories => 'إظهار المستودعات التي يستطيع الرمز رؤيتها';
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
  String get gitea => 'https://gitea.example.com';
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
  String get hidden => 'نموذج الإضافة مخفي إلى أن يُحمَّل config.yaml.';
  @override
  String get add => 'إضافة حساب';
  @override
  String get forge => 'المنصّة';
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
  @override
  String nameTaken({required Object name}) => 'يوجد حساب باسم “${name}” بالفعل';
}

// Path: accounts.needs
class _Translations$accounts$needs$ar extends Translations$accounts$needs$en {
  _Translations$accounts$needs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'أذونات الرمز المطلوبة';
  @override
  String get create => 'إنشاء رمز…';
  @override
  String createFor({required Object kind}) => 'إنشاء رمز: ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$ar kinds = _Translations$accounts$needs$kinds$ar._(_root);
  @override
  late final _Translations$accounts$needs$github$ar github = _Translations$accounts$needs$github$ar._(_root);
  @override
  late final _Translations$accounts$needs$gitea$ar gitea = _Translations$accounts$needs$gitea$ar._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$ar gitlab = _Translations$accounts$needs$gitlab$ar._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$ar buildkite = _Translations$accounts$needs$buildkite$ar._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$ar azuredevops = _Translations$accounts$needs$azuredevops$ar._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$ar bitbucket = _Translations$accounts$needs$bitbucket$ar._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$ar extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get health => 'الصحة';
  @override
  String get logs => 'السجلات';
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
  String get title => 'الصحة';
  @override
  String get posture => 'وضع العزل';
  @override
  String get recheck => 'إعادة الفحص';
  @override
  String get probingMac => 'جارٍ فحص هذا الـ Mac…';
  @override
  String get probingMachine => 'جارٍ فحص هذا الجهاز…';
  @override
  String checked({required Object time}) => 'تم الفحص ${time}';
  @override
  String get whenProbed => 'تُجرى الفحوص عند فتح التشخيص';
  @override
  String get none => 'لا يوجد';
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
      '${cores} نواة · ‎${memory} GB RAM‏ · ‎${disk} GB متاحة · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} نواة · ‎${memory} GB RAM‏ · ‎${disk} GB متاحة · Intel';
  @override
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} أنوية · ‎${memory} GB RAM‏ · ‎${disk} GB متاحة';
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
  String containerImageMissing({required Object image}) => 'الصورة ${image} لم تُبنَ بعد';
  @override
  String dockerImageMissing({required Object image}) => 'الصورة ${image} لم تُبنَ بعد (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'غير مدعوم على هذا الـ Mac — ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'غير مدعوم على هذا الجهاز — ${reason}';
  @override
  String get dockerNotEnabled => 'مثبّت — غير مفعّل لمهام Linux (فعّله في بيئات التشغيل)';
  @override
  String get dockerNotInstalled => 'غير مثبّت — اختياري، يشغّل مهام Linux (ثبّته من بيئات التشغيل)';
  @override
  String get images => 'استخدام قرص الصور';
  @override
  String get unusedImages => 'الصور غير المستخدمة';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count}، حتى ${size}';
  @override
  String get capacity => 'السعة';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '‎${vms} VMs‏ · ${slots} خانة مهام — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '‎${vms} نسخة‏ · ${slots} خانة مهام — ${limit}';
  @override
  String get diskPressure => 'ضغط القرص';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) =>
      '‎${free} GB متاحة، ويحتاج instance جديد من ${runtime} إلى ‎${disk} GB + ‎${reserve} GB احتياطية — يؤجّل الأسطول عمليات البدء الجديدة';
  @override
  String get isolation => 'العزل والنقل';
  @override
  String get isolationFine => 'لم يُعثر على ما يضعفه';
  @override
  String isolationRefused({required Object names}) => 'لا يبدأ أي مشغّل لـ: ${names}';
  @override
  String get blockedTasks => 'مهام لا يمكن تشغيلها';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String cached({required Object size}) => '‎${size} مخزّنة مؤقتًا';
  @override
  String cachedEmpty({required Object size}) =>
      '‎${size} مخزّنة مؤقتًا — مشتركة مع المشغّلات لكنها فارغة (شغّل image prepare)';
  @override
  String get projectImages => 'صور المشاريع';
  @override
  String storage({required Object key}) => 'التخزين · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · على ${mount} ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path} — غير صالح للاستخدام';
  @override
  String get hubCache => 'ذاكرة Docker Hub المؤقتة';
  @override
  String hubRunningAt({required Object address}) => 'تعمل على ${address} ✓';
  @override
  String get hubRunning => 'تعمل ✓';
  @override
  String hubProblem({required Object reason}) => 'لا تعمل — ${reason}';
  @override
  String get hubIdle => 'لا تعمل — تبدأ مع أول مشغّل Docker';
  @override
  String hubCached({required Object size, required Object folder}) => '‎${size} مخزّنة مؤقتًا في ${folder}';
  @override
  String hubEmpty({required Object folder}) => 'لا شيء مخزّن مؤقتًا في ${folder}';
  @override
  String get hubTtlOff => 'TTL متوقف — لا تنتهي صلاحية أي شيء';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) =>
      'القيمة في config.yaml هي ${time}؛ تسري عند البدء التالي للذاكرة المؤقتة';
  @override
  String hubBroken({required Object count}) =>
      'غير سليمة — المدخلات التالفة: ${count}. تفشل عمليات سحبها مع unexpected EOF؛ يحذفها مشغّل Docker التالي كي تُجلب من جديد.';
  @override
  String hubExamples({required Object names}) => 'مثل ${names}';
  @override
  String get hubIntact => 'المدخلات سليمة ✓';
  @override
  String get notChecked => 'لم يُفحص';
  @override
  String notCheckedDetail({required Object names}) => 'لا يفحص هذا الـ daemon: ‏${names}';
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
  String get softnetOn => 'مفعّل — لا تستطيع VMs المشغّلات الوصول إلى بعضها ولا إلى شبكتك المحلية';
  @override
  String get softnetStrict => 'مُفعَّل لأجهزة strict فقط — بقية أجهزة المشغّلات تتشارك شبكة واحدة';
  @override
  String get softnetOff => 'متوقف — تستطيع VMs المشغّلات الوصول إلى بعضها وإلى شبكتك المحلية';
  @override
  String get notChecked => 'لا يفحصه هذا الـ daemon';
  @override
  String get engine => 'محرّك صندوق الحماية';
  @override
  String get engineUnused => 'لم يُفحص — لا شيء في الإعداد يستخدم صندوق الحماية';
  @override
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'لا يوجد مستخدم مثبّت',
    one: 'مستخدم واحد مثبّت',
    two: 'مستخدمان مثبّتان',
    few: '${n} مستخدمين مثبّتين',
    many: '${n} مستخدمًا مثبّتًا',
    other: '${n} مستخدم مثبّت',
  );
  @override
  String get usersBroken => 'مثبّتون، مع وجود مشاكل';
  @override
  String get usersNeeded => 'غير مثبّتين — تحتاج إليهم مهمة';
  @override
  String get sharedGuests => 'أنظمة ضيفة مشتركة';
  @override
  String sharedGuestsDetail({required Object names}) => 'تستطيع المشغّلات قراءة بيانات اعتماد بعضها: ${names}';
  @override
  String get unisolated => 'مسارات ومهام غير معزولة';
  @override
  String get sharedCache => 'ذاكرة toolchains المؤقتة المشتركة';
  @override
  String get sharedCacheWritable => 'يمكن للمهام ذات isolation: none الكتابة فيها';
  @override
  String get sharedCacheSafe => 'لا تكتب أي مهمة في الذاكرة المؤقتة المشتركة مباشرة';
  @override
  String get runnerSandbox => 'عزل المشغّلات';
  @override
  String get runnerSandboxOn => 'مُفعَّل — يُعزل كل مشغّل في ضيف Linux غير strict';
  @override
  String get off => 'متوقف';
  @override
  String get hostileSuite => 'مجموعة اختبارات المهام العدائية';
  @override
  String get hostileSuiteDetail =>
      'نُفِّذ — المهمة المعزولة التي تعمل بصفتك تستطيع قراءة متغيرات برامجك الأخرى (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun => 'صمدت على Linux في حاوية سحابية، ولم تُجرَّب على جهاز فعلي بعد (docs/isolation.md)';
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
  String get failed => 'تعذّرت استعادة الوصول إلى Keychain';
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
  late final _Translations$diagnostics$logs$find$ar find = _Translations$diagnostics$logs$find$ar._(_root);
  @override
  String get title => 'السجلات';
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
  String matching({required Object n, required Object total}) => 'الأسطر المطابقة: ${n} من ${total}';
  @override
  String get empty => 'لا توجد أسطر في السجل بعد.';
  @override
  String get noMatch => 'لا توجد أسطر مطابقة.';
  @override
  String get output => 'خرج السجل';
  @override
  String get openFolder => 'فتح مجلد السجلات';
  @override
  String get openFailed => 'تعذّر فتح مجلد السجلات';
  @override
  String notOpened({required Object path}) => 'لم يفتح أي تطبيق ${path}';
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
  String get title => 'تشغيل اختبار أداء';
  @override
  String get subtitleMac =>
      'قِس سرعة إقلاع بيئات التشغيل وتنفيذ أحمال العمل وتثبيت toolchains على هذا الـ Mac. تُزال VMs والحاويات المؤقتة بعد ذلك.';
  @override
  String get subtitleMachine =>
      'قِس سرعة إقلاع بيئات التشغيل وتنفيذ أحمال العمل وتثبيت toolchains على هذا الجهاز. تُزال الحاويات المؤقتة بعد ذلك.';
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
        'يضم الأسطول ‎${n} VMs نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    many:
        'يضم الأسطول ‎${n} VM نشطًا. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    one: 'يضم الأسطول VM واحد نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    other:
        'يضم الأسطول ‎${n} VM نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    two:
        'يضم الأسطول VMان نشطان. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
    zero:
        'يضم الأسطول ‎${n} VM نشط. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي VMs المشغولة مهامها أولًا.',
  );
  @override
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    few:
        'يضم الأسطول ‎${n} نسخ نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
    many:
        'يضم الأسطول ‎${n} نسخة نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
    one: 'يضم الأسطول نسخة واحدة نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
    other:
        'يضم الأسطول ‎${n} نسخة نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
    two: 'يضم الأسطول نسختين نشطتين. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
    zero:
        'يضم الأسطول ‎${n} نسخة نشطة. يُوقف مؤقتًا أثناء تشغيل اختبار الأداء ويُستأنف بعده؛ تنهي النسخ المشغولة مهامها أولًا.',
  );
  @override
  String get confirmIdle => 'ينشئ اختبار الأداء VMs وحاويات مؤقتة ويزيلها عند انتهائه.';
  @override
  String get confirmIdleMachine => 'ينشئ اختبار الأداء حاويات مؤقتة ويزيلها عند انتهائه.';
  @override
  String get confirm => 'تشغيل';
  @override
  String get startFailed => 'تعذّر بدء اختبار الأداء';
  @override
  String get cancelFailed => 'تعذّر إيقاف اختبار الأداء';
  @override
  String get readFailed => 'تعذّرت قراءة ذلك التقرير';
  @override
  String get finished => 'انتهى اختبار الأداء.';
  @override
  String get cancelled => 'أُلغي اختبار الأداء.';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get comparison => 'مقارنة الإقلاع';
  @override
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'وسيط ${n} عملية تشغيل',
    one: 'وسيط عملية تشغيل واحدة',
    two: 'وسيط عمليتي تشغيل',
    few: 'وسيط ${n} عمليات تشغيل',
    many: 'وسيط ${n} عملية تشغيل',
    other: 'وسيط ${n} عملية تشغيل',
  );
  @override
  String get median => 'الوسيط لكل مرحلة';
  @override
  String skipped({required Object reason}) => 'تم التخطي — ${reason}';
  @override
  String failed({required Object reason}) => 'فشل — ${reason}';
  @override
  String get stepSkipped => 'تم التخطي';
  @override
  String throughput({required Object size}) => '‎${size}/ث';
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
  String get managed => 'أنشأه kinhin، لذا لا يمكن إلا حذفه.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} غير مثبّت على هذا الـ Mac. ثبّت Docker Desktop أو OrbStack أو colima، أو أداة container من Apple.';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} غير مثبّت على هذا الجهاز.';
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
  String deleteTitle({required Object name}) => 'حذف الحاوية “${name}”؟';
  @override
  String deleteMessage({required Object name}) => 'سيتم حذف “${name}” نهائيًا. لا يمكن التراجع عن هذا.';
  @override
  String deleteRunning({required Object name}) =>
      'سيتم حذف “${name}” نهائيًا. إنه قيد التشغيل وسيتم إيقافه أولًا. لا يمكن التراجع عن هذا.';
  @override
  String deleted({required Object name}) => 'تم حذف الحاوية “${name}”.';
  @override
  String deleteVolumeTitle({required Object name}) => 'حذف المجلد “${name}”؟';
  @override
  String get deleteVolumeMessage => 'سيُحذف المجلد وكل البيانات المخزنة فيه نهائيًا. لا يمكن التراجع عن هذا.';
  @override
  String deletedVolume({required Object name}) => 'تم حذف المجلد “${name}”.';
  @override
  String actionFailed({required Object name}) => 'تعذّر فعل ذلك مع “${name}”';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$ar extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'اختبار سير عمل';
  @override
  String get workflowSubtitle => 'تشغيل ملف سير عمل محليًا قبل الدفع';
  @override
  String get chooseWorkflow => 'اختيار ملف سير العمل…';
  @override
  String get videoTitle => 'إنشاء فيديو';
  @override
  String get videoSubtitle => 'فيديوهات إطلاق تُبنى في حاوية';
  @override
  String get makeVideo => 'إنشاء فيديو…';
  @override
  String get videoHint => 'ينزّل البناء الأول صورة الفيديو.';
  @override
  String get notInDaemon => 'لا يستطيع هذا الـ daemon فعل ذلك بعد.';
}

// Path: fleet.state
class _Translations$fleet$state$ar extends Translations$fleet$state$en {
  _Translations$fleet$state$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'جارٍ الفحص…';
  @override
  String get unreachable => 'لا يستجيب';
  @override
  String get stopped => 'متوقف';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get paused => 'متوقف مؤقتًا';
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
  @override
  String get stopTrying => 'إيقاف المحاولات';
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
  String get pause => 'إيقاف الأسطول مؤقتًا';
  @override
  String get resume => 'استئناف الأسطول';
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
  @override
  String get stopTrying => 'إيقاف محاولات تشغيل الأسطول';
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
  String pinJob({required Object name}) => 'تعذّر تثبيت ${name} في المقدمة';
  @override
  String unpinJob({required Object name}) => 'تعذّر إلغاء «تشغيل التالي» عن ${name}';
  @override
  String get requeue => 'تعذّرت إعادة المهام المنتظرة إلى الطابور';
  @override
  String get skip => 'تعذّر تخطي المهام المنتظرة';
  @override
  String get useConfig => 'تعذّر استخدام الإعدادات الجديدة';
}

// Path: fleet.notes
class _Translations$fleet$notes$ar extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'جارٍ فحص الأسطول…';
  @override
  String get stopped => 'الأسطول متوقف. شغّله ليلتقط المهام المنتظرة.';
  @override
  String get autoResume => 'الاستئناف التلقائي قيد التشغيل — يحرّر الأسطول نفسه عندما يصبح الطابور فارغًا.';
  @override
  String autoResumeEvery({required Object seconds}) =>
      'الاستئناف التلقائي مفعّل — يعيد المحرّك فحص الطابور كل ${seconds} ث ويستأنف بمجرد أن يفرغ.';
  @override
  String get starting => 'جارٍ تشغيل الأسطول… (عناصر التحكم معطّلة)';
  @override
  String get stopping => 'جارٍ إيقاف الأسطول… (عناصر التحكم معطّلة)';
  @override
  String get startDaemon =>
      'لا يمكن لهذه النسخة من kinhin تثبيت daemon الخلفية. شغّل `kinhin daemon` في Terminal لبدئه.';
  @override
  String get startDaemonMachine =>
      'لا يمكن لهذه النسخة من kinhin تثبيت daemon الخلفية. شغّل `kinhin daemon` في نافذة طرفية لبدئه.';
  @override
  String configProblem({required Object reason}) =>
      'تم حفظ تغيير إعداداتك لكن تعذّر تطبيقه: ${reason}. لا يزال الأسطول يستخدم الإعدادات السابقة.';
  @override
  String get updateDaemon => 'شغّل `kinhin daemon install` في الطرفية لاستخدام إصدار هذا التطبيق.';
  @override
  String get updateDaemonMachine => 'شغّل `kinhin daemon install` في نافذة طرفية لاستخدام إصدار هذا التطبيق.';
  @override
  String retry({required Object time}) => 'سيحاول kinhin التشغيل مجددًا من تلقاء نفسه في ${time}. لا يلزمك فعل أي شيء.';
  @override
  String get configChanged =>
      'جرى تغيير config.yaml خارج التطبيق ولم يُستخدم بعد. لا يزال الأسطول يستخدم الإعدادات السابقة.';
  @override
  String get useConfig => 'استخدام الإعدادات الجديدة';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$ar extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'هل تريد استخدام الإعدادات الجديدة الآن؟';
  @override
  String get message => 'الأسطول قيد التشغيل. تستمر مهامه ومثيلاته؛ ولا يتوقف أي منها.';
  @override
  String get confirm => 'استخدام الآن';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$ar extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إيقاف الأسطول؟';
  @override
  String get message =>
      'يؤدي هذا إلى إزالة كل المشغّلات وإلغاء أي مهمة تعمل عليها. للسماح للمهام الجارية بالانتهاء، أوقف الأسطول مؤقتًا بدلًا من ذلك.';
  @override
  String get confirm => 'إيقاف الأسطول';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$ar extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إيقاف الأسطول مؤقتًا؟';
  @override
  String get message => 'تنتهي المهام الجارية، لكن لن تبدأ مهام جديدة حتى تستأنف الأسطول.';
  @override
  String get confirm => 'إيقاف الأسطول مؤقتًا';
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
  @override
  String get messageMachine => 'يوقف هذا النسخة ويزيلها. تُلغى أي مهمة تعمل عليها.';
}

// Path: fleet.summary
class _Translations$fleet$summary$ar extends Translations$fleet$summary$en {
  _Translations$fleet$summary$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'الطابور ${queue} · المطلوب ${desired} · الحد ${cap}';
  @override
  String jobSlots({required Object n}) => 'خانات المهام: ${n}';
  @override
  String queueAge({required Object age}) => 'عمر الطابور ${age}';
  @override
  String checkingEvery({required Object seconds}) => 'يفحص كل ${seconds} ث';
  @override
  String slowed({required Object seconds, required Object reason}) => 'يفحص كل ${seconds} ث (${reason})';
  @override
  String get budgetLow => 'حصة API منخفضة';
  @override
  String rateLimit({required Object time}) =>
      'حصة API لدى المنصّة على وشك النفاد؛ أُبطئ الفحص إلى أن تتجدد عند ${time}.';
  @override
  String get host => 'المضيف';
  @override
  String queued({required Object repos}) => 'في الطابور: ${repos}';
  @override
  String running({required Object repos}) => 'قيد التشغيل: ${repos}';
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
  String jobs({required Object n, required Object names}) => 'المهام (${n}): ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent}%';
  @override
  String memory({required Object used}) => 'RAM ${used} GB';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
  @override
  String unisolated({required Object summary}) => '${summary} · غير معزول';
  @override
  late final _Translations$fleet$lane$isolation$ar isolation = _Translations$fleet$lane$isolation$ar._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$ar hostWarning = _Translations$fleet$lane$hostWarning$ar._(_root);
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
  @override
  String get unnamed => 'ينفّذ مهمة';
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
  String waiting({required Object time}) => 'ينتظر منذ ${time}';
  @override
  String more({required Object n}) => '${n} أخرى';
  @override
  String get noForges => 'لا توجد forges مرتبطة — الطابور سيبقى فارغًا دائمًا.';
  @override
  String get none => 'لا توجد مهام في الانتظار.';
  @override
  String get pinnedNote =>
      'تحصل المهام المثبّتة على الأولوية في خانة الـVM الحرة التالية عندما تستطيع بيئة تشغيلها استقبالها. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
  @override
  String get pinnedNoteMachine =>
      'تحصل المهام المثبّتة على الأولوية في خانة النسخة الحرة التالية عندما تستطيع بيئة تشغيلها استقبالها. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
  @override
  String get dragNote =>
      'اسحب المهام المثبّتة لتحديد أي بيئة تشغيل لها الأولوية على خانة الـVM الحرة التالية. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
  @override
  String get dragNoteMachine =>
      'اسحب المهام المثبّتة لتحديد أي بيئة تشغيل لها الأولوية على خانة النسخة الحرة التالية. وتظل المنصّة هي من تختار المهمة التي يأخذها المشغّل.';
  @override
  String move({required Object name}) => 'نقل ${name}';
}

// Path: fleet.eta
class _Translations$fleet$eta$ar extends Translations$fleet$eta$en {
  _Translations$fleet$eta$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الوقت المقدّر للطابور';
  @override
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'من ${n} مهمة منتهية',
    one: 'من مهمة منتهية واحدة',
    two: 'من مهمتين منتهيتين',
    few: 'من ${n} مهام منتهية',
    many: 'من ${n} مهمة منتهية',
    other: 'من ${n} مهمة منتهية',
  );
  @override
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'آخر ${n} يوم',
    one: 'آخر يوم',
    two: 'آخر يومين',
    few: 'آخر ${n} أيام',
    many: 'آخر ${n} يومًا',
    other: 'آخر ${n} يوم',
  );
  @override
  String get building => 'جارٍ جمع العيّنات';
  @override
  String get empty => 'لا بيانات بعد';
  @override
  String get off => 'متوقف';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
        n,
        zero: '≈ ${time} لإنهاء ${n} مهمة منتظرة',
        one: '≈ ${time} لإنهاء مهمة منتظرة واحدة',
        two: '≈ ${time} لإنهاء مهمتين منتظرتين',
        few: '≈ ${time} لإنهاء ${n} مهام منتظرة',
        many: '≈ ${time} لإنهاء ${n} مهمة منتظرة',
        other: '≈ ${time} لإنهاء ${n} مهمة منتظرة',
      );
  @override
  String get nothingToClear => 'الطابور فارغ — لا شيء لإنهائه';
  @override
  String get blocked => 'لا تقدير — لا مكان لتشغيل إحدى المهام المنتظرة';
  @override
  String typical({required Object mean, required Object median}) => 'المتوسط ${mean} · الوسيط ${median}';
  @override
  String recorded({required Object n, required Object needed}) => 'سُجّلت ${n} من ${needed} مهام منتهية';
  @override
  String buildingHint({required Object needed}) =>
      'يظهر التقدير بعد تسجيل العدد المطلوب من المهام المنتهية: ${needed}.';
  @override
  String get emptyHint => 'لم تُسجَّل مهام منتهية بعد. تظهر الأوقات مع انتهاء المهام.';
  @override
  String get offHint => 'اضبط eta.enabled: true في config.yaml لتسجيل أوقات المهام المنتهية.';
  @override
  late final _Translations$fleet$eta$confidence$ar confidence = _Translations$fleet$eta$confidence$ar._(_root);
  @override
  late final _Translations$fleet$eta$help$ar help = _Translations$fleet$eta$help$ar._(_root);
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
  String autoResumeCadence({required Object seconds}) =>
      'الاستئناف التلقائي مفعّل — يعيد فحص الطابور كل ${seconds} ث ويستأنف بمجرد أن يفرغ.';
  @override
  String active({required Object active, required Object capacity}) => '${active} من ‎${capacity} VMs نشطة.';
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
  @override
  String get stillPaused => 'لا يزال الأسطول متوقفًا مؤقتًا، فاستأنفه عندما تريد تشغيل مهام جديدة.';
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
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}.';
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
  String get readyInPart => 'كل ما فُحص يبدو سليمًا. افتح التشخيص لمعرفة ما لا يفحصه هذا الـ daemon.';
  @override
  String get notReady => 'kinhin ليس جاهزًا تمامًا. افتح التشخيص للتفاصيل.';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (و${more} أخرى)';
}

// Path: intents.failed
class _Translations$intents$failed$ar extends Translations$intents$failed$en {
  _Translations$intents$failed$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'لم يُعَدّ kinhin بعد. افتح kinhin لإكمال الإعداد.';
  @override
  String get busy => 'الأسطول قيد التشغيل أو الإيقاف بالفعل. حاول مرة أخرى بعد لحظات.';
  @override
  String get tooOld => 'يحتاج هذا الإجراء إلى daemon أحدث. حدّث الـ daemon لاستخدامه.';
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
  @override
  String get linux =>
      'على Linux صمد صندوق الحماية أمام مهام عدائية في حاوية سحابية. ولم يُجرَّب أي جهاز Linux فعلي بعد. تعمل المهمة في صندوق الحماية بصفتك المستخدم نفسه وتشارك الجهاز نواته، فلا تعطها إلا شيفرة تثق بها.';
}

// Path: isolation.reach
class _Translations$isolation$reach$ar extends Translations$isolation$reach$en {
  _Translations$isolation$reach$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ما الذي يمكن أن تصل إليه مهمة معزولة';
  @override
  String get details => 'التفاصيل';
  @override
  String get ownUser => 'بصفتك المستخدم نفسه (`isolation: shared`)';
  @override
  String get ownUserText =>
      'متغيرات برامجك الأخرى ووسائطها، والملفات خارج مجلدك الرئيسي مثل /Applications و /opt و /usr/local.';
  @override
  String get ownUserTextLinux =>
      'بقية النظام، مثل ‎/etc و‎/opt، حيث يستطيع مستخدمك قراءتها. المجلدات الرئيسية و‎/tmp و‎/run والأقراص الأخرى مخفية، باستثناء مجلد المهمة نفسها وأدواتها وما يحدده `allow_read:`‎.';
  @override
  String get kernel => 'النواة';
  @override
  String get kernelText => 'تشارك الجهاز نواته، مثل مهمة Docker، لذا يتيح استغلال ثغرة في النواة الخروج.';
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
      'فقط المضيفات المذكورة في `network:`‎. يمكن أن يُطلب من مضيف مسموح به مواقع أخرى يقدّمها، إلا إذا ضبطت المهمة `inspect_tls: true`.';
  @override
  String get closed => 'مغلق';
  @override
  String get closedText => 'الذاكرة المشتركة مرفوضة، وخطاف git الذي تزرعه مهمة يبقى داخل تشغيلها.';
  @override
  String get closedTextLinux =>
      'لا ترى إلا عملياتها وذاكرتها المشتركة وشبكتها، ولا تستطيع فتح Unix sockets، بما فيها الخاص بـ Docker.';
  @override
  String get guide => 'اقرأ دليل العزل';
}

// Path: isolation.levels
class _Translations$isolation$levels$ar extends Translations$isolation$levels$en {
  _Translations$isolation$levels$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'مستوى العزل';
  @override
  String get subtitle => 'ما تستطيع المهمة رؤيته ولمسه. يُضبط في config.yaml.';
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
  String get title => 'مهام CI';
  @override
  String get fleet => '`isolation:`‎ للأسطول كله';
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
  String get gvisor => 'gVisor ‏(runsc) لحاويات strict';
  @override
  String get gvisorDetail =>
      'يشغّل كل مهمة حاوية في وضع strict تحت gVisor، وهي نواة في مساحة المستخدم. أبطأ، مع سطح هجوم أصغر للنواة.';
  @override
  String get gvisorMissing => 'غير متاح: لم يُعثر على بيئة runsc على هذا الـ Mac. ثبّت gVisor لتفعيل هذا.';
  @override
  String get gvisorMissingMachine => 'غير متاح: لم يُعثر على بيئة runsc على هذا الجهاز. ثبّت gVisor لتفعيل هذا.';
  @override
  String get gvisorOff => 'عُثر على runsc. يفعّل `docker.runtime_sandbox: gvisor` في config.yaml هذا الخيار.';
  @override
  String get gvisorNotChecked =>
      'لم يُفحص: لا يوضح الـ daemon ما إذا كانت بيئة runsc موجودة. يفعّل `docker.runtime_sandbox: gvisor` في config.yaml هذا الخيار.';
  @override
  String get unsetMeans =>
      'عدم الضبط يعني strict: ينفّذ كل مشغّل مهمة واحدة أيًّا كان مصدرها. وفي حساب يضم مستودعات كثيرة، لا يخففه إلا `isolation:`‎ الخاص بالحساب أو الذي في المستوى الأعلى.';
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
  String unreachable({required Object host}) =>
      'يوجد ${host} على هذا الجهاز أو على شبكة خاصة لا يستطيع مشغّل strict الوصول إليها، لذا لن يتمكن من التسجيل أبدًا.';
  @override
  String get overridden =>
      'يطلب مشروع أو مسار في config.yaml المستوى strict، لذا لن يغيّر مستوى آخر لهذا الحساب شيئًا.';
  @override
  String get trust => 'اختيار `shared` أو `none` يعني أنك تثق بكل ما يشغّله هذا الحساب.';
}

// Path: isolation.runners
class _Translations$isolation$runners$ar extends Translations$isolation$runners$en {
  _Translations$isolation$runners$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المشغّلات لكل VM في وضع strict';
  @override
  String get subtitle => 'runners_per_vm في config.yaml. متوقف افتراضيًا.';
  @override
  String get label => 'المشغّلات لكل VM';
  @override
  String get help =>
      'من 1 إلى 8. عند 1، لكل مهمة VM خاص بها. وفوق 1، تتشارك المشغّلات VM واحدًا من Tart بصفة مستخدمين ضيوف منفصلين. ولا يوجد حدّ VM بين تلك المهام.';
  @override
  String get held => 'مثبّت على 1';
  @override
  String get shared => 'تتشارك المشغّلات كل VM. وتتشارك تلك المهام شبكة النظام الضيف وقرصه وذاكرته ونواته.';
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
  String get title => 'ملف تعريف صندوق الحماية';
  @override
  String get subtitle =>
      'تختار المهمة واحدًا باستخدام `profile:`‎، وتضيف المضيفين باستخدام `network:`‎ والمسارات باستخدام `allow_read:`‎.';
  @override
  String get canWrite => 'تستطيع الكتابة في';
  @override
  String get cannotRead => 'لا تستطيع قراءة';
  @override
  String get otherRuns => 'مجلدات المهام الأخرى';
  @override
  String get stillReadable => 'يظل بالإمكان قراءة مجلد التشغيل نفسه وأدواته وما يسميه `allow_read:`‎.';
  @override
  String get sharedTemp => 'يفتح هذا الملف الشخصي المجلد المؤقت الذي تتشاركه تطبيقاتك: استخدمه للشيفرة التي تثق بها.';
  @override
  String get hosts => 'المضيفات المسموح بها على الشبكة';
  @override
  String get noNetwork => 'لا شبكة.';
  @override
  String get noSimulator => 'لا يتوفر iOS Simulator ولا توقيع الشيفرة بسلسلة مفاتيح تسجيل الدخول.';
}

// Path: isolation.cache
class _Translations$isolation$cache$ar extends Translations$isolation$cache$en {
  _Translations$isolation$cache$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ذاكرة toolchains المؤقتة المشتركة';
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
  String get title => 'محرّك صندوق الحماية';
  @override
  String get subtitle =>
      'يستخدم kinhin‏ sandbox-runtime ‏(srt) من Anthropic، وهو مشروع مفتوح المصدر في مرحلة تجريبية، لبناء صندوق الحماية.';
  @override
  String get missing => 'لا يمكن بدء المهام المعزولة إلى أن يُثبَّت كل ما يلي.';
  @override
  String get notReady => 'لا يمكن بدء المهام المعزولة إلى أن يصبح كل ما يلي جاهزًا.';
  @override
  String get install => 'تثبيت';
  @override
  String get installFailed => 'تعذّر بدء التثبيت';
  @override
  String get copyCommand => 'نسخ الأمر';
  @override
  String minimum({required Object version}) => 'يحتاج إلى ${version} أو أحدث';
  @override
  String get seatbelt => 'تستخدم صناديق الحماية Seatbelt من Apple، الذي أوقفت Apple التوصية به لكنها لا تزال توفّره.';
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
  @override
  String get waiting => 'في انتظار مسؤول: يطلب macOS اسمًا وكلمة مرور. يمكنك متابعة استخدام kinhin في هذه الأثناء.';
  @override
  String get fixed => 'لا يستطيع هذا الـ daemon تغيير هذا الإعداد بعد.';
  @override
  String get failed => 'لم يتغيّر الإعداد';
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
  String get perTask => 'مستخدمون مؤقتون لكل مهمة';
  @override
  String get perTaskYes => 'Doctor: تحصل كل مهمة على مستخدم macOS جديد، يُحذف عند انتهائها.';
  @override
  String get perTaskNo => 'Doctor: لا يستطيع هذا الـ Mac إنشاء مستخدمين لكل مهمة.';
  @override
  String get perTaskUnknown => 'لم يفحص Doctor هذا بعد. شغّل kinhin doctor لمعرفة ذلك.';
  @override
  String get available => 'متاح';
  @override
  String get notAvailable => 'غير متاح';
  @override
  String get notChecked => 'لم يُفحص';
  @override
  String get removeHint => 'لا يثبّتهم التطبيق ولا يزيلهم. لإزالتهم مع مجلداتهم الرئيسية، شغّل هذا الأمر في الطرفية:';
  @override
  String get installHint => 'لا يثبّتهم التطبيق. شغّل هذه الأوامر بنفسك.';
  @override
  String get ready => 'مستخدمو صندوق الحماية مثبّتون.';
  @override
  String get checking => 'جارٍ التحقق من مستخدمي صندوق الحماية…';
  @override
  String get unknown =>
      'لم يُفحص: لا يوضح الـ daemon ما إذا كان مستخدمو صندوق الحماية مثبّتين. تُرفض مهام strict المعزولة إلى أن يُثبَّتوا.';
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
  String get titleMachine => 'Host (هذا الجهاز)';
  @override
  String get subtitle => 'المهام والمسارات التي تعمل مباشرة على جهاز Mac الخاص بك.';
  @override
  String get subtitleMachine => 'المهام والمسارات التي تعمل مباشرة على هذا الجهاز.';
  @override
  String get unisolated => 'غير معزول';
  @override
  String refused({required Object route}) =>
      'لا يستطيع kinhin بعد تشغيل مشغّل CI في صندوق حماية، لذا لا يبدأ أي مشغّل Host (يطلب ${route} العزل).';
  @override
  String refusedRoute({required Object pattern}) => 'مسار Host ‏${pattern}';
  @override
  String get warning => 'تعمل مسارات Host دون عزل. سيشغّلها إصدار قادم في صندوق حماية، وهو ما سيمنع:';
  @override
  String get blocksHooks => 'تثبيت git hooks، وكتابة ‎.gitconfig أو ملفات بدء الـ shell في مجلد عمل المهمة';
  @override
  String get blocksKeys => 'قراءة ‎~/.ssh وسلسلة مفاتيح تسجيل الدخول، وبالتالي لا توقيع للشيفرة بهوية محفوظة هناك';
  @override
  String get blocksKeysMachine => 'قراءة ‎~/.ssh وبيانات الاعتماد الأخرى للمستخدم';
  @override
  String get blocksDocker => 'استخدام Docker';
  @override
  String get blocksSimulator => 'محاكي iOS';
  @override
  String get blocksWrites => 'الكتابة خارج مجلد المهمة نفسها';
  @override
  String get blocksNetwork => 'الوصول عبر الشبكة إلى مضيفات غير مدرجة في قائمة السماح';
  @override
  String get nothing => 'لا شيء مضبوط للعمل دون عزل على هذا الـ Mac.';
  @override
  String get nothingMachine => 'لا شيء مضبوط للعمل دون عزل على هذا الجهاز.';
}

// Path: menu.app
class _Translations$menu$app$ar extends Translations$menu$app$en {
  _Translations$menu$app$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'حول Kinhin';
  @override
  String get hide => 'إخفاء Kinhin';
  @override
  String get hideOthers => 'إخفاء الآخرين';
  @override
  String get showAll => 'إظهار الكل';
  @override
  String get quit => 'إنهاء Kinhin';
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
  String get pending => 'في الطابور';
  @override
  String get running => 'قيد التشغيل';
  @override
  String get succeeded => 'نجحت';
  @override
  String get failed => 'فشلت';
  @override
  String get skipped => 'تم تخطيها';
  @override
  String get cancelled => 'أُلغي';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$ar extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'مشكلة في الإعداد';
  @override
  String banner({required Object reason}) => 'في config.yaml مشكلة — ${reason}. أصلحها عبر تحرير YAML…';
  @override
  String get readOnly => 'السعة والتوجيه للقراءة فقط إلى أن يُحمَّل config.yaml.';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$ar extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'سعة الأسطول';
  @override
  String get subtitle => 'تنطبق على كل بيئات التشغيل. تبقى التغييرات معلّقة إلى أن تضغط «تطبيق».';
  @override
  String get maxRunners => 'أكبر عدد من VMs في وقت واحد';
  @override
  String get maxRunnersMachine => 'أكبر عدد من النسخ في وقت واحد';
  @override
  String get minRunners => 'أقل عدد مُبقى جاهزًا';
  @override
  String get runnersPerVm => 'المهام لكل VM';
  @override
  String get runnersPerVmMachine => 'المهام لكل نسخة';
  @override
  String get pollInterval => 'البحث عن مهام كل (ث)';
  @override
  String get autoResume => 'الاستئناف من تلقاء نفسه عندما يصبح الطابور فارغًا';
  @override
  String get ephemeral => 'VM جديدة لكل مهمة (موصى به)';
  @override
  String get ephemeralMachine => 'نسخة جديدة لكل مهمة (موصى به)';
  @override
  String get eachVm => 'كل VM';
  @override
  String get eachVmMachine => 'كل نسخة';
  @override
  String get cpuCores => 'أنوية CPU';
  @override
  String get memory => 'الذاكرة (GB)';
  @override
  String get keepFreeMac => 'المتروك متاحًا لجهاز Mac الخاص بك';
  @override
  String get keepFreeOther => 'المتروك متاحًا لهذا الجهاز';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'القرص (GB)';
  @override
  String get sharesMacOs =>
      'تتشارك المهام كل VM من macOS في وضع strict كمستخدمين ضيوف منفصلين بدون sudo، ولا توجد حدود VM بينها. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
  @override
  String heldByAccounts({required Object names}) =>
      'مثبّت على 1: لا يمكن لـ ${names} مشاركة VM في وضع strict، لذلك تنفّذ كل VM وكل حاوية مهمة واحدة.';
  @override
  String heldByAccountsMachine({required Object names}) =>
      'مثبّت على 1: لا يمكن لـ ${names} مشاركة نسخة في وضع strict، لذلك تنفّذ كل حاوية مهمة واحدة.';
  @override
  String get noMacOsVm =>
      'مثبّت على 1: لا يشارك وضع strict إلا أجهزة VM من macOS. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.';
  @override
  String get noMacOsVmMachine => 'مثبّت على 1: في وضع strict تنفّذ كل حاوية مهمة واحدة.';
  @override
  String get pollIntervalShort => 'البحث كل (ث)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$ar extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => 'إبقاء خاملة';
  @override
  String get warmVms => 'VMs المهيّأة';
  @override
  String get warmHint => 'مُقلعة لكن غير مسجّلة؛ بما لا يتجاوز «أكبر عدد من VMs في وقت واحد»';
  @override
  String get vmsKeptReady => 'VMs جاهزة';
  @override
  String macOsLimit({required Object n}) => 'يسمح macOS بعدد ${n} من VMs لكل Mac عبر كل الصور';
  @override
  String get defaultPoolHint => 'يستخدمه المجمّع الافتراضي';
  @override
  String get withoutRestart => 'يسري دون إعادة تشغيل';
  @override
  String exceedsMost({required Object n}) => 'يتجاوز «أكبر عدد في وقت واحد» (${n})';
  @override
  String exceedsFleet({required Object n}) => 'يتجاوز «أكبر عدد من VMs في وقت واحد» (${n})';
  @override
  String exceedsFleetMachine({required Object n}) => 'يتجاوز «أكبر عدد من النسخ في وقت واحد» (${n})';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      'مجموع «إبقاء خاملة» هو ${total}، أي أكثر من «أكبر عدد من VMs في وقت واحد» (${n})';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      'مجموع «إبقاء خاملة» هو ${total}، أي أكثر من «أكبر عدد من النسخ في وقت واحد» (${n})';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String get none => 'لا تغييرات غير مطبّقة';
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
  String get subtitle => 'مجموع الحصص دائمًا 100%. اسحب أو اكتب رقمًا؛ اقفل مجمّعًا للحفاظ على حصته.';
  @override
  String get single => 'بيئة تشغيل واحدة فقط مفعّلة، فلا شيء للتقسيم. فعّل بيئة أخرى لتقاسم السعة.';
  @override
  String get afterApply => 'تتحدّث أعداد الـ instances بعد أن تضغط «تطبيق»';
  @override
  String get lock => 'قفل';
  @override
  String get unlock => 'إلغاء القفل';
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
  String cap({required Object n}) => 'الحد ${n}';
  @override
  String get noCap => 'لا ينطبق';
  @override
  String summary({required Object parts}) => 'توزيع السعة: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'الحد الأقصى ${limit} — ${name} مقفل.';
  @override
  String cappedMany({required Object limit, required Object names}) => 'الحد الأقصى ${limit} — ${names} مقفلة.';
  @override
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
        n,
        zero: 'حد ${name} هو 0 بهذا التقسيم — لن يحصل ${n} مسار إليه على مشغّل أبدًا',
        one: 'حد ${name} هو 0 بهذا التقسيم — لن يحصل مسار واحد إليه على مشغّل أبدًا',
        two: 'حد ${name} هو 0 بهذا التقسيم — لن يحصل مساران إليه على مشغّل أبدًا',
        few: 'حد ${name} هو 0 بهذا التقسيم — لن تحصل ${n} مسارات إليه على مشغّل أبدًا',
        many: 'حد ${name} هو 0 بهذا التقسيم — لن يحصل ${n} مسارًا إليه على مشغّل أبدًا',
        other: 'حد ${name} هو 0 بهذا التقسيم — لن يحصل ${n} مسار إليه على مشغّل أبدًا',
      );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$ar extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'جاهز';
  @override
  String missing({required Object tool}) => '${tool} غير موجود';
  @override
  String get needsAttention => 'يحتاج إلى انتباه';
  @override
  String get kDefault => 'افتراضي';
  @override
  String get unisolated => 'غير معزول';
  @override
  String enable({required Object name}) => 'تفعيل مجمّع ${name}';
  @override
  String get staysOn => 'تبقى بيئة التشغيل الافتراضية، أو بيئة تشغيل يستخدمها مسار، مفعّلة.';
  @override
  String get installContainerFirst => 'ثبّت Apple container لتفعيل هذا.';
  @override
  String get dockerOptional => 'Docker غير مثبّت — اختياري.';
  @override
  String get openDocker => 'فتح Docker';
  @override
  String get openDockerFailed => 'تعذّر فتح Docker';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$ar extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'خدمة الحاويات';
  @override
  String get installed => 'مثبّت ✓';
  @override
  String get serviceRunning => 'الخدمة تعمل';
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
  @override
  String get startFailed => 'تعذّر تشغيل خدمة الحاويات';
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
      'يُنزّل تجهيز صورة macOS ويخزّن حوالي ‎${gb} GB ويستغرق نحو ${time}، مرة واحدة. يمكنك بدء الأسطول أثناء ذلك: يستمر في الخلفية وتبدأ مهام macOS عند انتهائه. بيئات Linux أصغر بكثير.';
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
  late final _Translations$runtimesPage$image$problem$ar problem = _Translations$runtimesPage$image$problem$ar._(_root);
  @override
  String get byHand => 'لا يستطيع التطبيق بناء الصور على هذا النظام بعد. يبني هذا الأمر الصورة في الطرفية.';
  @override
  String get missingByHand =>
      'صورة المشغّل غير موجودة بعد، لذا لا يمكن بدء المهام. يبنيها هذا الأمر في الطرفية؛ وسيراها التطبيق عند اكتمالها.';
  @override
  String get startFailed => 'تعذّر بناء الصورة';
  @override
  String get costTime => 'من 20 إلى 60 دقيقة';
  @override
  String get noTartImages =>
      'لا يستطيع هذا الإصدار من kinhin إنشاء صور Tart. يمكنه استخدام صورة موجودة على جهاز Mac هذا: اكتب اسمها في config.yaml. يعرضها هذا الأمر.';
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
  @override
  String get linuxTitle => 'إعادة بناء صورة Linux؟';
  @override
  String get linuxMessage => 'يستغرق هذا وقتًا ويوقف مهام Linux الجديدة مؤقتًا.';
  @override
  String get linuxConfirm => 'إعادة بناء صورة Linux';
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
  String exists({required Object name}) => 'توجد صورة باسم “${name}” بالفعل.';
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
  String get toggle => 'خدمة مهام Linux أيضًا عبر tart ‏(VM بنظام Linux)';
  @override
  String get hint => 'يخدم Tart Linux المهام بعد إزالة الوسم macos.';
  @override
  String get base => 'صورة Linux الأساسية';
  @override
  String get chosenBelow =>
      'يخدم tart مهام Linux — تُختار صورته الأساسية أدناه. أضف صورة macOS ضمن «المزيد من الصور» كي يبقى لمهام macOS مكان تعمل فيه.';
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
  @override
  String get nativeAmd64 => 'amd64 (أصلي)';
  @override
  String get emulatedArm64 => 'arm64 (محاكاة)';
  @override
  String get platform => 'المنصة';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      'تحصل كل مهمة على حاوية Windows داخل VM صغيرة خاصة بها (عزل Hyper-V). حوّل Docker Desktop أولًا إلى حاويات Windows: فهو يشغّل إما حاويات Linux أو حاويات Windows. لا يملك kinhin جدار حماية لها بعد، لذلك يرفضها isolation: strict؛ اضبطه على shared. يؤدي التبديل بين Linux وWindows إلى إعادة ضبط الصورة وصورتها الأساسية.';
  @override
  String get mostAtOnce => 'أكبر عدد في وقت واحد';
  @override
  String get emulationNotice =>
      'يعمل linux/amd64 بالمحاكاة على Apple Silicon ‏(Rosetta إذا كانت مفعّلة في Docker Desktop، وإلا QEMU). توقّع مهام أبطأ (قد يكون QEMU أبطأ بعدة مرات)، وتفشل بعض البرامج تحت المحاكاة: JIT، وبعض عمليات بناء Go/Java/.NET، وكل ما يستخدم تعليمات CPU غير مدعومة. فضّل linux/arm64 ما لم تحتج مهمة إلى x86_64. يوفّر المحاكاة مزوّد Docker لديك؛ ولا يضبطها kinhin.';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'يعمل linux/${other} بالمحاكاة (QEMU) على هذا الجهاز. توقّع مهام أبطأ بعدة مرات، وتفشل بعض البرامج تحت المحاكاة: JIT، وبعض عمليات بناء Go/Java/.NET، وكل ما يستخدم تعليمات CPU غير مدعومة. فضّل linux/${native} ما لم تحتج مهمة إلى ${other}.';
  @override
  String get rebuildAfter => 'أعد بناء صورة Docker بعد تغيير المعمارية.';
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
  String get built => 'مبنية';
  @override
  String get notBuilt => 'غير مبنية';
  @override
  String get off => 'متوقف';
  @override
  String get kDefault => 'الافتراضي';
  @override
  String size({required Object cpus, required Object memory}) => '‎${cpus} vCPU · ‎${memory} GB';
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
      'لم تُبنَ بعد، لذا تنتظر مهامه. لا يستطيع هذا الإصدار من kinhin بناءها، ويستطيع ذلك إصدار Swift لأجهزة Mac: kinhin image prepare --container --pool ${name}';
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
  String get labels => 'الوسوم';
  @override
  String get labelsHint => 'مثلًا linux, big';
  @override
  String get cpus => 'المعالجات';
  @override
  String get most => 'أكبر عدد في وقت واحد';
  @override
  String get idleFloor => 'الحد الأدنى للخاملة';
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
  String get flags => 'خيارات التشغيل (واحد في كل سطر)';
  @override
  String get help =>
      'اترك الحقل فارغًا لاستخدام قيمة القسم container:. تأخذ خيارات التشغيل وسيطة واحدة في كل سطر. تحمل مشغّلات المجمّع أيضًا الوسم kinhin-container-<name>. لا يستطيع هذا الإصدار من kinhin بناء صورة مجمّع، ويستطيع ذلك إصدار Swift لأجهزة Mac: kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$ar problem =
      _Translations$runtimesPage$poolSheet$problem$ar._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$ar extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac => 'يشغّل المهام مباشرة على جهاز Mac الخاص بك، دون عزل. لا تستخدمه إلا المسارات التي تضيفها.';
  @override
  String get detailOther => 'يشغّل المهام مباشرة على هذا الجهاز، دون عزل. لا تستخدمه إلا المسارات التي تضيفها.';
  @override
  String get noSwitch => 'لا مفتاح تفعيل — أضف مسارًا إلى مستودع تثق به. يحتاج كل مسار Host إلى موافقة صريحة.';
  @override
  String get rights => 'تستطيع مهمة كهذه قراءة رموز kinhin، واستخدام Docker إذا كان مستخدمك يستطيع ذلك.';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$ar extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'المسارات';
  @override
  String get subtitle => 'أرسل مستودعًا، أو سير عمل واحدًا، إلى بيئة تشغيل.';
  @override
  String get add => 'إضافة مسار…';
  @override
  String get none => 'لا توجد مسارات — تستخدم كل مهمة المجمّع الافتراضي.';
  @override
  String removeNamed({required Object pattern}) => 'إزالة المسار ${pattern}';
  @override
  String get workflow => '(سير عمل)';
  @override
  String get defaultRuntime => 'المهام التي لا مسار لها تعمل على';
  @override
  String get defaultHelp => 'يُبقي المجمّع الافتراضي أيضًا على الحصة التي تتركها المجمّعات الأخرى.';
  @override
  String unmatched({required Object name}) => 'المهام غير المطابقة ← ${name}';
  @override
  String get fleetLabels => 'الوسوم الأساسية للأسطول (كل مشغّل)';
  @override
  String get containerLabels => 'وسوم إضافية للحاويات';
  @override
  String get labelsHelp => 'يجب أن تطلب المهام مجموعة جزئية من هذه عبر runs-on.';
  @override
  String get yamlHelp => 'كل إعداد ليس له عنصر تحكم موجود في config.yaml.';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$ar extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إضافة مسار';
  @override
  String get subtitle =>
      'أرسل مستودعًا، أو سير عمل واحدًا، إلى بيئة تشغيل. استخدم owner/repo أو owner/repo@Workflow Name.';
  @override
  String get pattern => 'نمط المستودع أو سير العمل';
  @override
  String get patternHint => 'acme/api  أو  acme/api@Workflow Name';
  @override
  String get runtime => 'بيئة التشغيل';
  @override
  String get consentMac => 'Host فقط: شغّل شيفرة هذا المستودع مباشرة على Mac الخاص بي، دون عزل';
  @override
  String get consentOther =>
      'لـ Host فقط: تشغيل شيفرة هذا المستودع مباشرة على هذا الجهاز، دون عزل. تستطيع مهمة كهذه قراءة رموز kinhin، واستخدام Docker إذا كان مستخدمك يستطيع ذلك.';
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
  @override
  String get help => 'لا يُحفظ إلا إذا أمكن تحميله. يُعاد تشغيل الأسطول عند الحاجة.';
  @override
  String get changed =>
      'لم يُحفظ: تغيّر config.yaml منذ أن فتحته. احفظ مرة أخرى لاستبدال ذلك التغيير بهذا النص، أو ألغِ وافتحه من جديد لرؤيته.';
  @override
  String masked({required Object mask}) =>
      'تمثّل ${mask} قيمة مخفية. اتركها كما هي للاحتفاظ بتلك القيمة، أو اكتب قيمة جديدة.';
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
  String byHand({required Object tool}) =>
      'لا يستطيع kinhin بعد تثبيت ${tool} من التطبيق على هذا النظام. ثبّته بنفسك: سيراه التطبيق بمجرد وجوده.';
  @override
  String get inTerminal => 'يحتاج هذا إلى كلمة مرورك، لذا شغّله بنفسك في الطرفية.';
  @override
  String get prepareImage => 'تنزيل الصورة الأساسية بعد ذلك';
  @override
  String get prepareImageCost => 'نحو ‎60 GB؛ يستغرق من 20 إلى 60 دقيقة.';
  @override
  String get copyCommand => 'نسخ الأمر';
  @override
  String get copied => 'تم النسخ';
  @override
  String get openGuide => 'فتح الدليل';
  @override
  String get install => 'تثبيت';
  @override
  String get startFailed => 'تعذّر بدء التثبيت';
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
  String get subtitle => 'اختر كيف يشغّل هذا الـ Mac مهام Linux. يمكنك تغيير ذلك لاحقًا في بيئات التشغيل.';
  @override
  String get tart => 'Tart (VM بنظام Linux)';
  @override
  String get containerSummary =>
      'عزل بمستوى VM، بدون daemon، كثافة عالية، ‎8 GB لكل instance — صورة مبنية على Debian/Ubuntu فقط، بدون amd64، تجريبي.';
  @override
  String get dockerSummary =>
      'أعلى كثافة إذا كان مزوّد Docker يعمل بالفعل؛ amd64 عبر المحاكاة مع تحفظات JIT/Go/Java/.NET؛ نواة مشتركة.';
  @override
  String get tartSummary =>
      'تحكم كامل: توزيعتك ووحدات النواة وsudo طويل؛ أقل كثافة، ‎50 GB لكل instance، يحتاج إلى ISO أو صورة منشورة.';
  @override
  String get containerNeeds => 'أداة container من Apple (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop أو OrbStack أو colima';
  @override
  String get tartNeeds => 'tart (لـ VMs بنظام macOS أيضًا)';
  @override
  String get startInstall => 'بدء التثبيت';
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
  @override
  String get system => 'مثل النظام';
  @override
  String notKept({required Object reason}) => 'يسري هذا إلى أن تنهي kinhin، لكن تعذّر حفظه: ${reason}';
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
  String get noMenuBarMachine => 'سطح المكتب هذا لا يعرض أيقونات في شريط النظام. في GNOME يضيفها ملحق AppIndicator.';
  @override
  String get atLogin => 'تشغيل kinhin عند تسجيل الدخول';
  @override
  String get notInstalled => 'ينطبق على تطبيق kinhin.app المثبّت.';
  @override
  String get notInstalledMachine => 'ينطبق على التطبيق المثبّت.';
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
  String get unversioned => 'نسخة تطوير';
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
  String get elsewhere => 'لا تحدّث هذه النسخة نفسها. حدّثها بالطريقة التي ثبّتّها بها.';
  @override
  String get check => 'التحقق من وجود تحديثات…';
  @override
  String get install => 'تثبيت التحديث…';
  @override
  String get badge => 'يتوفر تحديث';
  @override
  String badgeHint({required Object version}) => 'يتوفر تحديث — kinhin ${version}';
  @override
  String get automatic => 'التحقق من وجود تحديثات تلقائيًا';
  @override
  String get byPackage => 'نزّل الحزمة من صفحة الإصدار. ثم شغّل هذا في نافذة طرفية، في مجلد التنزيل.';
  @override
  String get byCommand => 'شغّل هذا في نافذة طرفية لتثبيته.';
  @override
  String get releasePage => 'صفحة الإصدار';
  @override
  String downloading({required Object version}) => 'جارٍ تنزيل kinhin ${version}…';
  @override
  String installing({required Object version}) => 'جارٍ تثبيت kinhin ${version}…';
  @override
  String get cannotStop => 'لم يعد بالإمكان إيقاف هذا. قد يطلب النظام إذنك.';
  @override
  String installed({required Object version}) => 'ثُبّت kinhin ${version}. أعد تشغيل kinhin لاستخدامه.';
  @override
  String daemonOld({required Object reason}) => 'لا يزال الـ daemon بالإصدار القديم لأنه لم يُعَد تشغيله: ${reason}';
  @override
  String notInstalled({required Object reason}) => 'لم يُثبَّت التحديث: ${reason}';
  @override
  String get cancelled => 'أُلغي التحديث. لم يتغيّر شيء.';
  @override
  String confirmTitle({required Object version}) => 'تثبيت kinhin ${version}؟';
  @override
  String get confirmMessage => 'يُعاد تشغيل الـ daemon بالإصدار الجديد. تستمر مهام الأسطول.';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: '${n} من عمليات تشغيل المهام جارية. ينتظر الـ daemon انتهاءها قبل إعادة تشغيله.',
    one: 'تشغيل مهمة واحد جارٍ. ينتظر الـ daemon انتهاءه قبل إعادة تشغيله.',
    two: 'عمليتا تشغيل مهام جاريتان. ينتظر الـ daemon انتهاءهما قبل إعادة تشغيله.',
    few: '${n} من عمليات تشغيل المهام جارية. ينتظر الـ daemon انتهاءها قبل إعادة تشغيله.',
    many: '${n} من عمليات تشغيل المهام جارية. ينتظر الـ daemon انتهاءها قبل إعادة تشغيله.',
    other: '${n} من عمليات تشغيل المهام جارية. ينتظر الـ daemon انتهاءها قبل إعادة تشغيله.',
  );
  @override
  String get restart => 'إعادة تشغيل kinhin';
  @override
  String get restartTitle => 'إعادة تشغيل kinhin؟';
  @override
  String get restartMessage => 'لا يزال عمل ينفذه التطبيق نفسه جاريًا، مثل تثبيت أداة. سيتوقف.';
  @override
  String get restartFailed => 'تعذّرت إعادة تشغيل kinhin';
  @override
  String restartByHand({required Object reason}) => 'أنهِ kinhin وافتحه مجددًا. ${reason}';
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
  String get subtitleMachine => 'استخدم `kinhin` في نافذة طرفية.';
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
  String get noFolderMachine => 'لا يوجد مجلد قابل للكتابة: ‎/usr/local/bin أو ‎~/.local/bin.';
  @override
  String get notBundled => 'متاح في تطبيق kinhin.app المثبّت.';
  @override
  String get notBundledMachine => 'متاح في التطبيق المثبّت.';
  @override
  String get needsMove => 'انقل kinhin إلى مجلد التطبيقات أولاً.';
  @override
  String get install => 'تثبيت أداة سطر الأوامر';
  @override
  String get useThisCopy => 'استخدام هذه النسخة';
  @override
  String get pathHint => 'إذا لم يعثر الطرفية على kinhin، فأضف ~/.local/bin إلى PATH.';
  @override
  String get pathHintMachine => 'إذا لم تعثر نافذة الطرفية على kinhin، فأضف ~/.local/bin إلى PATH.';
  @override
  String get failed => 'تعذّر إنشاء الرابط';
}

// Path: settings.files
class _Translations$settings$files$ar extends Translations$settings$files$en {
  _Translations$settings$files$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'الملفات';
  @override
  String get subtitle => 'يُحفظ كل ما هنا في config.yaml — افتحه للإعدادات التي ليس لها عنصر تحكم.';
  @override
  String get logs => 'السجلات';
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
  String get subtitle => 'إرسال المقاييس والـ traces إلى المجمِّع الخاص بك';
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
  String get prometheusUrl => 'عنوان URL لـ Prometheus';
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
  String ago({required Object time}) => 'قبل ${time}';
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

// Path: settings.alerts
class _Translations$settings$alerts$ar extends Translations$settings$alerts$en {
  _Translations$settings$alerts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'التنبيهات';
  @override
  String get subtitle => 'Webhooks لحالات الفشل وأحداث الإصلاح الذاتي';
  @override
  String get send => 'إرسال التنبيهات';
  @override
  String get allEvents => 'كل الأحداث';
  @override
  String get test => 'اختبار';
  @override
  String get none => 'لا webhooks بعد. أضف واحدًا لبدء تلقي التنبيهات.';
  @override
  String get add => 'إضافة webhook…';
  @override
  String get turnedOn => 'تم تفعيل التنبيهات في config.yaml.';
  @override
  String get turnedOff => 'تم إيقاف التنبيهات في config.yaml.';
  @override
  String removed({required Object name}) => 'تمت إزالة webhook ‏${name}.';
  @override
  String saved({required Object name}) => 'تم حفظ webhook ‏${name}.';
  @override
  String tested({required Object name}) => 'أُرسل تنبيه اختباري إلى ${name}.';
  @override
  String testFailed({required Object name, required Object reason}) => 'فشل الاختبار إلى ${name} — ${reason}';
  @override
  String get hintMac =>
      'تُحفظ عناوين URL للـ webhooks في config.yaml وتُعرض هنا دون مسارها. تُحفظ الرموز في Keychain، وليس في الملف أبدًا.';
  @override
  String get hint =>
      'تُحفظ عناوين URL للـ webhooks في config.yaml وتُعرض هنا دون مسارها. تُحفظ الرموز في مخزن بيانات الاعتماد في النظام، وليس في الملف أبدًا.';
}

// Path: settings.webhook
class _Translations$settings$webhook$ar extends Translations$settings$webhook$en {
  _Translations$settings$webhook$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'إضافة webhook';
  @override
  String get editTitle => 'تحرير webhook';
  @override
  String get name => 'الاسم';
  @override
  String get format => 'التنسيق';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => 'اتركه فارغًا للاحتفاظ بعنوان URL المحفوظ';
  @override
  String get token => 'الرمز';
  @override
  String get tokenHintMac => 'رمز bearer اختياري، يُحفظ في Keychain';
  @override
  String get tokenHint => 'رمز bearer اختياري، يُحفظ خارج config.yaml';
  @override
  String get minSeverity => 'الحد الأدنى للخطورة';
  @override
  String get defaultSeverity => 'الافتراضي';
  @override
  String get events => 'الأحداث';
  @override
  String get allEvents => 'كل أنواع الأحداث';
  @override
  String get noEvents => 'اختر نوع حدث واحدًا على الأقل، أو اخترها كلها.';
  @override
  String tokenNotStored({required Object reason}) => 'حُفظ الـ webhook، لكن تعذّر حفظ الرمز — ${reason}';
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
  String get subtitle => 'يعمل الأسطول في خدمة خلفية تستمر في العمل بعد إنهاء kinhin.';
  @override
  String get installed => 'مثبّت';
  @override
  String get yes => 'نعم';
  @override
  String get no => 'لا';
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
  String get restartFailed => 'تعذّرت إعادة تشغيل الـ daemon';
  @override
  String get installFailed => 'تعذّر تثبيت الـ daemon';
  @override
  String get uninstallFailed => 'تعذّر إلغاء تثبيت الـ daemon';
  @override
  String get uninstallHint =>
      'يؤدي إلغاء التثبيت إلى إيقاف الأسطول. سيثبّت kinhin الـ daemon مجددًا عند فتحه في المرة القادمة.';
  @override
  String get confirmTitle => 'إلغاء تثبيت الـ daemon؟';
  @override
  String get confirmMessage =>
      'يتوقف الأسطول وتُحذف أجهزته الافتراضية وتُلغى المهام الجارية. سيثبّت kinhin الـ daemon مجددًا عند فتحه في المرة القادمة.';
  @override
  String get confirmMessageMachine =>
      'يتوقف الأسطول وتُحذف نسخه وتُلغى المهام الجارية. سيثبّت kinhin الـ daemon مجددًا عند فتحه في المرة القادمة.';
  @override
  String get confirm => 'إلغاء التثبيت';
  @override
  String get binaryMissing =>
      'تم تثبيت LaunchAgent لـ daemon لكن ملفه التنفيذي مفقود — شغّل `kinhin daemon uninstall` لإزالته';
  @override
  String get binaryMissingMachine =>
      'daemon الخلفية مثبّت لكن ملفه التنفيذي مفقود — شغّل `kinhin daemon uninstall` لإزالته';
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
  String get title => 'صندوق الحماية';
  @override
  String get users => 'مستخدمو صندوق الحماية';
  @override
  String get ready => 'مثبّت';
  @override
  String get notInstalled => 'غير مثبّتة';
  @override
  String get needsAttention => 'يحتاج إلى انتباه';
  @override
  String get notChecked => 'لم يُفحص';
  @override
  String get unknown => 'لا يستطيع هذا الإصدار فحص مستخدمي صندوق الحماية، لذا قد يكونون ما زالوا على هذا الـ Mac.';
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
  @override
  String get removal => 'الأمر الذي يزيل مستخدمي صندوق الحماية';
  @override
  String get removeWith =>
      'لإزالة مستخدمي صندوق الحماية ‏(_kinhinsb*) ومجلداتهم الرئيسية، شغّل هذا الأمر في الطرفية. يطلب كلمة مرور المسؤول، ولا يمكن التراجع عن ذلك. تحتاج إليهم مهام strict المعزولة، ولن تعمل إلى أن يُشغَّل `kinhin sandbox setup` من جديد.';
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
  String get detail => 'محو بيانات الاعتماد أو الـ daemon أو كل شيء. ثلاثة تأكيدات.';
  @override
  String get preparing => 'جارٍ تجهيز إعادة الضبط…';
  @override
  String get failed => 'تعذّرت إعادة ضبط kinhin';
  @override
  String get scopeTitle => 'إعادة ضبط kinhin';
  @override
  String get scopeMessage => 'اختر ما تريد محوه. تعرض الشاشة التالية بالضبط ما سيُحذف — لا يمكن التراجع عن هذا.';
  @override
  String get next => 'متابعة';
  @override
  String planTitle({required Object scope}) => 'إعادة ضبط kinhin — ${scope}؟';
  @override
  String get planMessage => 'سيُمحى ما يلي. لا يمكن التراجع عن هذا.';
  @override
  String get wordTitle => 'اكتب reset للتأكيد';
  @override
  String get wordMessage => 'سيحذف kinhin كل ما هو مدرج أعلاه نهائيًا. لا تراجع ولا يُحتفظ بشيء.';
  @override
  String wordHint({required Object word}) => 'اكتب ${word}';
  @override
  String get erase => 'محو';
  @override
  late final _Translations$settings$reset$sandboxToo$ar sandboxToo = _Translations$settings$reset$sandboxToo$ar._(
    _root,
  );
  @override
  String get sandboxByHand => 'لا يستطيع إزالة مستخدمي صندوق الحماية إلا مسؤول. إذا بقوا، فشغّل هذا الأمر في الطرفية:';
  @override
  late final _Translations$settings$reset$scopes$ar scopes = _Translations$settings$reset$scopes$ar._(_root);
  @override
  late final _Translations$settings$reset$summaries$ar summaries = _Translations$settings$reset$summaries$ar._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$ar extends Translations$settings$feedback$en {
  _Translations$settings$feedback$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ملاحظات';
  @override
  String get report => 'الإبلاغ عن مشكلة';
  @override
  String get hint => 'يفتح GitHub issue في متصفحك.';
  @override
  String get withSupport => 'الملاحظات والدعم';
}

// Path: settings.support
class _Translations$settings$support$ar extends Translations$settings$support$en {
  _Translations$settings$support$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ادعم kinhin';
  @override
  String get subtitle => 'kinhin مجاني ويبنيه مطوّر واحد.';
  @override
  String get open => 'ادعم kinhin…';
  @override
  String get hint => 'يفتح النافذة نفسها التي تفتحها النجمة في الشريط الجانبي.';
  @override
  String get message => 'kinhin مجاني ويطوّره مطوّر واحد. التبرعات والرعاة تُبقيه مستمرًا.';
  @override
  String get gitHub => 'رعاية شهرية أو لمرة واحدة، بمستويات';
  @override
  String get payPal => 'تبرع لمرة واحدة';
  @override
  String get coffee => 'لمرة واحدة أو ‎\$1 شهريًا';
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

// Path: setup.subtitles
class _Translations$setup$subtitles$ar extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$ar connect = _Translations$setup$subtitles$connect$ar._(_root);
  @override
  String get machine => 'ثبّت ما تحتاجه لتشغيل المهام. يمكنك إضافة المزيد لاحقًا في بيئات التشغيل.';
  @override
  String get review => 'راجع الملخص ثم ابدأ. يمكنك تغيير أي شيء منه لاحقًا في الحسابات وبيئات التشغيل.';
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
  String get runtimeDocker => 'أعدّ شيئًا لتشغيل المهام عليه (الخطوة 2): Docker.';
  @override
  String label({required Object reasons}) => 'لا يمكن المتابعة بعد: ${reasons}';
  @override
  String get none => 'جاهز للبدء.';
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
      'يُنزّل تجهيز صورة macOS ويخزّن حوالي ‎${gb} GB ويستغرق نحو ${time}، مرة واحدة. يمكنك بدء الأسطول أثناء ذلك: يستمر في الخلفية وتبدأ مهام macOS عند انتهائه. بيئات Linux أصغر بكثير.';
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
  String get none => 'لا توجد بيئة Linux نشطة.';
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
  String get chooseHint => 'اختر كيف يشغّل هذا الـ Mac مهام Linux. يمكنك تغيير ذلك لاحقًا في بيئات التشغيل.';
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
  String missingBecause({required Object reason}) => 'غير مثبّت — ${reason}';
  @override
  String get stopped => 'مثبّت، لكن خدمته لا تعمل';
  @override
  String stoppedBecause({required Object reason}) => 'مثبّت، لكنه لا يعمل — ${reason}';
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
  String get failed => 'تعذّر بدء التثبيت';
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
  String get title => 'المراجعة';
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
      'الصورة:  لا تزال قيد التجهيز (حوالي ‎${gb} GB). تستمر في الخلفية؛ تبدأ مهام macOS بمجرد انتهائها.';
  @override
  String capacity({required Object shares}) => 'السعة:  ${shares}';
  @override
  String get needed => 'لا يزال مطلوبًا:';
  @override
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'بدء الأسطول تلقائيًا عند تسجيل الدخول';
  @override
  late final _Translations$setup$review$labels$ar labels = _Translations$setup$review$labels$ar._(_root);
  @override
  String get nothingChosen => 'لم يُختر بعد';
  @override
  String imageShort({required Object gb}) => 'ما زالت قيد التجهيز (نحو ‎${gb} GB)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}، الحساب ${name}';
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
  String linuxHost({required Object linux}) => 'مهام Linux ‏(${linux})';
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
  String get subtitle => 'قسّم السعة واطّلع على كيفية عمل toolchains.';
  @override
  late final _Translations$setup$tune$single$ar single = _Translations$setup$tune$single$ar._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      'مجموع الحصص دائمًا 100%. يحصل ${runtime} على ما تتركه البقية: ${percent}%.';
  @override
  String share({required Object runtime}) => '${runtime}، الحصة بـ %';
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
  @override
  String get textMachine =>
      'جدوِل سكربتًا أو أمرًا. يحصل كل تشغيل على حاوية جديدة أو بيئة معزولة بمجلد خاص، يُحذف بعده، باستثناء المخرجات التي تحتفظ بها.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$ar extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'المعرض…';
  @override
  String get back => '‹ المهام';
  @override
  String get title => 'معرض المهام';
  @override
  String get subtitle => 'مهام جاهزة. خصّص واحدة ثم أضفها إلى إعدادك. يمكنك إضافة المهمة نفسها مرة أخرى باسم جديد.';
  @override
  String get customize => 'تخصيص…';
  @override
  String from({required Object name}) => 'من المعرض · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$ar dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$ar._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$ar staleBranches =
      _Translations$tasks$gallery$staleBranches$ar._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$ar outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$ar._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$ar endpointUptime =
      _Translations$tasks$gallery$endpointUptime$ar._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$ar certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$ar._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$ar apiReport = _Translations$tasks$gallery$apiReport$ar._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$ar repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$ar._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$ar aiReview = _Translations$tasks$gallery$aiReview$ar._(_root);
  @override
  late final _Translations$tasks$gallery$fields$ar fields = _Translations$tasks$gallery$fields$ar._(_root);
  @override
  late final _Translations$tasks$gallery$levels$ar levels = _Translations$tasks$gallery$levels$ar._(_root);
  @override
  late final _Translations$tasks$gallery$problems$ar problems = _Translations$tasks$gallery$problems$ar._(_root);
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
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} في بيئة معزولة · ${unisolated} بلا عزل';
  @override
  String docker({required Object n}) => '${n} في Docker‏';
  @override
  String waiting({required Object n}) => '${n} في الانتظار';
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
  String get lastRun => 'آخر تشغيل';
  @override
  String get on => 'مفعّل';
  @override
  String get disabled => 'معطّلة';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · التالي ${next} · الأخير ${last}';
  @override
  String schedule({required Object name}) => 'جدولة ${name}';
  @override
  String unisolated({required Object name}) => '${name} غير معزولة: تعمل باسم مستخدمك بلا صندوق حماية.';
  @override
  String cannotRunMac({required Object name}) =>
      'لا يمكن تشغيل ${name}: على Mac لا يسمح isolation strict باستخدام Docker. اضبط runtime على tart أو container أو sandboxed، أو اضبط isolation على shared، في config.yaml.';
  @override
  String cannotRun({required Object name}) =>
      'لا يمكن تشغيل ${name} على هذا الجهاز بعزلها وبيئة تشغيلها. غيّرهما في config.yaml.';
}

// Path: tasks.running
class _Translations$tasks$running$ar extends Translations$tasks$running$en {
  _Translations$tasks$running$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => 'قيد التشغيل · بدأت ${time}';
  @override
  String retries({required Object used, required Object all}) => 'استُخدمت ${used} من ${all} من إعادات المحاولة';
  @override
  String get note => 'يعرض الخرج أحدث 500 سطر. يُحفظ السجل الكامل عند انتهاء التشغيل.';
  @override
  String waiting({required Object time}) => 'في انتظار مكان شاغر · منذ ${time}';
  @override
  String slot({required Object reason}) => 'يبدأ التشغيل من تلقاء نفسه فور توفر مكان شاغر: ${reason}';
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
  @override
  String get waiting => 'في الانتظار';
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
        one: 'فقدت تشغيلًا مجدولًا واحدًا منذ ${time} بينما لم يكن kinhin قيد التشغيل',
        other: 'فقدت ${n} عملية تشغيل مجدولة منذ ${time} بينما لم يكن kinhin قيد التشغيل',
        two: 'فقدت تشغيلين مجدولين منذ ${time} بينما لم يكن kinhin قيد التشغيل',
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
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => 'كل ساعة';
  @override
  String daily({required Object time}) => 'كل يوم عند ${time}';
  @override
  String weekdays({required Object time}) => 'من الاثنين إلى الجمعة عند ${time}';
  @override
  String monthly({required Object time}) => 'أول كل شهر عند ${time}';
  @override
  late final _Translations$tasks$schedule$days$ar days = _Translations$tasks$schedule$days$ar._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$ar extends Translations$tasks$time$en {
  _Translations$tasks$time$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get now => 'الآن';
  @override
  String inMinutes({required Object n}) => 'خلال ${n} د';
  @override
  String inHours({required Object n}) => 'خلال ${n} س';
  @override
  String inDays({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'خلال ${n} يوم',
    one: 'خلال يوم',
    two: 'خلال يومين',
    few: 'خلال ${n} أيام',
    many: 'خلال ${n} يومًا',
    other: 'خلال ${n} يوم',
  );
  @override
  String today({required Object time}) => 'اليوم ${time}';
  @override
  String yesterday({required Object time}) => 'أمس ${time}';
  @override
  String dayAt({required Object day, required Object time}) => '${day} ${time}';
  @override
  String seconds({required Object s}) => '${s} ث';
  @override
  String minutes({required Object m}) => '${m} د';
  @override
  String minutesSeconds({required Object m, required Object s}) => '${m} د ${s} ث';
  @override
  String hours({required Object h}) => '${h} س';
  @override
  String hoursMinutes({required Object h, required Object m}) => '${h} س ${m} د';
}

// Path: tasks.bytes
class _Translations$tasks$bytes$ar extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String b({required Object n}) => '‎${n} B';
  @override
  String kb({required Object n}) => '‎${n} KB';
  @override
  String mb({required Object n}) => '‎${n} MB';
  @override
  String gb({required Object n}) => '‎${n} GB';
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
  String silent({required Object reason}) => 'لا يخبر الـ daemon بحال الفحص، وقد يكون ما زال جاريًا: ${reason}';
  @override
  String get cancel => 'إلغاء الفحص';
  @override
  late final _Translations$tasks$check$close$ar close = _Translations$tasks$check$close$ar._(_root);
  @override
  String checked({required Object time}) => 'تم الفحص ${time}';
  @override
  String get never =>
      'لم يُفحص بعد. يبدأ الفحص VM المهمة أو حاويتها أو صندوق حمايتها مرة واحدة ويشغّل الأمر كما هو مكتوب.';
  @override
  String get neverMachine =>
      'لم يُفحص بعد. يبدأ الفحص حاوية المهمة أو صندوق حمايتها مرة واحدة ويشغّل الأمر كما هو مكتوب.';
  @override
  String get needsNewer => 'يحتاج التحقق من مهمة إلى daemon أحدث.';
  @override
  String failed({required Object reason}) => 'لم ينجح التحقق: ${reason}';
  @override
  String get found => 'موجود';
  @override
  String foundVersion({required Object version}) => 'موجود · ${version}';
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
  @override
  String get started => 'البدء';
  @override
  String get trigger => 'المحفّز';
  @override
  String get duration => 'المدة';
  @override
  String get exit => 'الخروج';
  @override
  String get result => 'النتيجة';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => 'رمز الخروج ${code}';
  @override
  String get timeout => 'انتهت المهلة';
}

// Path: tasks.log
class _Translations$tasks$log$ar extends Translations$tasks$log$en {
  _Translations$tasks$log$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'السجل';
  @override
  String get live => 'مباشر';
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
  String get subtitle => 'تسري التغييرات على التشغيل التالي.';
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
  String secret({required Object name}) => 'السر ${name}';
  @override
  String get alsoEnv => 'كمتغير بيئة أيضًا';
  @override
  String get stored => 'مخزّن';
  @override
  String get missing => 'مفقود';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => 'بدا شيء هنا كأنه بيانات اعتماد، لذا يخفيه الـ daemon.';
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

// Path: tasks.failures
class _Translations$tasks$failures$ar extends Translations$tasks$failures$en {
  _Translations$tasks$failures$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => 'تعذّر تشغيل ${name}';
  @override
  String get cancel => 'تعذّر إلغاء التشغيل';
  @override
  String enabled({required Object name}) => 'تعذّر تغيير ${name}';
  @override
  String get command => 'تعذّر تشغيل الأمر';
}

// Path: tasks.form
class _Translations$tasks$form$ar extends Translations$tasks$form$en {
  _Translations$tasks$form$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'مهمة جديدة';
  @override
  String editTitle({required Object name}) => 'تحرير ${name}';
  @override
  String get add => 'إضافة مهمة';
  @override
  late final _Translations$tasks$form$source$ar source = _Translations$tasks$form$source$ar._(_root);
  @override
  String get task => 'المهمة';
  @override
  String get masked => 'ما يبدو كأنه بيانات اعتماد مخفي هنا بصيغة [REDACTED]. ما تتركه كما هو يحتفظ بقيمته.';
  @override
  String cannotRunHere({required Object reason}) => 'يمكن حفظها، لكن لا يمكن تشغيلها على هذا الجهاز: ${reason}';
  @override
  String get name => 'الاسم';
  @override
  String get command => 'أمر أو سكربت';
  @override
  String get schedule => 'الجدولة';
  @override
  String get everyInterval => 'كل…';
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
  String get missed => 'إذا كان هذا الجهاز في وضع السكون حينها';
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
  String get noneWarningOther =>
      'يعمل «بلا» بصفتك المستخدم نفسه مع وصول كامل. اختر عزلًا آخر ما لم تحتج هذه المهمة إلى ملفاتك.';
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
  String get dockerHelpMachine =>
      'حاوية Docker جديدة ومقيّدة لكل تشغيل، تُحذف بعد ذلك. وهي تشارك حاوياتك الأخرى نواة Linux واحدة. يجب أن يكون Docker قيد التشغيل، وأن تحتوي الصورة على bash والأدوات التي يسردها الفحص. اترك الصورة فارغة لاستخدام صورة مشغّلات Docker لديك.';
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
  String get sandboxYouHelp =>
      'تعمل في صندوق الحماية بصفتك المستخدم نفسه، لذا تستطيع قراءة عملياتك الأخرى. ليس لها شبكة ما لم تُدرج مضيفات هنا.';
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
  String get secretsHelp => 'تُحفظ القيم في Keychain، وليس في ملف أبدًا.';
  @override
  String get secretsHelpOther => 'يحفظ الـ daemon القيم في ملف أسرار خاص به، وليس في config.yaml أبدًا.';
  @override
  String get item => 'عنصر Keychain';
  @override
  String get itemOther => 'اسم السر';
  @override
  String get pasteValue => 'لصق القيمة';
  @override
  String get addSecret => 'إضافة سر';
  @override
  String get removeSecret => 'إزالة السر';
  @override
  String get secretEnv => 'تعيينه كمتغير بيئة أيضًا';
  @override
  String get secretEnvDocker => 'تتلقى مهمة Docker أسرارها كملفات فقط. لاستخدام Env، اختر «VM» أو «معزولة».';
  @override
  String get secretEnvNone =>
      'يحتاج Env إلى العزل «VM» أو «معزولة» (isolation strict). مع «بلا»، تستطيع مهمة أخرى لمستخدمك قراءة متغيرات البيئة.';
  @override
  String get secretEnvOther =>
      'لا يستطيع تعيين الأسرار كمتغيرات بيئة أيضًا إلا isolation strict. وإلا فقد تقرؤها مهمة أخرى لمستخدمك.';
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
  String get title => 'تشغيل أمر';
  @override
  String get subtitle => 'يعمل مرة واحدة في صندوق حماية: في مجلد فارغ، دون شبكة ودون الوصول إلى ملفاتك. لا يُجدول شيء.';
  @override
  String get command => 'الأمر';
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
  String get title => 'كيف تعمل toolchains';
  @override
  String get subtitle => 'لا يُختار شيء في هذا التطبيق — تصف المستودعات ما تحتاجه.';
  @override
  String get collapse => 'طي';
  @override
  String get expand => 'توسيع';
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
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: '${n} مستودع يستخدم صورًا مشتقة',
    one: 'مستودع واحد يستخدم صورًا مشتقة',
    two: 'مستودعان يستخدمان صورًا مشتقة',
    few: '${n} مستودعات تستخدم صورًا مشتقة',
    many: '${n} مستودعًا يستخدم صورًا مشتقة',
    other: '${n} مستودع يستخدم صورًا مشتقة',
  );
  @override
  String get unreadable => 'تعذّرت قراءة config.yaml؛ راجع الرسالة أعلاه.';
  @override
  String get others => 'مستودعات أخرى';
  @override
  String tools({required Object names}) => 'الأدوات ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'Stacks ${names}';
  @override
  String baseImage({required Object name}) => 'الصورة الأساسية: ${name}';
  @override
  String derivedImage({required Object name}) => 'صورة مشتقة: ${name}';
  @override
  late final _Translations$toolchains$repos$source$ar source = _Translations$toolchains$repos$source$ar._(_root);
  @override
  late final _Translations$toolchains$repos$detail$ar detail = _Translations$toolchains$repos$detail$ar._(_root);
  @override
  String get noProjectImages =>
      'لا تعمل هنا أي مهمة في جهاز Tart افتراضي، لذلك لا تُبنى صور لمستودعات بعينها. تستخدم مهامها الصورة الأساسية.';
}

// Path: toolchains.images
class _Translations$toolchains$images$ar extends Translations$toolchains$images$en {
  _Translations$toolchains$images$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '‎${n} GB';
  @override
  String lastUsed({required Object when}) => 'آخر استخدام ${when}';
  @override
  String get justNow => 'الآن';
  @override
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'قبل ${n} دقيقة',
    one: 'قبل دقيقة',
    two: 'قبل دقيقتين',
    few: 'قبل ${n} دقائق',
    many: 'قبل ${n} دقيقة',
    other: 'قبل ${n} دقيقة',
  );
  @override
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'قبل ${n} ساعة',
    one: 'قبل ساعة',
    two: 'قبل ساعتين',
    few: 'قبل ${n} ساعات',
    many: 'قبل ${n} ساعة',
    other: 'قبل ${n} ساعة',
  );
  @override
  String daysAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: 'قبل ${n} يوم',
    one: 'قبل يوم',
    two: 'قبل يومين',
    few: 'قبل ${n} أيام',
    many: 'قبل ${n} يومًا',
    other: 'قبل ${n} يوم',
  );
  @override
  String get repoFileTitle => 'صور من ملفات .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'صور مشتقة لا تُفسّرها أي قائمة toolchains ثابتة. جاءت إصداراتها من ملفات المستودع وقت المهمة.';
  @override
  String get building => 'قيد البناء';
  @override
  String get missing => 'تُبنى قبل أول مهمة تحتاج إليها';
  @override
  String failed({required Object reason}) => 'تعذّر بناؤها: ${reason}';
  @override
  String unclear({required Object reason}) => 'غير معروف: ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$ar extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'فحص المستودعات';
  @override
  String get subtitle => 'ما يحتاجه كل مستودع، وما إذا كان إعداده يصرّح به بالفعل.';
  @override
  String get start => 'فحص المستودعات';
  @override
  String get again => 'الفحص مرة أخرى';
  @override
  String get failed => 'تعذّر فحص المستودعات';
  @override
  String get never => 'لم تُفحص بعد.';
  @override
  String get running => 'جارٍ قراءة المستودعات التي يحددها config.yaml…';
  @override
  String get filter => 'تصفية المستودعات';
  @override
  String get noneSelected => 'لا يحدد config.yaml أي مستودعات.';
  @override
  String get noneMatch => 'لا مستودع يطابق التصفية.';
  @override
  String repos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: '${n} مستودع',
    one: 'مستودع واحد',
    two: 'مستودعان',
    few: '${n} مستودعات',
    many: '${n} مستودعًا',
    other: '${n} مستودع',
  );
  @override
  String owners({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ar'))(
    n,
    zero: '${n} مالك',
    one: 'مالك واحد',
    two: 'مالكان',
    few: '${n} مالكين',
    many: '${n} مالكًا',
    other: '${n} مالك',
  );
  @override
  String withRepoFile({required Object n}) => '${n} مع .kinhin/config.yml';
  @override
  String withRecommendations({required Object n}) => '${n} مع توصيات';
  @override
  String coveredCount({required Object n}) => '${n} مغطّاة';
  @override
  String missingCount({required Object n}) => '${n} ناقصة';
  @override
  String notInspectedCount({required Object n}) => '${n} لم تُفحص';
  @override
  String get covered => 'مغطّى';
  @override
  String get missing => 'ناقص';
  @override
  String get noRecommendations => 'لا توصيات';
  @override
  String get notInspected => 'لم يُفحص';
  @override
  String get nothingFound => 'لم يُعثر على ملفات toolchain · الصورة الأساسية فقط';
  @override
  String allDeclared({required Object names}) => 'يوصى بـ ${names} · كلها مصرّح بها';
  @override
  String someMissing({required Object names, required Object missing}) => 'يوصى بـ ${names} · ينقص ${missing}';
  @override
  String get dependencies => 'التبعيات';
  @override
  String get dependenciesNote => 'ما تحتاجه ملفات المستودع، مع الملف الذي جاء منه كل عنصر.';
  @override
  String get noDependencies => 'لم يُعثر على ملفات تبعيات في هذا المستودع.';
  @override
  String get recommended => 'الموصى به';
  @override
  String get recommendedNote => 'الـ toolchains التي كان kinhin سيصرّح بها لهذا المستودع.';
  @override
  String get nothingToRecommend => 'لا شيء للتوصية به: لا تذكر ملفات المستودع أي toolchain يستطيع kinhin تثبيتها.';
  @override
  String get declared => 'المصرّح به';
  @override
  String get declaredInRepo => 'الـ toolchains التي يمنحها ملف .kinhin/config.yml في المستودع له.';
  @override
  String get declaredInConfig => 'الـ toolchains التي يمنحها config.yaml لهذا المستودع.';
  @override
  String get noneDeclared => 'لم يُصرَّح بشيء.';
  @override
  String addMissing({required Object names}) => 'الناقص: ${names}. أضفها إلى مدخل projects: لهذا المستودع.';
  @override
  String get image => 'الصورة';
  @override
  String get imageNote => 'الصورة المشتقة التي تستخدمها مهام هذا المستودع.';
  @override
  String get noImage => 'لا صورة مشتقة بعد. تبني أول مهمة لهذا المستودع واحدة.';
  @override
  String unmatched({required Object names}) => 'لا يعرف kinhin: ${names}';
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
  String get none => 'لم تُعَدّ أي بيئة تشغيل بعد. أعدّ واحدة في بيئات التشغيل.';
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
  String get failed => 'تعذّر بدء إعادة البناء';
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
  String get title => 'الفهرس';
  @override
  String get subtitle => 'ما يمكنك طلبه. انسخ سطرًا إلى .kinhin/config.yml في مستودع.';
  @override
  String get group => 'المجموعة';
  @override
  String get languages => 'اللغات';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'أدوات البناء';
  @override
  String get cloud => 'السحابة';
  @override
  String get stacks => 'Stacks';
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
  String get title => 'اختبار سير عمل';
  @override
  String get subtitle => 'تشغيل ملف سير عمل محليًا قبل الدفع';
  @override
  String get choose => 'اختيار ملف سير العمل…';
  @override
  String get name => 'سير العمل';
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
  String get pending => 'قيد الانتظار';
  @override
  String get running => 'قيد التشغيل';
  @override
  String partial({required Object n}) => 'جزئي — تم تخطي ${n} لعدم الدعم';
  @override
  String failedJobs({required Object n}) => 'فشل ${n}';
  @override
  String reach({required Object folder}) =>
      'تعمل المهام في حاويات Linux مع نسخة من ${folder}، بما فيها ‎.git وملفات مثل ‎.env. يمكن لخطواتها قراءة كل ذلك والوصول إلى الإنترنت، لذا اختبر الملفات التي تثق بها فقط.';
}

// Path: tools.video
class _Translations$tools$video$ar extends Translations$tools$video$en {
  _Translations$tools$video$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إنشاء فيديو';
  @override
  String get subtitle => 'فيديوهات إطلاق تُبنى في حاوية';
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
  String get createFailed => 'تعذّر إنشاء الفيديو';
  @override
  String get openFailed => 'تعذّرت قراءة الفيديوهات';
  @override
  String get buildFailed => 'تعذّر بدء البناء';
  @override
  String get fast => 'معاينة سريعة';
  @override
  String get build => 'بناء';
  @override
  late final _Translations$tools$video$showWhenDone$ar showWhenDone = _Translations$tools$video$showWhenDone$ar._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$ar show = _Translations$tools$video$show$ar._(_root);
  @override
  String get showFailed => 'تعذّر فتح المجلد';
  @override
  String get imageNote => 'تعمل عمليات البناء في حاوية (حاوية Apple أو Docker)؛ يُنزّل أول بناء صورة الفيديو.';
  @override
  String reach({required Object folder}) =>
      'يعمل البناء في حاوية ترى كل محتوى ${folder}، بما فيه ‎.git وملفات مثل ‎.env. يشغّل البناء نصوص المشروع البرمجية ويمكنه الوصول إلى الإنترنت، لذا ابنِ فقط مقاطع الفيديو التي تثق بها.';
  @override
  String get make => 'إنشاء الفيديو';
  @override
  String get music => 'الموسيقى';
  @override
  String get searchHint => 'ابحث عن موسيقى مجانية (CC0 والملك العام)';
  @override
  String get searchNote => 'تُرسل كلمات البحث إلى Openverse.';
  @override
  String get search => 'بحث';
  @override
  String get addToVideo => 'إضافة إلى الفيديو';
  @override
  String get builtIn => 'مضمّنة';
  @override
  String current({required Object track}) => 'الموسيقى في هذا الفيديو: ${track}';
  @override
  String added({required Object title, required Object video}) => 'تمت إضافة “${title}” إلى ${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      'تم حفظ “${title}”. أضف هذا إلى إعدادات الفيديو:\n${lines}';
  @override
  String credit({required Object credit}) => 'اذكر هذه المقطوعة مع الفيديو: ${credit}';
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

// Path: tray.status
class _Translations$tray$status$ar extends Translations$tray$status$en {
  _Translations$tray$status$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — الطابور ${queue} · المطلوب ${desired} · الحد ${cap}';
  @override
  String get autoResume => 'الاستئناف التلقائي: يُستأنف عندما يفرغ الطابور';
  @override
  String queueAge({required Object n}) => 'عمر الطابور: ${n} ث';
  @override
  String queueAgeStale({required Object n}) => 'عمر الطابور: ${n} ث (قديم — فشل فحص للمنصّة أو أن المحرّك متوقف)';
  @override
  String slowed({required Object seconds, required Object reason}) => 'يفحص كل ${seconds} ث (${reason})';
  @override
  String apiBudget({required Object time}) =>
      'حصة API لدى المنصّة على وشك النفاد؛ أُبطئ الفحص إلى أن تتجدد عند ${time}';
  @override
  String retry({required Object time}) => 'سيحاول مجددًا من تلقاء نفسه في ${time}';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$ar extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'الرمز مخزّن في Keychain ✓ — الصق رمزًا جديدًا فقط لاستبداله.';
  @override
  String get computer => 'الرمز محفوظ على هذا الجهاز ✓ — الصق رمزًا جديدًا فقط لاستبداله.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$ar extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'خطأ Keychain — ${reason}';
  @override
  String computer({required Object reason}) => 'خطأ في مخزن بيانات الاعتماد — ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$ar extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) =>
      'يتعذّر الوصول إلى ${forge} على هذا العنوان، لذا لم يُتحقق من الرمز. تحقق من عنوان الخادم ومن اتصال هذا الجهاز.';
  @override
  String tokenRefused({required Object forge}) => 'يستجيب ${forge} لكنه يرفض هذا الرمز. أنشئ رمزًا جديدًا والصقه.';
  @override
  String missingPermission({required Object forge}) =>
      'يتعرّف ${forge} على هذا الرمز، لكن تنقصه صلاحية. أضف الصلاحية أو أنشئ رمزًا جديدًا.';
  @override
  String notFound({required Object forge}) =>
      'لا يجد ${forge} بهذا الاسم شيئًا يمكن للرمز رؤيته. تحقق من الاسم أو من وصول الرمز إليه.';
  @override
  String rateLimited({required Object forge}) =>
      'لا يسمح ${forge} بمزيد من الطلبات حاليًا. انتظر قليلًا ثم حاول مجددًا؛ قد يكون الرمز سليمًا.';
  @override
  String serverError({required Object forge}) =>
      'يواجه ${forge} مشكلة من جهته حاليًا. حاول مجددًا لاحقًا؛ قد يكون الرمز سليمًا.';
  @override
  String get insecureAddress => 'لم يُرسَل الرمز لأن هذا العنوان غير مشفّر. استخدم عنوانًا يبدأ بـ ‎https://‎.';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$ar extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'استخدم owner/name لمستودع واحد، أو اسم مؤسسة فقط لخدمة كل مستودعاتها. يُحفظ الرمز في Keychain، وليس في ملف أبدًا. تُستضاف GitHub افتراضيًا على github.com. أضف مضيف enterprise فقط لـ GHES (https://github.example.com) أو إقامة بيانات GHEC (https://acme.ghe.com).';
  @override
  String get computer =>
      'استخدم owner/name لمستودع واحد، أو اسم مؤسسة فقط لخدمة كل مستودعاتها. يُحفظ الرمز في مخزن بيانات الاعتماد على هذا الجهاز، وليس في config.yaml أبدًا. تُستضاف GitHub افتراضيًا على github.com. أضف مضيف enterprise فقط لـ GHES ‏(https://github.example.com) أو GHEC data residency ‏(https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$ar extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'استخدم مسارًا لمستودع واحد (أو مشروع)، أو اسم مجموعة/مؤسسة لخدمة كل ما تحتها. يُحفظ الرمز في Keychain، وليس في ملف أبدًا.';
  @override
  String get computer =>
      'استخدم مسارًا لمستودع واحد (أو مشروع)، أو اسم مجموعة/مؤسسة لخدمة كل ما تحتها. يُحفظ الرمز في مخزن بيانات الاعتماد على هذا الجهاز، وليس في config.yaml أبدًا.';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$ar extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'رمز Fine-grained';
  @override
  String get classic => 'رمز Classic';
  @override
  String oneRepository({required Object kind}) => '${kind}، مستودع واحد';
  @override
  String organization({required Object kind}) => '${kind}، المؤسسة كاملة';
  @override
  String get access => 'رمز الوصول';
  @override
  String get personal => 'رمز وصول شخصي';
  @override
  String get projectOrGroup => 'رمز وصول لمشروع أو مجموعة';
  @override
  String get api => 'رمز وصول إلى API';
  @override
  String get repository => 'رمز وصول إلى مستودع';
  @override
  String get workspace => 'رمز وصول إلى workspace';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$ar extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access: ‏“${scope}” فقط';
  @override
  String get administration => 'Repository permissions → Administration: Read and write (تسجيل المشغّلات وإزالتها)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (رؤية المهام المنتظرة والجارية)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (تُضاف تلقائيًا)';
  @override
  String owner({required Object scope}) => 'Resource owner: المؤسسة “${scope}”';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (تسجيل المشغّلات وإزالتها؛ إذن Fine-grained الوحيد الذي تقبله نقاط نهاية المؤسسات)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (رؤية المهام المنتظرة والجارية — وصول Fine-grained الوحيد إلى عمليات التشغيل؛ لا توفّر GitHub للرموز إذنًا لعمليات التشغيل على مستوى المؤسسة)';
  @override
  String get classicRepository => 'Scope: repo';
  @override
  String get classicOrganization =>
      'Scopes: admin:org, repo — يغطي repo المشغّلات والمهام لكل مستودع؛ ويدير admin:org المشغّلات';
  @override
  String get note =>
      'لا تستطيع رموز Fine-grained وClassic قراءة عمليات التشغيل في المؤسسة كلها دفعة واحدة (لا توثّق GitHub نقطة نهاية لعمليات التشغيل على مستوى المؤسسة) — يقرأ kinhin عمليات تشغيل كل مستودع على حدة.';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$ar extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository =>
      'Scope: write:repository (تسجيل المشغّلات وإزالتها، وقراءة المهام المنتظرة، وسرد المستودعات)';
  @override
  String get organization => 'Scope: write:organization (تسجيل مشغّلات المؤسسة وإزالتها)';
  @override
  String get read => 'Scope: read:repository (سرد المستودعات، وقراءة المهام المنتظرة)';
  @override
  String onlyOrganization({required Object scope}) => 'للمؤسسة فقط — ${scope}';
  @override
  String get repositoryNote => 'يجب أن يكون مستخدم الرمز مالك المستودع (أو مسؤولًا)؛ لا تكفي الـ scopes وحدها.';
  @override
  String get organizationNote => 'يجب أن يكون مستخدم الرمز مالك المؤسسة (أو مسؤولًا)؛ لا تكفي الـ scopes وحدها.';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$ar extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'Scopes: create_runner, manage_runner, read_api (أو api)';
  @override
  String get role => 'الدور: Maintainer (مشروع) أو Owner (مجموعة)';
  @override
  String get note => 'يتطلب إنشاء المشغّلات دور Maintainer في مشروع أو Owner في مجموعة، وGitLab 16.0 أو أحدث.';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$ar extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access: ${name}';
  @override
  String get anyOrganization => 'Organization access: المؤسسة المطلوب خدمتها';
  @override
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';
  @override
  String get note =>
      'ينشئ kinhin رمز agent للـ cluster ‏(“kinhin: <account>”) للـ agents الخاصة به ويستبدله عند كل بدء.';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$ar extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'Scope: Agent Pools (Read & manage) — لا شيء غيره';
  @override
  String get role => 'الدور: Administrator على الـ agent pool';
  @override
  String get note =>
      'تسجّل الـ agents نفسها بهذا الرمز، لذا يُنسخ إلى كل instance مشغّل: استخدم رمزًا مخصصًا له هذا الـ scope فقط.';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$ar extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Scopes: runner:write, runner:read, pipeline:read (رموز المستودعات)';
  @override
  String get workspace => 'Scopes: runner (أو runner:write + runner:read), pipeline (أو pipeline:read)';
  @override
  String get note =>
      'لا تغطي كلمات مرور التطبيقات المشغّلات — استخدم رمز وصول إلى workspace أو إلى مستودع. ينشئ kinhin مشغّلًا واحدًا لكل instance ويلتقط سر OAuth الخاص به عند الإنشاء.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$ar extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'التنبيهات';
  @override
  String get hostRuntime => 'المهام على الجهاز نفسه';
  @override
  String get install => 'التثبيت';
  @override
  String get sandboxUsers => 'مستخدمو صندوق الحماية';
  @override
  String get storage => 'التخزين';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$ar extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'البحث في السجل';
  @override
  String count({required Object n, required Object total}) => '${n} من ${total}';
  @override
  String get none => 'لا نتائج مطابقة';
  @override
  String get previous => 'النتيجة السابقة';
  @override
  String get next => 'النتيجة التالية';
  @override
  String get close => 'إغلاق شريط البحث';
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

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$ar extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'تعمل هذه دون عزل على هذا الـ Mac. افتح العزل للتفاصيل.';
  @override
  String get other => 'تعمل هذه دون عزل على هذا الجهاز. افتح العزل للتفاصيل.';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$ar extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get low => 'موثوقية منخفضة';
  @override
  String get medium => 'موثوقية متوسطة';
  @override
  String get high => 'موثوقية عالية';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$ar extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'كيف يُحسب الوقت المقدّر للطابور';
  @override
  String get recording => 'يسجّل kinhin المدة التي تستغرقها المهام المنتهية وخطواتها.';
  @override
  String get mean =>
      'يستخدم الوقت المقدّر متوسط العيّنات الناجحة في الفترة المأخوذة في الحسبان، مجمّعة حسب بيئة التشغيل عند توفر عيّنات كافية، ويطرح الوقت الذي استغرقته المهام الجارية حتى الآن.';
  @override
  String get slots =>
      'توضع كل مهمة منتظرة في خانة المهام التالية المتاحة لبيئة تشغيلها. وتعرض كل مهمة وخطوة جارية الوقت المتبقي بناءً على مدتها المعتادة.';
  @override
  String get steps => 'تعتمد تقديرات الخطوات على الخطوات المنتهية التي لها الاسم نفسه، مع تفضيل بيئة تشغيل المهمة.';
  @override
  String get excluded => 'لا تُحسب المهام الفاشلة أو الملغاة أو التي انتهت مهلتها أو التي تم تخطيها ضمن العيّنات.';
  @override
  String get confidence => 'تعكس الموثوقية تباين العيّنات وحداثتها وتغطيتها لبيئات التشغيل.';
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
  String get softnet => 'تُقلع VMs الخاصة بـ Tart خلف Softnet';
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
  String get summary => 'تعمل المهمة على هذا الـ Mac في صندوق حماية بمجلد رئيسي ومجلد مؤقت خاصين بها.';
  @override
  String get summaryMachine => 'تعمل المهمة على هذا الجهاز في صندوق حماية بمجلد رئيسي ومجلد مؤقت خاصين بها.';
  @override
  String get writes => 'تقتصر الكتابة على المجلدات المدرجة';
  @override
  String get home => 'لا يمكنه قراءة مجلد المنزل أو وحدات التخزين الأخرى';
  @override
  String get network => 'لا شبكة ما لم تُدرج مضيفات';
  @override
  String get kernel => 'تشارك الـ Mac نواته: ليست حدًّا بمستوى VM';
  @override
  String get kernelMachine => 'تشارك الجهاز نواته: ليست حدًّا بمستوى VM';
  @override
  String get simulator => 'لا iOS Simulator ولا توقيع بسلسلة مفاتيح تسجيل الدخول';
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
  @override
  String get summary => 'تعمل بصفتك المستخدم نفسه مع وصول كامل.';
  @override
  String get xcode => 'يعمل Xcode والمحاكيات وKeychain كما تعمل معك';
  @override
  String get files => 'يستطيع أي شيء تشغّله قراءة ملفاتك';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$ar extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'يجب ألا تكون الصورة الأساسية فارغة.';
  @override
  String get leadingDash => 'يجب ألا تبدأ الصورة الأساسية بـ “-”.';
  @override
  String get containsSpace => 'يجب ألا تحتوي الصورة الأساسية على مسافات.';
  @override
  String get badDigest =>
      'يجب أن تنتهي الصورة الأساسية بـ digest من نوع sha256 مكوّن من 64 محرف hex بأحرف صغيرة (sha256:<hex>).';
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
  String takenName({required Object name}) => 'يوجد مجمّع باسم “${name}” بالفعل.';
  @override
  String get badCpus => 'يجب أن يكون عدد المعالجات عددًا صحيحًا، 1 أو أكثر.';
  @override
  String get badMemory => 'يجب أن تكون الذاكرة عددًا صحيحًا بالغيغابايت، 1 أو أكثر.';
  @override
  String get badMax => 'يجب أن يكون «أكبر عدد في وقت واحد» عددًا صحيحًا، 1 أو أكثر.';
  @override
  String get badIdle => 'يجب أن يكون «الحد الأدنى للخاملة» عددًا صحيحًا، 0 أو أكثر.';
  @override
  String idleOverMax({required Object n}) => 'يجب ألا يتجاوز «الحد الأدنى للخاملة» قيمة «أكبر عدد في وقت واحد» (${n}).';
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
  @override
  String get consentOther =>
      'تشغّل مسارات Host شيفرة هذا المستودع مباشرة على هذا الجهاز بصلاحياتك. حدّد المربع للتأكيد، أو اختر بيئة تشغيل أخرى.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$ar extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'النافذة + شريط القوائم';
  @override
  String get windowAndMenuBarMachine => 'النافذة + شريط النظام';
  @override
  String get windowOnly => 'النافذة فقط';
  @override
  String get menuBarOnly => 'شريط القوائم فقط';
  @override
  String get menuBarOnlyMachine => 'شريط النظام فقط';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$ar extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'يفتح نافذة الأسطول ويُبقي ○ في شريط القوائم.';
  @override
  String get windowAndMenuBarMachine => 'يفتح نافذة الأسطول ويُبقي ○ في شريط النظام.';
  @override
  String get windowOnly => 'تطبيق عادي — بلا عنصر في شريط القوائم؛ إغلاق النافذة ينهي kinhin.';
  @override
  String get windowOnlyMachine => 'تطبيق عادي — بلا أيقونة في شريط النظام؛ إغلاق النافذة ينهي kinhin.';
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
  String notAddedMachine({required Object reason}) => 'تعذّر ضبط kinhin ليفتح عند تسجيل الدخول: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'تعذّرت إزالة kinhin من عناصر تسجيل الدخول: ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'ما زال kinhin يفتح عند تسجيل الدخول: ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$ar extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'إزالة مستخدمي صندوق الحماية أيضًا؟';
  @override
  String get message =>
      'يزيل نطاق «كل شيء» أيضًا مستخدمي صندوق الحماية الخاصين بـ kinhin ‏(_kinhinsb*) ومجلداتهم الرئيسية. لا يمكن التراجع عن هذا.';
  @override
  String get confirm => 'إزالتهم';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ar extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get config => 'الإعداد وبيانات الاعتماد';
  @override
  String get daemon => 'Daemon';
  @override
  String get sandbox => 'مستخدمو صندوق الحماية';
  @override
  String get all => 'كل شيء';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$ar extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get config =>
      'حذف ملف الإعداد وكل الرموز المحفوظة والسجلات والحالة المحلية. يُحتفظ بـ VMs والصور وذاكرة toolchains المؤقتة والـ daemon.';
  @override
  String get configMachine =>
      'حذف ملف الإعداد وكل الرموز المحفوظة والسجلات والحالة المحلية. يُحتفظ بالحاويات والصور وذاكرة toolchains المؤقتة والـ daemon.';
  @override
  String get daemon =>
      'إيقاف الأسطول وإزالة daemon الخلفية. يُحتفظ بكل ما عدا ذلك؛ يعيد `kinhin daemon install` تثبيته.';
  @override
  String get sandbox =>
      'إزالة مستخدمي صندوق الحماية الخاصين بـ kinhin ‏(_kinhinsb*) ومجلداتهم الرئيسية ضمن ‎/private/var/kinhin-sandbox. يُحتفظ بكل ما عدا ذلك؛ يعيد `kinhin sandbox setup` إنشاءهم.';
  @override
  String get allMac =>
      'إعادة ضبط المصنع: الإعداد والرموز والسجلات والحالة والـ daemon وكل VMs والصور وذاكرة toolchains المؤقتة ومستخدمو صندوق الحماية الخاصون بـ kinhin.';
  @override
  String get all => 'إعادة ضبط المصنع: الإعداد والرموز والسجلات والحالة والـ daemon وذاكرة toolchains المؤقتة.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$ar extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'جهّز هذا الـ Mac';
  @override
  String get computer => 'تجهيز هذا الجهاز';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$ar extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'اختر كل منصّة تريد أن يخدمها kinhin والصق رمزًا. يبقى في Keychain.';
  @override
  String get computer =>
      'اختر كل منصّة تريد أن يخدمها kinhin والصق رمزًا. يبقى في مخزن بيانات الاعتماد على هذا الجهاز.';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$ar extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'فعّل واحدًا لتشغيل سير عمل Linux. بدون tart، هذا كل ما تحتاج إليه.';
  @override
  String get computer => 'فعّله لتشغيل سير عمل Linux.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$ar extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) => 'tart غير مثبّت، لذا ${runtime} مفعّل لمهام Linux. غيّره أدناه في أي وقت.';
  @override
  String computer({required Object runtime}) =>
      '${runtime} مثبّت، لذا فهو مفعّل لمهام Linux. يمكنك تغيير ذلك في أي وقت.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$ar extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'عزل بمستوى VM، بدون daemon، كثافة عالية، ‎8 GB لكل instance — صورة مبنية على Debian/Ubuntu فقط، بدون amd64، تجريبي.';
  @override
  String get docker =>
      'أعلى كثافة إذا كان مزوّد Docker يعمل بالفعل؛ amd64 عبر المحاكاة مع تحفظات JIT/Go/Java/.NET؛ نواة مشتركة.';
  @override
  String get tart =>
      'تحكم كامل: توزيعتك ووحدات النواة وsudo طويل؛ أقل كثافة، ‎50 GB لكل instance، يحتاج إلى ISO أو صورة منشورة.';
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
  String get serving => 'يخدم';
  @override
  String get runsOn => 'يعمل على';
  @override
  String get image => 'الصورة';
  @override
  String get capacity => 'السعة';
  @override
  String get needed => 'لا يزال مطلوبًا';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$ar extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'مُفعّل runtime واحد فقط، فلا شيء للتقسيم. فعّل آخر في الخطوة السابقة (Docker أو حاوية Apple أو tart) لتقسيم سعة هذا الـ Mac.';
  @override
  String get computer => 'بيئة تشغيل واحدة فقط مفعّلة، فلا شيء للتقسيم.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$ar extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'متوقف افتراضيًا: يحدد ملف المستودع ما يُثبَّت على هذا الـ Mac.';
  @override
  String get computer => 'متوقف افتراضيًا: ملف في المستودع يحدد ما يُثبَّت على هذا الجهاز.';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$ar extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'تدقيق ليلي للتبعيات';
  @override
  String get purpose =>
      'تستنسخ المستودع وتشغّل npm audit وتحفظ audit.json ضمن المخرجات. يفشل التشغيل عند العثور على تحذير أمني بالمستوى المحدد أو أعلى، مما يُطلق تنبيهًا.';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$ar extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'فروع مهجورة';
  @override
  String get purpose =>
      'تسرد فروع المستودع التي ليس فيها commit خلال عدد الأيام المحدد، في stale-branches.txt. تكتفي بالإبلاغ ولا تحذف شيئًا.';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$ar extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'تبعيات قديمة';
  @override
  String get purpose =>
      'تثبّت تبعيات npm لمستودع وتحفظ القديم منها في outdated.json. لا تفشل أبدًا بسبب الحزم القديمة، بل فقط عندما يتعطل الفحص نفسه.';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$ar extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'توفّر نقطة نهاية';
  @override
  String get purpose =>
      'تطلب عنوان URL كل 15 دقيقة وتفشل، مما يُطلق تنبيهًا، عندما لا تكون الحالة هي المتوقعة أو تنتهي مهلة الطلب.';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$ar extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'انتهاء صلاحية شهادة';
  @override
  String get purpose => 'تحذّر قبل انتهاء صلاحية شهادة TLS لمضيف.';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$ar extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'تقرير API';
  @override
  String get purpose => 'تجلب تقريرًا من API برمز محفوظ في Keychain.';
  @override
  String get purposeOther => 'تجلب تقريرًا من API برمز يحفظه الـ daemon.';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$ar extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'نسخة مطابقة من مستودع';
  @override
  String get purpose => 'تحتفظ بـ git bundle أسبوعي لمستودع، يُنسخ إلى الخارج ضمن المخرجات.';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$ar extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'مراجعة بالذكاء الاصطناعي';
  @override
  String get purpose =>
      'تبني برنامج ai-review من مستودع، وتطلب من نموذج Ollama محلي حكمًا على أحدث commit في مستودع آخر (decision.json)، وتكتب مراجعة نصية (review.md). شغّلها يدويًا.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$ar extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'المستودع (HTTPS)';
  @override
  String get level => 'الفشل ابتداءً من';
  @override
  String get staleDays => 'مهجور بعد (أيام)';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => 'الحالة المتوقعة';
  @override
  String get host => 'المضيف';
  @override
  String get warnDays => 'التحذير قبل (أيام)';
  @override
  String get reportUrl => 'عنوان URL للتقرير (HTTPS)';
  @override
  String get tokenItem => 'عنصر Keychain للرمز';
  @override
  String get tokenItemOther => 'اسم السر الخاص بالرمز';
  @override
  String get program => 'مستودع البرنامج (HTTPS)';
  @override
  String get programRef => 'فرع البرنامج أو وسمه';
  @override
  String get ollama => 'عنوان Ollama ‏(loopback)';
  @override
  String get decisionModel => 'نموذج الحكم';
  @override
  String get reviewModel => 'نموذج المراجعة';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$ar extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => 'متوسطة';
  @override
  String get high => 'عالية';
  @override
  String get critical => 'حرجة';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$ar extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'أدخل عنوان URL لمستودع يبدأ بـ https://، مثل https://github.com/acme/web.git.';
  @override
  String get url => 'أدخل عنوان URL يبدأ بـ https:// دون مسافات أو صياغة shell.';
  @override
  String days({required Object max}) => 'أدخل عددًا صحيحًا من الأيام، من 1 إلى ${max}.';
  @override
  String get status => 'أدخل رمز حالة HTTP، مثل 200.';
  @override
  String get host => 'أدخل اسم مضيف، مثل example.com.';
  @override
  String get item => 'استخدم الحروف والأرقام و . _ + : و - فقط.';
  @override
  String get ref => 'أدخل اسمًا دون مسافات لا يبدأ بشرطة.';
  @override
  String get ollama => 'أدخل 127.0.0.1 أو localhost مع منفذ، مثل 127.0.0.1:11434.';
  @override
  String get model => 'استخدم الحروف والأرقام و . _ + : و - فقط.';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$ar extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => 'كل أحد عند ${time}';
  @override
  String monday({required Object time}) => 'كل اثنين عند ${time}';
  @override
  String tuesday({required Object time}) => 'كل ثلاثاء عند ${time}';
  @override
  String wednesday({required Object time}) => 'كل أربعاء عند ${time}';
  @override
  String thursday({required Object time}) => 'كل خميس عند ${time}';
  @override
  String friday({required Object time}) => 'كل جمعة عند ${time}';
  @override
  String saturday({required Object time}) => 'كل سبت عند ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$ar extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'هل تريد إيقاف الفحص؟';
  @override
  String get message => 'إغلاق النموذج يوقف الفحص. إنه تشغيل حقيقي، لذا يبقى ما فعله حتى الآن.';
  @override
  String get confirm => 'إيقاف وإغلاق';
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
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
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
  String get file => 'اختيار ملف…';
  @override
  String get folder => 'اختيار مجلد…';
  @override
  String get needsNewer => 'تحتاج قراءة ملف أو مجلد إلى daemon أحدث. املأ المهمة بنفسك.';
  @override
  String get help =>
      'تقرأ kinhin ملفات البيان في المجلد، أو سطر shebang والأوامر في السكربت، وتملأ المهمة. لا ترى VM المشغّل أي مجلد من هذا الـ Mac، لذا يُنسخ السكربت إلى المهمة.';
  @override
  String get helpOther =>
      'يقرأ kinhin ملفات البيان في المجلد، أو سطر shebang والأوامر في السكربت، ويملأ المهمة. لا يرى المشغّل أي مجلد من هذا الجهاز، لذا يُنسخ السكربت إلى المهمة.';
  @override
  String get reading => 'جارٍ قراءة المصدر…';
  @override
  String get language => 'اللغة';
  @override
  String get detected => 'مُكتشَف';
  @override
  String called({required Object command}) => 'يستدعي السكربت ${command}';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'لم يتم اكتشاف أي أداة؛ الأمر أدناه نقطة بداية.';
  @override
  String replaced({required Object fields}) => 'استبدل المصدر ما كنت قد ضبطته: ${fields}.';
  @override
  String get putBack => 'استعادة ما أدخلته';
  @override
  late final _Translations$tasks$form$source$warnings$ar warnings = _Translations$tasks$form$source$warnings$ar._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$ar extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'أدخل اسمًا.';
  @override
  String get noCommand => 'أدخل أمرًا أو سكربتًا.';
  @override
  String get noInterval => 'أدخل رقمًا ووحدة، مثل 30m أو 6h.';
  @override
  String get envWithoutName => 'يحتاج كل متغير بيئة إلى اسم.';
  @override
  String get secretWithoutName => 'يحتاج كل سر إلى اسم.';
  @override
  String get noConsent => 'أكّد أن هذه المهمة غير معزولة.';
  @override
  String get changed =>
      'تغيّرت هذه المهمة في config.yaml أثناء فتح النموذج. احفظ مرة أخرى لاستبدالها بما هو هنا، أو ألغِ للإبقاء عليها.';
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
  @override
  String get noteMachine => 'متوقف افتراضيًا: ملف في المستودع يحدد ما يُثبَّت على هذا الجهاز.';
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

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$ar extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'الإظهار في Finder عند الانتهاء';
  @override
  String get other => 'فتح المجلد عند الانتهاء';
}

// Path: tools.video.show
class _Translations$tools$video$show$ar extends Translations$tools$video$show$en {
  _Translations$tools$video$show$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'إظهار في Finder';
  @override
  String get other => 'فتح المجلد';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$ar extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand => 'لم يُعثر في المجلد على أمر بناء أو اختبار؛ عدّل الأمر قبل إضافة المهمة.';
  @override
  String unknownTools({required Object names}) => 'غير موجودة في الفهرس، لذا لا يمكن لأي مهمة تثبيتها: ${names}';
  @override
  String get noRemote =>
      'لا ترى VM المشغّل أي مجلد من هذا الـ Mac، لذا تعمل هذه المهمة هنا دون عزل. أضف git remote إلى المجلد لتشغيلها في VM المشغّل.';
  @override
  String get noRemoteOther =>
      'لا ترى حاوية Docker أي مجلد من هذا الجهاز، لذا تعمل هذه المهمة هنا دون عزل. أضف git remote إلى المجلد لتشغيلها في حاوية Docker.';
  @override
  String get nothingDetected => 'لم تُكتشف في الملف أي لغة أو أداة؛ عدّل الأمر قبل إضافة المهمة.';
  @override
  String notAShellScript({required Object language}) =>
      'الملف مكتوب بلغة ${language}، لكن الـ shell هو الذي يقرأ المهمة؛ عدّل الأمر ليستدعي برنامج ${language}.';
  @override
  String get configUnreadable =>
      'تعذّر على kinhin قراءة config.yaml، لذا لا يعرف ما تحتويه الصورة. يُظهر الفحص الأدوات الناقصة.';
  @override
  String environmentVariables({required Object names}) =>
      'يستخدم الأمر متغيرات بيئة (${names}). لا ترث VM المشغّل بيئة هذا الـ Mac: ضع القيم غير الحساسة في env: والأسرار في secrets:، وتُقرأ عبر \$KINHIN_SECRETS_DIR/NAME أو، مع env: true، عبر \$NAME.';
  @override
  String environmentVariablesOther({required Object names}) =>
      'يستخدم الأمر متغيرات بيئة (${names}). لا ترث حاوية Docker بيئة هذا الجهاز: ضع القيم غير الحساسة في env: والأسرار في secrets:، وتُقرأ عبر \$KINHIN_SECRETS_DIR/NAME أو، مع env: true، عبر \$NAME.';
  @override
  String xcodeImage({required Object image}) => 'يحتاج هذا إلى Xcode الكامل: جهّز الصورة من أساس يتضمنه، مثل ${image}.';
  @override
  String xcodeBaseImage({required Object image}) =>
      'يلزم Xcode الكامل ولا يمكن تثبيته كسلسلة أدوات: اضبط base_image: (أو `image prepare --source`) على صورة تتضمنه، مثل ${image}';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'يلزم Xcode الكامل (مثبَّت على Xcode ${version}) ولا يمكن تثبيته كسلسلة أدوات: اضبط base_image: (أو `image prepare --source`) على صورة تتضمنه، مثل ${image}';
  @override
  String get xcodeNeedsMac =>
      'يحتاج هذا إلى Xcode الذي لا يعمل إلا على Mac، لذا لا يمكن للمهمة أن تعمل على هذا الجهاز.';
  @override
  String get hiddenCredential =>
      'يحتوي السكربت على ما يشبه بيانات اعتماد، وهي مخفية هنا. خزّنها كسرّ للمهمة وضع اسمها في الأمر بدلًا منها.';
}
