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
  late final _Translations$runtimes$he runtimes = _Translations$runtimes$he._(_root);
  @override
  late final _Translations$phases$he phases = _Translations$phases$he._(_root);
  @override
  late final _Translations$jobs$he jobs = _Translations$jobs$he._(_root);
  @override
  late final _Translations$diagnostics$he diagnostics = _Translations$diagnostics$he._(_root);
  @override
  late final _Translations$fleet$he fleet = _Translations$fleet$he._(_root);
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
  String get settings => 'הגדרות';
}

// Path: shell
class _Translations$shell$he extends Translations$shell$en {
  _Translations$shell$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get showValue => 'הצגת הערך';
  @override
  String get hideValue => 'הסתרת הערך';
}

// Path: runtimes
class _Translations$runtimes$he extends Translations$runtimes$en {
  _Translations$runtimes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get failed => 'נכשל';
}

// Path: jobs
class _Translations$jobs$he extends Translations$jobs$en {
  _Translations$jobs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => 'בוצע.';
  @override
  String get cancelled => 'בוטל.';
}

// Path: diagnostics
class _Translations$diagnostics$he extends Translations$diagnostics$en {
  _Translations$diagnostics$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  @override
  late final _Translations$diagnostics$workflow$he workflow = _Translations$diagnostics$workflow$he._(_root);
  @override
  late final _Translations$diagnostics$video$he video = _Translations$diagnostics$video$he._(_root);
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
  late final _Translations$fleet$actionFailed$he actionFailed = _Translations$fleet$actionFailed$he._(_root);
  @override
  late final _Translations$fleet$notes$he notes = _Translations$fleet$notes$he._(_root);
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
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$he extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get probingMac => 'בודק את ה-Mac הזה…';
  @override
  String checked({required Object time}) => 'נבדק ${time}';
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
      '${cores} ליבות · ${memory} GB RAM · ${disk} GB פנויים · Apple silicon';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} ליבות · ${memory} GB RAM · ${disk} GB פנויים · Intel';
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
  String containerImageMissing({required Object image}) =>
      'האימג\' ${image} עדיין לא נבנה (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) =>
      'האימג\' ${image} עדיין לא נבנה (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'לא נתמך ב-Mac הזה — ${reason}';
  @override
  String get images => 'שימוש בדיסק של אימג\'ים';
  @override
  String get unusedImages => 'אימג\'ים שאינם בשימוש';
  @override
  String get capacity => 'קיבולת';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      '${vms} VM · ${slots} משבצות משימה — ${limit}';
  @override
  String get diskPressure => 'עומס דיסק';
  @override
  String get isolation => 'בידוד והעברה';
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
  String cached({required Object size}) => '${size} במטמון';
  @override
  String cachedEmpty({required Object size}) => '${size} במטמון — משותף עם runners אך ריק (הריצו image prepare)';
  @override
  String get projectImages => 'אימג\'י פרויקטים';
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$he extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => 'נדרש אך לא מותקן — ה-VM לא יופעלו';
  @override
  String get softnetStrict => 'פעיל רק ל-VM במצב strict — שאר ה-VM של ה-runners חולקים רשת אחת';
  @override
  String get runnerSandbox => 'ארגז חול ל-runners';
  @override
  String get runnerSandboxOn => 'פעיל — כל runner באורח Linux שאינו strict רץ בארגז חול';
  @override
  String get off => 'כבוי';
  @override
  String get hostileSuiteDetail =>
      'הורצה — משימה בארגז חול שרצה כמשתמש שלך יכולה לקרוא את המשתנים של התוכניות האחרות שלך (docs/isolation.md)';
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
  String get empty => 'אין עדיין שורות יומן.';
  @override
  String get noMatch => 'אין שורות תואמות.';
  @override
  String get output => 'פלט יומן';
  @override
  String get openFolder => 'פתיחת תיקיית היומנים';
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
  String get subtitleMac =>
      'מדידה כמה מהר סביבות מאותחלות, עומסי עבודה רצים ו-toolchains מותקנים ב-Mac הזה. VM וקונטיינרים זמניים מוסרים לאחר מכן.';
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
        'בצי יש ${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    one: 'בצי יש ${n} VM חי. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    other:
        'בצי יש ${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
    two:
        'בצי יש ${n} VM חיים. הוא מושהה בזמן שבדיקת הביצועים רצה ומחודש לאחר מכן; VM עסוקים מסיימים את משימותיהם קודם.',
  );
  @override
  String get confirmIdle => 'בדיקת הביצועים יוצרת VM וקונטיינרים זמניים ומסירה אותם בסיומה.';
  @override
  String get confirm => 'הרצה';
  @override
  String get finished => 'בדיקת הביצועים הסתיימה.';
  @override
  String get cancelled => 'בדיקת הביצועים בוטלה.';
  @override
  String get running => 'פועל';
  @override
  String skipped({required Object reason}) => 'דולג — ${reason}';
  @override
  String failed({required Object reason}) => 'נכשל — ${reason}';
  @override
  String get stepSkipped => 'דולג';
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
  String notInstalledMac({required Object tool}) =>
      '${tool} לא מותקן ב-Mac הזה. התקינו Docker Desktop, OrbStack או colima, או את container CLI של Apple.';
  @override
  String get start => 'הפעלה';
  @override
  String get stop => 'עצירה';
  @override
  String get restart => 'הפעלה מחדש';
  @override
  String get delete => 'מחיקה…';
  @override
  String stopTitle({required Object name}) => 'לעצור את הקונטיינר “${name}”?';
  @override
  String get stopMessage => 'נראה שזה runner של kinhin CI — עצירתו תבטל כל משימה שהוא מריץ.';
  @override
  String restartTitle({required Object name}) => 'להפעיל מחדש את הקונטיינר “${name}”?';
  @override
  String get restartMessage => 'נראה שזה runner של kinhin CI — הפעלתו מחדש תבטל כל משימה שהוא מריץ.';
  @override
  String deleteTitle({required Object name}) => 'למחוק את הקונטיינר “${name}”?';
  @override
  String deleteMessage({required Object name}) => '“${name}” יימחק לצמיתות. אי אפשר לבטל פעולה זו.';
  @override
  String deleteRunning({required Object name}) =>
      '“${name}” יימחק לצמיתות. הוא פועל ויופסק קודם. אי אפשר לבטל פעולה זו.';
  @override
  String deleteRunner({required Object name}) =>
      '“${name}” יימחק לצמיתות. נראה שזה runner של kinhin CI — מחיקתו תבטל כל משימה שהוא מריץ. אי אפשר לבטל פעולה זו.';
  @override
  String deleteRunningRunner({required Object name}) =>
      '“${name}” יימחק לצמיתות. הוא פועל ויופסק קודם. נראה שזה runner של kinhin CI — מחיקתו תבטל כל משימה שהוא מריץ. אי אפשר לבטל פעולה זו.';
  @override
  String deleted({required Object name}) => 'הקונטיינר “${name}” נמחק.';
  @override
  String deleteVolumeTitle({required Object name}) => 'למחוק את הנפח “${name}”?';
  @override
  String get deleteVolumeMessage => 'הנפח וכל הנתונים שבו יימחקו לצמיתות. אי אפשר לבטל פעולה זו.';
  @override
  String deletedVolume({required Object name}) => 'הנפח “${name}” נמחק.';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$he extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'בחירת קובץ workflow…';
  @override
  String get makeVideo => 'יצירת סרטון…';
}

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$he extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'משימה';
  @override
  String get allJobs => 'כל המשימות';
  @override
  String get run => 'הרצת Workflow';
  @override
  String get runAgain => 'הרצה מחדש';
  @override
  String get done => 'סיום';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$he extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'בחירת מאגר קוד…';
  @override
  String get changeRepository => 'החלפת מאגר קוד…';
  @override
  String get pick => 'בחרו את המאגר שתיקיית .kinhin/videos/ שלו מכילה את הסרטונים שלכם.';
  @override
  String get videos => 'סרטונים';
  @override
  String get none => 'אין כאן עדיין סרטונים. צרו אחד למטה.';
  @override
  String get newName => 'שם סרטון חדש (ברירת מחדל: launch)';
  @override
  String get create => 'סרטון חדש';
  @override
  String get fast => 'תצוגה מקדימה מהירה';
  @override
  String get build => 'בנייה';
  @override
  String get showMac => 'הצגה ב-Finder';
  @override
  String get searchMusic => 'חיפוש מוזיקה חופשית (CC0 ונחלת הכלל)';
  @override
  String get search => 'חיפוש';
  @override
  String get add => 'הוספה לסרטון';
  @override
  String added({required Object title, required Object video}) => '“${title}” נוסף ל-${video}.';
  @override
  String saved({required Object title, required Object snippet}) =>
      '“${title}” נשמר. הוסיפו זאת לתצורת הסרטון:\n${snippet}';
  @override
  String get licenses => 'הרישיונות הם כפי שהמקור הצהיר. האחריות לשימוש ברצועה היא עליכם.';
  @override
  String get hint => 'בנייה רצה בקונטיינר (Apple container או Docker); הבנייה הראשונה מורידה את אימג\' הווידאו.';
}

// Path: fleet.state
class _Translations$fleet$state$he extends Translations$fleet$state$en {
  _Translations$fleet$state$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'בודק…';
  @override
  String get running => 'פועל';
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
}

// Path: fleet.notes
class _Translations$fleet$notes$he extends Translations$fleet$notes$en {
  _Translations$fleet$notes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'בודק את הצי…';
  @override
  String unreachable({required Object reason}) => 'הצי לא מגיב — ${reason}';
  @override
  String get autoResume => 'החידוש האוטומטי פועל — הצי משתחרר מעצמו כשהתור ריק.';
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
}

// Path: fleet.summary
class _Translations$fleet$summary$he extends Translations$fleet$summary$en {
  _Translations$fleet$summary$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'Host';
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
}
