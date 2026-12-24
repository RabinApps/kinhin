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
  late final _Translations$tasks$ar tasks = _Translations$tasks$ar._(_root);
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
  late final _Translations$tasks$tiles$ar tiles = _Translations$tasks$tiles$ar._(_root);
  @override
  late final _Translations$tasks$list$ar list = _Translations$tasks$list$ar._(_root);
  @override
  String get back => '‹ كل المهام';
  @override
  String get runNow => 'تشغيل الآن';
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
