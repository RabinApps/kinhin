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
  late final _Translations$isolation$he isolation = _Translations$isolation$he._(_root);
  @override
  late final _Translations$toolchains$he toolchains = _Translations$toolchains$he._(_root);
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
  String get copied => 'הועתק';
  @override
  String copyNamed({required Object name}) => 'העתקת ${name}';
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

// Path: isolation
class _Translations$isolation$he extends Translations$isolation$en {
  _Translations$isolation$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'פתיחת config.yaml';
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

// Path: toolchains
class _Translations$toolchains$he extends Translations$toolchains$en {
  _Translations$toolchains$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
}

// Path: isolation.reach
class _Translations$isolation$reach$he extends Translations$isolation$reach$en {
  _Translations$isolation$reach$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'למה משימה בארגז חול עדיין יכולה להגיע';
  @override
  String get ownUser => 'כמשתמש שלך (`isolation: shared`)';
  @override
  String get ownUserText =>
      'המשתנים והארגומנטים של התוכניות האחרות שלך, וקבצים מחוץ לתיקיית הבית שלך, כמו /Applications, ‏/opt ו-/usr/local.';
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
      'רק המארחים שב-`network:`. אפשר לבקש ממארח מורשה אתרים אחרים שהוא מגיש, אלא אם המשימה מגדירה `inspect_tls: true`.';
  @override
  String get closed => 'נסגר';
  @override
  String get closedText => 'זיכרון משותף נדחה, ו-hook של git שמשימה שותלת נשאר בתוך ההרצה שלה.';
  @override
  String get guide => 'לקריאת מדריך הבידוד';
}

// Path: isolation.levels
class _Translations$isolation$levels$he extends Translations$isolation$levels$en {
  _Translations$isolation$levels$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get unsetMeans =>
      'כשלא מוגדר, המצב הוא strict: כל runner מטפל בעבודה אחת, יהיה מקורה אשר יהיה. בחשבון עם מאגרים רבים, רק `isolation:` של החשבון או ברמה העליונה יכול להקל.';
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
  String get trust => '`shared` או `none` פירושם שאתם סומכים על כל מה שהחשבון הזה מריץ.';
}

// Path: isolation.runners
class _Translations$isolation$runners$he extends Translations$isolation$runners$en {
  _Translations$isolation$runners$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get subtitle =>
      'משימה בוחרת אחד באמצעות `profile:`, ומוסיפה מארחים באמצעות `network:` ונתיבים באמצעות `allow_read:`.';
  @override
  String get stillReadable => 'עדיין אפשר לקרוא את התיקייה של ההרצה, את הכלים שלה ואת מה שמצוין ב-`allow_read:`.';
  @override
  String get sharedTemp => 'פרופיל זה פותח את התיקייה הזמנית המשותפת ליישומים שלך: להשתמש בו רק לקוד מהימן.';
}

// Path: isolation.cache
class _Translations$isolation$cache$he extends Translations$isolation$cache$en {
  _Translations$isolation$cache$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get copyCommand => 'העתקת הפקודה';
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
  String get unisolated => 'לא מבודד';
  @override
  String get blocksSimulator => 'מכשיר ה-iOS Simulator';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$he extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String baseImage({required Object name}) => 'אימג\' בסיס: ${name}';
  @override
  late final _Translations$toolchains$repos$source$he source = _Translations$toolchains$repos$source$he._(_root);
  @override
  late final _Translations$toolchains$repos$detail$he detail = _Translations$toolchains$repos$detail$he._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$he extends Translations$toolchains$images$en {
  _Translations$toolchains$images$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => 'שימוש אחרון ${when}';
  @override
  String get repoFileTitle => 'אימג\'ים מקבצי .kinhin/config.yml';
  @override
  String get repoFileSubtitle =>
      'אימג\'ים נגזרים שאף רשימת toolchains קבועה לא מסבירה. הגרסאות שלהם הגיעו מקבצי המאגר בזמן המשימה.';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$he extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'אימג\'';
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
  String get defaultImage => 'ברירת מחדל';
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
  String get home => 'לא יכול לקרוא את תיקיית הבית או כרכים אחרים';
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
