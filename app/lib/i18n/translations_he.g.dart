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
  late final _Translations$runtimesPage$he runtimesPage = _Translations$runtimesPage$he._(_root);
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

// Path: runtimesPage
class _Translations$runtimesPage$he extends Translations$runtimesPage$en {
  _Translations$runtimesPage$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$he extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'יש בעיה ב-config.yaml — ${reason}. תקנו אותו עם עריכת YAML…';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$he extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => 'מספר מרבי של VM בו-זמנית';
  @override
  String get minRunners => 'הכי פחות נשמרים מוכנים';
  @override
  String get runnersPerVm => 'משימות לכל VM';
  @override
  String get autoResume => 'לחדש מעצמו כשהתור ריק';
  @override
  String get ephemeral => 'VM חדש לכל משימה (מומלץ)';
  @override
  String get cpuCores => 'ליבות CPU';
  @override
  String get memory => 'זיכרון (GB)';
  @override
  String get sharesMacOs =>
      'עבודות חולקות כל VM של macOS במצב strict כמשתמשי אורח נפרדים ללא sudo, בלי גבול VM ביניהן. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
  @override
  String heldByAccounts({required Object names}) =>
      'מוגבל ל-1: ${names} לא יכול לחלוק VM במצב strict, ולכן כל VM וכל קונטיינר מקבל עבודה אחת.';
  @override
  String get noMacOsVm =>
      'מוגבל ל-1: במצב strict משותפות רק מכונות VM של macOS. כל VM של Linux וכל קונטיינר מקבל עבודה אחת.';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$he extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => 'VM מוכנים';
  @override
  String get defaultPoolHint => 'בשימוש על ידי מאגר ברירת המחדל';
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
  String lockShare({required Object name}) => 'נעילת החלק של ${name}';
  @override
  String unlockShare({required Object name}) => 'שחרור נעילת החלק של ${name}';
  @override
  String share({required Object name}) => 'חלק התקציב של ${name}';
  @override
  String percent({required Object name}) => 'אחוז התקציב של ${name}';
  @override
  String summary({required Object parts}) => 'חלוקת קיבולת: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => 'מוגבל ל-${limit} — ${name} נעול.';
  @override
  String cappedMany({required Object limit, required Object names}) => 'מוגבל ל-${limit} — ${names} נעולים.';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$he extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'ברירת מחדל';
  @override
  String enable({required Object name}) => 'הפעלת מאגר ${name}';
  @override
  String get staysOn => 'סביבת ההרצה המוגדרת כברירת מחדל, או סביבה שנתיב משתמש בה, נשארת פעילה.';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$he extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'מותקן ✓';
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
  String removed({required Object name}) =>
      '\'${name}\' הוסר מהתצורה. ה-VM המוכן שלו עדיין בדיסק (tart delete ${name}).';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$he extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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
  String get off => 'כבוי';
  @override
  String get kDefault => 'ברירת מחדל';
  @override
  String defaultNamed({required Object name}) => 'מאגר ברירת מחדל ${name}';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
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
      'עדיין לא נבנה, ולכן המשימות שלו ממתינות. לבנייה: kinhin image prepare --container --pool ${name}';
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
  String get labelsHint => 'לדוגמה linux, big';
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
  String get help =>
      'השארת שדה ריק משתמשת בערך מהמקטע container:. דגלי ההרצה מקבלים ארגומנט אחד בכל שורה. ה-runners של המאגר נושאים גם את התווית kinhin-container-<name>; בונים את האימג׳ שלו עם kinhin image prepare --container --pool <name>.';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$he problem =
      _Translations$runtimesPage$poolSheet$problem$he._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$he extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ניתובים';
  @override
  String get add => 'הוספת ניתוב…';
  @override
  String get none => 'אין נתיבים — כל משימה משתמשת במאגר ברירת המחדל.';
  @override
  String removeNamed({required Object pattern}) => 'הסרת הניתוב ${pattern}';
  @override
  String get defaultHelp => 'מאגר ברירת המחדל גם שומר על החלק שהאחרים משאירים.';
  @override
  String unmatched({required Object name}) => 'משימות ללא התאמה ← ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$he extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  או  acme/api@Workflow Name';
  @override
  String get runtime => 'סביבת הרצה';
  @override
  String get consentMac => 'Host בלבד: להריץ את הקוד של המאגר הזה ישירות ב-Mac שלי, ללא בידוד';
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
  String get copyCommand => 'העתקת הפקודה';
  @override
  String get copied => 'הועתק';
  @override
  String get install => 'התקנה';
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
  String get tart => 'Tart (VM של Linux)';
  @override
  String get containerSummary =>
      'בידוד ברמת VM, ללא daemon, צפיפות גבוהה, 8 GB לכל מופע — אימג\' מבוסס Debian/Ubuntu בלבד, ללא amd64, בטא.';
  @override
  String get dockerSummary =>
      'הצפיפות הגבוהה ביותר אם ספק Docker כבר פועל; amd64 בהדמיה עם הסתייגויות JIT/Go/Java/.NET; kernel משותף.';
  @override
  String get tartSummary =>
      'שליטה מלאה: ה-distro שלכם, מודולי kernel, sudo ממושך; הצפיפות הנמוכה ביותר, 50 GB לכל מופע, דורש ISO או אימג\' שפורסם.';
  @override
  String get containerNeeds => 'Apple container CLI (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop, OrbStack או colima';
  @override
  String get tartNeeds => 'tart (גם עבור VM של macOS)';
  @override
  String get useIt => 'שימוש';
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
  String get badCpus => 'מספר המעבדים חייב להיות מספר שלם, 1 או יותר.';
  @override
  String get badMemory => 'הזיכרון חייב להיות מספר שלם של GB, 1 או יותר.';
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
}
