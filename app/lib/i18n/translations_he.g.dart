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
  late final _Translations$fleet$he fleet = _Translations$fleet$he._(_root);
  @override
  late final _Translations$settings$he settings = _Translations$settings$he._(_root);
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
  late final _Translations$settings$language$he language = _Translations$settings$language$he._(_root);
  @override
  late final _Translations$settings$launch$he launch = _Translations$settings$launch$he._(_root);
  @override
  late final _Translations$settings$commandLine$he commandLine = _Translations$settings$commandLine$he._(_root);
  @override
  late final _Translations$settings$files$he files = _Translations$settings$files$he._(_root);
  @override
  late final _Translations$settings$telemetry$he telemetry = _Translations$settings$telemetry$he._(_root);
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

// Path: settings.language
class _Translations$settings$language$he extends Translations$settings$language$en {
  _Translations$settings$language$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'שפה';
}

// Path: settings.launch
class _Translations$settings$launch$he extends Translations$settings$launch$en {
  _Translations$settings$launch$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הפעלה';
  @override
  String get startFleet => 'הפעל את הצי בהתחברות';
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
  String get notBundled => 'זמין ב-kinhin.app המותקן.';
  @override
  String get needsMove => 'יש להעביר קודם את kinhin לתיקיית היישומים.';
  @override
  String get install => 'התקנת כלי שורת הפקודה';
  @override
  String get useThisCopy => 'להשתמש בעותק הזה';
  @override
  String get pathHint => 'אם מסוף לא מוצא את kinhin, יש להוסיף את ~/.local/bin ל-PATH.';
}

// Path: settings.files
class _Translations$settings$files$he extends Translations$settings$files$en {
  _Translations$settings$files$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'קבצים';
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

// Path: settings.webhook
class _Translations$settings$webhook$he extends Translations$settings$webhook$en {
  _Translations$settings$webhook$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'שם';
  @override
  String get defaultSeverity => 'ברירת מחדל';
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
  String get installed => 'מותקן';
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
  String get uninstallHint => 'הסרת ההתקנה עוצרת את הצי. kinhin יתקין את ה-daemon שוב בפתיחה הבאה.';
  @override
  String get confirmTitle => 'להסיר את ה-daemon?';
  @override
  String get confirmMessage =>
      'הצי ייעצר, המכונות הווירטואליות יימחקו ומשימות רצות יבוטלו. kinhin יתקין את ה-daemon שוב בפתיחה הבאה.';
  @override
  String get confirm => 'הסר התקנה';
  @override
  String get binaryMissing =>
      'ה-LaunchAgent של ה-daemon מותקן אך הקובץ הבינארי שלו חסר — הריצו `kinhin daemon uninstall` כדי להסיר אותו';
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
  String get users => 'משתמשי ארגז החול';
  @override
  String get ready => 'מותקן';
  @override
  String get notInstalled => 'לא מותקן';
  @override
  String get needsAttention => 'דורש טיפול';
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
  String get preparing => 'מכין את האיפוס…';
  @override
  String get scopeTitle => 'איפוס kinhin';
  @override
  String get scopeMessage => 'בחרו מה למחוק. במסך הבא יופיע בדיוק מה יימחק — אי אפשר לבטל פעולה זו.';
  @override
  String get next => 'המשך';
  @override
  String planTitle({required Object scope}) => 'לאפס את kinhin — ${scope}?';
  @override
  String get wordTitle => 'הקלידו reset לאישור';
  @override
  String get wordMessage => 'kinhin ימחק לצמיתות את כל מה שמופיע למעלה. אין ביטול ושום דבר לא נשמר.';
  @override
  String wordHint({required Object word}) => 'הקלידו ${word}';
  @override
  String get erase => 'מחיקה';
  @override
  late final _Translations$settings$reset$scopes$he scopes = _Translations$settings$reset$scopes$he._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$he extends Translations$settings$feedback$en {
  _Translations$settings$feedback$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'משוב';
}

// Path: settings.support
class _Translations$settings$support$he extends Translations$settings$support$en {
  _Translations$settings$support$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'תמיכה ב-kinhin';
  @override
  String get open => 'תמיכה ב-kinhin…';
  @override
  String get message => 'kinhin חינמי ונבנה על ידי מפתח אחד. תרומות ונותני חסות מחזיקים אותו בחיים.';
  @override
  String get wantLogo => 'רוצים את הלוגו שלכם כאן?';
  @override
  String get becomeSponsor => 'להיות נותן חסות';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$he extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'משתמשי ארגז החול';
}
