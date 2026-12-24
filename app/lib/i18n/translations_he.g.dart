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
  late final _Translations$pipeline$he pipeline = _Translations$pipeline$he._(_root);
  @override
  late final _Translations$tools$he tools = _Translations$tools$he._(_root);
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
  @override
  String get daemonBadge => 'daemon ברקע';
  @override
  late final _Translations$fleet$eta$he eta = _Translations$fleet$eta$he._(_root);
}

// Path: pipeline
class _Translations$pipeline$he extends Translations$pipeline$en {
  _Translations$pipeline$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Pipeline';
  @override
  late final _Translations$pipeline$states$he states = _Translations$pipeline$states$he._(_root);
  @override
  String get thisVm => 'ה-VM הזה';
  @override
  String get loading => 'טוען…';
  @override
  String get none => 'אין משימה שרצה על ה-VM הזה.';
  @override
  String get ended => 'המשימה הזו הסתיימה; מוצג המצב האחרון הידוע שלה.';
  @override
  String jobsOnly({required Object forge}) => '${forge} מדווח על משימות, לא על שלבים בודדים.';
  @override
  String get wholeJob => 'פלט המשימה כולה';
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
  String get openInBrowser => 'פתיחה בדפדפן';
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
  String get requeue => 'לא ניתן להחזיר את המשימות לתור';
  @override
  String get skip => 'לא ניתן לדלג על המשימות בתור';
}

// Path: fleet.notes
class _Translations$fleet$notes$he extends Translations$fleet$notes$en {
  _Translations$fleet$notes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'בודק את הצי…';
  @override
  String get autoResume => 'החידוש האוטומטי פועל — הצי משתחרר מעצמו כשהתור ריק.';
  @override
  String get startDaemon =>
      'גרסה זו של kinhin לא יכולה להתקין את ה-daemon ברקע. הרץ `kinhin daemon` ב-Terminal כדי להפעיל אותו.';
  @override
  String configProblem({required Object reason}) =>
      'שינוי התצורה שלכם נשמר אך לא ניתן היה להחיל אותו: ${reason}. הצי עדיין משתמש בתצורה הקודמת.';
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'הדמון ברקע מריץ את ${daemon}, והיישום הוא ${app}.';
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
  @override
  String get noForges => 'אין פורג\'ים מחוברים — התור תמיד יהיה ריק.';
  @override
  String get pinnedNote =>
      'משימות מוצמדות מקבלות עדיפות על מקום ה־VM הפנוי הבא כשסביבת ההרצה שלהן יכולה לקבל אחד. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
  @override
  String get dragNote =>
      'גררו משימות מוצמדות כדי לקבוע לאיזו סביבת הרצה תהיה עדיפות על מקום ה־VM הפנוי הבא. ה־forge ממשיך לבחור איזו משימה הרצן ייקח.';
}

// Path: fleet.eta
class _Translations$fleet$eta$he extends Translations$fleet$eta$en {
  _Translations$fleet$eta$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'כבוי';
}

// Path: pipeline.states
class _Translations$pipeline$states$he extends Translations$pipeline$states$en {
  _Translations$pipeline$states$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get running => 'פועל';
  @override
  String get cancelled => 'בוטל';
}

// Path: tools.workflow
class _Translations$tools$workflow$he extends Translations$tools$workflow$en {
  _Translations$tools$workflow$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'בחירת קובץ workflow…';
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
  String get running => 'פועל';
  @override
  String partial({required Object n}) => 'חלקי — ${n} דולגו כלא נתמכים';
  @override
  String failedJobs({required Object n}) => '${n} נכשלו';
}

// Path: tools.video
class _Translations$tools$video$he extends Translations$tools$video$en {
  _Translations$tools$video$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get fast => 'תצוגה מקדימה מהירה';
  @override
  String get build => 'בנייה';
  @override
  String get imageNote => 'בנייה רצה בקונטיינר (Apple container או Docker); הבנייה הראשונה מורידה את אימג\' הווידאו.';
  @override
  String get searchHint => 'חיפוש מוזיקה חופשית (CC0 ונחלת הכלל)';
  @override
  String get search => 'חיפוש';
  @override
  String get addToVideo => 'הוספה לסרטון';
  @override
  String added({required Object title, required Object video}) => '“${title}” נוסף ל-${video}.';
  @override
  String saved({required Object title, required Object lines}) =>
      '“${title}” נשמר. הוסיפו זאת לתצורת הסרטון:\n${lines}';
  @override
  String get license => 'הרישיונות הם כפי שהמקור הצהיר. האחריות לשימוש ברצועה היא עליכם.';
}
