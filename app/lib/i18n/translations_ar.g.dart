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
  late final _Translations$isolation$ar isolation = _Translations$isolation$ar._(_root);
  @override
  late final _Translations$toolchains$ar toolchains = _Translations$toolchains$ar._(_root);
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
  String get copied => 'تم النسخ';
  @override
  String copyNamed({required Object name}) => 'نسخ ${name}';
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
