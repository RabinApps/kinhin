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
  late final _Translations$accounts$he accounts = _Translations$accounts$he._(_root);
  @override
  late final _Translations$fleet$he fleet = _Translations$fleet$he._(_root);
  @override
  late final _Translations$setup$he setup = _Translations$setup$he._(_root);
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

// Path: accounts
class _Translations$accounts$he extends Translations$accounts$en {
  _Translations$accounts$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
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

// Path: setup
class _Translations$setup$he extends Translations$setup$en {
  _Translations$setup$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) =>
      'שלב ${n} מתוך ${total} — ${title}';
  @override
  late final _Translations$setup$steps$he steps = _Translations$setup$steps$he._(_root);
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
  String notSaved({required Object reason}) => 'לא נשמר — ${reason}';
  @override
  late final _Translations$setup$review$he review = _Translations$setup$review$he._(_root);
  @override
  late final _Translations$setup$runsOn$he runsOn = _Translations$setup$runsOn$he._(_root);
  @override
  late final _Translations$setup$tune$he tune = _Translations$setup$tune$he._(_root);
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
  String tokenNotSaved({required Object reason}) => 'לא ניתן לשמור את הטוקן — ${reason}';
  @override
  String notSaved({required Object reason}) => 'לא נשמר — ${reason}';
  @override
  String notRemoved({required Object reason}) => 'לא ניתן להסיר — ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$he extends Translations$accounts$card$en {
  _Translations$accounts$card$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => 'כתובת שרת ${forge}';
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
  String get pastePersonal => 'הדביקו personal access token';
  @override
  String get add => 'הוספת חשבון';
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
}

// Path: accounts.needs
class _Translations$accounts$needs$he extends Translations$accounts$needs$en {
  _Translations$accounts$needs$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'הרשאות טוקן נדרשות';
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
  String label({required Object reasons}) => 'עדיין אי אפשר להמשיך: ${reasons}';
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
      'הכנת אימג\' macOS מורידה ומאחסנת כ-${gb} GB ולוקחת בערך ${time}, פעם אחת. אפשר להפעיל את הצי בזמן שהיא רצה: היא נמשכת ברקע ומשימות macOS מתחילות כשהיא מסתיימת. סביבות Linux קטנות הרבה יותר.';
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
  String get stopped => 'מותקן, אך השירות שלו לא פועל';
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
      'אימג\':  עדיין בהכנה (כ-${gb} GB). ההכנה נמשכת ברקע; משימות macOS יתחילו כשתסתיים.';
  @override
  String capacity({required Object shares}) => 'קיבולת:  ${shares}';
  @override
  String get needed => 'עדיין נדרש:';
  @override
  String get autostart => 'הפעל את הצי אוטומטית בהתחברות';
  @override
  late final _Translations$setup$review$labels$he labels = _Translations$setup$review$labels$he._(_root);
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
  late final _Translations$setup$tune$single$he single = _Translations$setup$tune$single$he._(_root);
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

// Path: accounts.status.stored
class _Translations$accounts$status$stored$he extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הטוקן נשמר ב-Keychain שלכם ✓ — הדביקו חדש רק כדי להחליף אותו.';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$he extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'שגיאת Keychain — ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$he extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'השתמשו ב-owner/name למאגר אחד, או רק בשם ארגון כדי לשרת כל מאגר בו. הטוקן נשמר ב-Keychain שלכם, לעולם לא בקובץ. GitHub מתארח כברירת מחדל ב-github.com. הוסיפו host ארגוני רק עבור GHES‏ (https://github.example.com) או GHEC data residency‏ (https://acme.ghe.com).';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$he extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'השתמשו בנתיב למאגר קוד (או פרויקט) אחד, או בשם קבוצה/ארגון כדי לשרת את כל מה שמתחתיו. הטוקן נשמר ב-Keychain שלכם, לעולם לא בקובץ.';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$he extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הכנת ה-Mac הזה';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$he extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'הפעילו אחת כדי להריץ workflows של Linux. בלי tart, זה כל מה שצריך.';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$he extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) =>
      'tart לא מותקן, ולכן ${runtime} מופעל למשימות Linux. אפשר לשנות זאת למטה בכל עת.';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$he extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer =>
      'בידוד ברמת VM, ללא daemon, צפיפות גבוהה, 8 GB לכל מופע — אימג\' מבוסס Debian/Ubuntu בלבד, ללא amd64, בטא.';
  @override
  String get docker =>
      'הצפיפות הגבוהה ביותר אם ספק Docker כבר פועל; amd64 בהדמיה עם הסתייגויות JIT/Go/Java/.NET; kernel משותף.';
  @override
  String get tart =>
      'שליטה מלאה: ה-distro שלכם, מודולי kernel, sudo ממושך; הצפיפות הנמוכה ביותר, 50 GB לכל מופע, דורש ISO או אימג\' שפורסם.';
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
  String get image => 'אימג\'';
  @override
  String get capacity => 'קיבולת';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$he extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      'רק סביבה אחת מופעלת, ולכן אין מה לחלק. הפעילו נוספת בשלב הקודם (Docker, Apple container או tart) כדי לחלק את קיבולת ה-Mac הזה.';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$he extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$he._(TranslationsHe root) : this._root = root, super.internal(root);

  final TranslationsHe _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'כבוי כברירת מחדל: קובץ במאגר קובע מה מותקן ב-Mac הזה.';
}
