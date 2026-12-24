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
  late final _Translations$accounts$ar accounts = _Translations$accounts$ar._(_root);
  @override
  late final _Translations$fleet$ar fleet = _Translations$fleet$ar._(_root);
  @override
  late final _Translations$setup$ar setup = _Translations$setup$ar._(_root);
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
  String get pastePersonal => 'الصق رمز وصول شخصي';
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
