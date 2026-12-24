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
  late final _Translations$tasks$he tasks = _Translations$tasks$he._(_root);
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
  String get stopped =>
      'ה-daemon של kinhin אינו פועל, ולכן אף משימה מתוזמנת לא תתחיל. כשהדמון חוזר, ריצות שהוחמצו פועלות לפי הגדרת החמצה של כל משימה.';
  @override
  String get openDaemonSettings => 'פתיחת הגדרות הדמון';
  @override
  String get readOnly => 'המשימות לקריאה בלבד עד שהדמון חוזר.';
  @override
  String get openConfig => 'פתיחת config.yaml';
  @override
  late final _Translations$tasks$empty$he empty = _Translations$tasks$empty$he._(_root);
  @override
  String caughtUp({required Object name}) => 'ריצה מתוזמנת הוחמצה. ${name} רצה פעם אחת כדי להשלים פערים.';
  @override
  String missedRun({required Object name}) => '${name} החמיצה ריצה מתוזמנת בזמן ש-kinhin לא היה פועל.';
  @override
  String get seeRun => 'הצגת ריצה';
  @override
  late final _Translations$tasks$tiles$he tiles = _Translations$tasks$tiles$he._(_root);
  @override
  late final _Translations$tasks$list$he list = _Translations$tasks$list$he._(_root);
  @override
  String get back => '‹ כל המשימות';
  @override
  String get runNow => 'הרצה עכשיו';
  @override
  String get edit => 'עריכה…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · הריצה הבאה ${time}';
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
  late final _Translations$tasks$form$he form = _Translations$tasks$form$he._(_root);
  @override
  late final _Translations$tasks$command$he command = _Translations$tasks$command$he._(_root);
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
      '${sandboxed} בארגז חול · ${vm} ב-VM · ${unisolated} ללא בידוד';
  @override
  String docker({required Object n}) => '${n} ב-Docker';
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
  String get on => 'מופעל';
  @override
  String schedule({required Object name}) => 'תזמון ${name}';
  @override
  String unisolated({required Object name}) => '${name} אינה מבודדת: היא רצה כהמשתמש שלך ללא ארגז חול.';
  @override
  String cannotRunMac({required Object name}) =>
      'לא ניתן להריץ את ${name}: ב-Mac,‏ isolation strict אינו מאפשר Docker. הגדירו את runtime ל-tart, ל-container או ל-sandboxed, או את isolation ל-shared, בקובץ config.yaml.';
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
  String get never =>
      'טרם נבדק. בדיקה מפעילה פעם אחת את ה-VM, הקונטיינר או ארגז החול של המשימה ומריצה את הפקודה כפי שנכתבה.';
  @override
  String get found => 'נמצא';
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
}

// Path: tasks.log
class _Translations$tasks$log$he extends Translations$tasks$log$en {
  _Translations$tasks$log$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'יומן';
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
  String get stored => 'שמור';
  @override
  String get missing => 'חסר';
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

// Path: tasks.form
class _Translations$tasks$form$he extends Translations$tasks$form$en {
  _Translations$tasks$form$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => 'משימה חדשה';
  @override
  String get add => 'הוספת משימה';
  @override
  late final _Translations$tasks$form$source$he source = _Translations$tasks$form$source$he._(_root);
  @override
  String get task => 'משימה';
  @override
  String get name => 'שם';
  @override
  String get command => 'פקודה או סקריפט';
  @override
  String get schedule => 'תזמון';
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
  String get item => 'פריט Keychain';
  @override
  String get addSecret => 'הוספת סוד';
  @override
  String get removeSecret => 'הסרת סוד';
  @override
  String get secretEnvDocker => 'משימת Docker מקבלת את הסודות שלה כקבצים בלבד. כדי להשתמש ב-Env, בחרו VM או ארגז חול.';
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
  String get command => 'פקודה';
  @override
  String get isolation => 'בידוד';
  @override
  String get timeout => 'פסק זמן';
  @override
  String get run => 'הרצה';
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
  String get help =>
      'kinhin קורא את מניפסטי התיקייה, או את שורת ה-shebang והפקודות של הסקריפט, וממלא את המשימה. VM של runner אינו רואה תיקייה של ה-Mac הזה, ולכן סקריפט מועתק אל המשימה.';
  @override
  String get reading => 'קורא את המקור…';
  @override
  String get language => 'שפה';
  @override
  String get detected => 'זוהה';
  @override
  String called({required Object command}) => 'הסקריפט קורא ל-${command}';
  @override
  String get noTools => 'לא זוהה כלי; הפקודה שלמטה היא נקודת פתיחה.';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$he extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => 'כל משתנה סביבה צריך שם.';
}
