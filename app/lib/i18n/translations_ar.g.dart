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
  late final _Translations$settings$ar settings = _Translations$settings$ar._(_root);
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
  String get startFleet => 'بدء الأسطول عند تسجيل الدخول';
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

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ar extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ar._(TranslationsAr root) : this._root = root, super.internal(root);

  final TranslationsAr _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'مستخدمو صندوق الحماية';
}
