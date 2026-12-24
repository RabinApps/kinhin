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
  late final _Translations$jobs$ar jobs = _Translations$jobs$ar._(_root);
  @override
  late final _Translations$fleet$ar fleet = _Translations$fleet$ar._(_root);
  @override
  late final _Translations$runtimesPage$ar runtimesPage = _Translations$runtimesPage$ar._(_root);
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

// Path: jobs
class _Translations$jobs$ar extends Translations$jobs$en {
  _Translations$jobs$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'تم.';
  @override
  String get cancelled => 'أُلغي.';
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
}

// Path: fleet.notes
class _Translations$fleet$notes$ar extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'جارٍ فحص الأسطول…';
  @override
  String unreachable({required Object reason}) => 'الأسطول لا يستجيب — ${reason}';
  @override
  String get autoResume => 'الاستئناف التلقائي قيد التشغيل — يحرّر الأسطول نفسه عندما يصبح الطابور فارغًا.';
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
  String defaultNamed({required Object name}) => 'المجمّع الافتراضي ${name}';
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
