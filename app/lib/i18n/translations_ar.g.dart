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
  late final _Translations$diagnostics$ar diagnostics = _Translations$diagnostics$ar._(_root);
  @override
  late final _Translations$fleet$ar fleet = _Translations$fleet$ar._(_root);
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
  @override
  late final _Translations$diagnostics$workflow$ar workflow = _Translations$diagnostics$workflow$ar._(_root);
  @override
  late final _Translations$diagnostics$video$ar video = _Translations$diagnostics$video$ar._(_root);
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

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$ar extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'مهمة';
  @override
  String get allJobs => 'كل المهام';
  @override
  String get run => 'تشغيل سير العمل';
  @override
  String get runAgain => 'تشغيل مجددًا';
  @override
  String get done => 'تم';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$ar extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'اختيار مستودع…';
  @override
  String get changeRepository => 'تغيير المستودع…';
  @override
  String get pick => 'اختر المستودع الذي يحتوي مجلد .kinhin/videos/ فيه على فيديوهاتك.';
  @override
  String get videos => 'الفيديوهات';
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
  String get showMac => 'إظهار في Finder';
  @override
  String get searchMusic => 'ابحث عن موسيقى مجانية (CC0 والملك العام)';
  @override
  String get search => 'بحث';
  @override
  String get add => 'إضافة إلى الفيديو';
  @override
  String added({required Object title, required Object video}) => 'تمت إضافة “${title}” إلى ${video}.';
  @override
  String saved({required Object title, required Object snippet}) =>
      'تم حفظ “${title}”. أضف هذا إلى إعدادات الفيديو:\n${snippet}';
  @override
  String get licenses => 'التراخيص كما صرّح بها المصدر. أنت مسؤول عن كيفية استخدامك للمقطوعة.';
  @override
  String get hint => 'تعمل عمليات البناء في حاوية (حاوية Apple أو Docker)؛ يُنزّل أول بناء صورة الفيديو.';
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
