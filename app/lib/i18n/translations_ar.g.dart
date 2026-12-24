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
  late final _Translations$pipeline$ar pipeline = _Translations$pipeline$ar._(_root);
  @override
  late final _Translations$tools$ar tools = _Translations$tools$ar._(_root);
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
  @override
  String get daemonBadge => 'daemon الخلفية';
  @override
  late final _Translations$fleet$eta$ar eta = _Translations$fleet$eta$ar._(_root);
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
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'تعمل خدمة الخلفية بالإصدار ${daemon}، وهذا التطبيق بالإصدار ${app}.';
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
