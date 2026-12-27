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
class TranslationsHe extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsHe({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.he,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <he>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsHe _root = this; // ignore: unused_field

  @override
  TranslationsHe $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsHe(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$he sections = _Translations$sections$he._(_root);
  @override
  late final _Translations$shell$he shell = _Translations$shell$he._(_root);
  @override
  late final _Translations$common$he common = _Translations$common$he._(_root);
  @override
  late final _Translations$time$he time = _Translations$time$he._(_root);
  @override
  late final _Translations$runtimes$he runtimes = _Translations$runtimes$he._(_root);
  @override
  late final _Translations$phases$he phases = _Translations$phases$he._(_root);
  @override
  late final _Translations$failures$he failures = _Translations$failures$he._(_root);
  @override
  late final _Translations$daemonStart$he daemonStart = _Translations$daemonStart$he._(_root);
  @override
  late final _Translations$jobs$he jobs = _Translations$jobs$he._(_root);
  @override
  late final _Translations$accounts$he accounts = _Translations$accounts$he._(_root);
  @override
  late final _Translations$diagnostics$he diagnostics = _Translations$diagnostics$he._(_root);
  @override
  late final _Translations$fleet$he fleet = _Translations$fleet$he._(_root);
  @override
  late final _Translations$intents$he intents = _Translations$intents$he._(_root);
  @override
  late final _Translations$isolation$he isolation = _Translations$isolation$he._(_root);
  @override
  late final _Translations$menu$he menu = _Translations$menu$he._(_root);
  @override
  late final _Translations$pipeline$he pipeline = _Translations$pipeline$he._(_root);
  @override
  late final _Translations$runtimesPage$he runtimesPage = _Translations$runtimesPage$he._(_root);
  @override
  late final _Translations$settings$he settings = _Translations$settings$he._(_root);
  @override
  late final _Translations$setup$he setup = _Translations$setup$he._(_root);
  @override
  late final _Translations$system$he system = _Translations$system$he._(_root);
  @override
  late final _Translations$tasks$he tasks = _Translations$tasks$he._(_root);
  @override
  late final _Translations$toolchains$he toolchains = _Translations$toolchains$he._(_root);
  @override
  late final _Translations$tools$he tools = _Translations$tools$he._(_root);
  @override
  late final _Translations$tray$he tray = _Translations$tray$he._(_root);
}

// Path: sections
class _Translations$sections$he extends Translations$sections$en {
  _Translations$sections$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'צי';
  @override
  String get tasks => 'משימות';
  @override
  String get runtimes => 'סביבות';
  @override
  String get accounts => 'חשבונות';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get isolation => 'בידוד';
  @override
  String get diagnostics => 'אבחון';
  @override
  String get settings => 'הגדרות';
}

// Path: shell
class _Translations$shell$he extends Translations$shell$en {
  _Translations$shell$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'פתיחת הניווט';
  @override
  String get showSidebar => 'הצגת סרגל הצד';
  @override
  String get hideSidebar => 'הסתרת סרגל הצד';
  @override
  String get sidebarNeedsRoom => 'הרחיבו את החלון כדי להציג את סרגל הצד';
  @override
  String get updateDaemon => 'הדף הזה דורש daemon חדש יותר. עדכנו את ה-daemon כדי להשתמש בו.';
  @override
  String get connecting => 'מתחבר…';
  @override
  String notResponding({required Object reason}) => 'הצי לא מגיב — ${reason}';
}

// Path: common
class _Translations$common$he extends Translations$common$en {
  _Translations$common$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'ביטול';
  @override
  String get ok => 'אישור';
  @override
  String get dismiss => 'סגירה';
  @override
  String get delete => 'מחיקה';
  @override
  String get save => 'שמירה';
  @override
  String get back => 'הקודם';
  @override
  String get close => 'סגירה';
  @override
  String get copy => 'העתקה';
  @override
  String get copied => 'הועתק';
  @override
  String copyNamed({required Object name}) => 'העתקת ${name}';
  @override
  String deleteNamed({required Object name}) => 'מחיקת ${name}';
  @override
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => 'בעבודה';
  @override
  String get openFailed => 'לא ניתן לפתוח';
  @override
  String get add => 'הוספה';
  @override
  String get remove => 'הסרה';
  @override
  String get edit => 'עריכה';
  @override
  String get retry => 'ניסיון חוזר';
  @override
  String get refresh => 'רענון';
  @override
  String get apply => 'החלה';
  @override
  String get revert => 'שחזור';
  @override
  String less({required Object name}) => '${name}: פחות';
  @override
  String more({required Object name}) => '${name}: יותר';
  @override
  String get showValue => 'הצגת הערך';
  @override
  String get hideValue => 'הסתרת הערך';
}

// Path: time
class _Translations$time$he extends Translations$time$en {
  _Translations$time$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} שנ׳';
  @override
  String minutes({required Object n}) => '${n} דק׳';
  @override
  String hours({required Object h, required Object m}) => '${h} שע׳ ${m} דק׳';
  @override
  String days({required Object d, required Object h}) => '${d} ימ׳ ${h} שע׳';
}

// Path: runtimes
class _Translations$runtimes$he extends Translations$runtimes$en {
  _Translations$runtimes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (קונטיינר Apple)';
  @override
  String get docker => 'Docker';
  @override
  String get host => 'Host';
}

// Path: phases
class _Translations$phases$he extends Translations$phases$en {
  _Translations$phases$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get cloning => 'משוכפל';
  @override
  String get booting => 'מאותחל';
  @override
  String get registering => 'נרשם';
  @override
  String get warm => 'חם';
  @override
  String get ready => 'מוכן';
  @override
  String get busy => 'תפוס';
  @override
  String get deleting => 'נמחק';
  @override
  String get failed => 'נכשל';
}

// Path: failures
class _Translations$failures$he extends Translations$failures$en {
  _Translations$failures$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'ה-daemon לא פועל';
  @override
  String pathTooLong({required Object path}) => 'הנתיב של ה-socket שלו ארוך מדי: ${path}';
  @override
  String timedOut({required Object seconds}) => 'אין תשובה תוך ${seconds} שנ׳';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => 'לא ניתן היה לקרוא את התשובה שלו (${detail})';
  @override
  String get tooOld => 'ה-daemon ישן יותר מהאפליקציה הזו — עדכנו אותו';
  @override
  String get configChanged => 'config.yaml השתנה בינתיים. הוא נקרא מחדש; בדקו אותו ונסו שוב';
  @override
  String get cliMissing => 'בגרסה זו של kinhin אין כלי שורת פקודה';
  @override
  String get cliTooOld => 'כלי שורת הפקודה באפליקציה הזו עדיין לא יכול לעשות זאת';
  @override
  String get stopped => 'הפעולה בוטלה';
}

// Path: daemonStart
class _Translations$daemonStart$he extends Translations$daemonStart$en {
  _Translations$daemonStart$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'הפעלת daemon';
  @override
  String get stillStarting => 'ה-daemon ברקע עדיין מתחיל. פתחו את kinhin שוב בעוד דקה.';
  @override
  String failed({required Object reason}) => 'kinhin לא הצליח להפעיל את ה-daemon ברקע: ${reason}';
  @override
  String get noAnswer => 'הוא לא מגיב';
  @override
  String get needsMove => 'kinhin לא הצליח להפעיל את ה-daemon ברקע: העבר את kinhin לתיקיית היישומים ופתח אותו מחדש.';
}

// Path: jobs
class _Translations$jobs$he extends Translations$jobs$en {
  _Translations$jobs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'בעבודה…';
  @override
  String get succeeded => 'בוצע.';
  @override
  String failed({required Object reason}) => 'הפעולה נכשלה: ${reason}';
  @override
  String byHand({required Object command}) => '\nאפשר גם להריץ זאת בטרמינל: ${command}';
  @override
  String byHandMachine({required Object command}) => '\nאפשר גם להריץ זאת בחלון טרמינל: ${command}';
  @override
  String get cancelled => 'בוטל.';
  @override
  String lost({required Object reason}) => 'אין עדכון כרגע: ${reason}';
  @override
  String get cancelFailed => 'לא ניתן לעצור';
}

// Path: accounts
class _Translations$accounts$he extends Translations$accounts$en {
  _Translations$accounts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$he subtitle = _Translations$accounts$subtitle$he._(_root);
  @override
  String configProblem({required Object reason}) =>
      'יש בעיה ב-config.yaml — ${reason}. תקנו אותו תחת סביבות ← עריכת YAML.';
  @override
  String get openConfig => 'פתיחת התצורה';
  @override
  late final _Translations$accounts$picker$he picker = _Translations$accounts$picker$he._(_root);
  @override
  late final _Translations$accounts$status$he status = _Translations$accounts$status$he._(_root);
  @override
  late final _Translations$accounts$card$he card = _Translations$accounts$card$he._(_root);
  @override
  late final _Translations$accounts$scopeLabel$he scopeLabel = _Translations$accounts$scopeLabel$he._(_root);
  @override
  late final _Translations$accounts$scopeHint$he scopeHint = _Translations$accounts$scopeHint$he._(_root);
  @override
  late final _Translations$accounts$serverHint$he serverHint = _Translations$accounts$serverHint$he._(_root);
  @override
  late final _Translations$accounts$removal$he removal = _Translations$accounts$removal$he._(_root);
  @override
  late final _Translations$accounts$more$he more = _Translations$accounts$more$he._(_root);
  @override
  late final _Translations$accounts$needs$he needs = _Translations$accounts$needs$he._(_root);
}

// Path: diagnostics
class _Translations$diagnostics$he extends Translations$diagnostics$en {
  _Translations$diagnostics$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'תקינות, יומנים, בדיקות ביצועים וכלים במקום אחד.';
  @override
  String get sections => 'חלקי האבחון';
  @override
  String ago({required Object time}) => 'לפני ${time}';
  @override
  late final _Translations$diagnostics$panes$he panes = _Translations$diagnostics$panes$he._(_root);
  @override
  late final _Translations$diagnostics$health$he health = _Translations$diagnostics$health$he._(_root);
  @override
  late final _Translations$diagnostics$checks$he checks = _Translations$diagnostics$checks$he._(_root);
  @override
  late final _Translations$diagnostics$posture$he posture = _Translations$diagnostics$posture$he._(_root);
  @override
  late final _Translations$diagnostics$healing$he healing = _Translations$diagnostics$healing$he._(_root);
  @override
  late final _Translations$diagnostics$outcomes$he outcomes = _Translations$diagnostics$outcomes$he._(_root);
  @override
  late final _Translations$diagnostics$keychain$he keychain = _Translations$diagnostics$keychain$he._(_root);
  @override
  late final _Translations$diagnostics$logs$he logs = _Translations$diagnostics$logs$he._(_root);
  @override
  late final _Translations$diagnostics$suites$he suites = _Translations$diagnostics$suites$he._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$he benchmarks = _Translations$diagnostics$benchmarks$he._(_root);
  @override
  late final _Translations$diagnostics$containers$he containers = _Translations$diagnostics$containers$he._(_root);
  @override
  late final _Translations$diagnostics$tools$he tools = _Translations$diagnostics$tools$he._(_root);
}

// Path: fleet
class _Translations$fleet$he extends Translations$fleet$en {
  _Translations$fleet$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$he state = _Translations$fleet$state$he._(_root);
  @override
  late final _Translations$fleet$actions$he actions = _Translations$fleet$actions$he._(_root);
  @override
  late final _Translations$fleet$actionNamed$he actionNamed = _Translations$fleet$actionNamed$he._(_root);
  @override
  late final _Translations$fleet$actionFailed$he actionFailed = _Translations$fleet$actionFailed$he._(_root);
  @override
  late final _Translations$fleet$notes$he notes = _Translations$fleet$notes$he._(_root);
  @override
  late final _Translations$fleet$reloadConfig$he reloadConfig = _Translations$fleet$reloadConfig$he._(_root);
  @override
  late final _Translations$fleet$stopFleet$he stopFleet = _Translations$fleet$stopFleet$he._(_root);
  @override
  late final _Translations$fleet$pauseFleet$he pauseFleet = _Translations$fleet$pauseFleet$he._(_root);
  @override
  late final _Translations$fleet$deleteInstance$he deleteInstance = _Translations$fleet$deleteInstance$he._(_root);
  @override
  late final _Translations$fleet$summary$he summary = _Translations$fleet$summary$he._(_root);
  @override
  late final _Translations$fleet$lane$he lane = _Translations$fleet$lane$he._(_root);
  @override
  late final _Translations$fleet$jobs$he jobs = _Translations$fleet$jobs$he._(_root);
  @override
  late final _Translations$fleet$queue$he queue = _Translations$fleet$queue$he._(_root);
  @override
  String get daemonBadge => 'daemon ברקע';
  @override
  late final _Translations$fleet$eta$he eta = _Translations$fleet$eta$he._(_root);
}

// Path: intents
class _Translations$intents$he extends Translations$intents$en {
  _Translations$intents$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$he status = _Translations$intents$status$he._(_root);
  @override
  late final _Translations$intents$pause$he pause = _Translations$intents$pause$he._(_root);
  @override
  late final _Translations$intents$resume$he resume = _Translations$intents$resume$he._(_root);
  @override
  late final _Translations$intents$start$he start = _Translations$intents$start$he._(_root);
  @override
  late final _Translations$intents$stop$he stop = _Translations$intents$stop$he._(_root);
  @override
  late final _Translations$intents$vm$he vm = _Translations$intents$vm$he._(_root);
  @override
  late final _Translations$intents$diagnosis$he diagnosis = _Translations$intents$diagnosis$he._(_root);
  @override
  late final _Translations$intents$autoResume$he autoResume = _Translations$intents$autoResume$he._(_root);
  @override
  late final _Translations$intents$doctor$he doctor = _Translations$intents$doctor$he._(_root);
  @override
  late final _Translations$intents$failed$he failed = _Translations$intents$failed$he._(_root);
}

// Path: isolation
class _Translations$isolation$he extends Translations$isolation$en {
  _Translations$isolation$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'איך עבודות ומשימות מופרדות מה-Mac שלכם וזו מזו.';
  @override
  String get subtitleMachine => 'איך עבודות ומשימות מופרדות מהמחשב הזה וזו מזו.';
  @override
  String get openConfig => 'פתיחת config.yaml';
  @override
  String get saveFailed => 'לא ניתן לשמור את ההגדרה';
  @override
  String get unchecked =>
      'ה-daemon לא יכול לומר אם משימות בארגז חול יכולות לרוץ כאן, ולכן שום דבר ברשימה הזו לא נחשב מוכן.';
  @override
  late final _Translations$isolation$banner$he banner = _Translations$isolation$banner$he._(_root);
  @override
  late final _Translations$isolation$reach$he reach = _Translations$isolation$reach$he._(_root);
  @override
  late final _Translations$isolation$levels$he levels = _Translations$isolation$levels$he._(_root);
  @override
  late final _Translations$isolation$jobs$he jobs = _Translations$isolation$jobs$he._(_root);
  @override
  late final _Translations$isolation$accounts$he accounts = _Translations$isolation$accounts$he._(_root);
  @override
  late final _Translations$isolation$runners$he runners = _Translations$isolation$runners$he._(_root);
  @override
  late final _Translations$isolation$profile$he profile = _Translations$isolation$profile$he._(_root);
  @override
  late final _Translations$isolation$cache$he cache = _Translations$isolation$cache$he._(_root);
  @override
  late final _Translations$isolation$engine$he engine = _Translations$isolation$engine$he._(_root);
  @override
  late final _Translations$isolation$ownUser$he ownUser = _Translations$isolation$ownUser$he._(_root);
  @override
  late final _Translations$isolation$users$he users = _Translations$isolation$users$he._(_root);
  @override
  late final _Translations$isolation$host$he host = _Translations$isolation$host$he._(_root);
}

// Path: menu
class _Translations$menu$he extends Translations$menu$en {
  _Translations$menu$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$he app = _Translations$menu$app$he._(_root);
  @override
  late final _Translations$menu$edit$he edit = _Translations$menu$edit$he._(_root);
  @override
  late final _Translations$menu$window$he window = _Translations$menu$window$he._(_root);
  @override
  late final _Translations$menu$help$he help = _Translations$menu$help$he._(_root);
}

// Path: pipeline
class _Translations$pipeline$he extends Translations$pipeline$en {
  _Translations$pipeline$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job} — שלבים';
  @override
  String minutes({required Object m, required Object s}) => '${m} דק׳ ${s} שנ׳';
  @override
  String timeLeft({required Object time}) => 'נותרו ≈ ${time}';
  @override
  late final _Translations$pipeline$states$he states = _Translations$pipeline$states$he._(_root);
  @override
  String get waiting => 'ממתין';
  @override
  String runningFor({required Object time}) => 'רץ כבר ${time}';
  @override
  String get finishedNow => 'הסתיים זה עתה';
  @override
  String finishedAgo({required Object time}) => 'הסתיים לפני ${time}';
  @override
  String get thisVm => 'ה-VM הזה';
  @override
  String get thisVmMachine => 'המופע הזה';
  @override
  String runner({required Object name}) => 'runner ${name}';
  @override
  String get loading => 'טוען…';
  @override
  String get none => 'אין משימה שרצה על ה-VM הזה.';
  @override
  String get noneMachine => 'אין משימה שרצה על המופע הזה.';
  @override
  String get ended => 'המשימה הזו הסתיימה; מוצג המצב האחרון הידוע שלה.';
  @override
  String jobsOnly({required Object forge}) => '${forge} מדווח על משימות, לא על שלבים בודדים.';
  @override
  String noSteps({required Object forge}) => '${forge} לא חושף שלבים עבור המשימה הזו.';
  @override
  String get stepsNote => 'השלבים נטענים מה-forge. ליומן המלא השתמשו ב״פתיחה בדפדפן״.';
  @override
  String get wholeJob => 'פלט המשימה כולה';
  @override
  String get live => 'חי';
  @override
  String get loadingOutput => 'טוען פלט…';
  @override
  String get notStarted => 'עדיין לא התחיל.';
  @override
  String noJobOutput({required Object forge}) => 'אין פלט מ-${forge} עבור המשימה הזו (עדיין).';
  @override
  String noStepOutput({required Object forge}) => 'אין פלט מ-${forge} עבור השלב הזה (עדיין).';
  @override
  String get noOutput => 'אין עדיין פלט.';
  @override
  String get truncated => 'מוצג רק הפלט האחרון.';
  @override
  String get allJobs => 'כל המשימות';
  @override
  String get steps => 'שלבים';
  @override
  String get openInBrowser => 'פתיחה בדפדפן';
  @override
  String get openFailed => 'לא ניתן לפתוח את הדפדפן';
}

// Path: runtimesPage
class _Translations$runtimesPage$he extends Translations$runtimesPage$en {
  _Translations$runtimesPage$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'איפה משימות רצות, כמה, ואיך הן מנותבות.';
  @override
  late final _Translations$runtimesPage$configProblem$he configProblem = _Translations$runtimesPage$configProblem$he._(
    _root,
  );
  @override
  String get editYaml => 'עריכת YAML…';
  @override
  String get updateFailed => 'לא ניתן לעדכן את תצורת הניתוב';
  @override
  String labels({required Object labels}) => 'תוויות: ${labels}';
  @override
  String get thisMachine => 'Host (המחשב הזה)';
  @override
  String get thisMac => 'Host (ה-Mac הזה)';
  @override
  String get appleContainer => 'Apple container';
  @override
  late final _Translations$runtimesPage$capacity$he capacity = _Translations$runtimesPage$capacity$he._(_root);
  @override
  late final _Translations$runtimesPage$idle$he idle = _Translations$runtimesPage$idle$he._(_root);
  @override
  late final _Translations$runtimesPage$apply$he apply = _Translations$runtimesPage$apply$he._(_root);
  @override
  late final _Translations$runtimesPage$split$he split = _Translations$runtimesPage$split$he._(_root);
  @override
  late final _Translations$runtimesPage$card$he card = _Translations$runtimesPage$card$he._(_root);
  @override
  late final _Translations$runtimesPage$tool$he tool = _Translations$runtimesPage$tool$he._(_root);
  @override
  late final _Translations$runtimesPage$image$he image = _Translations$runtimesPage$image$he._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$he rebuild = _Translations$runtimesPage$rebuild$he._(_root);
  @override
  late final _Translations$runtimesPage$images$he images = _Translations$runtimesPage$images$he._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$he tartLinux = _Translations$runtimesPage$tartLinux$he._(_root);
  @override
  late final _Translations$runtimesPage$docker$he docker = _Translations$runtimesPage$docker$he._(_root);
  @override
  late final _Translations$runtimesPage$pools$he pools = _Translations$runtimesPage$pools$he._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$he poolSheet = _Translations$runtimesPage$poolSheet$he._(_root);
  @override
  late final _Translations$runtimesPage$host$he host = _Translations$runtimesPage$host$he._(_root);
  @override
  late final _Translations$runtimesPage$routes$he routes = _Translations$runtimesPage$routes$he._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$he addRoute = _Translations$runtimesPage$addRoute$he._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$he editConfig = _Translations$runtimesPage$editConfig$he._(_root);
  @override
  late final _Translations$runtimesPage$install$he install = _Translations$runtimesPage$install$he._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$he homebrew = _Translations$runtimesPage$homebrew$he._(_root);
  @override
  late final _Translations$runtimesPage$linux$he linux = _Translations$runtimesPage$linux$he._(_root);
}

// Path: settings
class _Translations$settings$he extends Translations$settings$en {
  _Translations$settings$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => 'לא נשמר — ${reason}';
  @override
  String get notApplied => 'שינוי התצורה לא הוחל';
  @override
  String unreadableConfig({required Object reason}) =>
      'יש בעיה ב-config.yaml — ${reason}. תקנו אותו תחת סביבות ← עריכת YAML.';
  @override
  String get stillSaving => 'שינוי אחר עדיין נשמר — נסו שוב בעוד רגע.';
  @override
  late final _Translations$settings$language$he language = _Translations$settings$language$he._(_root);
  @override
  late final _Translations$settings$launch$he launch = _Translations$settings$launch$he._(_root);
  @override
  late final _Translations$settings$updates$he updates = _Translations$settings$updates$he._(_root);
  @override
  late final _Translations$settings$commandLine$he commandLine = _Translations$settings$commandLine$he._(_root);
  @override
  late final _Translations$settings$files$he files = _Translations$settings$files$he._(_root);
  @override
  late final _Translations$settings$telemetry$he telemetry = _Translations$settings$telemetry$he._(_root);
  @override
  late final _Translations$settings$alerts$he alerts = _Translations$settings$alerts$he._(_root);
  @override
  late final _Translations$settings$webhook$he webhook = _Translations$settings$webhook$he._(_root);
  @override
  late final _Translations$settings$daemon$he daemon = _Translations$settings$daemon$he._(_root);
  @override
  late final _Translations$settings$sandbox$he sandbox = _Translations$settings$sandbox$he._(_root);
  @override
  late final _Translations$settings$reset$he reset = _Translations$settings$reset$he._(_root);
  @override
  late final _Translations$settings$feedback$he feedback = _Translations$settings$feedback$he._(_root);
  @override
  late final _Translations$settings$support$he support = _Translations$settings$support$he._(_root);
}

// Path: setup
class _Translations$setup$he extends Translations$setup$en {
  _Translations$setup$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'שלב ${n} מתוך ${total} — ${title}';
  @override
  String badge({required Object n, required Object total}) => 'שלב ${n} מתוך ${total}';
  @override
  late final _Translations$setup$steps$he steps = _Translations$setup$steps$he._(_root);
  @override
  late final _Translations$setup$subtitles$he subtitles = _Translations$setup$subtitles$he._(_root);
  @override
  late final _Translations$setup$buttons$he buttons = _Translations$setup$buttons$he._(_root);
  @override
  String get startFailed => 'לא ניתן להפעיל את הצי';
  @override
  late final _Translations$setup$blockers$he blockers = _Translations$setup$blockers$he._(_root);
  @override
  late final _Translations$setup$mac$he mac = _Translations$setup$mac$he._(_root);
  @override
  late final _Translations$setup$linux$he linux = _Translations$setup$linux$he._(_root);
  @override
  late final _Translations$setup$tools$he tools = _Translations$setup$tools$he._(_root);
  @override
  late final _Translations$setup$install$he install = _Translations$setup$install$he._(_root);
  @override
  String get buildFailed => 'לא ניתן להתחיל את הבנייה';
  @override
  String notSaved({required Object reason}) => 'לא נשמר — ${reason}';
  @override
  late final _Translations$setup$review$he review = _Translations$setup$review$he._(_root);
  @override
  late final _Translations$setup$runsOn$he runsOn = _Translations$setup$runsOn$he._(_root);
  @override
  late final _Translations$setup$tune$he tune = _Translations$setup$tune$he._(_root);
}

// Path: system
class _Translations$system$he extends Translations$system$en {
  _Translations$system$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin דורש תשומת לב';
  @override
  String get notResponding => 'הצי של kinhin לא מגיב';
  @override
  String get fixedProblem => 'kinhin תיקן בעיה';
  @override
  String taskFailed({required Object name}) => 'המשימה ${name} נכשלה';
  @override
  String taskMissed({required Object name}) => 'המשימה ${name} החמיצה ריצה';
  @override
  String get servingJobs => 'kinhin משרת משימות CI';
  @override
  late final _Translations$system$failure$he failure = _Translations$system$failure$he._(_root);
  @override
  String updateFound({required Object version}) => '‎kinhin ${version} זמין';
  @override
  String get updateHint => 'פתחו את ההגדרות כדי להתקין אותו.';
}

// Path: tasks
class _Translations$tasks$he extends Translations$tasks$en {
  _Translations$tasks$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'משימות Cron ומשימות חד-פעמיות, כל אחת רצה בנפרד.';
  @override
  String get newTask => 'משימה חדשה…';
  @override
  String get runCommand => 'הרצת פקודה…';
  @override
  String get stopped =>
      'ה-daemon של kinhin אינו פועל, ולכן אף משימה מתוזמנת לא תתחיל. כשהדמון חוזר, ריצות שהוחמצו פועלות לפי הגדרת החמצה של כל משימה.';
  @override
  String get openDaemonSettings => 'פתיחת הגדרות הדמון';
  @override
  String get readOnly => 'המשימות לקריאה בלבד עד שהדמון חוזר.';
  @override
  String get openConfig => 'פתיחת config.yaml';
  @override
  String get needsNewer =>
      'משימות רצות על ה-daemon הזה, אבל כדי להוסיף, לשנות ולבדוק אותן באפליקציה נדרש daemon חדש יותר. עד אז, כתבו משימות ב-config.yaml.';
  @override
  late final _Translations$tasks$empty$he empty = _Translations$tasks$empty$he._(_root);
  @override
  String caughtUp({required Object name}) => 'ריצה מתוזמנת הוחמצה. ${name} רצה פעם אחת כדי להשלים פערים.';
  @override
  String missedRun({required Object name}) => '${name} החמיצה ריצה מתוזמנת בזמן ש-kinhin לא היה פועל.';
  @override
  String get seeRun => 'הצגת ריצה';
  @override
  late final _Translations$tasks$gallery$he gallery = _Translations$tasks$gallery$he._(_root);
  @override
  late final _Translations$tasks$tiles$he tiles = _Translations$tasks$tiles$he._(_root);
  @override
  late final _Translations$tasks$list$he list = _Translations$tasks$list$he._(_root);
  @override
  String get select => 'בחרו משימה';
  @override
  String get back => '‹ כל המשימות';
  @override
  String get runNow => 'הרצה עכשיו';
  @override
  String runNamed({required Object name}) => 'הרצת ${name} עכשיו';
  @override
  String get edit => 'עריכה…';
  @override
  String get cancelRun => 'ביטול הריצה';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · הריצה הבאה ${time}';
  @override
  late final _Translations$tasks$running$he running = _Translations$tasks$running$he._(_root);
  @override
  late final _Translations$tasks$places$he places = _Translations$tasks$places$he._(_root);
  @override
  late final _Translations$tasks$states$he states = _Translations$tasks$states$he._(_root);
  @override
  late final _Translations$tasks$triggers$he triggers = _Translations$tasks$triggers$he._(_root);
  @override
  late final _Translations$tasks$reasons$he reasons = _Translations$tasks$reasons$he._(_root);
  @override
  late final _Translations$tasks$schedule$he schedule = _Translations$tasks$schedule$he._(_root);
  @override
  late final _Translations$tasks$time$he time = _Translations$tasks$time$he._(_root);
  @override
  late final _Translations$tasks$bytes$he bytes = _Translations$tasks$bytes$he._(_root);
  @override
  late final _Translations$tasks$overlap$he overlap = _Translations$tasks$overlap$he._(_root);
  @override
  late final _Translations$tasks$whenMissed$he whenMissed = _Translations$tasks$whenMissed$he._(_root);
  @override
  late final _Translations$tasks$check$he check = _Translations$tasks$check$he._(_root);
  @override
  late final _Translations$tasks$history$he history = _Translations$tasks$history$he._(_root);
  @override
  late final _Translations$tasks$log$he log = _Translations$tasks$log$he._(_root);
  @override
  late final _Translations$tasks$artifacts$he artifacts = _Translations$tasks$artifacts$he._(_root);
  @override
  late final _Translations$tasks$settings$he settings = _Translations$tasks$settings$he._(_root);
  @override
  late final _Translations$tasks$isolationDetail$he isolationDetail = _Translations$tasks$isolationDetail$he._(_root);
  @override
  late final _Translations$tasks$failures$he failures = _Translations$tasks$failures$he._(_root);
  @override
  late final _Translations$tasks$form$he form = _Translations$tasks$form$he._(_root);
  @override
  late final _Translations$tasks$command$he command = _Translations$tasks$command$he._(_root);
}

// Path: toolchains
class _Translations$toolchains$he extends Translations$toolchains$en {
  _Translations$toolchains$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'מה מותקן בכל אימג\' runner.';
  @override
  String configProblem({required Object reason}) =>
      'יש בעיה ב-config.yaml — ${reason}. תקנו אותו תחת סביבות ← עריכת YAML.';
  @override
  late final _Translations$toolchains$guide$he guide = _Translations$toolchains$guide$he._(_root);
  @override
  late final _Translations$toolchains$repos$he repos = _Translations$toolchains$repos$he._(_root);
  @override
  late final _Translations$toolchains$images$he images = _Translations$toolchains$images$he._(_root);
  @override
  late final _Translations$toolchains$inspect$he inspect = _Translations$toolchains$inspect$he._(_root);
  @override
  late final _Translations$toolchains$base$he base = _Translations$toolchains$base$he._(_root);
  @override
  late final _Translations$toolchains$catalog$he catalog = _Translations$toolchains$catalog$he._(_root);
}

// Path: tools
class _Translations$tools$he extends Translations$tools$en {
  _Translations$tools$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$he workflow = _Translations$tools$workflow$he._(_root);
  @override
  late final _Translations$tools$video$he video = _Translations$tools$video$he._(_root);
}

// Path: tray
class _Translations$tray$he extends Translations$tray$en {
  _Translations$tray$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$he label = _Translations$tray$label$he._(_root);
  @override
  String get needsSetup => 'נדרשת הגדרה — פתחו את הלשונית Setup';
  @override
  late final _Translations$tray$status$he status = _Translations$tray$status$he._(_root);
  @override
  String get instances => 'VM';
  @override
  String get instancesMachine => 'מופעים';
  @override
  String get noInstances => '  (אין VM)';
  @override
  String get noInstancesMachine => '  (אין מופעים)';
  @override
  String get deleteHint => '(לחצו על VM כדי למחוק אותו — עם אישור תחילה)';
  @override
  String get deleteHintMachine => '(לחצו על מופע כדי למחוק אותו — עם אישור תחילה)';
  @override
  String taskRunning({required Object name, required Object place}) => '  פועל: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  הבא: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  כשל אחרון: ${name} · ${time}';
  @override
  String get notScheduled => '  לא מתוזמן — הדמון אינו פועל';
  @override
  String get runTask => 'הרצת משימה';
  @override
  String get runFailed => 'לא ניתן היה לבקש את הריצה';
  @override
  String get openTasks => 'פתיחת משימות…';
  @override
  String get open => 'פתיחת Kinhin';
  @override
  String get setup => 'Setup…';
  @override
  String get settings => 'הגדרות…';
  @override
  String get start => 'הפעלת הצי';
  @override
  String get stop => 'עצירת הצי';
  @override
  String get pause => 'השהיית הצי';
  @override
  String get resume => 'חידוש הצי';
  @override
  String update({required Object version}) => 'קיים עדכון — kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (מעודכן)';
  @override
  String get logs => 'פתיחת יומנים';
  @override
  String get support => 'תמיכה ב-kinhin…';
  @override
  String get quit => 'יציאה';
  @override
  String taskWaiting({required Object name, required Object place}) => '  ממתינה: ${name} · ${place}';
  @override
  String restart({required Object version}) => 'הפעלה מחדש של kinhin כדי להשתמש ב-${version}…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$he extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'מאיפה kinhin לוקח משימות. הטוקנים נשמרים ב-Keychain שלכם, לעולם לא בקובץ.';
  @override
  String get computer =>
      'מאיפה kinhin לוקח משימות. הטוקנים נשמרים במאגר פרטי ההתחברות של המחשב הזה, לעולם לא ב-config.yaml.';
}

// Path: accounts.picker
class _Translations$accounts$picker$he extends Translations$accounts$picker$en {
  _Translations$accounts$picker$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'איפה הקוד שלכם נמצא?';
  @override
  String get hint => 'בחרו כל פורג\' ש-kinhin צריך לשרת; לכל אחד כרטיס משלו למטה.';
  @override
  String get experimental => 'ניסיוני';
}

// Path: accounts.status
class _Translations$accounts$status$he extends Translations$accounts$status$en {
  _Translations$accounts$status$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'עדיין לא מחובר.';
  @override
  String get noToken => 'אין עדיין טוקן — הדביקו אחד כדי להתחבר.';
  @override
  late final _Translations$accounts$status$stored$he stored = _Translations$accounts$status$stored$he._(_root);
  @override
  late final _Translations$accounts$status$locked$he locked = _Translations$accounts$status$locked$he._(_root);
  @override
  String needsServer({required Object forge}) => 'הזינו קודם את כתובת שרת ${forge}.';
  @override
  String get needsToken => 'הדביקו קודם טוקן.';
  @override
  String needsScope({required Object field}) =>
      'מלאו קודם את “${field}” — kinhin יכול לבדוק את הטוקן הזה רק יחד עם השדה הזה.';
  @override
  String get checking => 'בודק את הטוקן…';
  @override
  String refused({required Object reason, required Object needs}) => 'הטוקן הזה לא עבד — ${reason}\nנדרש — ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: 'מחובר ✓ — ${n} מאגרים גלויים. בחרו אחד למטה.',
    one: 'מחובר ✓ — ${n} מאגר גלוי. בחרו אחד למטה.',
    other: 'מחובר ✓ — ${n} מאגרים גלויים. בחרו אחד למטה.',
    two: 'מחובר ✓ — ${n} מאגרים גלויים. בחרו אחד למטה.',
  );
  @override
  String serving({required Object scope}) => 'משרת כעת את ${scope} ✓';
  @override
  String servingOn({required Object scope, required Object forge}) => 'משרת כעת את ${scope} ב-${forge} ✓';
  @override
  String notInUse({required Object reason}) => 'הטוקן נשמר ✓, אבל הצי עדיין לא משתמש בו — ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'לא ניתן לשמור את הטוקן — ${reason}';
  @override
  String notSaved({required Object reason}) => 'לא נשמר — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'לא ניתן להסיר — ${reason}';
  @override
  late final _Translations$accounts$status$probe$he probe = _Translations$accounts$status$probe$he._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$he extends Translations$accounts$card$en {
  _Translations$accounts$card$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'כתובת השרת';
  @override
  String serverOf({required Object forge}) => 'כתובת שרת ${forge}';
  @override
  String get token => 'אסימון גישה';
  @override
  String tokenOf({required Object name}) => 'אסימון גישה של ${name}';
  @override
  String pasteToken({required Object forge}) => 'הדביקו אסימון גישה של ${forge}';
  @override
  String get connect => 'התחברות';
  @override
  String get replace => 'החלפה';
  @override
  String get connectFirst => 'התחברו קודם כדי לבחור מאגר קוד';
  @override
  String get showRepositories => 'הצגת מאגרי הקוד שהטוקן יכול לראות';
  @override
  String scopeOf({required Object forge}) => 'מאגר קוד או ארגון של ${forge} לשירות';
  @override
  late final _Translations$accounts$card$gitHubHint$he gitHubHint = _Translations$accounts$card$gitHubHint$he._(_root);
  @override
  late final _Translations$accounts$card$hint$he hint = _Translations$accounts$card$hint$he._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$he extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'מאגר קוד או ארגון';
  @override
  String get gitlab => 'קבוצה או פרויקט';
  @override
  String get buildkite => 'ארגון ו-cluster';
  @override
  String get azuredevops => 'Agent pool';
  @override
  String get bitbucket => 'Workspace או workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$he extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name, או שם ארגון';
  @override
  String get gitlab => 'group/subgroup או group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'שם agent pool';
  @override
  String get bitbucket => 'workspace, או workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$he extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get github => 'לדוגמה https://github.example.com או https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (אופציונלי)';
  @override
  String get gitea => 'https://gitea.example.com';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$he extends Translations$accounts$removal$en {
  _Translations$accounts$removal$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => 'להפסיק לשרת את ${name}?';
  @override
  String get message => 'פעולה זו מסירה את החשבון והטוקן שלו.';
  @override
  String get confirm => 'הסרת החשבון והטוקן';
}

// Path: accounts.more
class _Translations$accounts$more$he extends Translations$accounts$more$en {
  _Translations$accounts$more$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'חשבונות נוספים…';
  @override
  String get subtitle => 'שירות חשבונות נוספים (ארגון אחר, שרת שני, קבוצת GitLab) עם טוקנים משלהם.';
  @override
  String get hidden => 'טופס ההוספה מוסתר עד שאפשר יהיה לטעון את config.yaml.';
  @override
  String get add => 'הוספת חשבון';
  @override
  String get forge => 'Forge';
  @override
  String get name => 'שם';
  @override
  String get nameHint => 'שם, לדוגמה work';
  @override
  String get addButton => 'הוספת חשבון';
  @override
  String added({required Object name}) => '\'${name}\' נוסף — הדביקו את הטוקן שלו למטה.';
  @override
  String removed({required Object name}) => '\'${name}\' הוסר.';
  @override
  String notAdded({required Object reason}) => 'לא נוסף — ${reason}';
  @override
  String needsServer({required Object forge}) => 'לא נוסף — הזינו את כתובת שרת ${forge}.';
  @override
  String nameTaken({required Object name}) => 'כבר קיים חשבון בשם “${name}”';
}

// Path: accounts.needs
class _Translations$accounts$needs$he extends Translations$accounts$needs$en {
  _Translations$accounts$needs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הרשאות טוקן נדרשות';
  @override
  String get create => 'יצירת טוקן…';
  @override
  String createFor({required Object kind}) => 'יצירת טוקן: ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$he kinds = _Translations$accounts$needs$kinds$he._(_root);
  @override
  late final _Translations$accounts$needs$github$he github = _Translations$accounts$needs$github$he._(_root);
  @override
  late final _Translations$accounts$needs$gitea$he gitea = _Translations$accounts$needs$gitea$he._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$he gitlab = _Translations$accounts$needs$gitlab$he._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$he buildkite = _Translations$accounts$needs$buildkite$he._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$he azuredevops = _Translations$accounts$needs$azuredevops$he._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$he bitbucket = _Translations$accounts$needs$bitbucket$he._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$he extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get health => 'תקינות';
  @override
  String get logs => 'יומנים';
  @override
  String get benchmarks => 'בדיקות ביצועים';
  @override
  String get containers => 'קונטיינרים';
  @override
  String get tools => 'כלים';
  @override
  String get isolation => 'בידוד';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$he extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'תקינות';
  @override
  String get posture => 'מצב הבידוד';
  @override
  String get recheck => 'בדיקה חוזרת';
  @override
  String get probingMac => 'בודק את ה-Mac הזה…';
  @override
  String get probingMachine => 'בודק את המחשב הזה…';
  @override
  String checked({required Object time}) => 'נבדק ${time}';
  @override
  String get whenProbed => 'הבדיקה מתבצעת בפתיחת האבחון';
  @override
  String get none => 'אין';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$he extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} ליבות · ‎${memory} GB RAM‏ · ‎${disk} GB פנויים · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} ליבות · ‎${memory} GB RAM‏ · ‎${disk} GB פנויים · Intel';
  @override
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} ליבות · ‎${memory} GB RAM‏ · ‎${disk} GB פנויים';
  @override
  String get clt => 'Command Line Tools';
  @override
  String get tart => 'Tart (VM של macOS)';
  @override
  String get healthy => 'תקין';
  @override
  String fix({required Object command}) => 'תיקון: ${command}';
  @override
  String get baseImage => 'אימג\' בסיס (VM של macOS)';
  @override
  String get container => 'Apple container (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => 'מוכן — אימג\' ${image}';
  @override
  String containerImageMissing({required Object image}) => 'האימג\' ${image} עדיין לא נבנה';
  @override
  String dockerImageMissing({required Object image}) =>
      'האימג\' ${image} עדיין לא נבנה (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'לא נתמך ב-Mac הזה — ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'לא נתמך במחשב הזה — ${reason}';
  @override
  String get dockerNotEnabled => 'מותקן — לא מופעל למשימות Linux (הפעילו אותו תחת סביבות)';
  @override
  String get dockerNotInstalled => 'לא מותקן — אופציונלי, מריץ משימות Linux (התקינו אותו מתוך סביבות)';
  @override
  String get images => 'שימוש בדיסק של אימג\'ים';
  @override
  String get unusedImages => 'אימג\'ים שאינם בשימוש';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count}, עד ${size}';
  @override
  String get capacity => 'קיבולת';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '‎${vms} VM‏ · ${slots} משבצות משימה — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      '‎${vms} מופעים‏ · ${slots} משבצות משימה — ${limit}';
  @override
  String get diskPressure => 'עומס דיסק';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) => '‎${free} GB פנויים, מופע ${runtime} חדש צריך ‎${disk} GB + ‎${reserve} GB רזרבה — הצי מעכב הפעלות חדשות';
  @override
  String get isolation => 'בידוד והעברה';
  @override
  String get isolationFine => 'לא נמצא דבר שמחליש אותו';
  @override
  String isolationRefused({required Object names}) => 'אף runner לא מופעל עבור: ${names}';
  @override
  String get blockedTasks => 'משימות שלא יכולות לרוץ';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
  @override
  String softnetMissing({required Object fix}) => 'Softnet נדרש אך לא מותקן — ${fix}. מכונות ה-runners לא יופעלו.';
  @override
  String get softnetOn => 'Softnet מופעל — VM של runners מבודדים זה מזה ומה-LAN';
  @override
  String get softnetStrict => 'Softnet פעיל רק ל-VM במצב strict — שאר מכונות ה-runners חולקות רשת אחת';
  @override
  String get softnetOff => 'Softnet כבוי — VM של runners חולקים רשת אחת';
  @override
  String get toolchainCache => 'מטמון toolchains';
  @override
  String cached({required Object size}) => '‎${size} במטמון';
  @override
  String cachedEmpty({required Object size}) => '‎${size} במטמון — משותף עם runners אך ריק (הריצו image prepare)';
  @override
  String get projectImages => 'אימג\'י פרויקטים';
  @override
  String storage({required Object key}) => 'אחסון · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · על ${mount} ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path} — לא שמיש';
  @override
  String get hubCache => 'מטמון Docker Hub';
  @override
  String hubRunningAt({required Object address}) => 'פועל ב-${address} ✓';
  @override
  String get hubRunning => 'פועל ✓';
  @override
  String hubProblem({required Object reason}) => 'לא פועל — ${reason}';
  @override
  String get hubIdle => 'לא פועל — הוא מופעל עם ה-runner הראשון של Docker';
  @override
  String hubCached({required Object size, required Object folder}) => '‎${size} במטמון בתוך ${folder}';
  @override
  String hubEmpty({required Object folder}) => 'אין דבר במטמון בתוך ${folder}';
  @override
  String get hubTtlOff => 'TTL כבוי — שום דבר לא פג';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) => 'ב-config.yaml כתוב ${time}; זה יחול בהפעלה הבאה של המטמון';
  @override
  String hubBroken({required Object count}) =>
      'לא תקין — רשומות פגומות: ${count}. משיכות שלהן נכשלות עם unexpected EOF; ה-runner הבא של Docker מוחק אותן כדי שיורדו מחדש.';
  @override
  String hubExamples({required Object names}) => 'למשל ${names}';
  @override
  String get hubIntact => 'הרשומות תקינות ✓';
  @override
  String get notChecked => 'לא נבדק';
  @override
  String notCheckedDetail({required Object names}) => 'ה-daemon הזה לא בודק: ${names}';
  @override
  late final _Translations$diagnostics$checks$parts$he parts = _Translations$diagnostics$checks$parts$he._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$he extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'נדרש אך לא מותקן — ה-VM לא יופעלו';
  @override
  String get softnetOn => 'מופעל — VM של runners לא יכולים לגשת זה לזה או ל-LAN שלכם';
  @override
  String get softnetStrict => 'פעיל רק ל-VM במצב strict — שאר ה-VM של ה-runners חולקים רשת אחת';
  @override
  String get softnetOff => 'כבוי — VM של runners יכולים לגשת זה לזה ול-LAN שלכם';
  @override
  String get notChecked => 'לא נבדק על ידי ה-daemon הזה';
  @override
  String get engine => 'מנוע ארגז החול';
  @override
  String get engineUnused => 'לא נבדק — שום דבר בתצורה לא משתמש בארגז החול';
  @override
  String usersInstalled({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: '${n} מותקן',
    two: '${n} מותקנים',
    many: '${n} מותקנים',
    other: '${n} מותקנים',
  );
  @override
  String get usersBroken => 'מותקנים, עם בעיות';
  @override
  String get usersNeeded => 'לא מותקנים — משימה זקוקה להם';
  @override
  String get sharedGuests => 'אורחים משותפים';
  @override
  String sharedGuestsDetail({required Object names}) => 'runners יכולים לקרוא זה את פרטי ההתחברות של זה: ${names}';
  @override
  String get unisolated => 'ניתובים ומשימות לא מבודדים';
  @override
  String get sharedCache => 'מטמון toolchains משותף';
  @override
  String get sharedCacheWritable => 'משימות עם isolation: none יכולות לכתוב אליו';
  @override
  String get sharedCacheSafe => 'אף משימה לא כותבת ישירות למטמון המשותף';
  @override
  String get runnerSandbox => 'ארגז חול ל-runners';
  @override
  String get runnerSandboxOn => 'פעיל — כל runner באורח Linux שאינו strict רץ בארגז חול';
  @override
  String get off => 'כבוי';
  @override
  String get hostileSuite => 'חבילת בדיקות עם עבודות עוינות';
  @override
  String get hostileSuiteDetail =>
      'הורצה — משימה בארגז חול שרצה כמשתמש שלך יכולה לקרוא את המשתנים של התוכניות האחרות שלך (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun => 'עמד ב-Linux בקונטיינר בענן, עדיין לא נוסה במחשב פיזי (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$he extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'תיקון עצמי';
  @override
  String get off => 'כבוי — kinhin לא מתקן בעיות מעצמו (healing.enabled הוא false).';
  @override
  String get automatic => 'תיקונים בטוחים רצים אוטומטית; השאר ממתינים לאישורכם.';
  @override
  String get approvalOnly => 'אישור בלבד: כל תיקון ממתין לך.';
  @override
  String advisor({required Object name}) => 'יועץ: ${name}';
  @override
  String get noAdvisor => 'כללים בלבד — אין יועץ זמין.';
  @override
  String get waiting => 'ממתין לאישורכם';
  @override
  String get needsYou => 'דורש אותך';
  @override
  String get fixing => 'בתיקון כעת';
  @override
  String get recent => 'אחרונים';
  @override
  String get quiet => 'אין עדיין מה לתקן.';
  @override
  String get approve => 'אישור';
  @override
  String reasoning({required Object text}) => 'נימוק היועץ: ${text}';
  @override
  String approveFailed({required Object id}) => 'לא ניתן לאשר את התיקון ${id}';
  @override
  String dismissFailed({required Object id}) => 'לא ניתן לבטל את ${id}';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$he extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'דורש אישור';
  @override
  String get running => 'פועל';
  @override
  String get succeeded => 'תוקן';
  @override
  String get failed => 'התיקון נכשל';
  @override
  String get surfaced => 'דורש אותך';
  @override
  String get dismissed => 'נדחה';
  @override
  String get resolved => 'נעלם מעצמו';
  @override
  String get expired => 'פג תוקף';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$he extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'גישה ל-Keychain';
  @override
  String get subtitle => 'שחזרו את הגישה של גרסה זו לאסימונים ששמרה גרסה קודמת. לחצו על ״אפשר תמיד״ בכל בקשה.';
  @override
  String get restore => 'שחזור הגישה ל-Keychain';
  @override
  String get restoring => 'משחזר…';
  @override
  String get failed => 'לא ניתן לשחזר את הגישה ל-Keychain';
  @override
  String get environment => 'מצב משתני סביבה: אין גישה ל-Keychain לתקן.';
  @override
  String get empty => 'לא נמצאו פריטים ב-Keychain.';
  @override
  String restored({required Object count, required Object total}) =>
      'שוחזרה הגישה ל-${count} מתוך ${total} פריטים. אומת בתהליך חדש.';
  @override
  String blocked({required Object count, required Object total, required Object names}) =>
      '${count} מתוך ${total} שוחזרו; עדיין חסומים: ${names}. לחצו על ״אפשר תמיד״ בכל בקשה והפעילו שוב.';
  @override
  String unverified({required Object count, required Object total}) =>
      '${count} מתוך ${total} פריטים נקראו דרך בקשת הגישה. לא ניתן היה לאמת בתהליך חדש.';
  @override
  String unverifiedBlocked({required Object count, required Object total, required Object names}) =>
      '${count} מתוך ${total} פריטים נקראו; בקשת הגישה נכשלה עבור: ${names}. לא ניתן היה לאמת בתהליך חדש. לחצו על ״אפשר תמיד״ בכל בקשה והפעילו שוב.';
  @override
  String gone({required Object names}) => 'כבר לא נמצאים ב-Keychain: ${names}.';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$he extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$logs$find$he find = _Translations$diagnostics$logs$find$he._(_root);
  @override
  String get title => 'יומנים';
  @override
  String get search => 'חיפוש ביומנים (הודעה, רכיב, רמה)';
  @override
  String get searchShort => 'חיפוש ביומנים';
  @override
  String get level => 'סינון לפי רמת יומן';
  @override
  String get all => 'הכול';
  @override
  String get info => 'Info ומעלה';
  @override
  String get warnings => 'אזהרות ומעלה';
  @override
  String get errors => 'שגיאות';
  @override
  String get follow => 'מעקב';
  @override
  String lines({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} שורות',
    one: '${n} שורה',
    other: '${n} שורות',
    two: '${n} שורות',
  );
  @override
  String matching({required Object n, required Object total}) => 'שורות תואמות: ${n} מתוך ${total}';
  @override
  String get empty => 'אין עדיין שורות יומן.';
  @override
  String get noMatch => 'אין שורות תואמות.';
  @override
  String get output => 'פלט יומן';
  @override
  String get openFolder => 'פתיחת תיקיית היומנים';
  @override
  String get openFailed => 'לא ניתן לפתוח את תיקיית היומנים';
  @override
  String notOpened({required Object path}) => 'אף אפליקציה לא פתחה את ${path}';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$he extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get boot => 'אתחול';
  @override
  String get bootDetail => 'כמה זמן לוקח לכל סביבה לאתחל';
  @override
  String get casual => 'קליל';
  @override
  String get casualDetail => 'קלט/פלט של קבצים, git ובניית Swift באורח אחד';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'בניות xcodebuild נקיות ומצטברות';
  @override
  String get large => 'גדול';
  @override
  String get largeDetail => 'קצב דיסק רב-גיגה-בייט ותפוקת CPU רב-ליבתית';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get toolchainsDetail => 'התקנה, אימות ובנייה עם כל toolchain בקטלוג';
  @override
  String get video => 'סרטון';
  @override
  String get videoDetail => 'משיכת אימג\' ובניות וידאו נקיות ושמורות במטמון בקונטיינר';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$he extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הרצת בדיקת ביצועים';
  @override
  String get subtitleMac =>
      'מדידה כמה מהר סביבות מאותחלות, עומסי עבודה רצים ו-toolchains מותקנים ב-Mac הזה. VM וקונטיינרים זמניים מוסרים לאחר מכן.';
  @override
  String get subtitleMachine =>
      'מדידה כמה מהר סביבות מאותחלות, עומסי עבודה רצים ו-toolchains מותקנים במחשב הזה. קונטיינרים זמניים מוסרים לאחר מכן.';
  @override
  String lastRun({required Object when, required Object chip}) => 'הרצה אחרונה ${when} ב-${chip}';
  @override
  String get quick => 'מהיר';
  @override
  String get thorough => 'מקיף';
  @override
  String get run => 'הרצה…';
  @override
  String get toolchainsWarning =>
      'ריצה מקיפה של toolchains מתקינה כל כלי בקטלוג על אורח חדש ולוקחת 15 עד 30 דקות או יותר.';
  @override
  String get confirmTitle => 'להריץ את בדיקת הביצועים?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many:
        'בצי יש ‎${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    one: 'בצי יש ‎${n} VM חי. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    other:
        'בצי יש ‎${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    two:
        'בצי יש ‎${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
  );
  @override
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many:
        'בצי יש ‎${n} מופעים חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; מופעים עסוקים מסיימים את משימותיהם קודם.',
    one:
        'בצי יש ‎${n} מופע חי. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; מופעים עסוקים מסיימים את משימותיהם קודם.',
    other:
        'בצי יש ‎${n} מופעים חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; מופעים עסוקים מסיימים את משימותיהם קודם.',
    two:
        'בצי יש ‎${n} מופעים חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; מופעים עסוקים מסיימים את משימותיהם קודם.',
  );
  @override
  String get confirmIdle => 'בדיקת הביצועים יוצרת VM וקונטיינרים זמניים ומסירה אותם בסיומה.';
  @override
  String get confirmIdleMachine => 'בדיקת הביצועים יוצרת קונטיינרים זמניים ומסירה אותם בסיומה.';
  @override
  String get confirm => 'הרצה';
  @override
  String get startFailed => 'לא ניתן להתחיל את בדיקת הביצועים';
  @override
  String get cancelFailed => 'לא ניתן לעצור את בדיקת הביצועים';
  @override
  String get readFailed => 'לא ניתן לקרוא את הדוח הזה';
  @override
  String get finished => 'בדיקת הביצועים הסתיימה.';
  @override
  String get cancelled => 'בדיקת הביצועים בוטלה.';
  @override
  String get running => 'פועל';
  @override
  String get comparison => 'השוואת אתחול';
  @override
  String medianOf({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'חציון של הרצה ${n}',
    two: 'חציון של ${n} הרצות',
    many: 'חציון של ${n} הרצות',
    other: 'חציון של ${n} הרצות',
  );
  @override
  String get median => 'חציון לכל שלב';
  @override
  String skipped({required Object reason}) => 'דולג — ${reason}';
  @override
  String failed({required Object reason}) => 'נכשל — ${reason}';
  @override
  String get stepSkipped => 'דולג';
  @override
  String throughput({required Object size}) => '‎${size}/שנ׳';
  @override
  String get tool => 'כלי';
  @override
  String get install => 'התקנה';
  @override
  String get verify => 'אימות';
  @override
  String get workload => 'עומס עבודה';
  @override
  String sortBy({required Object column}) => 'מיון לפי ${column}';
  @override
  String get history => 'היסטוריה';
  @override
  String get historyHint => 'הדוחות החדשים ביותר נשמרים; לחצו על אחד כדי לראות אותו.';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$he extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'כלי';
  @override
  String get title => 'קונטיינרים';
  @override
  String get volumes => 'נפחים';
  @override
  String get appleContainer => 'Apple container';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'אין קונטיינרים.';
  @override
  String get noVolumes => 'אין נפחים.';
  @override
  String get managed => 'נוצר על ידי kinhin, לכן אפשר רק למחוק אותו.';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} לא מותקן ב-Mac הזה. התקינו Docker Desktop, OrbStack או colima, או את container CLI של Apple.';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} לא מותקן במחשב הזה.';
  @override
  String get start => 'הפעלה';
  @override
  String get stop => 'עצירה';
  @override
  String get restart => 'הפעלה מחדש';
  @override
  String get delete => 'מחיקה…';
  @override
  String startNamed({required Object name}) => 'הפעלת הקונטיינר ${name}';
  @override
  String stopNamed({required Object name}) => 'עצירת הקונטיינר ${name}';
  @override
  String restartNamed({required Object name}) => 'הפעלה מחדש של הקונטיינר ${name}';
  @override
  String deleteNamed({required Object name}) => 'מחיקת הקונטיינר ${name}';
  @override
  String deleteVolumeNamed({required Object name}) => 'מחיקת הנפח ${name}';
  @override
  String deleteTitle({required Object name}) => 'למחוק את הקונטיינר “${name}”?';
  @override
  String deleteMessage({required Object name}) => '“${name}” יימחק לצמיתות. אי אפשר לבטל פעולה זו.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” יימחק לצמיתות. הוא פועל ויופסק קודם. אי אפשר לבטל פעולה זו.';
  @override
  String deleted({required Object name}) => 'הקונטיינר “${name}” נמחק.';
  @override
  String deleteVolumeTitle({required Object name}) => 'למחוק את הנפח “${name}”?';
  @override
  String get deleteVolumeMessage => 'הנפח וכל הנתונים שבו יימחקו לצמיתות. אי אפשר לבטל פעולה זו.';
  @override
  String deletedVolume({required Object name}) => 'הנפח “${name}” נמחק.';
  @override
  String actionFailed({required Object name}) => 'לא ניתן לעשות זאת עם “${name}”';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$he extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'בדיקת workflow';
  @override
  String get workflowSubtitle => 'הרצת קובץ workflow באופן מקומי לפני push';
  @override
  String get chooseWorkflow => 'בחירת קובץ workflow…';
  @override
  String get videoTitle => 'יצירת סרטון';
  @override
  String get videoSubtitle => 'סרטוני השקה שנבנים בקונטיינר';
  @override
  String get makeVideo => 'יצירת סרטון…';
  @override
  String get videoHint => 'הבנייה הראשונה מורידה את אימג\' הווידאו.';
  @override
  String get notInDaemon => 'ה-daemon הזה עדיין לא יכול לעשות זאת.';
}

// Path: fleet.state
class _Translations$fleet$state$he extends Translations$fleet$state$en {
  _Translations$fleet$state$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'בודק…';
  @override
  String get unreachable => 'לא מגיב';
  @override
  String get stopped => 'נעצר';
  @override
  String get running => 'פועל';
  @override
  String get paused => 'מושהה';
  @override
  String get starting => 'מפעיל…';
  @override
  String get stopping => 'עוצר…';
}

// Path: fleet.actions
class _Translations$fleet$actions$he extends Translations$fleet$actions$en {
  _Translations$fleet$actions$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'הפעלה';
  @override
  String get stop => 'עצירה';
  @override
  String get pause => 'השהיה';
  @override
  String get resume => 'חידוש';
  @override
  String get runNext => 'הרץ הבא';
  @override
  String get clearNext => 'ניקוי';
  @override
  String get pipeline => 'Pipeline';
  @override
  String get viewJob => 'הצג משימה';
  @override
  String get requeue => 'החזרה לתור';
  @override
  String get skip => 'דילוג';
  @override
  String get moveUp => 'העלאה';
  @override
  String get moveDown => 'הורדה';
  @override
  String get stopTrying => 'הפסקת הניסיונות';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$he extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'הפעלת הצי';
  @override
  String get starting => 'מפעיל את הצי';
  @override
  String get stop => 'עצירת הצי';
  @override
  String get stopping => 'עוצר את הצי';
  @override
  String get pause => 'השהיית הצי';
  @override
  String get resume => 'חידוש הצי';
  @override
  String runNext({required Object name}) => 'הרץ את ${name} הבא';
  @override
  String clearNext({required Object name}) => 'ביטול ״הרץ הבא״ עבור ${name}';
  @override
  String pipeline({required Object id}) => 'הצגת ה-pipeline של ${id}';
  @override
  String viewJob({required Object name}) => 'הצג משימה ${name}';
  @override
  String requeue({required Object account}) => 'החזרת המשימות שבתור ב-${account} לתור';
  @override
  String skip({required Object account}) => 'דילוג על המשימות שבתור ב-${account}';
  @override
  String get dismissDisk => 'סגירת אזהרת עומס הדיסק';
  @override
  String get stopTrying => 'הפסקת הניסיונות להפעיל את הצי';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$he extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'לא ניתן להפעיל את הצי';
  @override
  String get stop => 'לא ניתן לעצור את הצי';
  @override
  String get pause => 'לא ניתן להשהות את הצי';
  @override
  String get resume => 'לא ניתן לחדש את הצי';
  @override
  String deleteInstance({required Object id}) => 'לא ניתן למחוק את ${id}';
  @override
  String pinJob({required Object name}) => 'לא ניתן להצמיד את ${name}';
  @override
  String unpinJob({required Object name}) => 'לא ניתן לבטל את ״הרץ הבא״ עבור ${name}';
  @override
  String get requeue => 'לא ניתן להחזיר את המשימות לתור';
  @override
  String get skip => 'לא ניתן לדלג על המשימות בתור';
  @override
  String get useConfig => 'לא ניתן להשתמש בהגדרות החדשות';
}

// Path: fleet.notes
class _Translations$fleet$notes$he extends Translations$fleet$notes$en {
  _Translations$fleet$notes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'בודק את הצי…';
  @override
  String get stopped => 'הצי עצור. הפעילו אותו כדי שייקח משימות שבתור.';
  @override
  String get autoResume => 'החידוש האוטומטי פועל — הצי משתחרר מעצמו כשהתור ריק.';
  @override
  String autoResumeEvery({required Object seconds}) =>
      'החידוש האוטומטי פועל — המנוע בודק שוב את התור כל ${seconds} שנ׳ ומחדש ברגע שהוא ריק.';
  @override
  String get starting => 'מפעיל את הצי… (הפקדים מושבתים)';
  @override
  String get stopping => 'עוצר את הצי… (הפקדים מושבתים)';
  @override
  String get startDaemon =>
      'גרסה זו של kinhin לא יכולה להתקין את ה-daemon ברקע. הרץ `kinhin daemon` ב-Terminal כדי להפעיל אותו.';
  @override
  String get startDaemonMachine =>
      'גרסה זו של kinhin לא יכולה להתקין את ה-daemon ברקע. הריצו `kinhin daemon` בחלון טרמינל כדי להפעיל אותו.';
  @override
  String configProblem({required Object reason}) =>
      'שינוי התצורה שלכם נשמר אך לא ניתן היה להחיל אותו: ${reason}. הצי עדיין משתמש בתצורה הקודמת.';
  @override
  String get updateDaemon => 'הריצו `kinhin daemon install` בטרמינל כדי להשתמש בגרסה של האפליקציה הזו.';
  @override
  String get updateDaemonMachine => 'הריצו `kinhin daemon install` בחלון טרמינל כדי להשתמש בגרסה של האפליקציה הזו.';
  @override
  String retry({required Object time}) => 'kinhin ינסה להפעיל שוב מעצמו בשעה ${time}. אין צורך לעשות דבר.';
  @override
  String get configChanged => '‎config.yaml השתנה מחוץ לאפליקציה ועדיין אינו בשימוש. הצי עדיין משתמש בהגדרות הקודמות.';
  @override
  String get useConfig => 'שימוש בהגדרות החדשות';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$he extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'להשתמש בהגדרות החדשות עכשיו?';
  @override
  String get message => 'הצי פועל. המשימות והמופעים שלו ממשיכים; דבר אינו נעצר.';
  @override
  String get confirm => 'שימוש עכשיו';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$he extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'לעצור את הצי?';
  @override
  String get message =>
      'פעולה זו מסירה את כל ה-runners ומבטלת כל משימה שרצה עליהם. כדי לאפשר למשימות שרצות להסתיים, השהו את הצי במקום זאת.';
  @override
  String get confirm => 'עצירת הצי';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$he extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'להשהות את הצי?';
  @override
  String get message => 'משימות שרצות מסתיימות, אבל לא יתחילו חדשות עד שתחדשו את הצי.';
  @override
  String get confirm => 'השהיית הצי';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$he extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => 'למחוק את ${id}?';
  @override
  String get message => 'פעולה זו עוצרת את ה-VM ומסירה אותו. כל משימה שרצה עליו מבוטלת.';
  @override
  String get messageMachine => 'פעולה זו עוצרת את המופע ומסירה אותו. כל משימה שרצה עליו מבוטלת.';
}

// Path: fleet.summary
class _Translations$fleet$summary$he extends Translations$fleet$summary$en {
  _Translations$fleet$summary$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'תור ${queue} · רצוי ${desired} · תקרה ${cap}';
  @override
  String jobSlots({required Object n}) => '${n} משבצות משימה';
  @override
  String queueAge({required Object age}) => 'גיל התור ${age}';
  @override
  String checkingEvery({required Object seconds}) => 'בודק כל ${seconds} שנ׳';
  @override
  String slowed({required Object seconds, required Object reason}) => 'בודק כל ${seconds} שנ׳ (${reason})';
  @override
  String get budgetLow => 'מכסת ה-API נמוכה';
  @override
  String rateLimit({required Object time}) =>
      'מכסת ה-API של ה-forge עומדת להיגמר; הבדיקות מואטות עד שתתאפס בשעה ${time}.';
  @override
  String get host => 'Host';
  @override
  String queued({required Object repos}) => 'בתור: ${repos}';
  @override
  String running({required Object repos}) => 'רצות: ${repos}';
}

// Path: fleet.lane
class _Translations$fleet$lane$he extends Translations$fleet$lane$en {
  _Translations$fleet$lane$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'ממתין';
  @override
  String instances({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} מופעים',
    one: '${n} מופע',
    other: '${n} מופעים',
    two: '${n} מופעים',
  );
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
        n,
        many: '${n} מופעים · תקרה ${cap}',
        one: '${n} מופע · תקרה ${cap}',
        other: '${n} מופעים · תקרה ${cap}',
        two: '${n} מופעים · תקרה ${cap}',
      );
  @override
  String pool({required Object name}) => 'מאגר ${name}';
  @override
  String jobs({required Object n, required Object names}) => 'משימות (${n}): ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent}%';
  @override
  String memory({required Object used}) => 'RAM ${used} GB';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
  @override
  String unisolated({required Object summary}) => '${summary} · לא מבודד';
  @override
  late final _Translations$fleet$lane$isolation$he isolation = _Translations$fleet$lane$isolation$he._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$he hostWarning = _Translations$fleet$lane$hostWarning$he._(_root);
}

// Path: fleet.jobs
class _Translations$fleet$jobs$he extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משימות נוכחיות';
  @override
  String get none => 'אין משימות רצות.';
  @override
  String get unnamed => 'מריץ משימה';
}

// Path: fleet.queue
class _Translations$fleet$queue$he extends Translations$fleet$queue$en {
  _Translations$fleet$queue$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עבודה בתור';
  @override
  String get empty => 'הישנות ראשונות';
  @override
  String total({required Object total}) => 'הישנות ראשונות · ${total} בתור';
  @override
  String totalPinned({required Object pinned, required Object total}) =>
      'הישנות ראשונות · ${pinned} מוצמדות · ${total} בתור';
  @override
  String get next => 'הבא';
  @override
  String waiting({required Object time}) => 'ממתין ${time}';
  @override
  String more({required Object n}) => 'עוד ${n}';
  @override
  String get noForges => 'אין פורג\'ים מחוברים — התור תמיד יהיה ריק.';
  @override
  String get none => 'אין משימות ממתינות.';
  @override
  String get pinnedNote =>
      'משימות מוצמדות מקבלות עדיפות על מקום ה־VM הפנוי הבא כשסביבת ההרצה שלהן יכולה לקבל אחד. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
  @override
  String get pinnedNoteMachine =>
      'משימות מוצמדות מקבלות עדיפות על מקום המופע הפנוי הבא כשסביבת ההרצה שלהן יכולה לקבל אחד. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
  @override
  String get dragNote =>
      'גררו משימות מוצמדות כדי לקבוע לאיזו סביבת הרצה תהיה עדיפות על מקום ה־VM הפנוי הבא. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
  @override
  String get dragNoteMachine =>
      'גררו משימות מוצמדות כדי לקבוע לאיזו סביבת הרצה תהיה עדיפות על מקום המופע הפנוי הבא. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
  @override
  String move({required Object name}) => 'העברת ${name}';
}

// Path: fleet.eta
class _Translations$fleet$eta$he extends Translations$fleet$eta$en {
  _Translations$fleet$eta$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'זמן משוער של התור';
  @override
  String samples({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'מתוך משימה ${n} שהסתיימה',
    two: 'מתוך ${n} משימות שהסתיימו',
    many: 'מתוך ${n} משימות שהסתיימו',
    other: 'מתוך ${n} משימות שהסתיימו',
  );
  @override
  String lookback({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'יום ${n} אחרון',
    two: '${n} הימים האחרונים',
    many: '${n} הימים האחרונים',
    other: '${n} הימים האחרונים',
  );
  @override
  String get building => 'אוסף דגימות';
  @override
  String get empty => 'אין עדיין נתונים';
  @override
  String get off => 'כבוי';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
        n,
        one: '≈ ${time} לסיום משימה ${n} שבתור',
        two: '≈ ${time} לסיום ${n} משימות שבתור',
        many: '≈ ${time} לסיום ${n} משימות שבתור',
        other: '≈ ${time} לסיום ${n} משימות שבתור',
      );
  @override
  String get nothingToClear => 'התור ריק — אין מה לסיים';
  @override
  String get blocked => 'אין הערכה — למשימה שבתור אין איפה לרוץ';
  @override
  String typical({required Object mean, required Object median}) => 'ממוצע ${mean} · חציון ${median}';
  @override
  String recorded({required Object n, required Object needed}) => 'נרשמו ${n} מתוך ${needed} משימות שהסתיימו';
  @override
  String buildingHint({required Object needed}) => 'ההערכה תופיע לאחר שיירשמו ${needed} משימות שהסתיימו.';
  @override
  String get emptyHint => 'עדיין לא נרשמו משימות שהסתיימו. הזמנים מופיעים ככל שמשימות מסתיימות.';
  @override
  String get offHint => 'הגדירו eta.enabled: true ב-config.yaml כדי לרשום זמנים של משימות שהסתיימו.';
  @override
  late final _Translations$fleet$eta$confidence$he confidence = _Translations$fleet$eta$confidence$he._(_root);
  @override
  late final _Translations$fleet$eta$help$he help = _Translations$fleet$eta$help$he._(_root);
}

// Path: intents.status
class _Translations$intents$status$he extends Translations$intents$status$en {
  _Translations$intents$status$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'הצי נעצר.';
  @override
  String get paused => 'הצי מושהה.';
  @override
  String get running => 'הצי פועל.';
  @override
  String get autoResume => 'החידוש האוטומטי פועל — הצי ישוחרר כשהתור יתרוקן.';
  @override
  String autoResumeCadence({required Object seconds}) =>
      'החידוש האוטומטי פועל — הוא בודק שוב את התור כל ${seconds} שנ׳ ומחדש ברגע שהוא ריק.';
  @override
  String active({required Object active, required Object capacity}) => '${active} מתוך ‎${capacity} VM פעילים.';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} משימות בתור.',
    one: '${n} משימה בתור.',
    other: '${n} משימות בתור.',
    two: '${n} משימות בתור.',
  );
  @override
  String lastError({required Object error}) => 'שגיאה אחרונה: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$he extends Translations$intents$pause$en {
  _Translations$intents$pause$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'הצי לא פועל, ולכן אין מה להשהות.';
  @override
  String get already => 'הצי כבר מושהה.';
  @override
  String get done => 'הצי מושהה. משימות רצות יסתיימו, אך VM חדשים לא יופעלו.';
}

// Path: intents.resume
class _Translations$intents$resume$he extends Translations$intents$resume$en {
  _Translations$intents$resume$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'הצי לא פועל, ולכן אין מה לחדש.';
  @override
  String get already => 'הצי לא מושהה.';
  @override
  String get done => 'הצי חודש.';
}

// Path: intents.start
class _Translations$intents$start$he extends Translations$intents$start$en {
  _Translations$intents$start$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'הצי כבר פועל.';
  @override
  String get done => 'הצי הופעל. משימות בתור יכולות להתחיל.';
  @override
  String get uncertain => 'ההפעלה מתבצעת — בדקו את מצב הצי בעוד רגע.';
}

// Path: intents.stop
class _Translations$intents$stop$he extends Translations$intents$stop$en {
  _Translations$intents$stop$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'הצי כבר נעצר.';
  @override
  String get done => 'הצי נעצר. VM חדשים לא יופעלו.';
  @override
  String get uncertain => 'העצירה מתבצעת — בדקו את מצב הצי בעוד רגע.';
}

// Path: intents.vm
class _Translations$intents$vm$he extends Translations$intents$vm$en {
  _Translations$intents$vm$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'לא נבחר VM.';
  @override
  String unknown({required Object id}) => 'אין VM בשם ${id} בצי.';
  @override
  String deleted({required Object id}) => 'ה-VM‏ ${id} נמחק.';
  @override
  String deletedAutoResume({required Object id}) =>
      'ה-VM‏ ${id} נמחק. הצי מושהה; החידוש האוטומטי ישחרר אותו כשהתור יתרוקן.';
  @override
  String deletedPaused({required Object id}) => 'ה-VM‏ ${id} נמחק. הצי מושהה, ולכן הוא לא ייווצר מחדש עד שתחדשו.';
  @override
  String deleting({required Object id}) => 'המחיקה של ${id} מתבצעת — בדקו את מצב הצי בעוד רגע.';
  @override
  String get stillPaused => 'הצי עדיין מושהה, לכן חדשו אותו כשתרצו שמשימות חדשות ירוצו.';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$he extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'ה-VM‏ ${id} עדיין משוכפל.';
  @override
  String booting({required Object id}) => 'ה-VM‏ ${id} מאותחל.';
  @override
  String registering({required Object id}) => 'ה-VM‏ ${id} נרשם.';
  @override
  String warm({required Object id}) => 'ה-VM‏ ${id} חם וממתין להיות מוקצה למשימה.';
  @override
  String ready({required Object id}) => 'ה-VM‏ ${id} מוכן וממתין למשימה.';
  @override
  String busy({required Object id}) => 'ה-VM‏ ${id} מריץ משימה.';
  @override
  String deleting({required Object id}) => 'ה-VM‏ ${id} נמחק.';
  @override
  String failed({required Object id}) => 'ה-VM‏ ${id} נכשל.';
  @override
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}.';
  @override
  String job({required Object job}) => 'הוא עובד על המשימה ${job}.';
  @override
  String lastJob({required Object job}) => 'המשימה האחרונה שלו הייתה ${job}.';
  @override
  String lastError({required Object error}) => 'שגיאה אחרונה: ${error}.';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$he extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => 'החידוש האוטומטי כבר פועל.';
  @override
  String get alreadyOff => 'החידוש האוטומטי כבר כבוי.';
  @override
  String get on => 'החידוש האוטומטי פועל. צי מושהה משתחרר מעצמו כשהתור ריק.';
  @override
  String get off => 'החידוש האוטומטי כבוי. השהיה נמשכת עד שתחדשו את הצי.';
}

// Path: intents.doctor
class _Translations$intents$doctor$he extends Translations$intents$doctor$en {
  _Translations$intents$doctor$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'הכול נראה תקין.';
  @override
  String get readyInPart => 'כל מה שנבדק נראה תקין. פתחו את האבחון כדי לראות מה ה-daemon הזה לא בודק.';
  @override
  String get notReady => 'kinhin לא מוכן לגמרי. פתחו את האבחון לפרטים.';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (ועוד ${more})';
}

// Path: intents.failed
class _Translations$intents$failed$he extends Translations$intents$failed$en {
  _Translations$intents$failed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'kinhin עדיין לא מוגדר. פתחו את kinhin כדי להשלים את ההגדרה.';
  @override
  String get busy => 'הצי כבר מופעל או נעצר. נסו שוב בעוד רגע.';
  @override
  String get tooOld => 'הפעולה הזו דורשת daemon חדש יותר. עדכנו את ה-daemon כדי להשתמש בה.';
}

// Path: isolation.banner
class _Translations$isolation$banner$he extends Translations$isolation$banner$en {
  _Translations$isolation$banner$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      'נבדק בפועל מול עבודות עוינות. משימה בארגז חול שרצה כמשתמש שלך יכולה לקרוא את המשתנים של התוכניות האחרות שלך, והפרופיל xcode מגיע גם אל launchd ואל התיקייה הזמנית שלך.';
  @override
  String get ownUserOff =>
      'נבדק בפועל מול עבודות עוינות. משימות בארגז חול כמשתמש שלך כבויות, ולכן משימה בארגז חול רצה כמשתמש נפרד וקוראת רק את מה שכל משתמש ב-Mac הזה יכול לקרוא.';
  @override
  String get linux =>
      'ב-Linux ארגז החול עמד מול משימות עוינות בקונטיינר בענן. עדיין לא נוסה מחשב Linux פיזי. משימה בארגז חול רצה כמשתמש שלכם וחולקת את ליבת המחשב, לכן תנו לה רק קוד שאתם סומכים עליו.';
}

// Path: isolation.reach
class _Translations$isolation$reach$he extends Translations$isolation$reach$en {
  _Translations$isolation$reach$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'למה משימה בארגז חול עדיין יכולה להגיע';
  @override
  String get details => 'פרטים';
  @override
  String get ownUser => 'כמשתמש שלך (`isolation: shared`)';
  @override
  String get ownUserText =>
      'המשתנים והארגומנטים של התוכניות האחרות שלך, וקבצים מחוץ לתיקיית הבית שלך, כמו /Applications, ‏/opt ו-/usr/local.';
  @override
  String get ownUserTextLinux =>
      'שאר המערכת, כמו ‎/etc ו-‎/opt, במקומות שהמשתמש שלכם יכול לקרוא. תיקיות הבית, ‎/tmp, ‎/run ודיסקים אחרים מוסתרים, מלבד התיקייה של המשימה עצמה, הכלים שלה ומה שמצוין ב-`allow_read:`‎.';
  @override
  String get kernel => 'ליבה';
  @override
  String get kernelText => 'היא חולקת את ליבת המחשב, כמו משימת Docker, ולכן ניצול פרצה בליבה מאפשר לצאת החוצה.';
  @override
  String get xcode => 'עם הפרופיל xcode, כמשתמש שלך';
  @override
  String get xcodeText =>
      'גם התיקייה הזמנית שלך ו-launchd: היא יכולה לקרוא את המשתנים שהוגדרו ב-launchd ולהפעיל, להשבית או להסיר עבודות טעונות. kinhin מחזיר את מה שהוא יכול.';
  @override
  String get sandboxUser => 'כמשתמש ארגז חול (`isolation: strict`)';
  @override
  String get sandboxUserText => 'רק מה שכל משתמש ב-Mac הזה יכול לקרוא. הבדיקות העוינות לא מצאו דבר נוסף.';
  @override
  String get network => 'רשת';
  @override
  String get networkText =>
      'רק המארחים שב-`network:`‎. אפשר לבקש ממארח מורשה אתרים אחרים שהוא מגיש, אלא אם המשימה מגדירה `inspect_tls: true`.';
  @override
  String get closed => 'נסגר';
  @override
  String get closedText => 'זיכרון משותף נדחה, ו-hook של git שמשימה שותלת נשאר בתוך ההרצה שלה.';
  @override
  String get closedTextLinux =>
      'היא רואה רק את התהליכים, הזיכרון המשותף והרשת שלה, ולא יכולה לפתוח Unix sockets, כולל זה של Docker.';
  @override
  String get guide => 'לקריאת מדריך הבידוד';
}

// Path: isolation.levels
class _Translations$isolation$levels$he extends Translations$isolation$levels$en {
  _Translations$isolation$levels$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'רמת הבידוד';
  @override
  String get subtitle => 'מה עבודה או משימה יכולה לראות ולגעת בו. מוגדר ב-config.yaml.';
  @override
  late final _Translations$isolation$levels$vm$he vm = _Translations$isolation$levels$vm$he._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$he sandboxed = _Translations$isolation$levels$sandboxed$he._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$he none = _Translations$isolation$levels$none$he._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$he extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עבודות CI';
  @override
  String get fleet => '`isolation:`‎ לכל הצי';
  @override
  String get unset => 'לא מוגדר (strict)';
  @override
  String project({required Object pattern}) => 'פרויקט ${pattern}';
  @override
  String route({required Object pattern}) => 'ניתוב ${pattern}';
  @override
  String get runnerSandbox => 'מבודד בארגז חול כל runner באורח Linux שאינו strict. הם חולקים את ליבת האורח.';
  @override
  String get runnerSandboxIdle => 'ללא השפעה: כל ה-runners כאן הם strict.';
  @override
  String get on => 'מופעל';
  @override
  String get off => 'כבוי';
  @override
  String get gvisor => 'gVisor‏ (runsc) לקונטיינרים במצב strict';
  @override
  String get gvisorDetail =>
      'מריץ כל עבודת קונטיינר במצב strict תחת gVisor, ליבה במרחב המשתמש. איטי יותר, עם משטח תקיפה קטן יותר של הליבה.';
  @override
  String get gvisorMissing => 'לא זמין: לא נמצאה סביבת runsc ב-Mac הזה. התקינו gVisor כדי להפעיל זאת.';
  @override
  String get gvisorMissingMachine => 'לא זמין: לא נמצאה סביבת runsc במחשב הזה. התקינו gVisor כדי להפעיל זאת.';
  @override
  String get gvisorOff => 'runsc נמצא. `docker.runtime_sandbox: gvisor` ב-config.yaml מפעיל זאת.';
  @override
  String get gvisorNotChecked =>
      'לא נבדק: ה-daemon לא מציין אם קיימת סביבת runsc. `docker.runtime_sandbox: gvisor` ב-config.yaml מפעיל זאת.';
  @override
  String get unsetMeans =>
      'כשלא מוגדר, המצב הוא strict: כל runner מטפל בעבודה אחת, יהיה מקורה אשר יהיה. בחשבון עם מאגרים רבים, רק `isolation:`‎ של החשבון או ברמה העליונה יכול להקל.';
  @override
  String get olderServers => 'runners של Gitea או Forgejo בשרתים ישנים יותר, עשויים לקבל עבודה שנייה לפני שהם נמחקים.';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$he extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'חשבונות';
  @override
  String get subtitle => 'חשבון יכול לבחור רמה משלו עבור ה-runners שלו. כשלא מוגדר, הוא הולך לפי הצי.';
  @override
  String level({required Object name}) => 'רמת הבידוד של ${name}';
  @override
  String followsFleet({required Object mode}) => 'הצי (${mode})';
  @override
  String get refused => 'במצב strict לא מופעל אף runner לחשבון הזה, ולכן העבודות שלו ממתינות.';
  @override
  String unreachable({required Object host}) =>
      '${host} נמצא במחשב הזה או ברשת פרטית, ש-runner במצב strict לא יכול לגשת אליה, ולכן הוא לעולם לא יוכל להירשם.';
  @override
  String get overridden => 'פרויקט או ניתוב ב-config.yaml מבקשים strict, ולכן רמה אחרת לחשבון הזה לא תשנה דבר.';
  @override
  String get trust => '`shared` או `none` פירושם שאתם סומכים על כל מה שהחשבון הזה מריץ.';
}

// Path: isolation.runners
class _Translations$isolation$runners$he extends Translations$isolation$runners$en {
  _Translations$isolation$runners$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'runners לכל VM במצב strict';
  @override
  String get subtitle => 'runners_per_vm ב-config.yaml. כבוי כברירת מחדל.';
  @override
  String get label => 'runners לכל VM';
  @override
  String get help =>
      'מ-1 עד 8. ב-1, לכל עבודה יש VM לעצמה. מעל 1, runners חולקים VM אחד של Tart כמשתמשי אורח נפרדים. אין גבול VM בין העבודות האלה.';
  @override
  String get held => 'מוגבל ל-1';
  @override
  String get shared => 'ה-runners חולקים כל VM. העבודות האלה חולקות את הרשת, הדיסק, הזיכרון והליבה של האורח.';
  @override
  String get strictShared =>
      'עבודות חולקות כל VM של macOS במצב strict כמשתמשי אורח נפרדים ללא sudo, בלי גבול VM ביניהן. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
  @override
  String heldByAccounts({required Object names}) =>
      'מוגבל ל-1: ${names} לא יכול לחלוק VM במצב strict, ולכן כל VM וכל קונטיינר מקבל עבודה אחת.';
  @override
  String get heldWithoutMacVm =>
      'מוגבל ל-1: במצב strict משותפות רק מכונות VM של macOS. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
}

// Path: isolation.profile
class _Translations$isolation$profile$he extends Translations$isolation$profile$en {
  _Translations$isolation$profile$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'פרופיל ארגז החול';
  @override
  String get subtitle =>
      'משימה בוחרת אחד באמצעות `profile:`‎, ומוסיפה מארחים באמצעות `network:`‎ ונתיבים באמצעות `allow_read:`‎.';
  @override
  String get canWrite => 'יכולה לכתוב';
  @override
  String get cannotRead => 'לא יכולה לקרוא';
  @override
  String get otherRuns => 'תיקיות של משימות אחרות';
  @override
  String get stillReadable => 'עדיין אפשר לקרוא את התיקייה של ההרצה, את הכלים שלה ואת מה שמצוין ב-`allow_read:`‎.';
  @override
  String get sharedTemp => 'פרופיל זה פותח את התיקייה הזמנית המשותפת ליישומים שלך: להשתמש בו רק לקוד מהימן.';
  @override
  String get hosts => 'מארחי רשת מורשים';
  @override
  String get noNetwork => 'אין רשת.';
  @override
  String get noSimulator => 'iOS Simulator וחתימת קוד עם צרור המפתחות של ההתחברות אינם זמינים.';
}

// Path: isolation.cache
class _Translations$isolation$cache$he extends Translations$isolation$cache$en {
  _Translations$isolation$cache$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'מטמון toolchains משותף';
  @override
  String get text =>
      'רק לפרויקטים שמפעילים את `share_cache`. מופעי strict לא מרכיבים אותו; מופעי shared מקבלים עותק פרטי מבסיס לקריאה בלבד.';
}

// Path: isolation.engine
class _Translations$isolation$engine$he extends Translations$isolation$engine$en {
  _Translations$isolation$engine$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'מנוע ארגז החול';
  @override
  String get subtitle =>
      'kinhin משתמש ב-sandbox-runtime‏ (srt) של Anthropic, פרויקט קוד פתוח בגרסת בטא, כדי לבנות את ארגז החול.';
  @override
  String get missing => 'משימות בארגז חול לא יכולות להתחיל עד שכל מה שלמטה יותקן.';
  @override
  String get notReady => 'משימות בארגז חול לא יכולות להתחיל עד שכל מה שלמטה יהיה מוכן.';
  @override
  String get install => 'התקנה';
  @override
  String get installFailed => 'לא ניתן היה להתחיל את ההתקנה';
  @override
  String get copyCommand => 'העתקת הפקודה';
  @override
  String minimum({required Object version}) => 'נדרשת גרסה ${version} ומעלה';
  @override
  String get seatbelt => 'ארגזי החול משתמשים ב-Seatbelt של Apple, ש-Apple הוציאה משימוש מומלץ אך עדיין מספקת.';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$he extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ארגז חול כמשתמש שלך';
  @override
  String get allow => 'לאפשר משימות בארגז חול כמשתמש שלך';
  @override
  String get keys => '`isolation: shared` עם `runtime: sandboxed`';
  @override
  String get text =>
      'כבוי עד שמנהל מערכת מפעיל אותו, כי משימה כזו יכולה לקרוא את המשתנים של התוכניות האחרות שלך. שינוי ההגדרה מבקש שם וסיסמה של מנהל מערכת. כל עוד הוא כבוי המשימות האלה נדחות, ו-`isolation: strict` מריץ אותן כמשתמש ארגז חול.';
  @override
  String get waiting => 'ממתין למנהל מערכת: macOS מבקש שם וסיסמה. בינתיים אפשר להמשיך להשתמש ב-kinhin.';
  @override
  String get fixed => 'ה-daemon הזה עדיין לא יכול לשנות את ההגדרה הזו.';
  @override
  String get failed => 'ההגדרה לא שונתה';
}

// Path: isolation.users
class _Translations$isolation$users$he extends Translations$isolation$users$en {
  _Translations$isolation$users$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משתמשי ארגז החול';
  @override
  String get text =>
      'משימות עם `isolation: strict` ו-`runtime: sandboxed` רצות בשם אחד ממשתמשי macOS האלה, לא בשמך, ולכן אינן יכולות לקרוא את התהליכים שלך.';
  @override
  String get status => 'מצב';
  @override
  String get installed => 'מותקן';
  @override
  String get notInstalled => 'לא מותקן';
  @override
  String get needsAttention => 'דורש טיפול';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => 'תפוס';
  @override
  String get idle => 'פנוי';
  @override
  String get perTask => 'משתמשים זמניים לכל משימה';
  @override
  String get perTaskYes => 'Doctor: כל משימה מקבלת משתמש macOS חדש, שנמחק כשהיא מסתיימת.';
  @override
  String get perTaskNo => 'Doctor: ה-Mac הזה לא יכול ליצור משתמשים לכל משימה.';
  @override
  String get perTaskUnknown => 'Doctor עדיין לא בדק זאת. הריצו kinhin doctor כדי לראות.';
  @override
  String get available => 'זמין';
  @override
  String get notAvailable => 'לא זמין';
  @override
  String get notChecked => 'לא נבדק';
  @override
  String get removeHint =>
      'האפליקציה לא מתקינה ולא מסירה אותם. כדי להסיר אותם ואת ספריות הבית שלהם, הריצו את זה בטרמינל:';
  @override
  String get installHint => 'האפליקציה לא מתקינה אותם. הריצו את הפקודות האלה בעצמכם.';
  @override
  String get ready => 'משתמשי ארגז החול מותקנים.';
  @override
  String get checking => 'בודק את משתמשי ארגז החול…';
  @override
  String get unknown =>
      'לא נבדק: ה-daemon לא מציין אם משתמשי ארגז החול מותקנים. משימות strict בארגז חול נדחות עד שהם יותקנו.';
  @override
  String get missingBanner => 'משתמשי ארגז החול אינם מותקנים. עד אז משימות strict בארגז חול נדחות.';
  @override
  String get brokenBanner => 'משתמשי ארגז החול אינם מוכנים. ייתכן שמשימות strict בארגז חול יידחו.';
  @override
  String get installCommand => 'התקן את משתמשי ארגז החול והכלים שלהם בטרמינל (פקודה אחת):';
  @override
  String get repairCommand => 'תקן אותם בטרמינל (פקודה אחת):';
}

// Path: isolation.host
class _Translations$isolation$host$he extends Translations$isolation$host$en {
  _Translations$isolation$host$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Host (ה-Mac הזה)';
  @override
  String get titleMachine => 'Host (המחשב הזה)';
  @override
  String get subtitle => 'משימות וניתובים שרצים ישירות ב-Mac שלכם.';
  @override
  String get subtitleMachine => 'משימות וניתובים שרצים ישירות במחשב הזה.';
  @override
  String get unisolated => 'לא מבודד';
  @override
  String refused({required Object route}) =>
      'kinhin עדיין לא יכול להריץ CI runner בארגז חול, ולכן אף runner של Host לא מופעל (${route} דורש בידוד).';
  @override
  String refusedRoute({required Object pattern}) => 'ניתוב Host ${pattern}';
  @override
  String get warning => 'ניתובי Host רצים ללא בידוד. גרסה עתידית תריץ אותם בארגז חול, מה שיחסום:';
  @override
  String get blocksHooks =>
      'התקנה של git hooks, וכתיבה של .gitconfig או של קובצי ההפעלה של ה-shell בספריית העבודה של העבודה';
  @override
  String get blocksKeys => 'קריאה של ~/.ssh ושל צרור המפתחות של ההתחברות, ולכן לא תהיה חתימת קוד עם זהות ששמורה שם';
  @override
  String get blocksKeysMachine => 'קריאה של ~/.ssh ושל פרטי התחברות אחרים של המשתמש';
  @override
  String get blocksDocker => 'שימוש ב-Docker';
  @override
  String get blocksSimulator => 'מכשיר ה-iOS Simulator';
  @override
  String get blocksWrites => 'כתיבה מחוץ לספרייה של העבודה עצמה';
  @override
  String get blocksNetwork => 'גישת רשת למארחים שאינם ברשימת המורשים';
  @override
  String get nothing => 'שום דבר לא מוגדר לרוץ ללא בידוד ב-Mac הזה.';
  @override
  String get nothingMachine => 'שום דבר לא מוגדר לרוץ ללא בידוד במחשב הזה.';
}

// Path: menu.app
class _Translations$menu$app$he extends Translations$menu$app$en {
  _Translations$menu$app$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'אודות Kinhin';
  @override
  String get hide => 'הסתרת Kinhin';
  @override
  String get hideOthers => 'הסתרת האחרים';
  @override
  String get showAll => 'הצגת הכול';
  @override
  String get quit => 'יציאה מ-Kinhin';
}

// Path: menu.edit
class _Translations$menu$edit$he extends Translations$menu$edit$en {
  _Translations$menu$edit$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עריכה';
  @override
  String get undo => 'ביטול פעולה';
  @override
  String get redo => 'ביצוע חוזר';
  @override
  String get cut => 'גזירה';
  @override
  String get copy => 'העתקה';
  @override
  String get paste => 'הדבקה';
  @override
  String get selectAll => 'בחירת הכול';
}

// Path: menu.window
class _Translations$menu$window$he extends Translations$menu$window$en {
  _Translations$menu$window$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'חלון';
  @override
  String get minimize => 'מזעור';
  @override
  String get close => 'סגירה';
}

// Path: menu.help
class _Translations$menu$help$he extends Translations$menu$help$en {
  _Translations$menu$help$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עזרה';
}

// Path: pipeline.states
class _Translations$pipeline$states$he extends Translations$pipeline$states$en {
  _Translations$pipeline$states$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get pending => 'בתור';
  @override
  String get running => 'פועל';
  @override
  String get succeeded => 'הצליח';
  @override
  String get failed => 'נכשל';
  @override
  String get skipped => 'דולג';
  @override
  String get cancelled => 'בוטל';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$he extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'בעיה בתצורה';
  @override
  String banner({required Object reason}) => 'יש בעיה ב-config.yaml — ${reason}. תקנו אותו עם עריכת YAML…';
  @override
  String get readOnly => 'הקיבולת והניתוב הם לקריאה בלבד עד שאפשר יהיה לטעון את config.yaml.';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$he extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'קיבולת הצי';
  @override
  String get subtitle => 'חל על כל הסביבות. השינויים ממתינים עד שתלחצו על ״החלה״.';
  @override
  String get maxRunners => 'מספר מרבי של VM בו-זמנית';
  @override
  String get maxRunnersMachine => 'מספר מרבי של מופעים בו-זמנית';
  @override
  String get minRunners => 'הכי פחות נשמרים מוכנים';
  @override
  String get runnersPerVm => 'משימות לכל VM';
  @override
  String get runnersPerVmMachine => 'משימות לכל מופע';
  @override
  String get pollInterval => 'חיפוש משימות כל (שנ׳)';
  @override
  String get autoResume => 'לחדש מעצמו כשהתור ריק';
  @override
  String get ephemeral => 'VM חדש לכל משימה (מומלץ)';
  @override
  String get ephemeralMachine => 'מופע חדש לכל משימה (מומלץ)';
  @override
  String get eachVm => 'כל VM';
  @override
  String get eachVmMachine => 'כל מופע';
  @override
  String get cpuCores => 'ליבות CPU';
  @override
  String get memory => 'זיכרון (GB)';
  @override
  String get keepFreeMac => 'להשאיר פנוי ל-Mac שלכם';
  @override
  String get keepFreeOther => 'להשאיר פנוי למחשב הזה';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'דיסק (GB)';
  @override
  String get sharesMacOs =>
      'עבודות חולקות כל VM של macOS במצב strict כמשתמשי אורח נפרדים ללא sudo, בלי גבול VM ביניהן. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
  @override
  String heldByAccounts({required Object names}) =>
      'מוגבל ל-1: ${names} לא יכול לחלוק VM במצב strict, ולכן כל VM וכל קונטיינר מקבל עבודה אחת.';
  @override
  String heldByAccountsMachine({required Object names}) =>
      'מוגבל ל-1: ${names} לא יכול לחלוק מופע במצב strict, ולכן כל קונטיינר מקבל עבודה אחת.';
  @override
  String get noMacOsVm =>
      'מוגבל ל-1: במצב strict משותפות רק מכונות VM של macOS. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
  @override
  String get noMacOsVmMachine => 'מוגבל ל-1: במצב strict כל קונטיינר מקבל עבודה אחת.';
  @override
  String get pollIntervalShort => 'חיפוש כל (שנ׳)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$he extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => 'לשמור פנויים';
  @override
  String get warmVms => 'VM חמים';
  @override
  String get warmHint => 'מאותחלים אך לא רשומים; לכל היותר ״מספר מרבי של VM בו-זמנית״';
  @override
  String get vmsKeptReady => 'VM מוכנים';
  @override
  String macOsLimit({required Object n}) => 'macOS מאפשר ‎${n} VM לכל Mac, בכל האימג\'ים יחד';
  @override
  String get defaultPoolHint => 'בשימוש על ידי מאגר ברירת המחדל';
  @override
  String get withoutRestart => 'חל ללא הפעלה מחדש';
  @override
  String exceedsMost({required Object n}) => 'חורג מ״מרבי בו-זמנית״ (${n})';
  @override
  String exceedsFleet({required Object n}) => 'חורג מ״מספר מרבי של VM בו-זמנית״ (${n})';
  @override
  String exceedsFleetMachine({required Object n}) => 'חורג מ״מספר מרבי של מופעים בו-זמנית״ (${n})';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      '״לשמור פנויים״ מסתכם ב-${total}, יותר מ״מספר מרבי של VM בו-זמנית״ (${n})';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      '״לשמור פנויים״ מסתכם ב-${total}, יותר מ״מספר מרבי של מופעים בו-זמנית״ (${n})';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$he extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} שינויים שלא הוחלו — החלה מפעילה מחדש את הצי אם צריך.',
    one: '${n} שינוי שלא הוחל — החלה מפעילה מחדש את הצי אם צריך.',
    other: '${n} שינויים שלא הוחלו — החלה מפעילה מחדש את הצי אם צריך.',
    two: '${n} שינויים שלא הוחלו — החלה מפעילה מחדש את הצי אם צריך.',
  );
  @override
  String get none => 'אין שינויים שלא הוחלו';
  @override
  String get applied => 'הוחל ✓';
  @override
  String notApplied({required Object reason}) => 'לא הוחל — ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$he extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'חלוקה בין סביבות';
  @override
  String get subtitle => 'החלקים מסתכמים תמיד ב-100%. גררו או הקלידו מספר; נעלו מאגר כדי לשמור על החלק שלו.';
  @override
  String get single => 'רק סביבה אחת מופעלת, ולכן אין מה לחלק. הפעילו עוד אחת כדי לחלק את הקיבולת.';
  @override
  String get afterApply => 'מספרי המופעים מתעדכנים אחרי שתלחצו על ״החלה״';
  @override
  String get lock => 'נעילה';
  @override
  String get unlock => 'שחרור נעילה';
  @override
  String lockHint({required Object name}) => 'נעילת החלק של ${name} כך שהמחוונים האחרים לא ישנו אותו';
  @override
  String unlockHint({required Object name}) => 'שחרור הנעילה של ${name}';
  @override
  String lockShare({required Object name}) => 'נעילת החלק של ${name}';
  @override
  String unlockShare({required Object name}) => 'שחרור נעילת החלק של ${name}';
  @override
  String share({required Object name}) => 'חלק התקציב של ${name}';
  @override
  String percent({required Object name}) => 'אחוז התקציב של ${name}';
  @override
  String cap({required Object n}) => 'תקרה ${n}';
  @override
  String get noCap => 'אין';
  @override
  String summary({required Object parts}) => 'חלוקת קיבולת: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'מוגבל ל-${limit} — ${name} נעול.';
  @override
  String cappedMany({required Object limit, required Object names}) => 'מוגבל ל-${limit} — ${names} נעולים.';
  @override
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
        n,
        one: 'ל-${name} יש תקרה של 0 בחלוקה הזו — ניתוב ${n} אליו לעולם לא יקבל runner',
        two: 'ל-${name} יש תקרה של 0 בחלוקה הזו — ${n} ניתובים אליו לעולם לא יקבלו runner',
        many: 'ל-${name} יש תקרה של 0 בחלוקה הזו — ${n} ניתובים אליו לעולם לא יקבלו runner',
        other: 'ל-${name} יש תקרה של 0 בחלוקה הזו — ${n} ניתובים אליו לעולם לא יקבלו runner',
      );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$he extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get ready => 'מוכן';
  @override
  String missing({required Object tool}) => '${tool} חסר';
  @override
  String get needsAttention => 'דורש טיפול';
  @override
  String get kDefault => 'ברירת מחדל';
  @override
  String get unisolated => 'לא מבודד';
  @override
  String enable({required Object name}) => 'הפעלת מאגר ${name}';
  @override
  String get staysOn => 'סביבת ההרצה המוגדרת כברירת מחדל, או סביבה שנתיב משתמש בה, נשארת פעילה.';
  @override
  String get installContainerFirst => 'התקינו את Apple container כדי להפעיל זאת.';
  @override
  String get dockerOptional => 'Docker לא מותקן — אופציונלי.';
  @override
  String get openDocker => 'פתיחת Docker';
  @override
  String get openDockerFailed => 'לא ניתן לפתוח את Docker';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$he extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'שירות הקונטיינרים';
  @override
  String get installed => 'מותקן ✓';
  @override
  String get serviceRunning => 'השירות פועל';
  @override
  String get serviceStopped => 'מותקן, אך השירות שלו לא פועל';
  @override
  String get notInstalled => 'לא מותקן';
  @override
  String missingPath({required Object path}) => 'לא מותקן — tart_path: ${path} לא קיים';
  @override
  String unsupported({required Object reason}) => 'לא נתמך — ${reason}';
  @override
  String get install => 'התקנה…';
  @override
  String get startService => 'הפעלת השירות';
  @override
  String get startFailed => 'לא ניתן להפעיל את שירות הקונטיינרים';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$he extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'אימג\' בסיס';
  @override
  String get needsTart => 'דורש tart קודם';
  @override
  String get ready => 'מוכן ✓';
  @override
  String get notPrepared => 'עדיין לא הוכן';
  @override
  String get prepare => 'הכנת אימג\'';
  @override
  String get rebuild => 'בניית האימג\' מחדש…';
  @override
  String get build => 'בניית אימג\'…';
  @override
  String cost({required Object gb, required Object time}) =>
      'הכנת אימג\' macOS מורידה ומאחסנת כ-‎${gb} GB ולוקחת בערך ${time}, פעם אחת. אפשר להפעיל את הצי בזמן שהיא רצה: היא נמשכת ברקע ומשימות macOS מתחילות כשהיא מסתיימת. סביבות Linux קטנות הרבה יותר.';
  @override
  String get other => 'אחר…';
  @override
  String usual({required Object title}) => '${title} (ברירת מחדל)';
  @override
  String get custom => 'אימג\' בסיס מותאם';
  @override
  String get customHint => 'לדוגמה debian:12 או ghcr.io/org/image:tag';
  @override
  String get pin => 'הצמדה…';
  @override
  String get resolving => 'מפענח…';
  @override
  String get pinHelp =>
      'שאלו את ה-registry איזה digest הוא מגיש ושמרו את ההפניה המקובעת, כך שכל בנייה תשתמש בביטים זהים';
  @override
  String get saved => 'אימג\' הבסיס נשמר. בנו מחדש את האימג\' כדי שייכנס לתוקף.';
  @override
  String savedNamed({required Object name}) => 'אימג\' הבסיס נשמר. בנו מחדש את \'${name}\' כדי שייכנס לתוקף.';
  @override
  late final _Translations$runtimesPage$image$problem$he problem = _Translations$runtimesPage$image$problem$he._(_root);
  @override
  String get byHand => 'האפליקציה עדיין לא יכולה לבנות אימג\'ים במערכת הזו. הפקודה הזו בונה את האימג\' בטרמינל.';
  @override
  String get missingByHand =>
      'אימג\' ה-runner עדיין לא קיים, ולכן משימות לא יכולות להתחיל. הפקודה הזו בונה אותו בטרמינל; האפליקציה תזהה אותו כשיהיה מוכן.';
  @override
  String get startFailed => 'לא ניתן לבנות את האימג\'';
  @override
  String get costTime => '20 עד 60 דקות';
  @override
  String get noTartImages =>
      'הגרסה הזו של kinhin לא יכולה ליצור אימג\'ים של Tart. היא יכולה להשתמש באימג\' שכבר נמצא ב-Mac הזה: כתבו את שמו ב-config.yaml. הפקודה הזו מציגה אותם.';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$he extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'לבנות מחדש את אימג\' ה-runner?';
  @override
  String get tartMessage =>
      'פעולה זו מחליפה את האימג\' הקיים באפייה חדשה מאימג\' הבסיס שנבחר ולוקחת זמן. VM שרצים ממשיכים לעבוד; חדשים משתמשים באימג\' שנבנה מחדש.';
  @override
  String namedTitle({required Object name}) => 'לבנות מחדש את האימג\' “${name}”?';
  @override
  String get namedMessage => 'פעולה זו מחליפה את האימג\' הקיים באפייה חדשה מאימג\' הבסיס שלו ולוקחת זמן.';
  @override
  String get confirm => 'בנייה מחדש';
  @override
  String get linuxTitle => 'לבנות מחדש את אימג\' Linux?';
  @override
  String get linuxMessage => 'זה לוקח זמן ומשהה משימות Linux חדשות.';
  @override
  String get linuxConfirm => 'בנייה מחדש של אימג\' Linux';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$he extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'אימג\'ים נוספים';
  @override
  String get labels => 'הרצת משימות עם התוויות';
  @override
  String get labelsHint => 'לדוגמה xcode';
  @override
  String get prepare => 'הכנה';
  @override
  String get rebuild => 'בנייה מחדש…';
  @override
  String get newName => 'שם אימג\' חדש';
  @override
  String get add => 'הוספת אימג\'';
  @override
  String exists({required Object name}) => 'כבר קיים אימג\' בשם “${name}”.';
  @override
  String removed({required Object name}) =>
      '\'${name}\' הוסר מהתצורה. ה-VM המוכן שלו עדיין בדיסק (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$he extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get toggle => 'לשרת גם משימות Linux עם tart‏ (VM של Linux)';
  @override
  String get hint => 'Tart Linux משרת משימות כשהתווית macos מוסרת.';
  @override
  String get base => 'אימג\' בסיס של Linux';
  @override
  String get chosenBelow =>
      'tart משרת משימות Linux — אימג\' הבסיס שלו נבחר למטה. הוסיפו אימג\' macOS תחת אימג\'ים נוספים כדי שלמשימות macOS עדיין יהיה מקום לרוץ.';
  @override
  String get labelWarning =>
      'תוויות הצי שלכם כוללות “macos”, ולכן משימות macOS היו נשלחות ל-VM הזה של Linux. ב-config.yaml, הסירו את “macos” מ-labels (הוסיפו “linux” אם המשימות מבקשות זאת).';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$he extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'ארכיטקטורה';
  @override
  String get native => 'arm64 (מקורי)';
  @override
  String get emulated => 'amd64 (בהדמיה)';
  @override
  String get nativeAmd64 => 'amd64 (מקורי)';
  @override
  String get emulatedArm64 => 'arm64 (בהדמיה)';
  @override
  String get platform => 'פלטפורמה';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      'כל משימה מקבלת קונטיינר Windows בתוך VM קטן משלה (בידוד Hyper-V). העבירו קודם את Docker Desktop לקונטיינרים של Windows: הוא מריץ או של Linux או של Windows. ל-kinhin עדיין אין חומת אש עבורם, ולכן isolation: strict דוחה אותם; הגדירו shared. מעבר בין Linux ל-Windows מאפס את האימג\' ואת אימג\' הבסיס שלו.';
  @override
  String get mostAtOnce => 'מרבי בו-זמנית';
  @override
  String get emulationNotice =>
      'linux/amd64 רץ בהדמיה על Apple silicon‏ (Rosetta אם היא מופעלת ב-Docker Desktop, אחרת QEMU). צפו למשימות איטיות יותר (QEMU יכול להיות איטי פי כמה), ותוכנות מסוימות נכשלות בהדמיה: JIT, חלק מהבניות של Go/Java/.NET וכל דבר שמשתמש בהוראות CPU שאינן נתמכות. העדיפו linux/arm64 אלא אם משימה צריכה x86_64. ההדמיה מסופקת על ידי ספק ה-Docker שלכם; kinhin לא מגדיר אותה.';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} רץ בהדמיה (QEMU) במחשב הזה. צפו למשימות איטיות פי כמה, ותוכנות מסוימות נכשלות בהדמיה: JIT, חלק מהבניות של Go/Java/.NET וכל דבר שמשתמש בהוראות CPU שאינן נתמכות. העדיפו linux/${native} אלא אם משימה צריכה ${other}.';
  @override
  String get rebuildAfter => 'בנו מחדש את אימג\' Docker אחרי שינוי הארכיטקטורה.';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$he extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pools';
  @override
  String get none => 'אין מאגרים בשם — כל משימת קונטיינרים רצה במאגר היחיד ש-container: מתאר.';
  @override
  String get add => 'הוספת מאגר קונטיינרים…';
  @override
  String get edit => 'עריכה…';
  @override
  String editNamed({required Object name}) => 'עריכת מאגר הקונטיינרים ${name}';
  @override
  String removeNamed({required Object name}) => 'הסרת מאגר הקונטיינרים ${name}';
  @override
  String get built => 'נבנה';
  @override
  String get notBuilt => 'לא נבנה';
  @override
  String get off => 'כבוי';
  @override
  String get kDefault => 'ברירת מחדל';
  @override
  String size({required Object cpus, required Object memory}) => '‎${cpus} vCPU · ‎${memory} GB';
  @override
  String max({required Object n}) => 'לכל היותר ${n} בו-זמנית';
  @override
  String minIdle({required Object n}) => 'מינימום פנויים ${n}';
  @override
  String get dockerOn => 'Docker מופעל';
  @override
  String get dockerOff => 'Docker כבוי';
  @override
  String get takesUnmatched => 'מקבל משימות ללא התאמה';
  @override
  String get takesUnmatchedFewest => 'מקבל משימות ללא התאמה (הכי מעט תוויות)';
  @override
  String image({required Object name}) => 'אימג׳: ${name}';
  @override
  String get takesNone => 'לא מקבל משימות, והרנרים שלו מתרוקנים.';
  @override
  String get takesNoneMarked => 'לא מקבל משימות, והסימון ברירת מחדל חל שוב כשהוא חוזר.';
  @override
  String buildIt({required Object name}) =>
      'עדיין לא נבנה, ולכן המשימות שלו ממתינות. הגרסה הזו של kinhin אינה יכולה לבנות אותו; גרסת Swift ל-Mac יכולה: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'להסיר את מאגר הקונטיינרים “${name}”?';
  @override
  String get removeMessage =>
      'kinhin מפסיק להפעיל runners עבור מאגר זה, ומשימות שמבקשות את התוויות שלו ממתינות. האימג׳ שלו נשאר בדיסק.';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$he extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'הוספת מאגר קונטיינרים';
  @override
  String get editTitle => 'עריכת מאגר קונטיינרים';
  @override
  String get firstPool =>
      'מאגרים בשם מחליפים את מאגר הקונטיינרים היחיד: המפתחות תחת container: הופכים לברירות המחדל של כל מאגר, ומשימה שאף מאגר לא תובע לפי התוויות שלו עוברת למאגר ברירת המחדל — זה שמסומן ברירת מחדל, מופעל ויכול להריץ את המשימה (הארכיטקטורה שלו, x64 או arm64, ותוויות הכלים שהיא מבקשת תואמות) — אחרת למאגר המופעל עם הכי מעט תוויות שיכול להריץ אותה.';
  @override
  String get name => 'שם';
  @override
  String get nameHint => 'לדוגמה big';
  @override
  String get labels => 'תוויות';
  @override
  String get labelsHint => 'לדוגמה linux, big';
  @override
  String get cpus => 'מעבדים';
  @override
  String get most => 'מרבי בו-זמנית';
  @override
  String get idleFloor => 'מינימום פנויים';
  @override
  String inherits({required Object value}) => 'יורש ${value}';
  @override
  String get noLimit => 'ללא הגבלה';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => 'ברירת מחדל (מופעל)';
  @override
  String get dockerDefaultOff => 'ברירת מחדל (כבוי)';
  @override
  String get on => 'מופעל';
  @override
  String get off => 'כבוי';
  @override
  String get takesUnclaimed => 'מקבל את המשימות שאף מאגר לא תובע לפי התוויות שלו';
  @override
  String get defaultHelp =>
      'מאגר אחד הוא ברירת המחדל: הוא מקבל את משימות הקונטיינרים שאף מאגר לא תובע לפי התוויות שלו ושהוא יכול להריץ — הארכיטקטורה של המשימה (x64 או arm64) ותוויות הכלים שהיא מבקשת תואמות — ואת המופעים שהמאגר שלהם לא ידוע. סימון המאגר הזה מבטל את הסימון של מאגר אחר. אם המאגר המסומן כבוי או לא יכול להריץ משימה, המאגר המופעל עם הכי מעט תוויות שיכול להריץ אותה מקבל את המשימה; בלי סימון, המאגר הזה הוא ברירת המחדל.';
  @override
  String get image => 'אימג\'';
  @override
  String get baseImage => 'אימג\' בסיס';
  @override
  String get flags => 'דגלי הרצה (אחד בכל שורה)';
  @override
  String get help =>
      'השארת שדה ריק משתמשת בערך מהמקטע container:. דגלי ההרצה מקבלים ארגומנט אחד בכל שורה. ה-runners של המאגר נושאים גם את התווית kinhin-container-<name>. הגרסה הזו של kinhin אינה יכולה לבנות אימג׳ של מאגר; גרסת Swift ל-Mac יכולה: kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$he problem =
      _Translations$runtimesPage$poolSheet$problem$he._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$he extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac => 'מריץ משימות ישירות ב-Mac שלכם, ללא בידוד. בשימוש רק על ידי ניתובים שתוסיפו.';
  @override
  String get detailOther => 'מריץ משימות ישירות במחשב הזה, ללא בידוד. בשימוש רק על ידי ניתובים שתוסיפו.';
  @override
  String get noSwitch => 'אין מתג הפעלה — הוסיפו ניתוב למאגר קוד שאתם סומכים עליו. כל ניתוב Host דורש הסכמה מפורשת.';
  @override
  String get rights => 'משימה כזו יכולה לקרוא את הטוקנים של kinhin, ולהשתמש ב-Docker אם המשתמש שלכם יכול.';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$he extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ניתובים';
  @override
  String get subtitle => 'שלחו מאגר קוד, או workflow אחד, לסביבה.';
  @override
  String get add => 'הוספת ניתוב…';
  @override
  String get none => 'אין נתיבים — כל משימה משתמשת במאגר ברירת המחדל.';
  @override
  String removeNamed({required Object pattern}) => 'הסרת הניתוב ${pattern}';
  @override
  String get workflow => '(workflow)';
  @override
  String get defaultRuntime => 'משימות ללא ניתוב רצות על';
  @override
  String get defaultHelp => 'מאגר ברירת המחדל גם שומר על החלק שהאחרים משאירים.';
  @override
  String unmatched({required Object name}) => 'משימות ללא התאמה ← ${name}';
  @override
  String get fleetLabels => 'תוויות הבסיס של הצי (כל runner)';
  @override
  String get containerLabels => 'תוויות נוספות לקונטיינרים';
  @override
  String get labelsHelp => 'משימות חייבות לבקש תת-קבוצה של אלה באמצעות runs-on.';
  @override
  String get yamlHelp => 'כל הגדרה שאין לה פקד נמצאת ב-config.yaml.';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$he extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הוספת ניתוב';
  @override
  String get subtitle => 'שלחו מאגר קוד, או workflow אחד, לסביבה. השתמשו ב-owner/repo או ב-owner/repo@Workflow Name.';
  @override
  String get pattern => 'תבנית של מאגר קוד או workflow';
  @override
  String get patternHint => 'acme/api  או  acme/api@Workflow Name';
  @override
  String get runtime => 'סביבת הרצה';
  @override
  String get consentMac => 'Host בלבד: להריץ את הקוד של המאגר הזה ישירות ב-Mac שלי, ללא בידוד';
  @override
  String get consentOther =>
      'Host בלבד: להריץ את הקוד של המאגר הזה ישירות במחשב הזה, ללא בידוד. משימה כזו יכולה לקרוא את הטוקנים של kinhin, ולהשתמש ב-Docker אם המשתמש שלכם יכול.';
  @override
  late final _Translations$runtimesPage$addRoute$problem$he problem = _Translations$runtimesPage$addRoute$problem$he._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$he extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עריכת config.yaml';
  @override
  String get openFailed => 'לא ניתן לפתוח את config.yaml';
  @override
  String get editor => 'עורך config.yaml';
  @override
  String get help => 'נשמר רק אם אפשר לטעון אותו. הצי מופעל מחדש במידת הצורך.';
  @override
  String get changed =>
      'לא נשמר: config.yaml השתנה מאז שפתחתם אותו. שמרו שוב כדי להחליף את השינוי הזה בטקסט הזה, או בטלו ופתחו אותו מחדש כדי לראות אותו.';
  @override
  String masked({required Object mask}) =>
      '${mask} מייצג ערך מוסתר. השאירו אותו כפי שהוא כדי לשמור על הערך, או הקלידו ערך חדש.';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$he extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'להתקין את ${tool}?';
  @override
  String get withHomebrew =>
      'kinhin יריץ זאת עם Homebrew. זה עשוי לקחת כמה דקות, וחלק מהמתקינים מבקשים את הסיסמה שלכם או דורשים הפעלה ראשונה לאחר מכן.';
  @override
  String byHand({required Object tool}) =>
      'kinhin עדיין לא יכול להתקין את ${tool} מהאפליקציה במערכת הזו. התקינו אותו בעצמכם: האפליקציה תזהה אותו ברגע שיהיה קיים.';
  @override
  String get inTerminal => 'לזה נדרשת הסיסמה שלכם, לכן הריצו זאת בעצמכם בטרמינל.';
  @override
  String get prepareImage => 'להוריד לאחר מכן את אימג\' הבסיס';
  @override
  String get prepareImageCost => 'כ-‎60 GB; לוקח 20 עד 60 דקות.';
  @override
  String get copyCommand => 'העתקת הפקודה';
  @override
  String get copied => 'הועתק';
  @override
  String get openGuide => 'פתיחת המדריך';
  @override
  String get install => 'התקנה';
  @override
  String get startFailed => 'לא ניתן להתחיל את ההתקנה';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$he extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew לא מותקן';
  @override
  String message({required Object tool}) =>
      'kinhin מתקין את ${tool} באמצעות Homebrew. התקינו קודם את Homebrew, או הורידו את ${tool} בעצמכם.';
  @override
  String download({required Object tool}) => 'הורדת ${tool}';
  @override
  String get get => 'קבלת Homebrew';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$he extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'הגדרת משימות Linux…';
  @override
  String get title => 'בחירת סביבת Linux';
  @override
  String get subtitle => 'בחרו איך ה-Mac הזה מריץ משימות Linux. אפשר לשנות זאת מאוחר יותר תחת סביבות.';
  @override
  String get tart => 'Tart (VM של Linux)';
  @override
  String get containerSummary =>
      'בידוד ברמת VM, ללא daemon, צפיפות גבוהה, ‎8 GB לכל מופע — אימג\' מבוסס Debian/Ubuntu בלבד, ללא amd64, בטא.';
  @override
  String get dockerSummary =>
      'הצפיפות הגבוהה ביותר אם ספק Docker כבר פועל; amd64 בהדמיה עם הסתייגויות JIT/Go/Java/.NET; kernel משותף.';
  @override
  String get tartSummary =>
      'שליטה מלאה: ה-distro שלכם, מודולי kernel, sudo ממושך; הצפיפות הנמוכה ביותר, ‎50 GB לכל מופע, דורש ISO או אימג\' שפורסם.';
  @override
  String get containerNeeds => 'Apple container CLI (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack או colima';
  @override
  String get tartNeeds => 'tart (גם עבור VM של macOS)';
  @override
  String get startInstall => 'התחלת ההתקנה';
  @override
  String get useIt => 'שימוש';
}

// Path: settings.language
class _Translations$settings$language$he extends Translations$settings$language$en {
  _Translations$settings$language$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'שפה';
  @override
  String get system => 'כמו במערכת';
  @override
  String notKept({required Object reason}) => 'זה בתוקף עד שתצאו מ-kinhin, אבל לא ניתן היה לשמור: ${reason}';
}

// Path: settings.launch
class _Translations$settings$launch$he extends Translations$settings$launch$en {
  _Translations$settings$launch$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הפעלה';
  @override
  String get show => 'הצגה בהפעלה';
  @override
  String get shows => 'מה kinhin מציג בהפעלה';
  @override
  late final _Translations$settings$launch$modes$he modes = _Translations$settings$launch$modes$he._(_root);
  @override
  late final _Translations$settings$launch$effects$he effects = _Translations$settings$launch$effects$he._(_root);
  @override
  String get noMenuBar => 'שולחן העבודה הזה אינו מציג פריטים בשורת התפריטים. ב-GNOME, ההרחבה AppIndicator מוסיפה אותם.';
  @override
  String get noMenuBarMachine =>
      'שולחן העבודה הזה אינו מציג סמלים במגש המערכת. ב-GNOME, ההרחבה AppIndicator מוסיפה אותם.';
  @override
  String get atLogin => 'הפעל את kinhin בהתחברות';
  @override
  String get notInstalled => 'חל על kinhin.app המותקן.';
  @override
  String get notInstalledMachine => 'חל על האפליקציה המותקנת.';
  @override
  String get startFleet => 'הפעל את הצי בהתחברות';
  @override
  late final _Translations$settings$launch$loginFailed$he loginFailed = _Translations$settings$launch$loginFailed$he._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$he extends Translations$settings$updates$en {
  _Translations$settings$updates$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'עדכונים';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String get unversioned => 'גרסת פיתוח';
  @override
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — נבדק לאחרונה ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — בודק…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} מעודכן';
  @override
  String upToDateSince({required Object current, required Object when}) =>
      'kinhin ${current} מעודכן — נבדק לאחרונה ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'קיים עדכון — kinhin ${version} (יש לכם ${current}).';
  @override
  String failed({required Object reason}) => 'בדיקת העדכונים נכשלה: ${reason}';
  @override
  String get elsewhere => 'העותק הזה לא מתעדכן מעצמו. עדכנו אותו באותה דרך שבה התקנתם אותו.';
  @override
  String get check => 'בדיקת עדכונים…';
  @override
  String get install => 'התקנת עדכון…';
  @override
  String get badge => 'קיים עדכון';
  @override
  String badgeHint({required Object version}) => 'קיים עדכון — kinhin ${version}';
  @override
  String get automatic => 'בדיקת עדכונים אוטומטית';
  @override
  String get byPackage => 'הורידו את החבילה מדף הגרסה. אחר כך הריצו את זה בחלון טרמינל, בתיקייה של ההורדה.';
  @override
  String get byCommand => 'הריצו את זה בחלון טרמינל כדי להתקין אותו.';
  @override
  String get releasePage => 'דף הגרסה';
  @override
  String downloading({required Object version}) => 'מוריד את kinhin ${version}…';
  @override
  String installing({required Object version}) => 'מתקין את kinhin ${version}…';
  @override
  String get cannotStop => 'כבר אי אפשר לעצור את זה. ייתכן שהמערכת תבקש את אישורכם.';
  @override
  String installed({required Object version}) => '‎kinhin ${version} מותקן. הפעילו מחדש את kinhin כדי להשתמש בו.';
  @override
  String daemonOld({required Object reason}) => 'ה-daemon עדיין בגרסה הישנה, כי הוא לא הופעל מחדש: ${reason}';
  @override
  String notInstalled({required Object reason}) => 'העדכון לא הותקן: ${reason}';
  @override
  String get cancelled => 'העדכון בוטל. דבר לא השתנה.';
  @override
  String confirmTitle({required Object version}) => 'להתקין את kinhin ${version}?';
  @override
  String get confirmMessage => 'ה-daemon יופעל מחדש עם הגרסה החדשה. המשימות של הצי ימשיכו.';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'ריצת משימה אחת פעילה. ה-daemon ממתין לסיומה לפני שהוא מופעל מחדש.',
    two: '${n} ריצות של משימות פעילות. ה-daemon ממתין לסיומן לפני שהוא מופעל מחדש.',
    many: '${n} ריצות של משימות פעילות. ה-daemon ממתין לסיומן לפני שהוא מופעל מחדש.',
    other: '${n} ריצות של משימות פעילות. ה-daemon ממתין לסיומן לפני שהוא מופעל מחדש.',
  );
  @override
  String get restart => 'הפעלה מחדש של kinhin';
  @override
  String get restartTitle => 'להפעיל מחדש את kinhin?';
  @override
  String get restartMessage => 'עבודה שהאפליקציה עצמה מבצעת עדיין פעילה, למשל התקנה של כלי. היא תיעצר.';
  @override
  String get restartFailed => 'לא ניתן להפעיל מחדש את kinhin';
  @override
  String restartByHand({required Object reason}) => 'צאו מ-kinhin ופתחו אותו שוב. ${reason}';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$he extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'כלי שורת פקודה';
  @override
  String get subtitle => 'שימוש ב-`kinhin` במסוף.';
  @override
  String get subtitleMachine => 'שימוש ב-`kinhin` בחלון טרמינל.';
  @override
  String get installed => 'מותקן';
  @override
  String get otherCopy => 'מצביע על עותק אחר של kinhin';
  @override
  String get foreign => 'כבר מותקן kinhin אחר';
  @override
  String get notInstalled => 'לא מותקן';
  @override
  String foreignFrom({required Object path, required Object source}) =>
      '${path}‏ (${source}). ‏kinhin משאיר אותו כפי שהוא.';
  @override
  String foreignAt({required Object path}) => '${path}. ‏kinhin משאיר אותו כפי שהוא.';
  @override
  String linksInto({required Object folder}) => 'הפקודה תקושר אל ${folder}.';
  @override
  String get noFolder => 'אין תיקייה שניתן לכתוב אליה: ‎/opt/homebrew/bin, ‎/usr/local/bin או ‎~/.local/bin.';
  @override
  String get noFolderMachine => 'אין תיקייה שניתן לכתוב אליה: ‎/usr/local/bin או ‎~/.local/bin.';
  @override
  String get notBundled => 'זמין ב-kinhin.app המותקן.';
  @override
  String get notBundledMachine => 'זמין באפליקציה המותקנת.';
  @override
  String get needsMove => 'יש להעביר קודם את kinhin לתיקיית היישומים.';
  @override
  String get install => 'התקנת כלי שורת הפקודה';
  @override
  String get useThisCopy => 'להשתמש בעותק הזה';
  @override
  String get pathHint => 'אם מסוף לא מוצא את kinhin, יש להוסיף את ~/.local/bin ל-PATH.';
  @override
  String get pathHintMachine => 'אם הטרמינל לא מוצא את kinhin, יש להוסיף את ~/.local/bin ל-PATH.';
  @override
  String get failed => 'לא ניתן ליצור את הקישור';
}

// Path: settings.files
class _Translations$settings$files$he extends Translations$settings$files$en {
  _Translations$settings$files$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'קבצים';
  @override
  String get subtitle => 'כל מה שכאן נשמר ב-config.yaml — פתחו אותו להגדרות שאין להן פקד.';
  @override
  String get logs => 'יומנים';
  @override
  String get openConfig => 'פתיחת קובץ תצורה';
  @override
  String get openLogs => 'פתיחת תיקיית היומנים';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$he extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'טלמטריה';
  @override
  String get subtitle => 'שליחת מדדים ו-traces לאספן שלכם';
  @override
  String get send => 'שליחת טלמטריה';
  @override
  String on({required Object signals}) => 'הטלמטריה פועלת ומייצאת: ${signals}.';
  @override
  String get notRunning =>
      'הטלמטריה מופעלת ב-config.yaml אך אינה פועלת. ייתכן ש-OTEL_SDK_DISABLED מוגדר, או שהמייצאים לא הצליחו להתחיל; ראו ביומנים.';
  @override
  String get waiting => 'הטלמטריה מופעלת ב-config.yaml ותתחיל יחד עם הצי.';
  @override
  String get off => 'הטלמטריה כבויה.';
  @override
  String unreachable({required Object reason}) => 'לא ניתן לקרוא את מצב הטלמטריה של ה-daemon: ${reason}';
  @override
  String get exportedBy => 'מיוצא על ידי ה-daemon.';
  @override
  String get prometheusUrl => 'כתובת ה-URL של Prometheus';
  @override
  String get prometheusAddress => 'כתובת Prometheus';
  @override
  String get noProblems => 'לא דווחו בעיות ייצוא.';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'בעיית ייצוא ${when} (${count} עד כה): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      'בעיית הייצוא האחרונה ${when} (${count} עד כה): ${message}';
  @override
  String ago({required Object time}) => 'לפני ${time}';
  @override
  String get turnedOn => 'הטלמטריה הופעלה ב-config.yaml.';
  @override
  String get turnedOff => 'הטלמטריה כובתה ב-config.yaml.';
  @override
  String get addressSaved => 'כתובת Prometheus נשמרה ב-config.yaml.';
  @override
  String get addressRemoved => 'נקודת הקצה של Prometheus הוסרה מ-config.yaml.';
  @override
  String get hint =>
      'כתובת האספן, האותות ושאר ההגדרות נקבעים ב-config.yaml. את פרטי ההתחברות לאספן יש לשים במשתנה הסביבה OTEL_EXPORTER_OTLP_HEADERS, לעולם לא בקובץ.';
}

// Path: settings.alerts
class _Translations$settings$alerts$he extends Translations$settings$alerts$en {
  _Translations$settings$alerts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'התראות';
  @override
  String get subtitle => 'Webhooks לכשלים ולאירועי תיקון עצמי';
  @override
  String get send => 'שליחת התראות';
  @override
  String get allEvents => 'כל האירועים';
  @override
  String get test => 'בדיקה';
  @override
  String get none => 'אין עדיין webhooks. הוסיפו אחד כדי להתחיל לקבל התראות.';
  @override
  String get add => 'הוספת webhook…';
  @override
  String get turnedOn => 'ההתראות הופעלו ב-config.yaml.';
  @override
  String get turnedOff => 'ההתראות כובו ב-config.yaml.';
  @override
  String removed({required Object name}) => 'ה-webhook ${name} הוסר.';
  @override
  String saved({required Object name}) => 'ה-webhook ${name} נשמר.';
  @override
  String tested({required Object name}) => 'התראת בדיקה נשלחה אל ${name}.';
  @override
  String testFailed({required Object name, required Object reason}) => 'הבדיקה אל ${name} נכשלה — ${reason}';
  @override
  String get hintMac =>
      'כתובות ה-webhooks נשמרות ב-config.yaml ומוצגות כאן ללא הנתיב שלהן. הטוקנים נשמרים ב-Keychain, לעולם לא בקובץ.';
  @override
  String get hint =>
      'כתובות ה-webhooks נשמרות ב-config.yaml ומוצגות כאן ללא הנתיב שלהן. הטוקנים נשמרים במאגר פרטי ההתחברות של המערכת, לעולם לא בקובץ.';
}

// Path: settings.webhook
class _Translations$settings$webhook$he extends Translations$settings$webhook$en {
  _Translations$settings$webhook$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'הוספת webhook';
  @override
  String get editTitle => 'עריכת webhook';
  @override
  String get name => 'שם';
  @override
  String get format => 'תבנית';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => 'השאירו ריק כדי לשמור על ה-URL השמור';
  @override
  String get token => 'טוקן';
  @override
  String get tokenHintMac => 'טוקן bearer אופציונלי, נשמר ב-Keychain';
  @override
  String get tokenHint => 'טוקן bearer אופציונלי, נשמר מחוץ ל-config.yaml';
  @override
  String get minSeverity => 'חומרה מינימלית';
  @override
  String get defaultSeverity => 'ברירת מחדל';
  @override
  String get events => 'אירועים';
  @override
  String get allEvents => 'כל סוגי האירועים';
  @override
  String get noEvents => 'בחרו לפחות סוג אירוע אחד, או את כולם.';
  @override
  String tokenNotStored({required Object reason}) => 'ה-webhook נשמר, אבל לא ניתן היה לשמור את הטוקן — ${reason}';
}

// Path: settings.daemon
class _Translations$settings$daemon$he extends Translations$settings$daemon$en {
  _Translations$settings$daemon$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'מצב daemon';
  @override
  String get subtitleMac => 'הצי רץ ב-LaunchAgent ברקע שממשיך לפעול אחרי היציאה מ-kinhin.';
  @override
  String get subtitle => 'הצי רץ בשירות ברקע שממשיך לפעול אחרי היציאה מ-kinhin.';
  @override
  String get installed => 'מותקן';
  @override
  String get yes => 'כן';
  @override
  String get no => 'לא';
  @override
  String get running => 'פועל';
  @override
  String get serving => 'משרת את הצי';
  @override
  String get notServing => 'לא משרת';
  @override
  String get restart => 'הפעלה מחדש של הדמון';
  @override
  String get install => 'התקנת daemon…';
  @override
  String get uninstall => 'הסרת daemon…';
  @override
  String get restarting => 'מפעיל מחדש את הדמון…';
  @override
  String get installing => 'מתקין את ה-daemon…';
  @override
  String get uninstalling => 'מסיר את ה-daemon…';
  @override
  String get restartFailed => 'לא ניתן להפעיל מחדש את ה-daemon';
  @override
  String get installFailed => 'לא ניתן להתקין את ה-daemon';
  @override
  String get uninstallFailed => 'לא ניתן להסיר את התקנת ה-daemon';
  @override
  String get uninstallHint => 'הסרת ההתקנה עוצרת את הצי. kinhin יתקין את ה-daemon שוב בפתיחה הבאה.';
  @override
  String get confirmTitle => 'להסיר את ה-daemon?';
  @override
  String get confirmMessage =>
      'הצי ייעצר, המכונות הווירטואליות יימחקו ומשימות רצות יבוטלו. kinhin יתקין את ה-daemon שוב בפתיחה הבאה.';
  @override
  String get confirmMessageMachine =>
      'הצי ייעצר, המופעים יימחקו ומשימות רצות יבוטלו. kinhin יתקין את ה-daemon שוב בפתיחה הבאה.';
  @override
  String get confirm => 'הסר התקנה';
  @override
  String get binaryMissing =>
      'ה-LaunchAgent של ה-daemon מותקן אך הקובץ הבינארי שלו חסר — הריצו `kinhin daemon uninstall` כדי להסיר אותו';
  @override
  String get binaryMissingMachine =>
      'ה-daemon ברקע מותקן אך הקובץ הבינארי שלו חסר — הריצו `kinhin daemon uninstall` כדי להסיר אותו';
  @override
  String mismatch({required Object daemon, required Object app}) => 'הדמון ברקע מריץ את ${daemon}, והיישום הוא ${app}.';
  @override
  String olderBuild({required Object app}) => 'הדמון ברקע מריץ גרסה ישנה יותר מהיישום (${app}).';
  @override
  String get useThisCopy => 'להשתמש בעותק של היישום';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$he extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ארגז חול';
  @override
  String get users => 'משתמשי ארגז החול';
  @override
  String get ready => 'מותקן';
  @override
  String get notInstalled => 'לא מותקן';
  @override
  String get needsAttention => 'דורש טיפול';
  @override
  String get notChecked => 'לא נבדק';
  @override
  String get unknown => 'הגרסה הזו לא יכולה לבדוק את משתמשי ארגז החול, ולכן ייתכן שהם עדיין ב-Mac הזה.';
  @override
  String get missing => 'משתמשי ארגז החול אינם מותקנים. עד אז משימות strict בארגז חול נדחות.';
  @override
  String get broken => 'משתמשי ארגז החול אינם מוכנים. ייתכן שמשימות strict בארגז חול יידחו.';
  @override
  String get installWith => 'התקן את משתמשי ארגז החול והכלים שלהם בטרמינל (פקודה אחת):';
  @override
  String get repairWith => 'תקן אותם בטרמינל (פקודה אחת):';
  @override
  String get copyCommand => 'העתקת הפקודה';
  @override
  String get removal => 'את הפקודה שמסירה את משתמשי ארגז החול';
  @override
  String get removeWith =>
      'כדי להסיר את משתמשי ארגז החול ‏(_kinhinsb*) ואת ספריות הבית שלהם, הריצו את זה בטרמינל. הפקודה מבקשת את סיסמת מנהל המערכת שלכם, ואי אפשר לבטל אותה. משימות strict בארגז חול זקוקות למשתמשים האלה, ולא יפעלו עד שמריצים שוב את `kinhin sandbox setup`.';
}

// Path: settings.reset
class _Translations$settings$reset$he extends Translations$settings$reset$en {
  _Translations$settings$reset$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'איפוס';
  @override
  String get action => 'איפוס kinhin…';
  @override
  String get detail => 'מחיקת פרטי ההתחברות, ה-daemon או הכול. שלושה אישורים.';
  @override
  String get preparing => 'מכין את האיפוס…';
  @override
  String get failed => 'לא ניתן לאפס את kinhin';
  @override
  String get scopeTitle => 'איפוס kinhin';
  @override
  String get scopeMessage => 'בחרו מה למחוק. במסך הבא יופיע בדיוק מה יימחק — אי אפשר לבטל פעולה זו.';
  @override
  String get next => 'המשך';
  @override
  String planTitle({required Object scope}) => 'לאפס את kinhin — ${scope}?';
  @override
  String get planMessage => 'כל זה יימחק. אי אפשר לבטל פעולה זו.';
  @override
  String get wordTitle => 'הקלידו reset לאישור';
  @override
  String get wordMessage => 'kinhin ימחק לצמיתות את כל מה שמופיע למעלה. אין ביטול ושום דבר לא נשמר.';
  @override
  String wordHint({required Object word}) => 'הקלידו ${word}';
  @override
  String get erase => 'מחיקה';
  @override
  late final _Translations$settings$reset$sandboxToo$he sandboxToo = _Translations$settings$reset$sandboxToo$he._(
    _root,
  );
  @override
  String get sandboxByHand => 'רק מנהל מערכת יכול להסיר את משתמשי ארגז החול. אם הם נשארים, הריצו את זה בטרמינל:';
  @override
  late final _Translations$settings$reset$scopes$he scopes = _Translations$settings$reset$scopes$he._(_root);
  @override
  late final _Translations$settings$reset$summaries$he summaries = _Translations$settings$reset$summaries$he._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$he extends Translations$settings$feedback$en {
  _Translations$settings$feedback$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משוב';
  @override
  String get report => 'דיווח על בעיה';
  @override
  String get hint => 'פותח GitHub issue בדפדפן שלכם.';
  @override
  String get withSupport => 'משוב ותמיכה';
}

// Path: settings.support
class _Translations$settings$support$he extends Translations$settings$support$en {
  _Translations$settings$support$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'תמיכה ב-kinhin';
  @override
  String get subtitle => 'kinhin חינמי ונבנה על ידי מפתח אחד.';
  @override
  String get open => 'תמיכה ב-kinhin…';
  @override
  String get hint => 'פותח את אותו חלון כמו הכוכב שבסרגל הצד.';
  @override
  String get message => 'kinhin חינמי ונבנה על ידי מפתח אחד. תרומות ונותני חסות מחזיקים אותו בחיים.';
  @override
  String get gitHub => 'חסות חודשית או חד-פעמית, עם דרגות';
  @override
  String get payPal => 'תרומה חד-פעמית';
  @override
  String get coffee => 'חד-פעמי או ‎\$1 לחודש';
  @override
  String get wantLogo => 'רוצים את הלוגו שלכם כאן?';
  @override
  String get becomeSponsor => 'להיות נותן חסות';
}

// Path: setup.steps
class _Translations$setup$steps$he extends Translations$setup$steps$en {
  _Translations$setup$steps$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'חיבור הקוד שלכם';
  @override
  late final _Translations$setup$steps$machine$he machine = _Translations$setup$steps$machine$he._(_root);
  @override
  String get review => 'סקירה והפעלה';
}

// Path: setup.subtitles
class _Translations$setup$subtitles$he extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$he connect = _Translations$setup$subtitles$connect$he._(_root);
  @override
  String get machine => 'התקינו את מה שצריך כדי להריץ משימות. אפשר להוסיף עוד מאוחר יותר תחת סביבות.';
  @override
  String get review => 'בדקו את הסיכום ואז הפעילו. אפשר לשנות כל דבר מאוחר יותר תחת חשבונות וסביבות.';
}

// Path: setup.buttons
class _Translations$setup$buttons$he extends Translations$setup$buttons$en {
  _Translations$setup$buttons$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'דילוג לעת עתה';
  @override
  String get openConfig => 'פתיחת config.yaml';
  @override
  String get next => 'המשך';
  @override
  String get start => 'הפעלת הצי';
}

// Path: setup.blockers
class _Translations$setup$blockers$he extends Translations$setup$blockers$en {
  _Translations$setup$blockers$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) => 'חברו את ${forges} ובחרו מאגר קוד, פרויקט או קבוצה (שלב 1).';
  @override
  String get runtime =>
      'הגדירו משהו להרצת משימות (שלב 2): סביבת Linux (Docker או Apple container), או tart למשימות macOS.';
  @override
  String get runtimeDocker => 'הגדירו משהו להרצת משימות (שלב 2): Docker.';
  @override
  String label({required Object reasons}) => 'עדיין אי אפשר להמשיך: ${reasons}';
  @override
  String get none => 'מוכן להפעלה.';
}

// Path: setup.mac
class _Translations$setup$mac$he extends Translations$setup$mac$en {
  _Translations$setup$mac$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משימות macOS (אופציונלי)';
  @override
  String get subtitle =>
      'הריצו workflows של macOS במכונות וירטואליות חד-פעמיות המופעלות על ידי tart. דלגו על זה אם אתם צריכים רק משימות Linux.';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'אימג\' בסיס';
  @override
  String get prepare => 'הכנת אימג\'';
  @override
  String get rebuild => 'בניית האימג\' מחדש…';
  @override
  String get needsTart => 'דורש tart קודם';
  @override
  String imageReady({required Object image}) => '${image} מוכן ✓';
  @override
  String imageMissing({required Object image}) => '${image} עדיין לא הוכן — לוקח זמן, פעם אחת';
  @override
  String get imageBuilding => 'מכין את אימג\' ה-runner — זה לוקח זמן…';
  @override
  String cost({required Object gb, required Object time}) =>
      'הכנת אימג\' macOS מורידה ומאחסנת כ-‎${gb} GB ולוקחת בערך ${time}, פעם אחת. אפשר להפעיל את הצי בזמן שהיא רצה: היא נמשכת ברקע ומשימות macOS מתחילות כשהיא מסתיימת. סביבות Linux קטנות הרבה יותר.';
  @override
  String get imagesHint =>
      'אימג\'ים מוכנים נוספים, כמו אחד על בסיס Xcode או בסיס Linux. לכל אחד בסיס משלו והוא נבנה מחדש בנפרד. אימג\' בשם Linux מסיר אוטומטית את התווית `macos` של הצי.';
  @override
  String get servesLinux =>
      'tart משרת משימות Linux — אימג\' הבסיס שלו נבחר תחת משימות Linux למטה. הוסיפו אימג\' macOS תחת אימג\'ים נוספים כדי שלמשימות macOS עדיין יהיה מקום לרוץ.';
  @override
  String get costTime => '20 עד 60 דקות';
  @override
  String get rebuildTitle => 'לבנות מחדש את אימג\' ה-runner?';
  @override
  String get rebuildMessage =>
      'פעולה זו מחליפה את האימג\' הקיים באפייה חדשה מאימג\' הבסיס שנבחר ולוקחת זמן. VM שרצים ממשיכים לעבוד; חדשים משתמשים באימג\' שנבנה מחדש.';
  @override
  String get rebuildConfirm => 'בנייה מחדש';
}

// Path: setup.linux
class _Translations$setup$linux$he extends Translations$setup$linux$en {
  _Translations$setup$linux$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משימות Linux (אופציונלי)';
  @override
  late final _Translations$setup$linux$subtitle$he subtitle = _Translations$setup$linux$subtitle$he._(_root);
  @override
  String get setUp => 'הגדרת משימות Linux…';
  @override
  String get none => 'אין סביבת Linux פעילה.';
  @override
  String get appleContainer => 'Apple container';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (VM של Linux)';
  @override
  String get buildImage => 'בניית אימג\'…';
  @override
  String get macosLabel =>
      'תוויות הצי שלכם כוללות “macos”, ולכן משימות macOS היו נשלחות ל-VM הזה של Linux. ב-config.yaml, הסירו את “macos” מ-labels (הוסיפו “linux” אם המשימות מבקשות זאת).';
  @override
  String get tartImage => 'אימג\' הבסיס נשמר. בנו מחדש את האימג\' כדי שייכנס לתוקף.';
  @override
  late final _Translations$setup$linux$switchedOn$he switchedOn = _Translations$setup$linux$switchedOn$he._(_root);
  @override
  String get chooseTitle => 'בחירת סביבת Linux';
  @override
  String get chooseHint => 'בחרו איך ה-Mac הזה מריץ משימות Linux. אפשר לשנות זאת מאוחר יותר תחת סביבות.';
  @override
  late final _Translations$setup$linux$summaries$he summaries = _Translations$setup$linux$summaries$he._(_root);
  @override
  late final _Translations$setup$linux$needs$he needs = _Translations$setup$linux$needs$he._(_root);
  @override
  String get use => 'שימוש';
  @override
  String get installAndUse => 'התקנה ושימוש';
  @override
  String get startAndUse => 'הפעלת השירות ושימוש';
  @override
  String get unavailable => 'דורש tart קודם';
}

// Path: setup.tools
class _Translations$setup$tools$he extends Translations$setup$tools$en {
  _Translations$setup$tools$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'מותקן ✓';
  @override
  String get missing => 'לא מותקן';
  @override
  String missingBecause({required Object reason}) => 'לא מותקן — ${reason}';
  @override
  String get stopped => 'מותקן, אך השירות שלו לא פועל';
  @override
  String stoppedBecause({required Object reason}) => 'מותקן, אבל לא עובד — ${reason}';
  @override
  String unsupported({required Object reason}) => 'לא נתמך — ${reason}';
  @override
  String get install => 'התקנה…';
  @override
  String get startService => 'הפעלת השירות';
}

// Path: setup.install
class _Translations$setup$install$he extends Translations$setup$install$en {
  _Translations$setup$install$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => 'להתקין את ${tool}?';
  @override
  String get hint =>
      'kinhin יריץ זאת עם Homebrew. זה עשוי לקחת כמה דקות, וחלק מהמתקינים מבקשים את הסיסמה שלכם או דורשים הפעלה ראשונה לאחר מכן.';
  @override
  String get confirm => 'התקנה';
  @override
  String get copy => 'העתקת הפקודה';
  @override
  String get copied => 'הועתק';
  @override
  String download({required Object tool}) => 'הורדת ${tool}';
  @override
  String get failed => 'לא ניתן להתחיל את ההתקנה';
  @override
  String get brewTitle => 'Homebrew לא מותקן';
  @override
  String brewHint({required Object tool}) =>
      'kinhin מתקין את ${tool} באמצעות Homebrew. התקינו קודם את Homebrew, או הורידו את ${tool} בעצמכם.';
  @override
  String get getBrew => 'קבלת Homebrew';
}

// Path: setup.review
class _Translations$setup$review$he extends Translations$setup$review$en {
  _Translations$setup$review$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'סקירה';
  @override
  String get serving => 'משרת:';
  @override
  String get servingNothing => 'משרת:  — עדיין לא נבחר';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}, חשבון ${name}';
  @override
  String runsOn({required Object runtimes}) => 'רץ על:  ${runtimes}';
  @override
  String image({required Object gb}) =>
      'אימג\':  עדיין בהכנה (כ-‎${gb} GB). ההכנה נמשכת ברקע; משימות macOS יתחילו כשתסתיים.';
  @override
  String capacity({required Object shares}) => 'קיבולת:  ${shares}';
  @override
  String get needed => 'עדיין נדרש:';
  @override
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'הפעל את הצי אוטומטית בהתחברות';
  @override
  late final _Translations$setup$review$labels$he labels = _Translations$setup$review$labels$he._(_root);
  @override
  String get nothingChosen => 'עדיין לא נבחר';
  @override
  String imageShort({required Object gb}) => 'עדיין בהכנה (כ-‎${gb} GB)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}, חשבון ${name}';
}

// Path: setup.runsOn
class _Translations$setup$runsOn$he extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'משימות macOS‏ (tart)';
  @override
  String both({required Object linux}) => 'משימות macOS‏ (tart) ומשימות Linux‏ (${linux})';
  @override
  String linux({required Object linux}) => 'משימות Linux בלבד (${linux}) — משימות macOS דורשות tart, שאינו מוגדר';
  @override
  String linuxHost({required Object linux}) => 'משימות Linux (${linux})';
  @override
  String get nothing => 'עדיין כלום';
}

// Path: setup.tune
class _Translations$setup$tune$he extends Translations$setup$tune$en {
  _Translations$setup$tune$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'כוונון (אופציונלי)';
  @override
  String get subtitle => 'חלקו את הקיבולת וראו איך toolchains עובדים.';
  @override
  late final _Translations$setup$tune$single$he single = _Translations$setup$tune$single$he._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      'החלקים מסתכמים תמיד ב-100%. ${runtime} מקבל את מה שהאחרים משאירים: ${percent}%.';
  @override
  String share({required Object runtime}) => '${runtime}, חלק ב-%';
  @override
  String get toolchains => 'Toolchains';
  @override
  String get intro =>
      'כל מאגר צריך toolchains משלו, ושום דבר לא נבחר באפליקציה הזו. הגדירו אותם ב-.kinhin/config.yml של המאגר (או ב-.kinhin.yml הישן; מופעל על ידי ערך projects: עם repo_file: true ב-config.yaml), או רשמו אותם ישירות תחת projects[].toolchains ב-config.yaml.';
  @override
  String get repoTitle => 'במאגר: .kinhin/config.yml';
  @override
  String get repoNote => 'בצעו commit לזה בתור .kinhin/config.yml במאגר, ואז הפעילו אותו ב-config.yaml עם הקטע השני.';
  @override
  String get honorTitle => 'ב-config.yaml: כיבוד קובץ המאגר';
  @override
  late final _Translations$setup$tune$honorNote$he honorNote = _Translations$setup$tune$honorNote$he._(_root);
  @override
  String get directTitle => 'ב-config.yaml: toolchains שהוגדרו ישירות';
  @override
  String get directNote => 'לא נדרש קובץ במאגר. הגרסאות האלה חלות על כל מאגר תואם.';
  @override
  String get none =>
      'מאגרים ללא אף אחד מהם מקבלים את אימג\' הבסיס הפשוט, בלי toolchains אפויים. המשימות שלהם עדיין יכולות להריץ `kinhin-toolchain install` בכל משימה.';
  @override
  String get docs => 'קראו את התיעוד: toolchains לכל פרויקט';
}

// Path: system.failure
class _Translations$system$failure$he extends Translations$system$failure$en {
  _Translations$system$failure$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin נתקל בבעיה';
  @override
  String message({required Object reason}) =>
      'kinhin קרס באופן בלתי צפוי:\n\n${reason}\n\nיומנים: ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$he extends Translations$tasks$empty$en {
  _Translations$tasks$empty$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'אין עדיין משימות';
  @override
  String get text =>
      'תזמנו סקריפט או פקודה. כל הרצה מקבלת VM חדש או ארגז חול עם תיקייה משלה, שנמחקת לאחריה, למעט התוצרים ששומרים.';
  @override
  String get textMachine =>
      'תזמנו סקריפט או פקודה. כל הרצה מקבלת קונטיינר חדש או ארגז חול עם תיקייה משלה, שנמחקת לאחריה, למעט התוצרים ששומרים.';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$he extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'גלריה…';
  @override
  String get back => '‹ משימות';
  @override
  String get title => 'גלריית המשימות';
  @override
  String get subtitle =>
      'משימות מוכנות. התאימו אחת, ואז הוסיפו אותה להגדרה שלכם. אפשר להוסיף את אותה משימה שוב בשם חדש.';
  @override
  String get customize => 'התאמה אישית…';
  @override
  String from({required Object name}) => 'מהגלריה · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$he dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$he._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$he staleBranches =
      _Translations$tasks$gallery$staleBranches$he._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$he outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$he._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$he endpointUptime =
      _Translations$tasks$gallery$endpointUptime$he._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$he certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$he._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$he apiReport = _Translations$tasks$gallery$apiReport$he._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$he repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$he._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$he aiReview = _Translations$tasks$gallery$aiReview$he._(_root);
  @override
  late final _Translations$tasks$gallery$fields$he fields = _Translations$tasks$gallery$fields$he._(_root);
  @override
  late final _Translations$tasks$gallery$levels$he levels = _Translations$tasks$gallery$levels$he._(_root);
  @override
  late final _Translations$tasks$gallery$problems$he problems = _Translations$tasks$gallery$problems$he._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$he extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => 'הריצה הבאה';
  @override
  String get lastDay => '24 השעות האחרונות';
  @override
  String succeeded({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} הצליחו',
    one: '${n} הצליחה',
    other: '${n} הצליחו',
    two: '${n} הצליחו',
  );
  @override
  String failedMissed({required Object failed, required Object missed}) => '${failed} נכשלו · ${missed} הוחמצו';
  @override
  String get runningNow => 'פועל עכשיו';
  @override
  String tasks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} משימות',
    one: '${n} משימה',
    other: '${n} משימות',
    two: '${n} משימות',
  );
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      '${sandboxed} בארגז חול · ${vm} ב-VM‏ · ${unisolated} ללא בידוד';
  @override
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      '${sandboxed} בארגז חול · ${unisolated} ללא בידוד';
  @override
  String docker({required Object n}) => '${n} ב-Docker‏';
  @override
  String waiting({required Object n}) => '${n} בהמתנה';
}

// Path: tasks.list
class _Translations$tasks$list$he extends Translations$tasks$list$en {
  _Translations$tasks$list$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'כל המשימות';
  @override
  String get subtitle => 'משימות CI נשארות ב-Fleet. אלו ריצות ש-kinhin מפעיל בעצמו.';
  @override
  String get task => 'משימה';
  @override
  String get isolation => 'בידוד';
  @override
  String get nextRun => 'הריצה הבאה';
  @override
  String get lastRun => 'הריצה האחרונה';
  @override
  String get on => 'מופעל';
  @override
  String get disabled => 'מושבתת';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · הבאה ${next} · אחרונה ${last}';
  @override
  String schedule({required Object name}) => 'תזמון ${name}';
  @override
  String unisolated({required Object name}) => '${name} אינה מבודדת: היא רצה כהמשתמש שלך ללא ארגז חול.';
  @override
  String cannotRunMac({required Object name}) =>
      'לא ניתן להריץ את ${name}: ב-Mac,‏ isolation strict אינו מאפשר Docker. הגדירו את runtime ל-tart, ל-container או ל-sandboxed, או את isolation ל-shared, בקובץ config.yaml.';
  @override
  String cannotRun({required Object name}) =>
      '${name} לא יכולה לרוץ במחשב הזה עם הבידוד והסביבה שלה. שנו אותם ב-config.yaml.';
}

// Path: tasks.running
class _Translations$tasks$running$he extends Translations$tasks$running$en {
  _Translations$tasks$running$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => 'רצה · התחילה ${time}';
  @override
  String retries({required Object used, required Object all}) => 'נוצלו ${used} מתוך ${all} ניסיונות חוזרים';
  @override
  String get note => 'הפלט מציג את 500 השורות האחרונות. היומן המלא נשמר בסיום הריצה.';
  @override
  String waiting({required Object time}) => 'ממתינה למקום פנוי · מאז ${time}';
  @override
  String slot({required Object reason}) => 'הריצה תתחיל מעצמה ברגע שיתפנה מקום: ${reason}';
}

// Path: tasks.places
class _Translations$tasks$places$he extends Translations$tasks$places$en {
  _Translations$tasks$places$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'ארגז חול';
  @override
  String get sandboxUser => 'משתמש נפרד';
  @override
  String get sandboxYou => 'ארגז חול (אתה)';
  @override
  String get unisolated => 'לא מבודד';
  @override
  String get unavailable => 'לא ניתן להריץ';
}

// Path: tasks.states
class _Translations$tasks$states$he extends Translations$tasks$states$en {
  _Translations$tasks$states$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => 'טרם רצה';
  @override
  String get running => 'פועל';
  @override
  String get succeeded => 'הצליחה';
  @override
  String get failed => 'נכשל';
  @override
  String get timedOut => 'פסק הזמן';
  @override
  String get cancelled => 'בוטלה';
  @override
  String get skipped => 'דולג';
  @override
  String get missed => 'הוחמצה';
  @override
  String get waiting => 'ממתינה';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$he extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'תזמון';
  @override
  String get manual => 'ידני';
  @override
  String get catchUp => 'הוחמצה → הרצה אחת';
  @override
  String get check => 'בדיקה';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$he extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => 'הסתיים עם קוד ${code}';
  @override
  String timedOut({required Object limit}) => 'חריגה ממגבלת הזמן ${limit} והתהליך הופסק';
  @override
  String get interrupted => 'הופסק: התהליך שהריץ אותו הסתיים';
  @override
  String get overlapped => 'דולג: הפעלה קודמת עדיין נמשכת (concurrency: forbid)';
  @override
  String get queueFull => 'דולג: תור ההפעלות הממתינות מלא';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
        n,
        many: 'הוחמצו ${n} הפעלות מתוזמנות מאז ${time} בזמן ש-kinhin לא היה פעיל',
        one: 'הוחמצה ${n} הפעלה מתוזמנת מאז ${time} בזמן ש-kinhin לא היה פעיל',
        other: 'הוחמצו ${n} הפעלות מתוזמנות מאז ${time} בזמן ש-kinhin לא היה פעיל',
        two: 'הוחמצו ${n} הפעלות מתוזמנות מאז ${time} בזמן ש-kinhin לא היה פעיל',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$he extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => 'הרצה ידנית';
  @override
  String every({required Object time}) => 'כל ${time}';
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => 'כל שעה';
  @override
  String daily({required Object time}) => 'כל יום בשעה ${time}';
  @override
  String weekdays({required Object time}) => 'בימים שני עד שישי בשעה ${time}';
  @override
  String monthly({required Object time}) => 'בראשון לחודש בשעה ${time}';
  @override
  late final _Translations$tasks$schedule$days$he days = _Translations$tasks$schedule$days$he._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$he extends Translations$tasks$time$en {
  _Translations$tasks$time$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get now => 'עכשיו';
  @override
  String inMinutes({required Object n}) => 'בעוד ${n} דק׳';
  @override
  String inHours({required Object n}) => 'בעוד ${n} שע׳';
  @override
  String inDays({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'בעוד יום ${n}',
    two: 'בעוד ${n} ימים',
    many: 'בעוד ${n} ימים',
    other: 'בעוד ${n} ימים',
  );
  @override
  String today({required Object time}) => 'היום ${time}';
  @override
  String yesterday({required Object time}) => 'אתמול ${time}';
  @override
  String dayAt({required Object day, required Object time}) => '${day} ${time}';
  @override
  String seconds({required Object s}) => '${s} שנ׳';
  @override
  String minutes({required Object m}) => '${m} דק׳';
  @override
  String minutesSeconds({required Object m, required Object s}) => '${m} דק׳ ${s} שנ׳';
  @override
  String hours({required Object h}) => '${h} שע׳';
  @override
  String hoursMinutes({required Object h, required Object m}) => '${h} שע׳ ${m} דק׳';
}

// Path: tasks.bytes
class _Translations$tasks$bytes$he extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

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
class _Translations$tasks$overlap$he extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'דילוג על הריצה החדשה';
  @override
  String get queue => 'הכנסת הריצה החדשה לתור';
  @override
  String get both => 'הרצת שניהם';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$he extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'דילוג עליה';
  @override
  String get runOnce => 'הרצה פעם אחת בהתעוררות';
}

// Path: tasks.check
class _Translations$tasks$check$he extends Translations$tasks$check$en {
  _Translations$tasks$check$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'בדיקה';
  @override
  String get subtitle =>
      'מריץ את המשימה פעם אחת על ה-runner שלה ומפרט את הכלים שנמצאו. זו ריצה אמיתית, ללא ניסיונות חוזרים.';
  @override
  String get button => 'בדיקה';
  @override
  String get running => 'בודק על ה-runner…';
  @override
  String silent({required Object reason}) => 'ה-daemon אינו מדווח מה מצב הבדיקה, וייתכן שהיא עדיין נמשכת: ${reason}';
  @override
  String get cancel => 'ביטול הבדיקה';
  @override
  late final _Translations$tasks$check$close$he close = _Translations$tasks$check$close$he._(_root);
  @override
  String checked({required Object time}) => 'נבדק ${time}';
  @override
  String get never =>
      'טרם נבדק. בדיקה מפעילה פעם אחת את ה-VM, הקונטיינר או ארגז החול של המשימה ומריצה את הפקודה כפי שנכתבה.';
  @override
  String get neverMachine =>
      'טרם נבדק. בדיקה מפעילה פעם אחת את הקונטיינר או ארגז החול של המשימה ומריצה את הפקודה כפי שנכתבה.';
  @override
  String get needsNewer => 'בדיקת משימה דורשת daemon חדש יותר.';
  @override
  String failed({required Object reason}) => 'הבדיקה לא עבדה: ${reason}';
  @override
  String get found => 'נמצא';
  @override
  String foundVersion({required Object version}) => 'נמצא · ${version}';
  @override
  String get missing => 'חסר';
  @override
  String get unknown => 'לא ידוע';
  @override
  late final _Translations$tasks$check$summary$he summary = _Translations$tasks$check$summary$he._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$he extends Translations$tasks$history$en {
  _Translations$tasks$history$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'היסטוריית ריצות';
  @override
  String get subtitle => '50 הריצות האחרונות, עם היומנים והארטיפקטים שלהן.';
  @override
  String get none => 'אין עדיין ריצות.';
  @override
  String get started => 'התחלה';
  @override
  String get trigger => 'גורם מפעיל';
  @override
  String get duration => 'משך';
  @override
  String get exit => 'יציאה';
  @override
  String get result => 'תוצאה';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => 'קוד יציאה ${code}';
  @override
  String get timeout => 'פסק זמן';
}

// Path: tasks.log
class _Translations$tasks$log$he extends Translations$tasks$log$en {
  _Translations$tasks$log$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'יומן';
  @override
  String get live => 'חי';
  @override
  String get finished => 'הסתיים';
  @override
  String get none => 'אין פלט.';
  @override
  String get newest => 'הפלט מציג את 500 השורות החדשות ביותר.';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$he extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ארטיפקטים';
  @override
  String get subtitle => 'הועתקו לפני שתיקיית הריצה נמחקה.';
}

// Path: tasks.settings
class _Translations$tasks$settings$he extends Translations$tasks$settings$en {
  _Translations$tasks$settings$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הגדרות';
  @override
  String get subtitle => 'השינויים חלים מהריצה הבאה.';
  @override
  String get schedule => 'תזמון';
  @override
  String get command => 'פקודה';
  @override
  String get isolation => 'בידוד';
  @override
  String get overlap => 'כאשר ריצות חופפות';
  @override
  String get missed => 'כאשר מפספסים ריצה';
  @override
  String get timeout => 'פסק זמן';
  @override
  String get network => 'רשת';
  @override
  String get noNetwork => 'אין רשת';
  @override
  String get artifacts => 'שמירת ארטיפקטים';
  @override
  String get environment => 'סביבה';
  @override
  String secret({required Object name}) => 'סוד ${name}';
  @override
  String get alsoEnv => 'גם כמשתנה סביבה';
  @override
  String get stored => 'שמור';
  @override
  String get missing => 'חסר';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => 'משהו כאן נראה כמו פרטי התחברות, ולכן ה-daemon מסתיר אותו.';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$he extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM חדש של Tart לכל הרצה, שנמחק לאחריה';
  @override
  String get container => 'קונטיינר Apple חדש לכל הרצה, שנמחק לאחריה';
  @override
  String get docker => 'קונטיינר Docker חדש לכל הרצה, שנמחק לאחריה · חולק את הליבה שלו';
  @override
  String sandboxUser({required Object profile}) => 'פרופיל: ${profile} · רצה בשם משתמש נפרד של ארגז החול';
  @override
  String sandboxYou({required Object profile}) =>
      'פרופיל: ${profile} · רצה בשמך, ולכן יכולה לקרוא את התהליכים האחרים שלך';
}

// Path: tasks.failures
class _Translations$tasks$failures$he extends Translations$tasks$failures$en {
  _Translations$tasks$failures$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => 'לא ניתן להריץ את ${name}';
  @override
  String get cancel => 'לא ניתן לבטל את הריצה';
  @override
  String enabled({required Object name}) => 'לא ניתן לשנות את ${name}';
  @override
  String get command => 'לא ניתן להריץ את הפקודה';
}

// Path: tasks.form
class _Translations$tasks$form$he extends Translations$tasks$form$en {
  _Translations$tasks$form$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'משימה חדשה';
  @override
  String editTitle({required Object name}) => 'עריכת ${name}';
  @override
  String get add => 'הוספת משימה';
  @override
  late final _Translations$tasks$form$source$he source = _Translations$tasks$form$source$he._(_root);
  @override
  String get task => 'משימה';
  @override
  String get masked => 'מה שנראה כמו פרטי התחברות מוסתר כאן בתור [REDACTED]. מה שתשאירו כפי שהוא ישמור על ערכו.';
  @override
  String cannotRunHere({required Object reason}) => 'אפשר לשמור אותה, אבל לא להריץ אותה במחשב הזה: ${reason}';
  @override
  String get name => 'שם';
  @override
  String get command => 'פקודה או סקריפט';
  @override
  String get schedule => 'תזמון';
  @override
  String get everyInterval => 'כל…';
  @override
  String get cronExpression => 'ביטוי Cron';
  @override
  String get byHand => 'ידנית';
  @override
  String get timeZone => 'אזור זמן';
  @override
  String get interval => 'מרווח (לדוגמה 30m או 6h)';
  @override
  String next({required Object times}) => 'הבא: ${times}';
  @override
  String get overlap => 'אם הריצה הקודמת עדיין רצה';
  @override
  String get overlapSkip => 'דילוג';
  @override
  String get overlapQueue => 'תור';
  @override
  String get overlapAllow => 'לאפשר חפיפה';
  @override
  String get missedMac => 'אם ה-Mac היה במצב שינה באותו זמן';
  @override
  String get missed => 'אם המחשב הזה היה במצב שינה באותו זמן';
  @override
  String get timeout => 'פסק זמן (דק׳)';
  @override
  String get retries => 'ניסיונות חוזרים';
  @override
  String get isolation => 'בידוד';
  @override
  String get modeNone => 'ללא';
  @override
  String get noneWarning =>
      '„ללא” רץ כמשתמש שלך עם גישה מלאה. בחרו VM או ארגז חול, אלא אם המשימה צריכה את צרור המפתחות או הקבצים שלכם.';
  @override
  String get noneWarningOther =>
      '״ללא״ רץ כמשתמש שלכם עם גישה מלאה. בחרו בידוד אחר, אלא אם המשימה צריכה את הקבצים שלכם.';
  @override
  String get consent => 'אני מבין שמשימה זו אינה מבודדת';
  @override
  String get runtime => 'סביבת הרצה';
  @override
  String get tart => 'VM של Tart';
  @override
  String get container => 'קונטיינר';
  @override
  String get image => 'אימג\' (אופציונלי)';
  @override
  String get vmHelp =>
      'VM חדש של Tart או קונטיינר Apple בכל ריצה, שנמחקים לאחר מכן. האימג\' חייב להיות כזה שנבנה עם `kinhin image prepare`, וכבר להכיל את הכלים שהבדיקה מפרטת.';
  @override
  String get dockerHelp =>
      'קונטיינר Docker חדש ונעול בכל ריצה, שנמחק לאחר מכן. הוא חלש יותר מ-VM: הוא חולק ליבת Linux אחת עם הקונטיינרים האחרים שלכם. Docker חייב לפעול, והאימג\' צריך להכיל bash ואת הכלים שהבדיקה מפרטת. השאירו את האימג\' ריק כדי להשתמש בזה של ה-runners של Docker.';
  @override
  String get dockerHelpMachine =>
      'קונטיינר Docker חדש ונעול בכל ריצה, שנמחק לאחר מכן. הוא חולק ליבת Linux אחת עם הקונטיינרים האחרים שלכם. Docker חייב לפעול, והאימג\' צריך להכיל bash ואת הכלים שהבדיקה מפרטת. השאירו את האימג\' ריק כדי להשתמש בזה של ה-runners של Docker.';
  @override
  String get profile => 'פרופיל';
  @override
  String get generic => 'כללי';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'מארחי רשת (אופציונלי)';
  @override
  String get inspect => 'בדיקת HTTPS';
  @override
  String get inspectHelp =>
      'ארגז החול מפענח HTTPS אל המארחים האלה ודוחה בקשה שמיועדת לאתר אחר. תוכניות שמקבעות אישורים מפסיקות לעבוד.';
  @override
  String get inspectNeedsHost => 'בדיקת HTTPS צריכה מארח רשת.';
  @override
  String get sandboxUserHelp =>
      'רצה בשם משתמש נפרד של ארגז החול, לא בשמך, ולכן אינה יכולה לקרוא את התהליכים שלך. אין iOS Simulator ואין חתימה עם צרור המפתחות של ההתחברות, ואין רשת אלא אם config.yaml מפרט מארחים. כדי להריץ אותה בשמך, הגדר `isolation: shared` ב-config.yaml.';
  @override
  String get sandboxYouHelp =>
      'רצה בארגז החול בשמכם, ולכן יכולה לקרוא את התהליכים האחרים שלכם. אין לה רשת אלא אם מפרטים כאן מארחים.';
  @override
  String get environment => 'סביבה';
  @override
  String get environmentHelp => 'משתנים רגילים. הערכים נשמרים כטקסט ב-config.yaml.';
  @override
  String get value => 'ערך';
  @override
  String get addVariable => 'הוספת משתנה';
  @override
  String get removeVariable => 'הסרת משתנה';
  @override
  String get secrets => 'סודות';
  @override
  String get secretsHelp => 'הערכים נשמרים ב-Keychain, לעולם לא בקובץ.';
  @override
  String get secretsHelpOther => 'ה-daemon שומר את הערכים בקובץ סודות משלו, לעולם לא ב-config.yaml.';
  @override
  String get item => 'פריט Keychain';
  @override
  String get itemOther => 'שם הסוד';
  @override
  String get pasteValue => 'הדבקת ערך';
  @override
  String get addSecret => 'הוספת סוד';
  @override
  String get removeSecret => 'הסרת סוד';
  @override
  String get secretEnv => 'להגדיר גם כמשתנה סביבה';
  @override
  String get secretEnvDocker => 'משימת Docker מקבלת את הסודות שלה כקבצים בלבד. כדי להשתמש ב-Env, בחרו VM או ארגז חול.';
  @override
  String get secretEnvNone =>
      'Env דורש בידוד VM או ארגז חול (isolation strict). תחת ״ללא״, עבודה אחרת של המשתמש שלכם יכולה לקרוא את משתני הסביבה.';
  @override
  String get secretEnvOther =>
      'רק isolation strict יכול להגדיר סודות גם כמשתני סביבה. אחרת, עבודה אחרת של המשתמש שלכם עלולה לקרוא אותם.';
  @override
  String get checkSubtitle => 'מריץ את המשימה פעם אחת על ה-runner שלה, עם בדיקה לכל כלי שהיא צריכה.';
  @override
  String get checkNever => 'טרם נבדק. בדיקה היא ריצה אמיתית, ולכן עשויה להיות לה השפעה לוואי.';
  @override
  late final _Translations$tasks$form$problems$he problems = _Translations$tasks$form$problems$he._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$he extends Translations$tasks$command$en {
  _Translations$tasks$command$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הרצת פקודה';
  @override
  String get subtitle => 'רצה פעם אחת בארגז חול: בתיקייה ריקה, בלי רשת ובלי גישה לקבצים שלך. שום דבר לא מתוזמן.';
  @override
  String get command => 'פקודה';
  @override
  String get timeout => 'פסק זמן';
  @override
  String get run => 'הרצה';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$he extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'איך toolchains עובדים';
  @override
  String get subtitle => 'שום דבר לא נבחר באפליקציה הזו — מאגרי הקוד מתארים מה הם צריכים.';
  @override
  String get collapse => 'כיווץ';
  @override
  String get expand => 'הרחבה';
  @override
  String get intro =>
      'כל מאגר צריך toolchains משלו, ושום דבר לא נבחר באפליקציה הזו. הגדירו אותם ב-.kinhin/config.yml של המאגר (או ב-.kinhin.yml הישן; מופעל על ידי ערך projects: עם repo_file: true ב-config.yaml), או רשמו אותם ישירות תחת projects[].toolchains ב-config.yaml.';
  @override
  String get neither =>
      'מאגרים ללא אף אחד מהם מקבלים את אימג\' הבסיס הפשוט, בלי toolchains אפויים. המשימות שלהם עדיין יכולות להריץ `kinhin-toolchain install` בכל משימה.';
  @override
  String get docs => 'קראו את התיעוד: toolchains לכל פרויקט';
  @override
  late final _Translations$toolchains$guide$repoFile$he repoFile = _Translations$toolchains$guide$repoFile$he._(_root);
  @override
  late final _Translations$toolchains$guide$honor$he honor = _Translations$toolchains$guide$honor$he._(_root);
  @override
  late final _Translations$toolchains$guide$direct$he direct = _Translations$toolchains$guide$direct$he._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$he extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'מאגרים';
  @override
  String derived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'מאגר קוד ${n} משתמש באימג\'ים נגזרים',
    two: '${n} מאגרי קוד משתמשים באימג\'ים נגזרים',
    many: '${n} מאגרי קוד משתמשים באימג\'ים נגזרים',
    other: '${n} מאגרי קוד משתמשים באימג\'ים נגזרים',
  );
  @override
  String get unreadable => 'לא ניתן היה לקרוא את config.yaml; ראו את ההודעה למעלה.';
  @override
  String get others => 'מאגרי קוד אחרים';
  @override
  String tools({required Object names}) => 'כלים ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'Stacks ${names}';
  @override
  String baseImage({required Object name}) => 'אימג\' בסיס: ${name}';
  @override
  String derivedImage({required Object name}) => 'אימג\' נגזר: ${name}';
  @override
  late final _Translations$toolchains$repos$source$he source = _Translations$toolchains$repos$source$he._(_root);
  @override
  late final _Translations$toolchains$repos$detail$he detail = _Translations$toolchains$repos$detail$he._(_root);
  @override
  String get noProjectImages =>
      'אף משימה כאן לא רצה במכונה וירטואלית של Tart, ולכן לא נבנים אימג\'ים למאגרי קוד בודדים. המשימות שלהם משתמשות באימג\' הבסיס.';
}

// Path: toolchains.images
class _Translations$toolchains$images$he extends Translations$toolchains$images$en {
  _Translations$toolchains$images$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '‎${n} GB';
  @override
  String lastUsed({required Object when}) => 'שימוש אחרון ${when}';
  @override
  String get justNow => 'ממש עכשיו';
  @override
  String minutesAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'לפני דקה ${n}',
    two: 'לפני ${n} דקות',
    many: 'לפני ${n} דקות',
    other: 'לפני ${n} דקות',
  );
  @override
  String hoursAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'לפני שעה ${n}',
    two: 'לפני ${n} שעות',
    many: 'לפני ${n} שעות',
    other: 'לפני ${n} שעות',
  );
  @override
  String daysAgo({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'לפני יום ${n}',
    two: 'לפני ${n} ימים',
    many: 'לפני ${n} ימים',
    other: 'לפני ${n} ימים',
  );
  @override
  String get repoFileTitle => 'אימג\'ים מקבצי .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'אימג\'ים נגזרים שאף רשימת toolchains קבועה לא מסבירה. הגרסאות שלהם הגיעו מקבצי המאגר בזמן המשימה.';
  @override
  String get building => 'בבנייה';
  @override
  String get missing => 'נבנה לפני המשימה הראשונה שצריכה אותו';
  @override
  String failed({required Object reason}) => 'הבנייה נכשלה: ${reason}';
  @override
  String unclear({required Object reason}) => 'לא ידוע: ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$he extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'סריקת מאגרי קוד';
  @override
  String get subtitle => 'מה כל מאגר קוד צריך, והאם התצורה שלו כבר מצהירה על כך.';
  @override
  String get start => 'סריקת מאגרי קוד';
  @override
  String get again => 'סריקה חוזרת';
  @override
  String get failed => 'לא ניתן לסרוק את מאגרי הקוד';
  @override
  String get never => 'עדיין לא נסרקו.';
  @override
  String get running => 'קורא את מאגרי הקוד ש-config.yaml בוחר…';
  @override
  String get filter => 'סינון מאגרי קוד';
  @override
  String get noneSelected => 'config.yaml לא בוחר אף מאגר קוד.';
  @override
  String get noneMatch => 'אין מאגר קוד שתואם לסינון.';
  @override
  String repos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'מאגר קוד ${n}',
    two: '${n} מאגרי קוד',
    many: '${n} מאגרי קוד',
    other: '${n} מאגרי קוד',
  );
  @override
  String owners({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    one: 'בעלים ${n}',
    two: '${n} בעלים',
    many: '${n} בעלים',
    other: '${n} בעלים',
  );
  @override
  String withRepoFile({required Object n}) => '${n} עם .kinhin/config.yml';
  @override
  String withRecommendations({required Object n}) => '${n} עם המלצות';
  @override
  String coveredCount({required Object n}) => '${n} מכוסים';
  @override
  String missingCount({required Object n}) => '${n} חסרים';
  @override
  String notInspectedCount({required Object n}) => '${n} לא נסרקו';
  @override
  String get covered => 'מכוסה';
  @override
  String get missing => 'חסר';
  @override
  String get noRecommendations => 'אין המלצות';
  @override
  String get notInspected => 'לא נסרק';
  @override
  String get nothingFound => 'לא נמצאו קובצי toolchain · אימג\' בסיס בלבד';
  @override
  String allDeclared({required Object names}) => 'מומלץ: ${names} · הכול מוצהר';
  @override
  String someMissing({required Object names, required Object missing}) => 'מומלץ: ${names} · חסר ${missing}';
  @override
  String get dependencies => 'תלויות';
  @override
  String get dependenciesNote => 'מה הקבצים של מאגר הקוד צריכים, עם הקובץ שממנו הגיע כל פריט.';
  @override
  String get noDependencies => 'לא נמצאו קובצי תלויות במאגר הקוד הזה.';
  @override
  String get recommended => 'מומלץ';
  @override
  String get recommendedNote => 'ה-toolchains ש-kinhin היה מצהיר עליהם עבור מאגר הקוד הזה.';
  @override
  String get nothingToRecommend => 'אין מה להמליץ: הקבצים של מאגר הקוד לא מציינים toolchain ש-kinhin יכול להתקין.';
  @override
  String get declared => 'מוצהר';
  @override
  String get declaredInRepo => 'ה-toolchains ש-.kinhin/config.yml של מאגר הקוד נותן לו.';
  @override
  String get declaredInConfig => 'ה-toolchains ש-config.yaml נותן למאגר הקוד הזה.';
  @override
  String get noneDeclared => 'לא הוצהר דבר.';
  @override
  String addMissing({required Object names}) => 'חסר: ${names}. הוסיפו אותם לערך projects: של מאגר הקוד הזה.';
  @override
  String get image => 'אימג\'';
  @override
  String get imageNote => 'האימג\' הנגזר שהמשימות של מאגר הקוד הזה משתמשות בו.';
  @override
  String get noImage => 'אין עדיין אימג\' נגזר. המשימה הראשונה של מאגר הקוד הזה בונה אחד.';
  @override
  String unmatched({required Object names}) => 'kinhin לא מכיר: ${names}';
}

// Path: toolchains.base
class _Translations$toolchains$base$he extends Translations$toolchains$base$en {
  _Translations$toolchains$base$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'אימג\'י בסיס';
  @override
  String get subtitle => 'האימג\' שממנו כל משימה מתחילה. אימג\'ים לכל מאגר עם toolchains משוכפלים ממנו.';
  @override
  String get none => 'עדיין לא הוגדרה סביבה. הגדירו אחת תחת סביבות.';
  @override
  String get macos => 'אימג\' macOS‏ (tart)';
  @override
  String get appleContainer => 'אימג\' Linux‏ (Apple container)';
  @override
  String get docker => 'אימג\' Linux‏ (Docker)';
  @override
  String get rebuild => 'בנייה מחדש של אימג\' הבסיס…';
  @override
  String confirmTitle({required Object image}) => 'לבנות מחדש את ${image}?';
  @override
  String get confirmMessage =>
      'פעולה זו מחליפה את אימג\' הבסיס באימג\' חדש שיש בו רק סוכני runner. זה יכול לקחת 10–30 דקות ומוריד הרבה. אימג\'ים לכל מאגר עם toolchains נאפים בנפרד, כשמשימה צריכה אותם.';
  @override
  String get confirm => 'בניית האימג\' מחדש';
  @override
  String get failed => 'לא ניתן להתחיל את הבנייה מחדש';
  @override
  String running({required Object image}) => 'בונה מחדש את ${image}… זה יכול לקחת זמן.';
  @override
  String succeeded({required Object image}) => '${image} נבנה מחדש ✓';
  @override
  String get cancelled => 'בוטל — האימג\' הקודם לא שונה';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$he extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'קטלוג';
  @override
  String get subtitle => 'מה אפשר לבקש. העתיקו שורה אל .kinhin/config.yml של מאגר קוד.';
  @override
  String get group => 'קבוצה';
  @override
  String get languages => 'שפות';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'כלי בנייה';
  @override
  String get cloud => 'ענן';
  @override
  String get stacks => 'Stacks';
  @override
  String get examples => 'דוגמאות';
  @override
  String get stacksNote => 'מתכונים מצורפים: כמה כלים שמותקנים יחד.';
  @override
  String get examplesNote => 'העתיקו אל .kinhin/config.yml במאגר (או אל config.yaml).';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'macOS בלבד';
  @override
  String get linuxOnly => 'Linux בלבד';
  @override
  String get latest => 'latest';
  @override
  String get noVersion => 'ללא @version';
  @override
  String requires({required Object names}) => 'דורש ${names} ב-specs (לעולם לא מותקן מרומז)';
  @override
  String get bakeTitle => 'איך אימג\'ים נאפים';
  @override
  String get bake =>
      'ה-toolchains של כל פרויקט נאפים פעם אחת לאימג\' המשוכפל מאימג\' הבסיס, כך שקבוצות זהות בין מאגרים חולקות אימג\'. משימה בתור מגדירה את הקבוצה שלה מתוך .kinhin/config.yml של המאגר (או .kinhin.yml) ב-branch או ב-tag של המשימה (רק כשבערך הפרויקט יש repo_file: true), ואז מה-toolchains של ערך הפרויקט עצמו. מאגרים ללא אף אחד מהם מקבלים את אימג\' הבסיס הפשוט ועדיין יכולים להריץ kinhin-toolchain install בכל משימה. אם האימג\' עדיין לא נאפה, האפייה מתחילה ברקע והמשימה רצה בינתיים על אימג\' הבסיס; משימות מאוחרות יותר משתמשות באימג\' האפוי. Pull requests מ-fork אף פעם לא משתמשים בקובץ של המאגר עצמו. אימג\'ים נגזרים שלא בשימוש, או שחורגים ממגבלת האימג\'ים, נמחקים.';
  @override
  String get platforms =>
      'ערכים של macOS בלבד (למשל react-native) מדולגים באימג\'י Linux. כלים ללא @version‏ (php, dotnet, yamllint, composer) מתקינים את הגרסה הנוכחית של הפלטפורמה.';
  @override
  late final _Translations$toolchains$catalog$goNode$he goNode = _Translations$toolchains$catalog$goNode$he._(_root);
  @override
  late final _Translations$toolchains$catalog$web$he web = _Translations$toolchains$catalog$web$he._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$he flutter = _Translations$toolchains$catalog$flutter$he._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$he expo = _Translations$toolchains$catalog$expo$he._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$he jvm = _Translations$toolchains$catalog$jvm$he._(_root);
}

// Path: tools.workflow
class _Translations$tools$workflow$he extends Translations$tools$workflow$en {
  _Translations$tools$workflow$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'בדיקת workflow';
  @override
  String get subtitle => 'הרצת קובץ workflow באופן מקומי לפני push';
  @override
  String get choose => 'בחירת קובץ workflow…';
  @override
  String get name => 'Workflow';
  @override
  String get job => 'משימה';
  @override
  String get jobLabel => 'משימת workflow';
  @override
  String get allJobs => 'כל המשימות';
  @override
  String get noJobs => 'אין משימות להרצה';
  @override
  String get run => 'הרצת Workflow';
  @override
  String get runAgain => 'הרצה מחדש';
  @override
  String get done => 'סיום';
  @override
  String get pending => 'ממתין';
  @override
  String get running => 'פועל';
  @override
  String partial({required Object n}) => 'חלקי — ${n} דולגו כלא נתמכים';
  @override
  String failedJobs({required Object n}) => '${n} נכשלו';
  @override
  String reach({required Object folder}) =>
      'המשימות רצות בקונטיינרים של Linux עם עותק של ${folder}, כולל ‎.git וקבצים כמו ‎.env. השלבים שלהן יכולים לקרוא את כולו ולגשת לאינטרנט, לכן כדאי לבדוק רק קבצים מהימנים.';
}

// Path: tools.video
class _Translations$tools$video$he extends Translations$tools$video$en {
  _Translations$tools$video$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'יצירת סרטון';
  @override
  String get subtitle => 'סרטוני השקה שנבנים בקונטיינר';
  @override
  String get chooseRepository => 'בחירת מאגר קוד…';
  @override
  String get changeRepository => 'החלפת מאגר קוד…';
  @override
  String get repositoryHint => 'בחרו את המאגר שתיקיית .kinhin/videos/ שלו מכילה את הסרטונים שלכם.';
  @override
  String get video => 'סרטון';
  @override
  String get none => 'אין כאן עדיין סרטונים. צרו אחד למטה.';
  @override
  String get newName => 'שם סרטון חדש (ברירת מחדל: launch)';
  @override
  String get create => 'סרטון חדש';
  @override
  String get createFailed => 'לא ניתן ליצור את הסרטון';
  @override
  String get openFailed => 'לא ניתן לקרוא את הסרטונים';
  @override
  String get buildFailed => 'לא ניתן להתחיל את הבנייה';
  @override
  String get fast => 'תצוגה מקדימה מהירה';
  @override
  String get build => 'בנייה';
  @override
  late final _Translations$tools$video$showWhenDone$he showWhenDone = _Translations$tools$video$showWhenDone$he._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$he show = _Translations$tools$video$show$he._(_root);
  @override
  String get showFailed => 'לא ניתן לפתוח את התיקייה';
  @override
  String get imageNote => 'בנייה רצה בקונטיינר (Apple container או Docker); הבנייה הראשונה מורידה את אימג\' הווידאו.';
  @override
  String reach({required Object folder}) =>
      'הבנייה רצה בקונטיינר שרואה את כל ${folder}, כולל ‎.git וקבצים כמו ‎.env. היא מריצה את הסקריפטים של הפרויקט ויכולה לגשת לאינטרנט, לכן כדאי לבנות רק סרטונים מהימנים.';
  @override
  String get make => 'יצירת סרטון';
  @override
  String get music => 'מוזיקה';
  @override
  String get searchHint => 'חיפוש מוזיקה חופשית (CC0 ונחלת הכלל)';
  @override
  String get searchNote => 'מילות החיפוש נשלחות אל Openverse.';
  @override
  String get search => 'חיפוש';
  @override
  String get addToVideo => 'הוספה לסרטון';
  @override
  String get builtIn => 'מובנה';
  @override
  String current({required Object track}) => 'המוזיקה בסרטון הזה: ${track}';
  @override
  String added({required Object title, required Object video}) => '“${title}” נוסף ל-${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      '“${title}” נשמר. הוסיפו זאת לתצורת הסרטון:\n${lines}';
  @override
  String credit({required Object credit}) => 'יש לציין את הרצועה הזו לצד הסרטון: ${credit}';
  @override
  String get license => 'הרישיונות הם כפי שהמקור הצהיר. האחריות לשימוש ברצועה היא עליכם.';
}

// Path: tray.label
class _Translations$tray$label$he extends Translations$tray$label$en {
  _Translations$tray$label$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin, לא פועל';
  @override
  String get starting => 'kinhin, מתחיל';
  @override
  String get stopping => 'kinhin, נעצר';
  @override
  String running({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: 'kinhin, ${n} runners',
    one: 'kinhin, ${n} runner',
    other: 'kinhin, ${n} runners',
    two: 'kinhin, ${n} runners',
  );
  @override
  String paused({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: 'kinhin, ${n} runners, מושהה',
    one: 'kinhin, ${n} runner, מושהה',
    other: 'kinhin, ${n} runners, מושהה',
    two: 'kinhin, ${n} runners, מושהה',
  );
  @override
  String get updatingQueue => 'kinhin, מעדכן את התור';
}

// Path: tray.status
class _Translations$tray$status$he extends Translations$tray$status$en {
  _Translations$tray$status$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — תור ${queue} · רצוי ${desired} · תקרה ${cap}';
  @override
  String get autoResume => 'חידוש אוטומטי: משחרר כשהתור ריק';
  @override
  String queueAge({required Object n}) => 'גיל התור: ${n} שנ׳';
  @override
  String queueAgeStale({required Object n}) => 'גיל התור: ${n} שנ׳ (לא עדכני — בדיקה של ה-forge נכשלה או שהמנוע עצור)';
  @override
  String slowed({required Object seconds, required Object reason}) => 'בודק כל ${seconds} שנ׳ (${reason})';
  @override
  String apiBudget({required Object time}) =>
      'מכסת ה-API של ה-forge עומדת להיגמר; הבדיקות מואטות עד שתתאפס בשעה ${time}';
  @override
  String retry({required Object time}) => 'ינסה שוב מעצמו בשעה ${time}';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$he extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הטוקן נשמר ב-Keychain שלכם ✓ — הדביקו חדש רק כדי להחליף אותו.';
  @override
  String get computer => 'הטוקן נשמר במחשב הזה ✓ — הדביקו חדש רק כדי להחליף אותו.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$he extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'שגיאת Keychain — ${reason}';
  @override
  String computer({required Object reason}) => 'שגיאה במאגר פרטי ההתחברות — ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$he extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) =>
      'לא ניתן להגיע אל ${forge} בכתובת הזו, ולכן הטוקן לא נבדק. בדקו את כתובת השרת ואת החיבור של המחשב הזה.';
  @override
  String tokenRefused({required Object forge}) => '‎${forge} עונה, אך דוחה את הטוקן הזה. צרו טוקן חדש והדביקו אותו.';
  @override
  String missingPermission({required Object forge}) =>
      '‎${forge} מזהה את הטוקן הזה, אך חסרה לו הרשאה. הוסיפו את ההרשאה, או צרו טוקן חדש.';
  @override
  String notFound({required Object forge}) =>
      '‎${forge} לא מוצא בשם הזה דבר שהטוקן רשאי לראות. בדקו את השם, או את הגישה של הטוקן אליו.';
  @override
  String rateLimited({required Object forge}) =>
      '‎${forge} לא מאפשר כרגע בקשות נוספות. המתינו מעט ונסו שוב; ייתכן שהטוקן תקין.';
  @override
  String serverError({required Object forge}) => 'יש כרגע תקלה ב-${forge} עצמו. נסו שוב מאוחר יותר; ייתכן שהטוקן תקין.';
  @override
  String get insecureAddress => 'הטוקן לא נשלח, כי הכתובת הזו אינה מוצפנת. השתמשו בכתובת שמתחילה ב-‎https://‎.';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$he extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'השתמשו ב-owner/name למאגר אחד, או רק בשם ארגון כדי לשרת כל מאגר בו. הטוקן נשמר ב-Keychain שלכם, לעולם לא בקובץ. GitHub מתארח כברירת מחדל ב-github.com. הוסיפו host ארגוני רק עבור GHES‏ (https://github.example.com) או GHEC data residency‏ (https://acme.ghe.com).';
  @override
  String get computer =>
      'השתמשו ב-owner/name למאגר אחד, או רק בשם ארגון כדי לשרת כל מאגר בו. הטוקן נשמר במאגר פרטי ההתחברות של המחשב הזה, לעולם לא ב-config.yaml. GitHub מתארח כברירת מחדל ב-github.com. הוסיפו host ארגוני רק עבור GHES‏ (https://github.example.com) או GHEC data residency‏ (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$he extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'השתמשו בנתיב למאגר קוד (או פרויקט) אחד, או בשם קבוצה/ארגון כדי לשרת את כל מה שמתחתיו. הטוקן נשמר ב-Keychain שלכם, לעולם לא בקובץ.';
  @override
  String get computer =>
      'השתמשו בנתיב למאגר קוד (או פרויקט) אחד, או בשם קבוצה/ארגון כדי לשרת את כל מה שמתחתיו. הטוקן נשמר במאגר פרטי ההתחברות של המחשב הזה, לעולם לא ב-config.yaml.';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$he extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'טוקן Fine-grained';
  @override
  String get classic => 'טוקן Classic';
  @override
  String oneRepository({required Object kind}) => '${kind}, מאגר קוד אחד';
  @override
  String organization({required Object kind}) => '${kind}, כל הארגון';
  @override
  String get access => 'אסימון גישה';
  @override
  String get personal => 'אסימון גישה אישי';
  @override
  String get projectOrGroup => 'אסימון גישה של פרויקט או קבוצה';
  @override
  String get api => 'אסימון גישה ל-API';
  @override
  String get repository => 'אסימון גישה של מאגר קוד';
  @override
  String get workspace => 'אסימון גישה של workspace';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$he extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access: רק “${scope}”';
  @override
  String get administration => 'Repository permissions → Administration: Read and write (רישום והסרה של runners)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (צפייה במשימות שבתור ובמשימות רצות)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (נוסף אוטומטית)';
  @override
  String owner({required Object scope}) => 'Resource owner: הארגון “${scope}”';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (רישום והסרה של runners; הרשאת ה-Fine-grained היחידה שנקודות הקצה של ארגונים מקבלות)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (צפייה במשימות שבתור ובמשימות רצות — הגישה היחידה של Fine-grained להרצות; ל-GitHub אין הרשאת הרצות לטוקנים ברמת הארגון)';
  @override
  String get classicRepository => 'Scope: repo';
  @override
  String get classicOrganization =>
      'Scopes: admin:org, repo — repo מכסה runners ומשימות של כל מאגר קוד; admin:org מנהל runners';
  @override
  String get note =>
      'טוקנים מסוג Fine-grained ו-Classic לא יכולים לקרוא בבת אחת את ההרצות של כל הארגון (GitHub לא מתעדת נקודת קצה להרצות ברמת הארגון) — kinhin קורא את ההרצות של כל מאגר קוד בנפרד.';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$he extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository =>
      'Scope: write:repository (רישום והסרה של runners, קריאת משימות שבתור, הצגת רשימת מאגרי הקוד)';
  @override
  String get organization => 'Scope: write:organization (רישום והסרה של ה-runners של הארגון)';
  @override
  String get read => 'Scope: read:repository (הצגת רשימת מאגרי הקוד, קריאת משימות שבתור)';
  @override
  String onlyOrganization({required Object scope}) => 'רק עבור ארגון — ${scope}';
  @override
  String get repositoryNote =>
      'המשתמש של הטוקן חייב להיות הבעלים של מאגר הקוד (או מנהל מערכת); scopes לבדם אינם מספיקים.';
  @override
  String get organizationNote =>
      'המשתמש של הטוקן חייב להיות הבעלים של הארגון (או מנהל מערכת); scopes לבדם אינם מספיקים.';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$he extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'Scopes: create_runner, manage_runner, read_api (או api)';
  @override
  String get role => 'תפקיד: Maintainer (פרויקט) או Owner (קבוצה)';
  @override
  String get note => 'יצירת runners דורשת Maintainer בפרויקט או Owner בקבוצה, ו-GitLab 16.0 ומעלה.';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$he extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access: ${name}';
  @override
  String get anyOrganization => 'Organization access: הארגון שיש לשרת';
  @override
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';
  @override
  String get note => 'kinhin יוצר טוקן agent של cluster (“kinhin: <account>”) עבור ה-agents שלו ומחליף אותו בכל הפעלה.';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$he extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'Scope: Agent Pools (Read & manage) — שום דבר אחר';
  @override
  String get role => 'תפקיד: Administrator ב-agent pool';
  @override
  String get note =>
      'ה-agents נרשמים עם הטוקן הזה, ולכן הוא מועתק לכל מופע runner: השתמשו בטוקן ייעודי שיש לו רק ה-scope הזה.';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$he extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'Scopes: runner:write, runner:read, pipeline:read (טוקנים של מאגר קוד)';
  @override
  String get workspace => 'Scopes: runner (או runner:write + runner:read), pipeline (או pipeline:read)';
  @override
  String get note =>
      'סיסמאות אפליקציה לא מכסות runners — השתמשו באסימון גישה של workspace או של מאגר קוד. kinhin יוצר runner אחד לכל מופע ושומר את סוד ה-OAuth שלו בעת היצירה.';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$he extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'התראות';
  @override
  String get hostRuntime => 'משימות על המחשב עצמו';
  @override
  String get install => 'התקנה';
  @override
  String get sandboxUsers => 'משתמשי ארגז החול';
  @override
  String get storage => 'אחסון';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$he extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'חיפוש ביומן';
  @override
  String count({required Object n, required Object total}) => '${n} מתוך ${total}';
  @override
  String get none => 'אין התאמות';
  @override
  String get previous => 'ההתאמה הקודמת';
  @override
  String get next => 'ההתאמה הבאה';
  @override
  String get close => 'סגירת סרגל החיפוש';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$he extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'קונטיינר';
  @override
  String get none => 'לא מבודד';
}

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$he extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'אלה רצים ללא בידוד ב-Mac הזה. פתחו את בידוד לפרטים.';
  @override
  String get other => 'אלה רצים ללא בידוד במחשב הזה. פתחו את בידוד לפרטים.';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$he extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get low => 'מהימנות נמוכה';
  @override
  String get medium => 'מהימנות בינונית';
  @override
  String get high => 'מהימנות גבוהה';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$he extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'איך מחושב הזמן המשוער';
  @override
  String get recording => 'kinhin רושם כמה זמן נמשכות משימות שהסתיימו והשלבים שלהן.';
  @override
  String get mean =>
      'הזמן המשוער משתמש בממוצע של דגימות מוצלחות בתקופה הנבחנת, מקובצות לפי סביבה כשיש מספיק דגימות, ומפחית את הזמן שמשימות רצות כבר צרכו.';
  @override
  String get slots =>
      'כל משימה בתור משובצת במשבצת המשימה הפנויה הבאה של הסביבה שלה. כל משימה ושלב שרצים מציגים את הזמן שנותר לפי המשך הרגיל שלהם.';
  @override
  String get steps => 'הערכות של שלבים מתבססות על שלבים שהסתיימו באותו שם, עם עדיפות לסביבה של המשימה.';
  @override
  String get excluded => 'משימות שנכשלו, בוטלו, חרגו ממגבלת הזמן או דולגו לא נחשבות כדגימות.';
  @override
  String get confidence => 'המהימנות משקפת את פיזור הדגימות, את העדכניות שלהן ואת כיסוי הסביבות.';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$he extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'מכונה וירטואלית';
  @override
  String get badge => 'ברירת מחדל';
  @override
  String get summary => 'VM של Tart או קונטיינר Apple חדשים. ברירת המחדל, `isolation: strict`.';
  @override
  String get ownKernel => 'ליבה, דיסק ותהליכים משלו';
  @override
  String get oneRunner => 'runner אחד לכל VM כברירת מחדל';
  @override
  String get softnet => 'VM של Tart מאותחלים מאחורי Softnet';
  @override
  String get lan => 'קונטיינרים של Apple יכולים לגשת לרשת המקומית שלך';
  @override
  String get twoVms => 'רק שני מכונות macOS וירטואליות רצות בו-זמנית';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$he extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'ארגז חול';
  @override
  String get badge => 'משימות';
  @override
  String get summary => 'משימה רצה ב-Mac הזה בארגז חול עם תיקיית בית ותיקייה זמנית משלה.';
  @override
  String get summaryMachine => 'משימה רצה במחשב הזה בארגז חול עם תיקיית בית ותיקייה זמנית משלה.';
  @override
  String get writes => 'הכתיבה מוגבלת לתיקיות שברשימה';
  @override
  String get home => 'לא יכול לקרוא את תיקיית הבית או כרכים אחרים';
  @override
  String get network => 'אין רשת, אלא אם מפרטים מארחים';
  @override
  String get kernel => 'חולקת את ליבת ה-Mac: זה לא גבול של VM';
  @override
  String get kernelMachine => 'חולקת את ליבת המחשב: זה לא גבול של VM';
  @override
  String get simulator => 'אין iOS Simulator ואין חתימה עם צרור המפתחות של ההתחברות';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$he extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'ללא';
  @override
  String get badge => 'לא מבודד';
  @override
  String get summary => 'רצה כמשתמש שלכם עם גישה מלאה.';
  @override
  String get xcode => 'Xcode, סימולטורים ו-Keychain עובדים כמו אצלכם';
  @override
  String get files => 'כל דבר שהיא מריצה יכול לקרוא את הקבצים שלכם';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$he extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'אימג\' הבסיס לא יכול להיות ריק.';
  @override
  String get leadingDash => 'אימג\' הבסיס לא יכול להתחיל ב-“-”.';
  @override
  String get containsSpace => 'אימג\' הבסיס לא יכול להכיל רווחים.';
  @override
  String get badDigest => 'אימג\' הבסיס חייב להסתיים ב-digest מסוג sha256 של 64 תווי hex באותיות קטנות (sha256:<hex>).';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$he extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'יש להזין שם מאגר.';
  @override
  String get badName =>
      'שם מאגר מורכב מאותיות קטנות, ספרות ומקפים פנימיים, עד 32 תווים (הוא הופך לחלק מתווית של runner).';
  @override
  String takenName({required Object name}) => 'כבר קיים מאגר בשם “${name}”.';
  @override
  String get badCpus => 'מספר המעבדים חייב להיות מספר שלם, 1 או יותר.';
  @override
  String get badMemory => 'הזיכרון חייב להיות מספר שלם של GB, 1 או יותר.';
  @override
  String get badMax => '״מרבי בו-זמנית״ חייב להיות מספר שלם, 1 או יותר.';
  @override
  String get badIdle => '״מינימום פנויים״ חייב להיות מספר שלם, 0 או יותר.';
  @override
  String idleOverMax({required Object n}) => '״מינימום פנויים״ חייב להיות לכל היותר ״מרבי בו-זמנית״ (${n}).';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$he extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'הזינו קודם מאגר קוד (owner/repo).';
  @override
  String exists({required Object pattern}) => 'כבר קיים ניתוב עבור \'${pattern}\'.';
  @override
  String get consentMac =>
      'ניתובי Host מריצים את הקוד של המאגר הזה ישירות ב-Mac שלכם עם ההרשאות שלכם. סמנו את התיבה לאישור, או בחרו סביבה אחרת.';
  @override
  String get consentOther =>
      'ניתובי Host מריצים את הקוד של המאגר הזה ישירות במחשב הזה עם ההרשאות שלכם. סמנו את התיבה לאישור, או בחרו סביבה אחרת.';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$he extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'חלון + שורת תפריטים';
  @override
  String get windowAndMenuBarMachine => 'חלון + מגש המערכת';
  @override
  String get windowOnly => 'חלון בלבד';
  @override
  String get menuBarOnly => 'שורת תפריטים בלבד';
  @override
  String get menuBarOnlyMachine => 'מגש המערכת בלבד';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$he extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'פותח חלון צי ושומר את ה-○ בשורת התפריטים.';
  @override
  String get windowAndMenuBarMachine => 'פותח חלון צי ושומר את ה-○ במגש המערכת.';
  @override
  String get windowOnly => 'אפליקציה רגילה — ללא פריט בשורת התפריטים; סגירת החלון סוגרת את kinhin.';
  @override
  String get windowOnlyMachine => 'אפליקציה רגילה — ללא סמל במגש המערכת; סגירת החלון סוגרת את kinhin.';
  @override
  String get menuBarOnly => 'אפליקציית המגש הקלאסית — פתחו את החלון בכל עת מהתפריט.';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$he extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הפעלה בהתחברות';
  @override
  String get needsApproval =>
      'kinhin צריך את אישורכם כדי להיפתח בהתחברות. אשרו זאת ב-System Settings → General → Login Items.';
  @override
  String notAdded({required Object reason}) => 'לא ניתן היה להוסיף את kinhin לפריטי ההתחברות שלכם: ${reason}';
  @override
  String notAddedMachine({required Object reason}) => 'לא ניתן היה להגדיר את kinhin להיפתח בהתחברות: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'לא ניתן היה להסיר את kinhin מפריטי ההתחברות שלכם: ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'kinhin עדיין נפתח בהתחברות: ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$he extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'להסיר גם את משתמשי ארגז החול?';
  @override
  String get message =>
      'ההיקף ״הכול״ מסיר גם את משתמשי ארגז החול של kinhin‏ (_kinhinsb*) ואת ספריות הבית שלהם. אי אפשר לבטל פעולה זו.';
  @override
  String get confirm => 'להסיר אותם';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$he extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get config => 'תצורה ופרטי התחברות';
  @override
  String get daemon => 'Daemon';
  @override
  String get sandbox => 'משתמשי ארגז החול';
  @override
  String get all => 'הכול';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$he extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get config =>
      'מחיקת קובץ התצורה, כל הטוקנים השמורים, היומנים והמצב המקומי. ה-VM, האימג\'ים, מטמון ה-toolchains וה-daemon נשמרים.';
  @override
  String get configMachine =>
      'מחיקת קובץ התצורה, כל הטוקנים השמורים, היומנים והמצב המקומי. הקונטיינרים, האימג\'ים, מטמון ה-toolchains וה-daemon נשמרים.';
  @override
  String get daemon => 'עצירת הצי והסרת ה-daemon שברקע. כל השאר נשמר; `kinhin daemon install` מתקין אותו מחדש.';
  @override
  String get sandbox =>
      'הסרת משתמשי ארגז החול של kinhin‏ (_kinhinsb*) וספריות הבית שלהם תחת ‎/private/var/kinhin-sandbox. כל השאר נשמר; `kinhin sandbox setup` יוצר אותם מחדש.';
  @override
  String get allMac =>
      'איפוס להגדרות היצרן: תצורה, טוקנים, יומנים, מצב, ה-daemon, כל ה-VM והאימג\'ים, מטמון ה-toolchains ומשתמשי ארגז החול של kinhin.';
  @override
  String get all => 'איפוס להגדרות היצרן: תצורה, טוקנים, יומנים, מצב, ה-daemon ומטמון ה-toolchains.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$he extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הכנת ה-Mac הזה';
  @override
  String get computer => 'הכנת המחשב הזה';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$he extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'בחרו כל forge ש-kinhin צריך לשרת והדביקו טוקן. הוא נשאר ב-Keychain שלכם.';
  @override
  String get computer => 'בחרו כל forge ש-kinhin צריך לשרת והדביקו טוקן. הוא נשאר במאגר פרטי ההתחברות של המחשב הזה.';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$he extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הפעילו אחת כדי להריץ workflows של Linux. בלי tart, זה כל מה שצריך.';
  @override
  String get computer => 'הפעילו כדי להריץ workflows של Linux.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$he extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart לא מותקן, ולכן ${runtime} מופעל למשימות Linux. אפשר לשנות זאת למטה בכל עת.';
  @override
  String computer({required Object runtime}) =>
      '${runtime} מותקן, ולכן הוא מופעל למשימות Linux. אפשר לשנות זאת בכל עת.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$he extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'בידוד ברמת VM, ללא daemon, צפיפות גבוהה, ‎8 GB לכל מופע — אימג\' מבוסס Debian/Ubuntu בלבד, ללא amd64, בטא.';
  @override
  String get docker =>
      'הצפיפות הגבוהה ביותר אם ספק Docker כבר פועל; amd64 בהדמיה עם הסתייגויות JIT/Go/Java/.NET; kernel משותף.';
  @override
  String get tart =>
      'שליטה מלאה: ה-distro שלכם, מודולי kernel, sudo ממושך; הצפיפות הנמוכה ביותר, ‎50 GB לכל מופע, דורש ISO או אימג\' שפורסם.';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$he extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'Apple container CLI (brew install container)';
  @override
  String get docker => 'Docker Desktop, OrbStack או colima';
  @override
  String get tart => 'tart (גם עבור VM של macOS)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$he extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get serving => 'משרת';
  @override
  String get runsOn => 'רץ על';
  @override
  String get image => 'אימג\'';
  @override
  String get capacity => 'קיבולת';
  @override
  String get needed => 'עדיין נדרש';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$he extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'רק סביבה אחת מופעלת, ולכן אין מה לחלק. הפעילו נוספת בשלב הקודם (Docker, Apple container או tart) כדי לחלק את קיבולת ה-Mac הזה.';
  @override
  String get computer => 'רק סביבה אחת מופעלת, ולכן אין מה לחלק.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$he extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'כבוי כברירת מחדל: קובץ במאגר קובע מה מותקן ב-Mac הזה.';
  @override
  String get computer => 'כבוי כברירת מחדל: קובץ במאגר קובע מה מותקן במחשב הזה.';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$he extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'ביקורת תלויות לילית';
  @override
  String get purpose =>
      'משכפלת את מאגר הקוד, מריצה npm audit ושומרת את audit.json כארטיפקט. הריצה נכשלת כשנמצאת התראת אבטחה ברמה שנבחרה או מעליה, וזה יוצר התראה.';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$he extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'ענפים נטושים';
  @override
  String get purpose =>
      'מפרטת את הענפים של מאגר קוד ללא commit במספר הימים הנתון, בקובץ stale-branches.txt. רק מדווחת, ולא מוחקת דבר.';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$he extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'תלויות מיושנות';
  @override
  String get purpose =>
      'מתקינה את תלויות ה-npm של מאגר קוד ושומרת את מה שמיושן ב-outdated.json. לעולם לא נכשלת בגלל חבילות מיושנות, רק כשהבדיקה עצמה נכשלת.';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$he extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'זמינות נקודת קצה';
  @override
  String get purpose =>
      'שולחת בקשה לכתובת URL כל 15 דקות ונכשלת, מה שיוצר התראה, כשהסטטוס אינו הצפוי או כשהבקשה חורגת ממגבלת הזמן.';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$he extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'תפוגת תעודה';
  @override
  String get purpose => 'מזהירה לפני שתעודת ה-TLS של מארח פגה.';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$he extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'דוח API';
  @override
  String get purpose => 'מביאה דוח מ-API עם טוקן שנשמר ב-Keychain.';
  @override
  String get purposeOther => 'מביאה דוח מ-API עם טוקן שה-daemon שומר.';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$he extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'שיקוף מאגר קוד';
  @override
  String get purpose => 'שומרת git bundle שבועי של מאגר קוד, שמועתק החוצה כארטיפקט.';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$he extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'סקירת AI';
  @override
  String get purpose =>
      'בונה את התוכנית ai-review ממאגר קוד, מבקשת ממודל Ollama מקומי הכרעה על ה-commit האחרון של מאגר קוד אחר (decision.json), וכותבת סקירה מילולית (review.md). להרצה ידנית.';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$he extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'מאגר קוד (HTTPS)';
  @override
  String get level => 'להיכשל החל מרמה';
  @override
  String get staleDays => 'נטוש אחרי (ימים)';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => 'סטטוס צפוי';
  @override
  String get host => 'Host';
  @override
  String get warnDays => 'להזהיר בתוך (ימים)';
  @override
  String get reportUrl => 'URL של הדוח (HTTPS)';
  @override
  String get tokenItem => 'פריט Keychain לטוקן';
  @override
  String get tokenItemOther => 'שם הסוד של הטוקן';
  @override
  String get program => 'מאגר הקוד של התוכנית (HTTPS)';
  @override
  String get programRef => 'ענף או תג של התוכנית';
  @override
  String get ollama => 'כתובת Ollama ‏(loopback)';
  @override
  String get decisionModel => 'מודל להכרעה';
  @override
  String get reviewModel => 'מודל לסקירה';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$he extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => 'בינונית';
  @override
  String get high => 'גבוהה';
  @override
  String get critical => 'קריטית';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$he extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'הזינו URL של מאגר קוד שמתחיל ב-https://, לדוגמה https://github.com/acme/web.git.';
  @override
  String get url => 'הזינו URL שמתחיל ב-https:// ללא רווחים או תחביר shell.';
  @override
  String days({required Object max}) => 'הזינו מספר שלם של ימים, 1 עד ${max}.';
  @override
  String get status => 'הזינו קוד סטטוס HTTP, לדוגמה 200.';
  @override
  String get host => 'הזינו שם מארח, לדוגמה example.com.';
  @override
  String get item => 'השתמשו רק באותיות, ספרות, . _ + : ו-‎-.';
  @override
  String get ref => 'הזינו שם ללא רווחים שאינו מתחיל במקף.';
  @override
  String get ollama => 'הזינו 127.0.0.1 או localhost עם פורט, כמו 127.0.0.1:11434.';
  @override
  String get model => 'השתמשו רק באותיות, ספרות, . _ + : ו-‎-.';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$he extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => 'בימי ראשון בשעה ${time}';
  @override
  String monday({required Object time}) => 'בימי שני בשעה ${time}';
  @override
  String tuesday({required Object time}) => 'בימי שלישי בשעה ${time}';
  @override
  String wednesday({required Object time}) => 'בימי רביעי בשעה ${time}';
  @override
  String thursday({required Object time}) => 'בימי חמישי בשעה ${time}';
  @override
  String friday({required Object time}) => 'בימי שישי בשעה ${time}';
  @override
  String saturday({required Object time}) => 'בימי שבת בשעה ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$he extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'לעצור את הבדיקה?';
  @override
  String get message => 'סגירת הטופס עוצרת את הבדיקה. זו ריצה אמיתית, ולכן מה שהיא עשתה עד עכשיו נשאר.';
  @override
  String get confirm => 'עצירה וסגירה';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$he extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => 'חסר: ${tools}';
  @override
  String notProbed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: '${n} כלים לא נבדקו',
    one: '${n} כלי לא נבדק',
    other: '${n} כלים לא נבדקו',
    two: '${n} כלים לא נבדקו',
  );
  @override
  String get noTools => 'לא צוינו כלים';
  @override
  String get oneFound => 'נמצא כלי אחד';
  @override
  String allFound({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('he'))(
    n,
    many: 'כל ${n} הכלים נמצאו',
    one: 'הכלי היחיד (${n}) נמצא',
    other: 'כל ${n} הכלים נמצאו',
    two: 'שני הכלים (${n}) נמצאו',
  );
  @override
  String get succeeded => 'ההרצה הצליחה';
  @override
  String failed({required Object code}) => 'ההרצה נכשלה (קוד יציאה ${code})';
  @override
  String get timedOut => 'ההרצה חרגה ממגבלת הזמן';
  @override
  String get cancelled => 'ההרצה בוטלה';
  @override
  String get skipped => 'ההרצה דולגה';
  @override
  String get running => 'ההרצה עדיין נמשכת';
  @override
  String get missed => 'ההרצה הוחמצה';
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$he extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'מהמקור';
  @override
  String get choose => 'בחירת קובץ או תיקייה…';
  @override
  String get file => 'בחירת קובץ…';
  @override
  String get folder => 'בחירת תיקייה…';
  @override
  String get needsNewer => 'קריאת קובץ או תיקייה דורשת daemon חדש יותר. מלאו את המשימה בעצמכם.';
  @override
  String get help =>
      'kinhin קורא את מניפסטי התיקייה, או את שורת ה-shebang והפקודות של הסקריפט, וממלא את המשימה. VM של runner אינו רואה תיקייה של ה-Mac הזה, ולכן סקריפט מועתק אל המשימה.';
  @override
  String get helpOther =>
      'kinhin קורא את מניפסטי התיקייה, או את שורת ה-shebang והפקודות של הסקריפט, וממלא את המשימה. runner אינו רואה תיקייה של המחשב הזה, ולכן סקריפט מועתק אל המשימה.';
  @override
  String get reading => 'קורא את המקור…';
  @override
  String get language => 'שפה';
  @override
  String get detected => 'זוהה';
  @override
  String called({required Object command}) => 'הסקריפט קורא ל-${command}';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'לא זוהה כלי; הפקודה שלמטה היא נקודת פתיחה.';
  @override
  String replaced({required Object fields}) => 'המקור החליף את מה שהגדרתם: ${fields}.';
  @override
  String get putBack => 'החזרת מה שהגדרתי';
  @override
  late final _Translations$tasks$form$source$warnings$he warnings = _Translations$tasks$form$source$warnings$he._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$he extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'הזינו שם.';
  @override
  String get noCommand => 'הזינו פקודה או סקריפט.';
  @override
  String get noInterval => 'הזינו מספר ויחידה, כמו 30m או 6h.';
  @override
  String get envWithoutName => 'כל משתנה סביבה צריך שם.';
  @override
  String get secretWithoutName => 'לכל סוד צריך להיות שם.';
  @override
  String get noConsent => 'אשרו שהמשימה הזו אינה מבודדת.';
  @override
  String get changed =>
      'המשימה הזו השתנתה ב-config.yaml בזמן שהטופס היה פתוח. שמרו שוב כדי להחליף אותה במה שכאן, או בטלו כדי להשאיר אותה.';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$he extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'במאגר: .kinhin/config.yml';
  @override
  String get note => 'בצעו commit לזה בתור .kinhin/config.yml במאגר, ואז הפעילו אותו ב-config.yaml עם הקטע השני.';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$he extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ב-config.yaml: כיבוד קובץ המאגר';
  @override
  String get note => 'כבוי כברירת מחדל: קובץ במאגר קובע מה מותקן ב-Mac הזה.';
  @override
  String get noteMachine => 'כבוי כברירת מחדל: קובץ במאגר קובע מה מותקן במחשב הזה.';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$he extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ב-config.yaml: toolchains שהוגדרו ישירות';
  @override
  String get note => 'לא נדרש קובץ במאגר. הגרסאות האלה חלות על כל מאגר תואם.';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$he extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml מכובד';
  @override
  String get project => 'toolchains של פרויקטים';
  @override
  String get none => 'אין toolchains';
  @override
  String get others => 'לא נאפו toolchains';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$he extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'הגרסאות באות מ-.kinhin/config.yml (או מ-.kinhin.yml הישן) במאגר, ב-branch/tag של כל משימה. כשלמאגר אין קובץ שמיש, משתמשים ב-toolchains של הפרויקט שלמטה.';
  @override
  String get repoFile =>
      'הגרסאות באות מ-.kinhin/config.yml (או מ-.kinhin.yml הישן) במאגר, ב-branch/tag של כל משימה. בלי קובץ שמיש, המשימות משתמשות באימג\' הבסיס.';
  @override
  String get project => 'הקובץ .kinhin/config.yml של המאגר מתעלמים ממנו (repo_file כבוי); הגרסאות האלה חלות.';
  @override
  String get none => 'אין toolchains בערך הפרויקט הזה ו-repo_file כבוי: המשימות משתמשות באימג\' הבסיס.';
  @override
  String get others =>
      'לא נאפו toolchains: המשימות משתמשות באימג\' הבסיס (הן עדיין יכולות להריץ `kinhin-toolchain install` בכל משימה).';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$he extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => 'שתי שפות מקובעות. מאגרים שמתפענחים לאותה קבוצה חולקים אימג\' אחד.';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$he extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'אפליקציית ווב עם pnpm ו-Playwright';
  @override
  String get note => 'pnpm ו-Playwright צריכים Node, ולכן node מופיע ברשימה גם הוא.';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$he extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ערימת Flutter';
  @override
  String get note => 'macOS ו-Linux. הגרסה שאחרי @ היא גרסת Flutter SDK.';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$he extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (React Native עם Node)';
  @override
  String get note => 'ערימת expo צריכה Node, ולכן node נמצא ב-specs.';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$he extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'JVM עם Gradle';
  @override
  String get note => 'gradle צריך JDK, ולכן java מופיע ברשימה גם הוא.';
}

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$he extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הצגה ב-Finder בסיום';
  @override
  String get other => 'פתיחת התיקייה בסיום';
}

// Path: tools.video.show
class _Translations$tools$video$show$he extends Translations$tools$video$show$en {
  _Translations$tools$video$show$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הצגה ב-Finder';
  @override
  String get other => 'פתיחת התיקייה';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$he extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand => 'לא נמצאה בתיקייה פקודת בנייה או בדיקה; ערכו את הפקודה לפני הוספת המשימה.';
  @override
  String unknownTools({required Object names}) => 'לא נמצאים בקטלוג, ולכן שום משימה לא יכולה להתקין אותם: ${names}';
  @override
  String get noRemote =>
      'VM של runner אינו רואה תיקייה של ה-Mac הזה, ולכן המשימה רצה כאן ללא בידוד. הוסיפו לתיקייה git remote כדי להריץ אותה ב-VM של runner.';
  @override
  String get noRemoteOther =>
      'קונטיינר Docker אינו רואה תיקייה של המחשב הזה, ולכן המשימה רצה כאן ללא בידוד. הוסיפו לתיקייה git remote כדי להריץ אותה בקונטיינר Docker.';
  @override
  String get nothingDetected => 'לא זוהו בקובץ שפה או כלי; ערכו את הפקודה לפני הוספת המשימה.';
  @override
  String notAShellScript({required Object language}) =>
      'הקובץ כתוב ב-${language}, אבל shell הוא שקורא את המשימה; ערכו את הפקודה כך שתקרא לתוכנית של ${language}.';
  @override
  String get configUnreadable =>
      'kinhin לא הצליח לקרוא את config.yaml, ולכן אינו יודע מה האימג\' כולל. הבדיקה מראה אילו כלים חסרים.';
  @override
  String environmentVariables({required Object names}) =>
      'הפקודה משתמשת במשתני סביבה (${names}). VM של runner אינו יורש את הסביבה של ה-Mac הזה: שימו ערכים לא רגישים ב-env: וסודות ב-secrets:, שנקראים כ-\$KINHIN_SECRETS_DIR/NAME או, עם env: true, כ-\$NAME.';
  @override
  String environmentVariablesOther({required Object names}) =>
      'הפקודה משתמשת במשתני סביבה (${names}). קונטיינר Docker אינו יורש את הסביבה של המחשב הזה: שימו ערכים לא רגישים ב-env: וסודות ב-secrets:, שנקראים כ-\$KINHIN_SECRETS_DIR/NAME או, עם env: true, כ-\$NAME.';
  @override
  String xcodeImage({required Object image}) => 'נדרש Xcode מלא: הכינו את האימג\' מבסיס שכולל אותו, כמו ${image}.';
  @override
  String xcodeBaseImage({required Object image}) =>
      'נדרש Xcode מלא, ואי אפשר להתקין אותו כ-toolchain: הגדירו את base_image: (או `image prepare --source`) לאימג\' שכולל אותו, כמו ${image}';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      'נדרש Xcode מלא (מקובע ל-Xcode ${version}), ואי אפשר להתקין אותו כ-toolchain: הגדירו את base_image: (או `image prepare --source`) לאימג\' שכולל אותו, כמו ${image}';
  @override
  String get xcodeNeedsMac => 'נדרש Xcode, שרץ רק על Mac, ולכן המשימה לא יכולה לעבוד על המחשב הזה.';
  @override
  String get hiddenCredential =>
      'הסקריפט מכיל משהו שנראה כמו פרטי גישה, והוא מוסתר כאן. שמרו אותו כסוד של המשימה ושימו את שמו בפקודה במקומו.';
}
