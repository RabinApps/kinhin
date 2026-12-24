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
class TranslationsJa extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsJa({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       _meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.ja,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <ja>.
  final TranslationMetadata<AppLocale, Translations> _meta;
  @override
  TranslationMetadata<AppLocale, Translations> get $meta => _meta;

  late final TranslationsJa _root = this; // ignore: unused_field

  @override
  TranslationsJa $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) =>
      TranslationsJa(meta: meta ?? this.$meta);

  // Translations
  @override
  late final _Translations$sections$ja sections = _Translations$sections$ja._(_root);
  @override
  late final _Translations$shell$ja shell = _Translations$shell$ja._(_root);
  @override
  late final _Translations$common$ja common = _Translations$common$ja._(_root);
  @override
  late final _Translations$runtimes$ja runtimes = _Translations$runtimes$ja._(_root);
  @override
  late final _Translations$phases$ja phases = _Translations$phases$ja._(_root);
  @override
  late final _Translations$daemonStart$ja daemonStart = _Translations$daemonStart$ja._(_root);
  @override
  late final _Translations$jobs$ja jobs = _Translations$jobs$ja._(_root);
  @override
  late final _Translations$accounts$ja accounts = _Translations$accounts$ja._(_root);
  @override
  late final _Translations$diagnostics$ja diagnostics = _Translations$diagnostics$ja._(_root);
  @override
  late final _Translations$fleet$ja fleet = _Translations$fleet$ja._(_root);
  @override
  late final _Translations$intents$ja intents = _Translations$intents$ja._(_root);
  @override
  late final _Translations$isolation$ja isolation = _Translations$isolation$ja._(_root);
  @override
  late final _Translations$menu$ja menu = _Translations$menu$ja._(_root);
  @override
  late final _Translations$pipeline$ja pipeline = _Translations$pipeline$ja._(_root);
  @override
  late final _Translations$runtimesPage$ja runtimesPage = _Translations$runtimesPage$ja._(_root);
  @override
  late final _Translations$settings$ja settings = _Translations$settings$ja._(_root);
  @override
  late final _Translations$setup$ja setup = _Translations$setup$ja._(_root);
  @override
  late final _Translations$system$ja system = _Translations$system$ja._(_root);
  @override
  late final _Translations$tasks$ja tasks = _Translations$tasks$ja._(_root);
  @override
  late final _Translations$toolchains$ja toolchains = _Translations$toolchains$ja._(_root);
  @override
  late final _Translations$tools$ja tools = _Translations$tools$ja._(_root);
  @override
  late final _Translations$tray$ja tray = _Translations$tray$ja._(_root);
}

// Path: sections
class _Translations$sections$ja extends Translations$sections$en {
  _Translations$sections$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get fleet => 'フリート';
  @override
  String get tasks => 'タスク';
  @override
  String get runtimes => 'ランタイム';
  @override
  String get accounts => 'アカウント';
  @override
  String get toolchains => 'ツールチェーン';
  @override
  String get isolation => '分離';
  @override
  String get settings => '設定';
}

// Path: shell
class _Translations$shell$ja extends Translations$shell$en {
  _Translations$shell$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get showSidebar => 'サイドバーを表示';
  @override
  String get hideSidebar => 'サイドバーを隠す';
  @override
  String get sidebarNeedsRoom => 'ウインドウを広げるとサイドバーを表示できます';
  @override
  String notResponding({required Object reason}) => 'フリートが応答しません — ${reason}';
}

// Path: common
class _Translations$common$ja extends Translations$common$en {
  _Translations$common$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get cancel => 'キャンセル';
  @override
  String get ok => 'OK';
  @override
  String get dismiss => '却下';
  @override
  String get delete => '削除';
  @override
  String get save => '保存';
  @override
  String get back => '戻る';
  @override
  String get close => '閉じる';
  @override
  String get copy => 'コピー';
  @override
  String get copied => 'コピーしました';
  @override
  String copyNamed({required Object name}) => '${name} をコピー';
  @override
  String deleteNamed({required Object name}) => '${name} を削除';
  @override
  String get working => '処理中';
  @override
  String get add => '追加';
  @override
  String get remove => '削除';
  @override
  String get edit => '編集';
  @override
  String get retry => '再試行';
  @override
  String get refresh => '更新';
  @override
  String get apply => '適用';
  @override
  String get revert => '元に戻す';
  @override
  String get showValue => '値を表示';
  @override
  String get hideValue => '値を隠す';
}

// Path: runtimes
class _Translations$runtimes$ja extends Translations$runtimes$en {
  _Translations$runtimes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get docker => 'Docker';
  @override
  String get host => 'ホスト';
}

// Path: phases
class _Translations$phases$ja extends Translations$phases$en {
  _Translations$phases$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get failed => '失敗';
}

// Path: daemonStart
class _Translations$daemonStart$ja extends Translations$daemonStart$en {
  _Translations$daemonStart$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get stillStarting => 'バックグラウンドデーモンはまだ起動中です。1 分後に kinhin を開き直してください。';
  @override
  String failed({required Object reason}) => 'kinhin はバックグラウンドデーモンを起動できませんでした: ${reason}';
  @override
  String get noAnswer => '応答がありません';
  @override
  String get needsMove => 'kinhin はバックグラウンドデーモンを起動できませんでした。kinhin をアプリケーションフォルダに移動してから開き直してください。';
}

// Path: jobs
class _Translations$jobs$ja extends Translations$jobs$en {
  _Translations$jobs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => '完了しました。';
  @override
  String byHand({required Object command}) => '\nTerminal でも実行できます: ${command}';
  @override
  String get cancelled => 'キャンセルしました。';
}

// Path: accounts
class _Translations$accounts$ja extends Translations$accounts$en {
  _Translations$accounts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$picker$ja picker = _Translations$accounts$picker$ja._(_root);
  @override
  late final _Translations$accounts$status$ja status = _Translations$accounts$status$ja._(_root);
  @override
  late final _Translations$accounts$card$ja card = _Translations$accounts$card$ja._(_root);
  @override
  late final _Translations$accounts$scopeLabel$ja scopeLabel = _Translations$accounts$scopeLabel$ja._(_root);
  @override
  late final _Translations$accounts$scopeHint$ja scopeHint = _Translations$accounts$scopeHint$ja._(_root);
  @override
  late final _Translations$accounts$serverHint$ja serverHint = _Translations$accounts$serverHint$ja._(_root);
  @override
  late final _Translations$accounts$removal$ja removal = _Translations$accounts$removal$ja._(_root);
  @override
  late final _Translations$accounts$more$ja more = _Translations$accounts$more$ja._(_root);
  @override
  late final _Translations$accounts$needs$ja needs = _Translations$accounts$needs$ja._(_root);
}

// Path: diagnostics
class _Translations$diagnostics$ja extends Translations$diagnostics$en {
  _Translations$diagnostics$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$diagnostics$panes$ja panes = _Translations$diagnostics$panes$ja._(_root);
  @override
  late final _Translations$diagnostics$health$ja health = _Translations$diagnostics$health$ja._(_root);
  @override
  late final _Translations$diagnostics$checks$ja checks = _Translations$diagnostics$checks$ja._(_root);
  @override
  late final _Translations$diagnostics$posture$ja posture = _Translations$diagnostics$posture$ja._(_root);
  @override
  late final _Translations$diagnostics$healing$ja healing = _Translations$diagnostics$healing$ja._(_root);
  @override
  late final _Translations$diagnostics$outcomes$ja outcomes = _Translations$diagnostics$outcomes$ja._(_root);
  @override
  late final _Translations$diagnostics$keychain$ja keychain = _Translations$diagnostics$keychain$ja._(_root);
  @override
  late final _Translations$diagnostics$logs$ja logs = _Translations$diagnostics$logs$ja._(_root);
  @override
  late final _Translations$diagnostics$suites$ja suites = _Translations$diagnostics$suites$ja._(_root);
  @override
  late final _Translations$diagnostics$benchmarks$ja benchmarks = _Translations$diagnostics$benchmarks$ja._(_root);
  @override
  late final _Translations$diagnostics$containers$ja containers = _Translations$diagnostics$containers$ja._(_root);
  @override
  late final _Translations$diagnostics$tools$ja tools = _Translations$diagnostics$tools$ja._(_root);
}

// Path: fleet
class _Translations$fleet$ja extends Translations$fleet$en {
  _Translations$fleet$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$fleet$state$ja state = _Translations$fleet$state$ja._(_root);
  @override
  late final _Translations$fleet$actions$ja actions = _Translations$fleet$actions$ja._(_root);
  @override
  late final _Translations$fleet$actionNamed$ja actionNamed = _Translations$fleet$actionNamed$ja._(_root);
  @override
  late final _Translations$fleet$actionFailed$ja actionFailed = _Translations$fleet$actionFailed$ja._(_root);
  @override
  late final _Translations$fleet$notes$ja notes = _Translations$fleet$notes$ja._(_root);
  @override
  late final _Translations$fleet$deleteInstance$ja deleteInstance = _Translations$fleet$deleteInstance$ja._(_root);
  @override
  late final _Translations$fleet$summary$ja summary = _Translations$fleet$summary$ja._(_root);
  @override
  late final _Translations$fleet$lane$ja lane = _Translations$fleet$lane$ja._(_root);
  @override
  late final _Translations$fleet$jobs$ja jobs = _Translations$fleet$jobs$ja._(_root);
  @override
  late final _Translations$fleet$queue$ja queue = _Translations$fleet$queue$ja._(_root);
  @override
  String get daemonBadge => 'バックグラウンドデーモン';
  @override
  late final _Translations$fleet$eta$ja eta = _Translations$fleet$eta$ja._(_root);
}

// Path: intents
class _Translations$intents$ja extends Translations$intents$en {
  _Translations$intents$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$intents$status$ja status = _Translations$intents$status$ja._(_root);
  @override
  late final _Translations$intents$pause$ja pause = _Translations$intents$pause$ja._(_root);
  @override
  late final _Translations$intents$resume$ja resume = _Translations$intents$resume$ja._(_root);
  @override
  late final _Translations$intents$start$ja start = _Translations$intents$start$ja._(_root);
  @override
  late final _Translations$intents$stop$ja stop = _Translations$intents$stop$ja._(_root);
  @override
  late final _Translations$intents$vm$ja vm = _Translations$intents$vm$ja._(_root);
  @override
  late final _Translations$intents$diagnosis$ja diagnosis = _Translations$intents$diagnosis$ja._(_root);
  @override
  late final _Translations$intents$autoResume$ja autoResume = _Translations$intents$autoResume$ja._(_root);
  @override
  late final _Translations$intents$doctor$ja doctor = _Translations$intents$doctor$ja._(_root);
}

// Path: isolation
class _Translations$isolation$ja extends Translations$isolation$en {
  _Translations$isolation$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get openConfig => 'config.yaml を開く';
  @override
  late final _Translations$isolation$banner$ja banner = _Translations$isolation$banner$ja._(_root);
  @override
  late final _Translations$isolation$reach$ja reach = _Translations$isolation$reach$ja._(_root);
  @override
  late final _Translations$isolation$levels$ja levels = _Translations$isolation$levels$ja._(_root);
  @override
  late final _Translations$isolation$jobs$ja jobs = _Translations$isolation$jobs$ja._(_root);
  @override
  late final _Translations$isolation$accounts$ja accounts = _Translations$isolation$accounts$ja._(_root);
  @override
  late final _Translations$isolation$runners$ja runners = _Translations$isolation$runners$ja._(_root);
  @override
  late final _Translations$isolation$profile$ja profile = _Translations$isolation$profile$ja._(_root);
  @override
  late final _Translations$isolation$cache$ja cache = _Translations$isolation$cache$ja._(_root);
  @override
  late final _Translations$isolation$engine$ja engine = _Translations$isolation$engine$ja._(_root);
  @override
  late final _Translations$isolation$ownUser$ja ownUser = _Translations$isolation$ownUser$ja._(_root);
  @override
  late final _Translations$isolation$users$ja users = _Translations$isolation$users$ja._(_root);
  @override
  late final _Translations$isolation$host$ja host = _Translations$isolation$host$ja._(_root);
}

// Path: menu
class _Translations$menu$ja extends Translations$menu$en {
  _Translations$menu$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$menu$app$ja app = _Translations$menu$app$ja._(_root);
  @override
  late final _Translations$menu$edit$ja edit = _Translations$menu$edit$ja._(_root);
  @override
  late final _Translations$menu$window$ja window = _Translations$menu$window$ja._(_root);
  @override
  late final _Translations$menu$help$ja help = _Translations$menu$help$ja._(_root);
}

// Path: pipeline
class _Translations$pipeline$ja extends Translations$pipeline$en {
  _Translations$pipeline$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'パイプライン';
  @override
  late final _Translations$pipeline$states$ja states = _Translations$pipeline$states$ja._(_root);
  @override
  String get thisVm => 'この VM';
  @override
  String get loading => '読み込み中…';
  @override
  String get none => 'この VM ではジョブが実行されていません。';
  @override
  String get ended => 'このジョブは完了しました。最後に確認できた状態を表示しています。';
  @override
  String jobsOnly({required Object forge}) => '${forge} はステップ単位ではなく、ジョブ単位で報告します。';
  @override
  String get wholeJob => 'ジョブ全体の出力';
  @override
  String get loadingOutput => '出力を読み込み中…';
  @override
  String get notStarted => 'まだ開始されていません。';
  @override
  String noJobOutput({required Object forge}) => '${forge} には、このジョブの出力がまだありません。';
  @override
  String noStepOutput({required Object forge}) => '${forge} には、このステップの出力がまだありません。';
  @override
  String get noOutput => '出力はまだありません。';
  @override
  String get truncated => '最新の出力のみを表示しています。';
  @override
  String get allJobs => 'すべてのジョブ';
  @override
  String get openInBrowser => 'ブラウザで開く';
}

// Path: runtimesPage
class _Translations$runtimesPage$ja extends Translations$runtimesPage$en {
  _Translations$runtimesPage$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$runtimesPage$configProblem$ja configProblem = _Translations$runtimesPage$configProblem$ja._(
    _root,
  );
  @override
  String get editYaml => 'YAML を編集…';
  @override
  String get updateFailed => 'ルーティング設定を更新できませんでした';
  @override
  String labels({required Object labels}) => 'ラベル: ${labels}';
  @override
  String get thisMac => 'ホスト (この Mac)';
  @override
  String get appleContainer => 'Apple コンテナ';
  @override
  late final _Translations$runtimesPage$capacity$ja capacity = _Translations$runtimesPage$capacity$ja._(_root);
  @override
  late final _Translations$runtimesPage$idle$ja idle = _Translations$runtimesPage$idle$ja._(_root);
  @override
  late final _Translations$runtimesPage$apply$ja apply = _Translations$runtimesPage$apply$ja._(_root);
  @override
  late final _Translations$runtimesPage$split$ja split = _Translations$runtimesPage$split$ja._(_root);
  @override
  late final _Translations$runtimesPage$card$ja card = _Translations$runtimesPage$card$ja._(_root);
  @override
  late final _Translations$runtimesPage$tool$ja tool = _Translations$runtimesPage$tool$ja._(_root);
  @override
  late final _Translations$runtimesPage$image$ja image = _Translations$runtimesPage$image$ja._(_root);
  @override
  late final _Translations$runtimesPage$rebuild$ja rebuild = _Translations$runtimesPage$rebuild$ja._(_root);
  @override
  late final _Translations$runtimesPage$images$ja images = _Translations$runtimesPage$images$ja._(_root);
  @override
  late final _Translations$runtimesPage$tartLinux$ja tartLinux = _Translations$runtimesPage$tartLinux$ja._(_root);
  @override
  late final _Translations$runtimesPage$docker$ja docker = _Translations$runtimesPage$docker$ja._(_root);
  @override
  late final _Translations$runtimesPage$pools$ja pools = _Translations$runtimesPage$pools$ja._(_root);
  @override
  late final _Translations$runtimesPage$poolSheet$ja poolSheet = _Translations$runtimesPage$poolSheet$ja._(_root);
  @override
  late final _Translations$runtimesPage$routes$ja routes = _Translations$runtimesPage$routes$ja._(_root);
  @override
  late final _Translations$runtimesPage$addRoute$ja addRoute = _Translations$runtimesPage$addRoute$ja._(_root);
  @override
  late final _Translations$runtimesPage$editConfig$ja editConfig = _Translations$runtimesPage$editConfig$ja._(_root);
  @override
  late final _Translations$runtimesPage$install$ja install = _Translations$runtimesPage$install$ja._(_root);
  @override
  late final _Translations$runtimesPage$homebrew$ja homebrew = _Translations$runtimesPage$homebrew$ja._(_root);
  @override
  late final _Translations$runtimesPage$linux$ja linux = _Translations$runtimesPage$linux$ja._(_root);
}

// Path: settings
class _Translations$settings$ja extends Translations$settings$en {
  _Translations$settings$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String notSaved({required Object reason}) => '保存しませんでした — ${reason}';
  @override
  String get notApplied => '設定の変更は適用されませんでした';
  @override
  late final _Translations$settings$language$ja language = _Translations$settings$language$ja._(_root);
  @override
  late final _Translations$settings$launch$ja launch = _Translations$settings$launch$ja._(_root);
  @override
  late final _Translations$settings$updates$ja updates = _Translations$settings$updates$ja._(_root);
  @override
  late final _Translations$settings$commandLine$ja commandLine = _Translations$settings$commandLine$ja._(_root);
  @override
  late final _Translations$settings$files$ja files = _Translations$settings$files$ja._(_root);
  @override
  late final _Translations$settings$telemetry$ja telemetry = _Translations$settings$telemetry$ja._(_root);
  @override
  late final _Translations$settings$webhook$ja webhook = _Translations$settings$webhook$ja._(_root);
  @override
  late final _Translations$settings$daemon$ja daemon = _Translations$settings$daemon$ja._(_root);
  @override
  late final _Translations$settings$sandbox$ja sandbox = _Translations$settings$sandbox$ja._(_root);
  @override
  late final _Translations$settings$reset$ja reset = _Translations$settings$reset$ja._(_root);
  @override
  late final _Translations$settings$feedback$ja feedback = _Translations$settings$feedback$ja._(_root);
  @override
  late final _Translations$settings$support$ja support = _Translations$settings$support$ja._(_root);
}

// Path: setup
class _Translations$setup$ja extends Translations$setup$en {
  _Translations$setup$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String header({required Object n, required Object total, required Object title}) => 'ステップ ${n}/${total} — ${title}';
  @override
  late final _Translations$setup$steps$ja steps = _Translations$setup$steps$ja._(_root);
  @override
  late final _Translations$setup$buttons$ja buttons = _Translations$setup$buttons$ja._(_root);
  @override
  String get startFailed => 'フリートを開始できませんでした';
  @override
  late final _Translations$setup$blockers$ja blockers = _Translations$setup$blockers$ja._(_root);
  @override
  late final _Translations$setup$mac$ja mac = _Translations$setup$mac$ja._(_root);
  @override
  late final _Translations$setup$linux$ja linux = _Translations$setup$linux$ja._(_root);
  @override
  late final _Translations$setup$tools$ja tools = _Translations$setup$tools$ja._(_root);
  @override
  late final _Translations$setup$install$ja install = _Translations$setup$install$ja._(_root);
  @override
  String notSaved({required Object reason}) => '保存しませんでした — ${reason}';
  @override
  late final _Translations$setup$review$ja review = _Translations$setup$review$ja._(_root);
  @override
  late final _Translations$setup$runsOn$ja runsOn = _Translations$setup$runsOn$ja._(_root);
  @override
  late final _Translations$setup$tune$ja tune = _Translations$setup$tune$ja._(_root);
}

// Path: system
class _Translations$system$ja extends Translations$system$en {
  _Translations$system$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get needsAttention => 'kinhin の対応が必要です';
  @override
  String get notResponding => 'kinhin フリートが応答しません';
  @override
  String get fixedProblem => 'kinhin が問題を修正しました';
  @override
  String get servingJobs => 'kinhin が CI ジョブを処理中です';
  @override
  late final _Translations$system$failure$ja failure = _Translations$system$failure$ja._(_root);
}

// Path: tasks
class _Translations$tasks$ja extends Translations$tasks$en {
  _Translations$tasks$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'Cron ジョブと 1 回限りのタスクを、それぞれ個別に実行します。';
  @override
  String get newTask => '新しいタスク…';
  @override
  String get stopped => 'kinhin デーモンが実行されていないため、スケジュールされたタスクは開始されません。デーモンが戻ると、逃した実行は各タスクの実行を逃した場合の設定に従います。';
  @override
  String get openDaemonSettings => 'デーモン設定を開く';
  @override
  String get readOnly => 'デーモンが戻るまでタスクは読み取り専用です。';
  @override
  String get openConfig => 'config.yaml を開く';
  @override
  late final _Translations$tasks$empty$ja empty = _Translations$tasks$empty$ja._(_root);
  @override
  String caughtUp({required Object name}) => 'スケジュールされた実行を逃しました。${name} が追いつくために 1 回実行しました。';
  @override
  String missedRun({required Object name}) => 'kinhin が実行されていない間に、${name} がスケジュールされた実行を逃しました。';
  @override
  String get seeRun => '実行を表示';
  @override
  late final _Translations$tasks$gallery$ja gallery = _Translations$tasks$gallery$ja._(_root);
  @override
  late final _Translations$tasks$tiles$ja tiles = _Translations$tasks$tiles$ja._(_root);
  @override
  late final _Translations$tasks$list$ja list = _Translations$tasks$list$ja._(_root);
  @override
  String get back => '‹ すべてのタスク';
  @override
  String get runNow => '今すぐ実行';
  @override
  String runNamed({required Object name}) => '${name} を今すぐ実行';
  @override
  String get edit => '編集…';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · 次回実行 ${time}';
  @override
  late final _Translations$tasks$places$ja places = _Translations$tasks$places$ja._(_root);
  @override
  late final _Translations$tasks$states$ja states = _Translations$tasks$states$ja._(_root);
  @override
  late final _Translations$tasks$triggers$ja triggers = _Translations$tasks$triggers$ja._(_root);
  @override
  late final _Translations$tasks$reasons$ja reasons = _Translations$tasks$reasons$ja._(_root);
  @override
  late final _Translations$tasks$schedule$ja schedule = _Translations$tasks$schedule$ja._(_root);
  @override
  late final _Translations$tasks$overlap$ja overlap = _Translations$tasks$overlap$ja._(_root);
  @override
  late final _Translations$tasks$whenMissed$ja whenMissed = _Translations$tasks$whenMissed$ja._(_root);
  @override
  late final _Translations$tasks$check$ja check = _Translations$tasks$check$ja._(_root);
  @override
  late final _Translations$tasks$history$ja history = _Translations$tasks$history$ja._(_root);
  @override
  late final _Translations$tasks$log$ja log = _Translations$tasks$log$ja._(_root);
  @override
  late final _Translations$tasks$artifacts$ja artifacts = _Translations$tasks$artifacts$ja._(_root);
  @override
  late final _Translations$tasks$settings$ja settings = _Translations$tasks$settings$ja._(_root);
  @override
  late final _Translations$tasks$isolationDetail$ja isolationDetail = _Translations$tasks$isolationDetail$ja._(_root);
  @override
  late final _Translations$tasks$form$ja form = _Translations$tasks$form$ja._(_root);
  @override
  late final _Translations$tasks$command$ja command = _Translations$tasks$command$ja._(_root);
}

// Path: toolchains
class _Translations$toolchains$ja extends Translations$toolchains$en {
  _Translations$toolchains$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$toolchains$guide$ja guide = _Translations$toolchains$guide$ja._(_root);
  @override
  late final _Translations$toolchains$repos$ja repos = _Translations$toolchains$repos$ja._(_root);
  @override
  late final _Translations$toolchains$images$ja images = _Translations$toolchains$images$ja._(_root);
  @override
  late final _Translations$toolchains$inspect$ja inspect = _Translations$toolchains$inspect$ja._(_root);
  @override
  late final _Translations$toolchains$base$ja base = _Translations$toolchains$base$ja._(_root);
  @override
  late final _Translations$toolchains$catalog$ja catalog = _Translations$toolchains$catalog$ja._(_root);
}

// Path: tools
class _Translations$tools$ja extends Translations$tools$en {
  _Translations$tools$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tools$workflow$ja workflow = _Translations$tools$workflow$ja._(_root);
  @override
  late final _Translations$tools$video$ja video = _Translations$tools$video$ja._(_root);
}

// Path: tray
class _Translations$tray$ja extends Translations$tray$en {
  _Translations$tray$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tray$label$ja label = _Translations$tray$label$ja._(_root);
  @override
  String get instances => 'VM';
  @override
  String get noInstances => '  (VM なし)';
  @override
  String taskRunning({required Object name, required Object place}) => '  実行中: ${name} · ${place}';
  @override
  String taskNext({required Object name, required Object when}) => '  次回: ${name} · ${when}';
  @override
  String taskFailed({required Object name, required Object time}) => '  前回の失敗: ${name} · ${time}';
  @override
  String get notScheduled => '  スケジュールなし — デーモンが実行されていません';
  @override
  String get runTask => 'タスクを実行';
  @override
  String get runFailed => '実行を要求できませんでした';
  @override
  String get openTasks => 'タスクを開く…';
  @override
  String get open => 'kinhin を開く';
  @override
  String get setup => 'セットアップ…';
  @override
  String get settings => '設定…';
  @override
  String get start => 'フリートを開始';
  @override
  String get stop => 'フリートを停止';
  @override
  String get pause => 'フリートを一時停止';
  @override
  String get resume => 'フリートを再開';
  @override
  String update({required Object version}) => 'アップデートがあります — kinhin ${version}…';
  @override
  String version({required Object version}) => 'kinhin ${version}';
  @override
  String upToDate({required Object version}) => '  kinhin ${version} (最新です)';
  @override
  String get logs => 'ログを開く';
  @override
  String get support => 'kinhin を支援…';
  @override
  String get quit => '終了';
}

// Path: accounts.picker
class _Translations$accounts$picker$ja extends Translations$accounts$picker$en {
  _Translations$accounts$picker$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'コードはどこにありますか?';
  @override
  String get hint => 'kinhin が処理するフォージをすべて選択してください。それぞれ下に専用のカードが表示されます。';
  @override
  String get experimental => '実験的';
}

// Path: accounts.status
class _Translations$accounts$status$ja extends Translations$accounts$status$en {
  _Translations$accounts$status$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notConnected => 'まだ接続されていません。';
  @override
  String get noToken => 'トークンがまだありません — 貼り付けて接続してください。';
  @override
  late final _Translations$accounts$status$stored$ja stored = _Translations$accounts$status$stored$ja._(_root);
  @override
  late final _Translations$accounts$status$locked$ja locked = _Translations$accounts$status$locked$ja._(_root);
  @override
  String needsServer({required Object forge}) => '先に ${forge} のサーバアドレスを入力してください。';
  @override
  String get needsToken => '先にトークンを貼り付けてください。';
  @override
  String get checking => 'トークンを確認中…';
  @override
  String refused({required Object reason, required Object needs}) => 'そのトークンは使用できませんでした — ${reason}\n必要な権限 — ${needs}';
  @override
  String connected({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
    n,
    other: '接続しました ✓ — ${n} 件のリポジトリが表示されています。下から 1 つ選択してください。',
  );
  @override
  String serving({required Object scope}) => '${scope} を処理中 ✓';
  @override
  String servingOn({required Object forge, required Object scope}) => '${forge} の ${scope} を処理中 ✓';
  @override
  String tokenNotSaved({required Object reason}) => 'トークンを保存できませんでした — ${reason}';
  @override
  String notSaved({required Object reason}) => '保存しませんでした — ${reason}';
  @override
  String notRemoved({required Object reason}) => '削除できませんでした — ${reason}';
}

// Path: accounts.card
class _Translations$accounts$card$ja extends Translations$accounts$card$en {
  _Translations$accounts$card$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String serverOf({required Object forge}) => '${forge} サーバアドレス';
  @override
  String tokenOf({required Object name}) => '${name} アクセストークン';
  @override
  String pasteToken({required Object forge}) => '${forge} アクセストークンを貼り付け';
  @override
  String get connect => '接続';
  @override
  String get replace => '置き換え';
  @override
  String get connectFirst => '先に接続してリポジトリを選択してください';
  @override
  String scopeOf({required Object forge}) => '${forge} の対象リポジトリまたは組織';
  @override
  late final _Translations$accounts$card$gitHubHint$ja gitHubHint = _Translations$accounts$card$gitHubHint$ja._(_root);
  @override
  late final _Translations$accounts$card$hint$ja hint = _Translations$accounts$card$hint$ja._(_root);
}

// Path: accounts.scopeLabel
class _Translations$accounts$scopeLabel$ja extends Translations$accounts$scopeLabel$en {
  _Translations$accounts$scopeLabel$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'リポジトリまたは組織';
  @override
  String get gitlab => 'グループまたはプロジェクト';
  @override
  String get buildkite => '組織とクラスタ';
  @override
  String get azuredevops => 'エージェントプール';
  @override
  String get bitbucket => 'ワークスペースまたは workspace/repo';
}

// Path: accounts.scopeHint
class _Translations$accounts$scopeHint$ja extends Translations$accounts$scopeHint$en {
  _Translations$accounts$scopeHint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'owner/name、または組織名';
  @override
  String get gitlab => 'group/subgroup または group/project';
  @override
  String get buildkite => 'org-slug/cluster';
  @override
  String get azuredevops => 'エージェントプール名';
  @override
  String get bitbucket => 'workspace、または workspace/repo-slug';
}

// Path: accounts.serverHint
class _Translations$accounts$serverHint$ja extends Translations$accounts$serverHint$en {
  _Translations$accounts$serverHint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get github => '例: https://github.example.com または https://acme.ghe.com';
  @override
  String get gitlab => 'https://gitlab.com (省略可)';
  @override
  String get azuredevops => 'https://dev.azure.com/your-org';
}

// Path: accounts.removal
class _Translations$accounts$removal$ja extends Translations$accounts$removal$en {
  _Translations$accounts$removal$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => '${name} の処理を停止しますか?';
  @override
  String get message => 'これにより、アカウントとトークンが削除されます。';
  @override
  String get confirm => 'アカウントとトークンを削除';
}

// Path: accounts.more
class _Translations$accounts$more$ja extends Translations$accounts$more$en {
  _Translations$accounts$more$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'その他のアカウント…';
  @override
  String get subtitle => '追加のアカウント (別の組織、2 番目のサーバ、GitLab グループなど) を、それぞれのトークンで処理します。';
  @override
  String get add => 'アカウントを追加';
  @override
  String get name => '名前';
  @override
  String get nameHint => '名前 (例: work)';
  @override
  String get addButton => 'アカウントを追加';
  @override
  String added({required Object name}) => '「${name}」を追加しました — 下にトークンを貼り付けてください。';
  @override
  String removed({required Object name}) => '「${name}」を削除しました。';
  @override
  String notAdded({required Object reason}) => '追加しませんでした — ${reason}';
  @override
  String needsServer({required Object forge}) => '追加しませんでした — ${forge} のサーバアドレスを入力してください。';
}

// Path: accounts.needs
class _Translations$accounts$needs$ja extends Translations$accounts$needs$en {
  _Translations$accounts$needs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'トークンに必要な権限';
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$ja extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get benchmarks => 'ベンチマーク';
  @override
  String get containers => 'コンテナ';
  @override
  String get tools => 'ツール';
  @override
  String get isolation => '分離';
}

// Path: diagnostics.health
class _Translations$diagnostics$health$ja extends Translations$diagnostics$health$en {
  _Translations$diagnostics$health$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get probingMac => 'この Mac を調査中…';
  @override
  String checked({required Object time}) => '${time} に確認済み';
}

// Path: diagnostics.checks
class _Translations$diagnostics$checks$ja extends Translations$diagnostics$checks$en {
  _Translations$diagnostics$checks$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'ホスト';
  @override
  String hostArm({required Object cores, required Object memory, required Object disk}) =>
      '${cores} コア · RAM ${memory} GB · 空き ${disk} GB · Apple シリコン';
  @override
  String hostIntel({required Object cores, required Object memory, required Object disk}) =>
      '${cores} コア · RAM ${memory} GB · 空き ${disk} GB · Intel';
  @override
  String get clt => 'コマンドラインツール';
  @override
  String get tart => 'Tart (macOS VM)';
  @override
  String get healthy => '正常';
  @override
  String fix({required Object command}) => '修正: ${command}';
  @override
  String get baseImage => 'ベースイメージ (macOS VM)';
  @override
  String get container => 'Apple コンテナ (Linux)';
  @override
  String get docker => 'Docker (Linux)';
  @override
  String imageReady({required Object image}) => '準備完了 — イメージ ${image}';
  @override
  String containerImageMissing({required Object image}) =>
      'イメージ ${image} はまだビルドされていません (kinhin image prepare --container)';
  @override
  String dockerImageMissing({required Object image}) => 'イメージ ${image} はまだビルドされていません (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'この Mac では非対応 — ${reason}';
  @override
  String get images => 'イメージのディスク使用量';
  @override
  String get unusedImages => '未使用のイメージ';
  @override
  String get capacity => 'キャパシティ';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      'VM ${vms} 台 · ジョブスロット ${slots} — ${limit}';
  @override
  String get diskPressure => 'ディスク逼迫';
  @override
  String get isolation => '分離とトランスポート';
  @override
  String softnetMissing({required Object fix}) => 'Softnet が必要ですがインストールされていません — ${fix}。ランナー VM は起動しません。';
  @override
  String get softnetOn => 'Softnet オン — ランナー VM は互いに、また LAN から分離されます';
  @override
  String get softnetStrict => 'Softnet は strict の VM のみオン — ほかのランナー VM はネットワークを共有します';
  @override
  String get softnetOff => 'Softnet オフ — ランナー VM は 1 つのネットワークを共有します';
  @override
  String get toolchainCache => 'ツールチェーンのキャッシュ';
  @override
  String cached({required Object size}) => '${size} キャッシュ済み';
  @override
  String cachedEmpty({required Object size}) => '${size} キャッシュ済み — ランナーと共有されていますが空です (image prepare を実行してください)';
  @override
  String get projectImages => 'プロジェクトイメージ';
  @override
  late final _Translations$diagnostics$checks$parts$ja parts = _Translations$diagnostics$checks$parts$ja._(_root);
}

// Path: diagnostics.posture
class _Translations$diagnostics$posture$ja extends Translations$diagnostics$posture$en {
  _Translations$diagnostics$posture$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get softnetMissing => '必要ですが未インストールのため、VM は起動しません';
  @override
  String get softnetStrict => 'strict の VM のみオン — ほかのランナー VM はネットワークを共有します';
  @override
  String get runnerSandbox => 'ランナーのサンドボックス';
  @override
  String get runnerSandboxOn => 'オン — strict でない Linux ゲストの各ランナーをサンドボックス化します';
  @override
  String get off => 'オフ';
  @override
  String get hostileSuiteDetail => '実行済み — 自分のユーザーとしてサンドボックスで実行されるタスクは、ほかのプログラムの変数を読み取れます (docs/isolation.md)';
}

// Path: diagnostics.healing
class _Translations$diagnostics$healing$ja extends Translations$diagnostics$healing$en {
  _Translations$diagnostics$healing$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '自己修復';
  @override
  String get off => 'オフ — kinhin は問題を自動では修正しません (healing.enabled が false です)。';
  @override
  String get automatic => '安全な修正は自動で実行され、それ以外はあなたの承認を待ちます。';
  @override
  String get approvalOnly => '承認のみ: すべての修正はあなたの承認を待ちます。';
  @override
  String advisor({required Object name}) => 'アドバイザー: ${name}';
  @override
  String get noAdvisor => 'ルールのみ — アドバイザーは利用できません。';
  @override
  String get waiting => '承認待ち';
  @override
  String get needsYou => '対応が必要';
  @override
  String get fixing => '修正中';
  @override
  String get recent => '最近';
  @override
  String get quiet => '今のところ修正するものはありません。';
  @override
  String get approve => '承認';
  @override
  String reasoning({required Object text}) => 'アドバイザーの判断: ${text}';
  @override
  String approveFailed({required Object id}) => '修正 ${id} を承認できませんでした';
  @override
  String dismissFailed({required Object id}) => '${id} を却下できませんでした';
}

// Path: diagnostics.outcomes
class _Translations$diagnostics$outcomes$ja extends Translations$diagnostics$outcomes$en {
  _Translations$diagnostics$outcomes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get pending => '承認が必要';
  @override
  String get running => '実行中';
  @override
  String get succeeded => '修正済み';
  @override
  String get failed => '修正に失敗';
  @override
  String get surfaced => '対応が必要';
  @override
  String get dismissed => '却下済み';
  @override
  String get resolved => '自然に解消';
  @override
  String get expired => '期限切れ';
}

// Path: diagnostics.keychain
class _Translations$diagnostics$keychain$ja extends Translations$diagnostics$keychain$en {
  _Translations$diagnostics$keychain$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'キーチェーンへのアクセス';
  @override
  String get subtitle => '以前のビルドが保存したトークンへの、このビルドのアクセスを復元します。すべての確認ダイアログで「常に許可」をクリックしてください。';
  @override
  String get restore => 'キーチェーンアクセスを復元';
  @override
  String get restoring => '復元中…';
  @override
  String get environment => '環境変数モード: 修復するキーチェーンアクセスはありません。';
  @override
  String get empty => 'キーチェーン項目が見つかりません。';
  @override
  String restored({required Object total, required Object count}) =>
      '${total} 件中 ${count} 件へのアクセスを復元しました。新しいプロセスで検証済みです。';
  @override
  String blocked({required Object total, required Object count, required Object names}) =>
      '${total} 件中 ${count} 件を復元しました。引き続きブロックされている項目: ${names}。各ダイアログで「常に許可」をクリックして、もう一度実行してください。';
  @override
  String unverified({required Object total, required Object count}) =>
      '確認ダイアログで ${total} 件中 ${count} 件を読み取りました。新しいプロセスで検証できませんでした。';
  @override
  String unverifiedBlocked({required Object total, required Object count, required Object names}) =>
      '${total} 件中 ${count} 件を読み取りました。確認に失敗した項目: ${names}。新しいプロセスで検証できませんでした。各ダイアログで「常に許可」をクリックして、もう一度実行してください。';
  @override
  String gone({required Object names}) => 'キーチェーンに存在しなくなった項目: ${names}。';
}

// Path: diagnostics.logs
class _Translations$diagnostics$logs$ja extends Translations$diagnostics$logs$en {
  _Translations$diagnostics$logs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get search => 'ログを検索 (メッセージ、コンポーネント、レベル)';
  @override
  String get searchShort => 'ログを検索';
  @override
  String get level => 'ログレベルで絞り込み';
  @override
  String get all => 'すべて';
  @override
  String get info => '情報以上';
  @override
  String get warnings => '警告以上';
  @override
  String get errors => 'エラー';
  @override
  String get follow => '追従';
  @override
  String lines({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 行');
  @override
  String get empty => 'ログの行はまだありません。';
  @override
  String get noMatch => '一致する行がありません。';
  @override
  String get output => 'ログ出力';
  @override
  String get openFolder => 'ログフォルダを開く';
}

// Path: diagnostics.suites
class _Translations$diagnostics$suites$ja extends Translations$diagnostics$suites$en {
  _Translations$diagnostics$suites$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get boot => '起動';
  @override
  String get bootDetail => '各ランタイムの起動にかかる時間';
  @override
  String get casual => 'カジュアル';
  @override
  String get casualDetail => '1 つのゲストでのファイル I/O、git、Swift ビルド';
  @override
  String get xcode => 'Xcode';
  @override
  String get xcodeDetail => 'クリーンビルドと差分の xcodebuild ビルド';
  @override
  String get large => '大規模';
  @override
  String get largeDetail => '数 GB のディスクとマルチコア CPU のスループット';
  @override
  String get toolchains => 'ツールチェーン';
  @override
  String get toolchainsDetail => 'すべてのカタログツールチェーンでインストール、検証、ビルド';
  @override
  String get video => 'ビデオ';
  @override
  String get videoDetail => 'イメージの取得、およびコンテナでのクリーンビルドとキャッシュ済みビデオビルド';
}

// Path: diagnostics.benchmarks
class _Translations$diagnostics$benchmarks$ja extends Translations$diagnostics$benchmarks$en {
  _Translations$diagnostics$benchmarks$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitleMac => 'この Mac で、ランタイムの起動、ワークロードの実行、ツールチェーンのインストールの速さを測定します。一時的な VM とコンテナは、終了後に削除されます。';
  @override
  String lastRun({required Object chip, required Object when}) => '${chip} で ${when} に最終実行';
  @override
  String get quick => 'クイック';
  @override
  String get thorough => '徹底';
  @override
  String get run => '実行…';
  @override
  String get toolchainsWarning => '徹底的なツールチェーン実行では、カタログ内のすべてのツールを新しいゲストにインストールするため、15〜30 分以上かかります。';
  @override
  String get confirmTitle => 'ベンチマークを実行しますか?';
  @override
  String confirmLive({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
    n,
    other: 'フリートには ${n} 台の稼働中の VM があります。ベンチマークの実行中は一時停止し、終了後に再開します。使用中の VM は先にジョブを完了します。',
  );
  @override
  String get confirmIdle => 'ベンチマークは一時的な VM とコンテナを作成し、終了時に削除します。';
  @override
  String get confirm => '実行';
  @override
  String get finished => 'ベンチマークが完了しました。';
  @override
  String get cancelled => 'ベンチマークをキャンセルしました。';
  @override
  String get running => '実行中';
  @override
  String skipped({required Object reason}) => 'スキップしました — ${reason}';
  @override
  String failed({required Object reason}) => '失敗 — ${reason}';
  @override
  String get stepSkipped => 'スキップ';
  @override
  String get tool => 'ツール';
  @override
  String get install => 'インストール';
  @override
  String get verify => '検証';
  @override
  String get workload => 'ワークロード';
  @override
  String sortBy({required Object column}) => '${column} で並べ替え';
  @override
  String get history => '履歴';
  @override
  String get historyHint => '最新のレポートが保持されます。クリックすると表示できます。';
}

// Path: diagnostics.containers
class _Translations$diagnostics$containers$ja extends Translations$diagnostics$containers$en {
  _Translations$diagnostics$containers$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get tool => 'ツール';
  @override
  String get title => 'コンテナ';
  @override
  String get volumes => 'ボリューム';
  @override
  String get appleContainer => 'Apple コンテナ';
  @override
  String get docker => 'Docker';
  @override
  String get none => 'コンテナはありません。';
  @override
  String get noVolumes => 'ボリュームはありません。';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} がこの Mac にインストールされていません。Docker Desktop、OrbStack、colima、または Apple の container CLI をインストールしてください。';
  @override
  String get start => '開始';
  @override
  String get stop => '停止';
  @override
  String get restart => '再起動';
  @override
  String get delete => '削除…';
  @override
  String startNamed({required Object name}) => 'コンテナ ${name} を開始';
  @override
  String stopNamed({required Object name}) => 'コンテナ ${name} を停止';
  @override
  String restartNamed({required Object name}) => 'コンテナ ${name} を再起動';
  @override
  String deleteNamed({required Object name}) => 'コンテナ ${name} を削除';
  @override
  String deleteVolumeNamed({required Object name}) => 'ボリューム ${name} を削除';
  @override
  String stopTitle({required Object name}) => 'コンテナ「${name}」を停止しますか?';
  @override
  String get stopMessage => 'kinhin の CI ランナーのようです — 停止すると、実行中のジョブはキャンセルされます。';
  @override
  String restartTitle({required Object name}) => 'コンテナ「${name}」を再起動しますか?';
  @override
  String get restartMessage => 'kinhin の CI ランナーのようです — 再起動すると、実行中のジョブはキャンセルされます。';
  @override
  String deleteTitle({required Object name}) => 'コンテナ「${name}」を削除しますか?';
  @override
  String deleteMessage({required Object name}) => '「${name}」は完全に削除されます。この操作は取り消せません。';
  @override
  String deleteRunning({required Object name}) => '「${name}」は完全に削除されます。実行中のため、先に停止されます。この操作は取り消せません。';
  @override
  String deleteRunner({required Object name}) =>
      '「${name}」は完全に削除されます。kinhin の CI ランナーのようです。削除すると、実行中のジョブはキャンセルされます。この操作は取り消せません。';
  @override
  String deleteRunningRunner({required Object name}) =>
      '「${name}」は完全に削除されます。実行中のため、先に停止されます。kinhin の CI ランナーのようです。削除すると、実行中のジョブはキャンセルされます。この操作は取り消せません。';
  @override
  String deleted({required Object name}) => 'コンテナ「${name}」を削除しました。';
  @override
  String deleteVolumeTitle({required Object name}) => 'ボリューム「${name}」を削除しますか?';
  @override
  String get deleteVolumeMessage => 'ボリュームとその中のすべてのデータは完全に削除されます。この操作は取り消せません。';
  @override
  String deletedVolume({required Object name}) => 'ボリューム「${name}」を削除しました。';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$ja extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get chooseWorkflow => 'ワークフローファイルを選択…';
  @override
  String get makeVideo => 'ビデオを作成…';
}

// Path: fleet.state
class _Translations$fleet$state$ja extends Translations$fleet$state$en {
  _Translations$fleet$state$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get checking => '確認中…';
  @override
  String get running => '実行中';
  @override
  String get starting => '開始中…';
  @override
  String get stopping => '停止中…';
}

// Path: fleet.actions
class _Translations$fleet$actions$ja extends Translations$fleet$actions$en {
  _Translations$fleet$actions$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get start => '開始';
  @override
  String get stop => '停止';
  @override
  String get pause => '一時停止';
  @override
  String get resume => '再開';
  @override
  String get runNext => '次に実行';
  @override
  String get clearNext => '解除';
  @override
  String get pipeline => 'パイプライン';
  @override
  String get viewJob => 'ジョブを表示';
  @override
  String get requeue => '再キュー';
  @override
  String get skip => 'スキップ';
  @override
  String get moveUp => '上へ';
  @override
  String get moveDown => '下へ';
}

// Path: fleet.actionNamed
class _Translations$fleet$actionNamed$ja extends Translations$fleet$actionNamed$en {
  _Translations$fleet$actionNamed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'フリートを開始';
  @override
  String get starting => 'フリートを開始中';
  @override
  String get stop => 'フリートを停止';
  @override
  String get stopping => 'フリートを停止中';
  @override
  String runNext({required Object name}) => '${name} を次に実行';
  @override
  String clearNext({required Object name}) => '${name} の「次に実行」を解除';
  @override
  String pipeline({required Object id}) => '${id} のパイプラインを表示';
  @override
  String viewJob({required Object name}) => 'ジョブ ${name} を表示';
  @override
  String requeue({required Object account}) => '${account} の待機中ジョブを再キュー';
  @override
  String skip({required Object account}) => '${account} の待機中ジョブをスキップ';
  @override
  String get dismissDisk => 'ディスク逼迫の警告を閉じる';
}

// Path: fleet.actionFailed
class _Translations$fleet$actionFailed$ja extends Translations$fleet$actionFailed$en {
  _Translations$fleet$actionFailed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'フリートを開始できませんでした';
  @override
  String get stop => 'フリートを停止できませんでした';
  @override
  String get pause => 'フリートを一時停止できませんでした';
  @override
  String get resume => 'フリートを再開できませんでした';
  @override
  String deleteInstance({required Object id}) => '${id} を削除できませんでした';
  @override
  String get requeue => '待機中のジョブを再キューできませんでした';
  @override
  String get skip => '待機中のジョブをスキップできませんでした';
}

// Path: fleet.notes
class _Translations$fleet$notes$ja extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'フリートを確認中…';
  @override
  String get autoResume => '自動再開はオンです — キューが空になると、フリートは自動的に解放されます。';
  @override
  String get startDaemon => 'この kinhin のビルドはバックグラウンドデーモンをインストールできません。ターミナルで `kinhin daemon` を実行して起動してください。';
  @override
  String configProblem({required Object reason}) => '設定の変更は保存されましたが、適用できませんでした: ${reason}。フリートは以前の設定を使用し続けています。';
}

// Path: fleet.deleteInstance
class _Translations$fleet$deleteInstance$ja extends Translations$fleet$deleteInstance$en {
  _Translations$fleet$deleteInstance$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object id}) => '${id} を削除しますか?';
  @override
  String get message => 'VM を停止して削除します。VM 上で実行中のジョブはキャンセルされます。';
}

// Path: fleet.summary
class _Translations$fleet$summary$ja extends Translations$fleet$summary$en {
  _Translations$fleet$summary$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'ホスト';
}

// Path: fleet.lane
class _Translations$fleet$lane$ja extends Translations$fleet$lane$en {
  _Translations$fleet$lane$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get idle => 'アイドル';
  @override
  String instances({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} インスタンス');
  @override
  String instancesWithCap({required num n, required Object cap}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} インスタンス · 上限 ${cap}');
  @override
  String pool({required Object name}) => 'プール ${name}';
  @override
  late final _Translations$fleet$lane$isolation$ja isolation = _Translations$fleet$lane$isolation$ja._(_root);
}

// Path: fleet.jobs
class _Translations$fleet$jobs$ja extends Translations$fleet$jobs$en {
  _Translations$fleet$jobs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '現在のジョブ';
  @override
  String get none => '実行中のジョブはありません。';
}

// Path: fleet.queue
class _Translations$fleet$queue$ja extends Translations$fleet$queue$en {
  _Translations$fleet$queue$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '待機中の作業';
  @override
  String get empty => '古い順';
  @override
  String total({required Object total}) => '古い順 · 待機 ${total} 件';
  @override
  String totalPinned({required Object pinned, required Object total}) => '古い順 · 固定 ${pinned} 件 · 待機 ${total} 件';
  @override
  String get next => '次';
  @override
  String get noForges => 'フォージが接続されていません — キューは常に空になります。';
  @override
  String get pinnedNote => '固定したジョブは、そのランタイムが受け入れられる場合に、次の空き VM 枠で優先されます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
  @override
  String get dragNote => '固定したジョブをドラッグして、次の空き VM 枠でどのランタイムを優先するかを決めます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
}

// Path: fleet.eta
class _Translations$fleet$eta$ja extends Translations$fleet$eta$en {
  _Translations$fleet$eta$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get off => 'オフ';
}

// Path: intents.status
class _Translations$intents$status$ja extends Translations$intents$status$en {
  _Translations$intents$status$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get stopped => 'フリートは停止しています。';
  @override
  String get paused => 'フリートは一時停止中です。';
  @override
  String get running => 'フリートは実行中です。';
  @override
  String get autoResume => '自動再開はオンです — キューが空になるとフリートを解放します。';
  @override
  String active({required Object active, required Object capacity}) => '${active} 台中 ${capacity} 台の VM がアクティブです。';
  @override
  String queued({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 件のジョブが待機中です。');
  @override
  String lastError({required Object error}) => '最後のエラー: ${error}';
}

// Path: intents.pause
class _Translations$intents$pause$ja extends Translations$intents$pause$en {
  _Translations$intents$pause$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'フリートが実行されていないため、一時停止するものがありません。';
  @override
  String get already => 'フリートはすでに一時停止中です。';
  @override
  String get done => '一時停止しました。実行中のジョブは完了しますが、新しい VM は起動しません。';
}

// Path: intents.resume
class _Translations$intents$resume$ja extends Translations$intents$resume$en {
  _Translations$intents$resume$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'フリートが実行されていないため、再開するものがありません。';
  @override
  String get already => 'フリートは一時停止していません。';
  @override
  String get done => '再開しました。';
}

// Path: intents.start
class _Translations$intents$start$ja extends Translations$intents$start$en {
  _Translations$intents$start$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'フリートはすでに実行中です。';
  @override
  String get done => '開始しました。待機中のジョブを開始できます。';
  @override
  String get uncertain => '開始処理中です — しばらくしてからフリートの状態を確認してください。';
}

// Path: intents.stop
class _Translations$intents$stop$ja extends Translations$intents$stop$en {
  _Translations$intents$stop$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get already => 'フリートはすでに停止しています。';
  @override
  String get done => '停止しました。新しい VM は起動しません。';
  @override
  String get uncertain => '停止処理中です — しばらくしてからフリートの状態を確認してください。';
}

// Path: intents.vm
class _Translations$intents$vm$ja extends Translations$intents$vm$en {
  _Translations$intents$vm$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notChosen => 'VM が選択されていません。';
  @override
  String unknown({required Object id}) => 'VM ${id} はフリートにありません。';
  @override
  String deleted({required Object id}) => 'VM ${id} を削除しました。';
  @override
  String deletedAutoResume({required Object id}) => 'VM ${id} を削除しました。フリートは一時停止中です。キューが空になると自動再開で解放されます。';
  @override
  String deletedPaused({required Object id}) => 'VM ${id} を削除しました。フリートは一時停止中のため、再開するまで再作成されません。';
  @override
  String deleting({required Object id}) => '${id} を削除中です — しばらくしてからフリートの状態を確認してください。';
}

// Path: intents.diagnosis
class _Translations$intents$diagnosis$ja extends Translations$intents$diagnosis$en {
  _Translations$intents$diagnosis$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String cloning({required Object id}) => 'VM ${id} はまだクローン中です。';
  @override
  String booting({required Object id}) => 'VM ${id} は起動中です。';
  @override
  String registering({required Object id}) => 'VM ${id} は登録中です。';
  @override
  String warm({required Object id}) => 'VM ${id} はウォーム状態で、ジョブへの割り当てを待っています。';
  @override
  String ready({required Object id}) => 'VM ${id} は準備完了で、ジョブを待機しています。';
  @override
  String busy({required Object id}) => 'VM ${id} はジョブを実行中です。';
  @override
  String deleting({required Object id}) => 'VM ${id} は削除中です。';
  @override
  String failed({required Object id}) => 'VM ${id} は失敗しました。';
  @override
  String job({required Object job}) => 'ジョブ ${job} を処理中です。';
  @override
  String lastJob({required Object job}) => '直前のジョブは ${job} でした。';
  @override
  String lastError({required Object error}) => '最後のエラー: ${error}。';
}

// Path: intents.autoResume
class _Translations$intents$autoResume$ja extends Translations$intents$autoResume$en {
  _Translations$intents$autoResume$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get alreadyOn => '自動再開はすでにオンです。';
  @override
  String get alreadyOff => '自動再開はすでにオフです。';
  @override
  String get on => '自動再開をオンにしました。一時停止中のフリートは、キューが空になると自動的に解放されます。';
  @override
  String get off => '自動再開をオフにしました。一時停止は、フリートを再開するまで続きます。';
}

// Path: intents.doctor
class _Translations$intents$doctor$ja extends Translations$intents$doctor$en {
  _Translations$intents$doctor$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get ready => '問題ありません。';
  @override
  String get notReady => 'kinhin の準備が完全には整っていません。詳細は診断で確認してください。';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (ほか ${more} 件)';
}

// Path: isolation.banner
class _Translations$isolation$banner$ja extends Translations$isolation$banner$en {
  _Translations$isolation$banner$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get ownUserAllowed =>
      '悪意のあるジョブに対して実際に検証済みです。自分のユーザーとしてサンドボックスで実行されるタスクは、ほかのプログラムの変数を読み取れます。xcode プロファイルは launchd と一時フォルダにも届きます。';
  @override
  String get ownUserOff =>
      '悪意のあるジョブに対して実際に検証済みです。自分のユーザーとしてサンドボックスで実行するタスクはオフのため、サンドボックス内のタスクは別のユーザーとして実行され、この Mac のすべてのユーザーが読めるものだけを読み取ります。';
}

// Path: isolation.reach
class _Translations$isolation$reach$ja extends Translations$isolation$reach$en {
  _Translations$isolation$reach$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'サンドボックス内のタスクがまだ届く範囲';
  @override
  String get ownUser => '自分のユーザーとして（`isolation: shared`）';
  @override
  String get ownUserText => 'ほかのプログラムの変数と引数、および /Applications、/opt、/usr/local など、ホームフォルダの外にあるファイル。';
  @override
  String get xcode => 'xcode プロファイルで、自分のユーザーとして';
  @override
  String get xcodeText => '一時フォルダと launchd にも届きます。launchd に設定された変数を読み取り、読み込まれたジョブを開始、無効化、削除できます。kinhin は元に戻せるものを戻します。';
  @override
  String get sandboxUser => 'サンドボックスユーザーとして（`isolation: strict`）';
  @override
  String get sandboxUserText => 'この Mac のすべてのユーザーが読めるものだけです。攻撃テストではそれ以上は見つかりませんでした。';
  @override
  String get network => 'ネットワーク';
  @override
  String get networkText =>
      '`network:` にあるホストだけです。タスクが `inspect_tls: true` を設定しない限り、許可されたホストに、そのホストが配信するほかのサイトを要求できます。';
  @override
  String get closed => '対策済み';
  @override
  String get closedText => '共有メモリは拒否され、タスクが仕込んだ git フックはその実行の中にとどまります。';
  @override
  String get guide => '分離ガイドを読む';
}

// Path: isolation.levels
class _Translations$isolation$levels$ja extends Translations$isolation$levels$en {
  _Translations$isolation$levels$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$isolation$levels$vm$ja vm = _Translations$isolation$levels$vm$ja._(_root);
  @override
  late final _Translations$isolation$levels$sandboxed$ja sandboxed = _Translations$isolation$levels$sandboxed$ja._(
    _root,
  );
  @override
  late final _Translations$isolation$levels$none$ja none = _Translations$isolation$levels$none$ja._(_root);
}

// Path: isolation.jobs
class _Translations$isolation$jobs$ja extends Translations$isolation$jobs$en {
  _Translations$isolation$jobs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get unset => '未設定（strict）';
  @override
  String project({required Object pattern}) => 'プロジェクト ${pattern}';
  @override
  String route({required Object pattern}) => 'ルート ${pattern}';
  @override
  String get runnerSandbox => 'strict でない Linux ゲストの各ランナーをサンドボックス化します。ゲストのカーネルは共有されます。';
  @override
  String get runnerSandboxIdle => '効果なし: ここのランナーはすべて strict です。';
  @override
  String get on => 'オン';
  @override
  String get off => 'オフ';
  @override
  String get unsetMeans =>
      '未設定は strict を意味します。各ランナーは、出どころに関係なく 1 つのジョブを処理します。多数のリポジトリを持つアカウントでは、そのアカウント自身か最上位の `isolation:` だけが緩和できます。';
  @override
  String get olderServers => '古いサーバー上の Gitea や Forgejo のランナーは、削除される前に 2 つ目のジョブを受け取ることがあります。';
}

// Path: isolation.accounts
class _Translations$isolation$accounts$ja extends Translations$isolation$accounts$en {
  _Translations$isolation$accounts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'アカウント';
  @override
  String get subtitle => 'アカウントごとに、そのランナーのレベルを選べます。未設定の場合はフリートに従います。';
  @override
  String level({required Object name}) => '${name} の分離レベル';
  @override
  String followsFleet({required Object mode}) => 'フリート(${mode})';
  @override
  String get refused => 'strict ではこのアカウントのランナーを起動しないため、ジョブは待機します。';
  @override
  String get trust => '`shared` や `none` は、そのアカウントが実行するすべてを信頼することを意味します。';
}

// Path: isolation.runners
class _Translations$isolation$runners$ja extends Translations$isolation$runners$en {
  _Translations$isolation$runners$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get strictShared =>
      'ジョブは sudo を使えない別々のゲストユーザーとして各 strict macOS VM を共有し、ジョブ間に VM の境界はありません。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
  @override
  String heldByAccounts({required Object names}) => '1 に制限中: ${names} は strict VM を共有できないため、各 VM とコンテナが受け持つジョブは 1 つです。';
  @override
  String get heldWithoutMacVm => '1 に制限中: strict で共有されるのは macOS VM だけです。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
}

// Path: isolation.profile
class _Translations$isolation$profile$ja extends Translations$isolation$profile$en {
  _Translations$isolation$profile$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'タスクは `profile:` で 1 つを選び、`network:` でホストを、`allow_read:` でパスを追加します。';
  @override
  String get stillReadable => '実行ごとのフォルダ、そのツール、`allow_read:` で指定したものは引き続き読み取れます。';
  @override
  String get sharedTemp => 'このプロファイルはアプリ共通の一時フォルダを開きます。信頼できるコードにだけ使ってください。';
}

// Path: isolation.cache
class _Translations$isolation$cache$ja extends Translations$isolation$cache$en {
  _Translations$isolation$cache$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get text => '`share_cache` をオンにしたプロジェクトのみです。strict のインスタンスはマウントせず、shared のインスタンスは読み取り専用の元データから専用コピーを受け取ります。';
}

// Path: isolation.engine
class _Translations$isolation$engine$ja extends Translations$isolation$engine$en {
  _Translations$isolation$engine$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get copyCommand => 'コマンドをコピー';
}

// Path: isolation.ownUser
class _Translations$isolation$ownUser$ja extends Translations$isolation$ownUser$en {
  _Translations$isolation$ownUser$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '自分のユーザーとしてのサンドボックス';
  @override
  String get allow => '自分のユーザーとしてサンドボックスで実行するタスクを許可';
  @override
  String get keys => '`isolation: shared` と `runtime: sandboxed`';
  @override
  String get text =>
      '管理者がオンにするまではオフです。このようなタスクは、ほかのプログラムの変数を読み取れるためです。変更には管理者の名前とパスワードが必要です。オフの間、これらのタスクは拒否され、`isolation: strict` ではサンドボックスユーザーとして実行されます。';
}

// Path: isolation.users
class _Translations$isolation$users$ja extends Translations$isolation$users$en {
  _Translations$isolation$users$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'サンドボックス用ユーザ';
  @override
  String get text =>
      '`isolation: strict` と `runtime: sandboxed` のタスクは、あなたではなくこれらの macOS ユーザのいずれかとして実行されるため、あなたのプロセスを読み取れません。';
  @override
  String get status => '状態';
  @override
  String get installed => 'インストール済み';
  @override
  String get notInstalled => '未インストール';
  @override
  String get needsAttention => '要確認';
  @override
  String uid({required Object uid}) => 'uid ${uid}';
  @override
  String get busy => '使用中';
  @override
  String get idle => '空き';
  @override
  String get ready => 'サンドボックス用ユーザはインストール済みです。';
  @override
  String get checking => 'サンドボックス用ユーザを確認中…';
  @override
  String get missingBanner => 'サンドボックス用ユーザがインストールされていません。インストールするまで、strict のサンドボックスタスクは拒否されます。';
  @override
  String get brokenBanner => 'サンドボックス用ユーザの準備ができていません。strict のサンドボックスタスクは拒否される可能性があります。';
  @override
  String get installCommand => 'ターミナルでサンドボックスユーザーとそのツールをインストールします (1 つのコマンド):';
  @override
  String get repairCommand => 'ターミナルで修復します (1 つのコマンド):';
}

// Path: isolation.host
class _Translations$isolation$host$ja extends Translations$isolation$host$en {
  _Translations$isolation$host$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ホスト (この Mac)';
  @override
  String get unisolated => '非分離';
  @override
  String get blocksSimulator => 'iOS シミュレータ';
}

// Path: menu.app
class _Translations$menu$app$ja extends Translations$menu$app$en {
  _Translations$menu$app$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'kinhin について';
  @override
  String get hide => 'kinhin を隠す';
  @override
  String get hideOthers => 'ほかを隠す';
  @override
  String get showAll => 'すべてを表示';
  @override
  String get quit => 'kinhin を終了';
}

// Path: menu.edit
class _Translations$menu$edit$ja extends Translations$menu$edit$en {
  _Translations$menu$edit$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '編集';
  @override
  String get undo => '取り消す';
  @override
  String get redo => 'やり直し';
  @override
  String get cut => 'カット';
  @override
  String get copy => 'コピー';
  @override
  String get paste => 'ペースト';
  @override
  String get selectAll => 'すべてを選択';
}

// Path: menu.window
class _Translations$menu$window$ja extends Translations$menu$window$en {
  _Translations$menu$window$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ウインドウ';
  @override
  String get minimize => '最小化';
  @override
  String get close => '閉じる';
}

// Path: menu.help
class _Translations$menu$help$ja extends Translations$menu$help$en {
  _Translations$menu$help$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ヘルプ';
}

// Path: pipeline.states
class _Translations$pipeline$states$ja extends Translations$pipeline$states$en {
  _Translations$pipeline$states$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get running => '実行中';
  @override
  String get cancelled => 'キャンセルしました';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$ja extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String banner({required Object reason}) => 'config.yaml に問題があります — ${reason}。YAML を編集… で修正してください。';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$ja extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get maxRunners => '同時に実行する最大 VM 数';
  @override
  String get minRunners => '準備状態の最小数';
  @override
  String get runnersPerVm => 'VM あたりのジョブ数';
  @override
  String get autoResume => 'キューが空になったら自動で再開';
  @override
  String get ephemeral => 'ジョブごとに新しい VM (推奨)';
  @override
  String get cpuCores => 'CPU コア数';
  @override
  String get memory => 'メモリ (GB)';
  @override
  String get sharesMacOs =>
      'ジョブは sudo を使えない別々のゲストユーザーとして各 strict macOS VM を共有し、ジョブ間に VM の境界はありません。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
  @override
  String heldByAccounts({required Object names}) => '1 に制限中: ${names} は strict VM を共有できないため、各 VM とコンテナが受け持つジョブは 1 つです。';
  @override
  String get noMacOsVm => '1 に制限中: strict で共有されるのは macOS VM だけです。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$ja extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get vmsKeptReady => '準備済みの VM 数';
  @override
  String get defaultPoolHint => '既定プールで使用中';
}

// Path: runtimesPage.apply
class _Translations$runtimesPage$apply$ja extends Translations$runtimesPage$apply$en {
  _Translations$runtimesPage$apply$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String pending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
    n,
    other: '未適用の変更が ${n} 件あります — 「適用」を押すと、必要に応じてフリートが再起動します。',
  );
  @override
  String get applied => '適用しました ✓';
  @override
  String notApplied({required Object reason}) => '適用しませんでした — ${reason}';
}

// Path: runtimesPage.split
class _Translations$runtimesPage$split$ja extends Translations$runtimesPage$split$en {
  _Translations$runtimesPage$split$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ランタイム間の分割';
  @override
  String lockHint({required Object name}) => '${name} の配分をロックして、ほかのスライダが変更しないようにします';
  @override
  String unlockHint({required Object name}) => '${name} のロックを解除';
  @override
  String lockShare({required Object name}) => '${name} の配分をロック';
  @override
  String unlockShare({required Object name}) => '${name} の配分のロックを解除';
  @override
  String share({required Object name}) => '${name} の予算の配分';
  @override
  String percent({required Object name}) => '${name} の予算の割合';
  @override
  String summary({required Object parts}) => 'キャパシティの配分: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => '上限 ${limit} — ${name} はロックされています。';
  @override
  String cappedMany({required Object limit, required Object names}) => '上限 ${limit} — ${names} はロックされています。';
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$ja extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get kDefault => 'デフォルト';
  @override
  String enable({required Object name}) => 'プール ${name} を有効にする';
  @override
  String get staysOn => 'デフォルトのランタイム、またはルートが使用するランタイムはオンのままです。';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$ja extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'インストール済み ✓';
  @override
  String get serviceStopped => 'インストール済みですが、サービスが実行されていません';
  @override
  String get notInstalled => '未インストール';
  @override
  String missingPath({required Object path}) => '未インストール — tart_path: ${path} が存在しません';
  @override
  String unsupported({required Object reason}) => '非対応 — ${reason}';
  @override
  String get install => 'インストール…';
  @override
  String get startService => 'サービスを開始';
}

// Path: runtimesPage.image
class _Translations$runtimesPage$image$ja extends Translations$runtimesPage$image$en {
  _Translations$runtimesPage$image$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get base => 'ベースイメージ';
  @override
  String get needsTart => '先に tart が必要です';
  @override
  String get ready => '準備完了 ✓';
  @override
  String get notPrepared => 'まだ準備されていません';
  @override
  String get prepare => 'イメージを準備';
  @override
  String get rebuild => 'イメージを再構築…';
  @override
  String get build => 'イメージをビルド…';
  @override
  String cost({required Object gb, required Object time}) =>
      'macOS イメージの準備では、約 ${gb} GB をダウンロードして保存し、1 回あたり${time}ほどかかります。実行中でもフリートを開始できます。処理はバックグラウンドで続行され、完了すると macOS ジョブが始まります。Linux ランタイムははるかに小さくなります。';
  @override
  String get other => 'その他…';
  @override
  String usual({required Object title}) => '${title} (デフォルト)';
  @override
  String get custom => 'カスタムベースイメージ';
  @override
  String get customHint => '例: debian:12 または ghcr.io/org/image:tag';
  @override
  String get pin => '固定…';
  @override
  String get resolving => '解決中…';
  @override
  String get pinHelp => 'レジストリが提供するダイジェストを取得して固定した参照を保存し、すべてのビルドで同一の内容を使用します';
  @override
  String get saved => 'ベースイメージを保存しました。反映するにはイメージを再構築してください。';
  @override
  String savedNamed({required Object name}) => 'ベースイメージを保存しました。反映するには「${name}」を再構築してください。';
  @override
  String get costTime => '20〜60 分';
}

// Path: runtimesPage.rebuild
class _Translations$runtimesPage$rebuild$ja extends Translations$runtimesPage$rebuild$en {
  _Translations$runtimesPage$rebuild$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get tartTitle => 'ランナーイメージを再構築しますか?';
  @override
  String get tartMessage => '既存のイメージを、選択したベースイメージから新しくビルドしたものに置き換えます。時間がかかります。実行中の VM は動作を続け、新しい VM は再構築したイメージを使用します。';
  @override
  String namedTitle({required Object name}) => 'イメージ「${name}」を再構築しますか?';
  @override
  String get namedMessage => '既存のイメージを、ベースイメージから新しくビルドしたものに置き換えます。時間がかかります。';
  @override
  String get confirm => '再構築';
}

// Path: runtimesPage.images
class _Translations$runtimesPage$images$ja extends Translations$runtimesPage$images$en {
  _Translations$runtimesPage$images$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'その他のイメージ';
  @override
  String get labels => 'ラベルを指定してジョブを実行';
  @override
  String get labelsHint => '例: xcode';
  @override
  String get prepare => '準備';
  @override
  String get rebuild => '再構築…';
  @override
  String get newName => '新しいイメージ名';
  @override
  String get add => 'イメージを追加';
  @override
  String removed({required Object name}) => '「${name}」を設定から削除しました。準備済みの VM はディスクに残っています (tart delete ${name})。';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$ja extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get labelWarning =>
      'フリートのラベルに「macos」が含まれているため、macOS ジョブがこの Linux VM に送られます。config.yaml の labels から「macos」を削除してください (ジョブが要求する場合は「linux」を追加してください)。';
}

// Path: runtimesPage.docker
class _Translations$runtimesPage$docker$ja extends Translations$runtimesPage$docker$en {
  _Translations$runtimesPage$docker$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get architecture => 'アーキテクチャ';
  @override
  String get native => 'arm64 (ネイティブ)';
  @override
  String get emulated => 'amd64 (エミュレーション)';
}

// Path: runtimesPage.pools
class _Translations$runtimesPage$pools$ja extends Translations$runtimesPage$pools$en {
  _Translations$runtimesPage$pools$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'プール';
  @override
  String get none => '名前付きプールはありません。すべてのコンテナジョブは container: が表す単一のプールで実行されます。';
  @override
  String get add => 'コンテナプールを追加…';
  @override
  String get edit => '編集…';
  @override
  String editNamed({required Object name}) => 'コンテナプール ${name} を編集';
  @override
  String removeNamed({required Object name}) => 'コンテナプール ${name} を削除';
  @override
  String get off => 'オフ';
  @override
  String get kDefault => 'デフォルト';
  @override
  String size({required Object cpus, required Object memory}) => '${cpus} vCPU · ${memory} GB';
  @override
  String max({required Object n}) => '同時に最大 ${n}';
  @override
  String minIdle({required Object n}) => '最小待機 ${n}';
  @override
  String get dockerOn => 'Docker オン';
  @override
  String get dockerOff => 'Docker オフ';
  @override
  String get takesUnmatched => '一致しないジョブを受け持つ';
  @override
  String get takesUnmatchedFewest => '一致しないジョブを受け持つ（ラベル最少）';
  @override
  String image({required Object name}) => 'イメージ: ${name}';
  @override
  String get takesNone => 'ジョブを受け付けず、ランナーは順次終了します。';
  @override
  String get takesNoneMarked => 'ジョブを受け付けず、「デフォルト」のマークは復帰時に再び適用されます。';
  @override
  String buildIt({required Object name}) =>
      'まだビルドされていないため、ジョブは待機します。ビルド: kinhin image prepare --container --pool ${name}';
  @override
  String removeTitle({required Object name}) => 'コンテナプール「${name}」を削除しますか?';
  @override
  String get removeMessage => 'kinhin はこのプールのランナーを起動しなくなり、そのラベルを要求するジョブは待機します。イメージはディスクに残ります。';
}

// Path: runtimesPage.poolSheet
class _Translations$runtimesPage$poolSheet$ja extends Translations$runtimesPage$poolSheet$en {
  _Translations$runtimesPage$poolSheet$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'コンテナプールを追加';
  @override
  String get editTitle => 'コンテナプールを編集';
  @override
  String get firstPool =>
      '名前付きプールは単一のコンテナプールに置き換わります。container: 以下のキーは各プールの既定値となり、どのプールのラベルにも一致しないジョブは既定プールへ —「デフォルト」とマークされ有効で、ジョブを実行できるプール（アーキテクチャ x64 または arm64 と、求められるツールラベルが一致）— そうでなければ、実行可能な有効プールのうちラベルが最も少ないものへ送られます。';
  @override
  String get name => '名前';
  @override
  String get nameHint => '例: big';
  @override
  String get labelsHint => '例: linux, big';
  @override
  String inherits({required Object value}) => '${value} を継承';
  @override
  String get noLimit => '上限なし';
  @override
  String get docker => 'Docker';
  @override
  String get dockerDefaultOn => '既定（オン）';
  @override
  String get dockerDefaultOff => '既定（オフ）';
  @override
  String get on => 'オン';
  @override
  String get off => 'オフ';
  @override
  String get takesUnclaimed => 'どのプールのラベルにも要求されないジョブを受け持ちます';
  @override
  String get defaultHelp =>
      '1つのプールが既定です。どのプールのラベルでも要求されないコンテナジョブのうち実行できるもの（ジョブのアーキテクチャ x64 または arm64 と求められるツールラベルが一致）と、プールが不明なインスタンスを受け持ちます。このプールをマークすると別のプールのマークが外れます。マークされたプールがオフかジョブを実行できない場合、実行可能な有効プールのうちラベルが最も少ないものがそのジョブを受け持ちます。マークがない場合、そのプールが既定です。';
  @override
  String get image => 'イメージ';
  @override
  String get baseImage => 'ベースイメージ';
  @override
  String get help =>
      '空欄のフィールドは container: セクションの値を使います。実行フラグは 1 行に 1 つの引数です。プールのランナーには kinhin-container-<name> ラベルも付きます。イメージは kinhin image prepare --container --pool <name> でビルドします。';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$ja problem =
      _Translations$runtimesPage$poolSheet$problem$ja._(_root);
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$ja extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ルート';
  @override
  String get add => 'ルートを追加…';
  @override
  String get none => 'ルートなし — すべてのジョブは既定プールを使用します。';
  @override
  String removeNamed({required Object pattern}) => 'ルート ${pattern} を削除';
  @override
  String get defaultHelp => '既定プールは、他のプールが残した割合も保持します。';
  @override
  String unmatched({required Object name}) => '一致しないジョブ → ${name}';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$ja extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get patternHint => 'acme/api  または  acme/api@Workflow Name';
  @override
  String get runtime => 'ランタイム';
  @override
  String get consentMac => 'ホストのみ: このリポジトリのコードを分離せずに Mac 上で直接実行する';
  @override
  late final _Translations$runtimesPage$addRoute$problem$ja problem = _Translations$runtimesPage$addRoute$problem$ja._(
    _root,
  );
}

// Path: runtimesPage.editConfig
class _Translations$runtimesPage$editConfig$ja extends Translations$runtimesPage$editConfig$en {
  _Translations$runtimesPage$editConfig$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'config.yaml を編集';
  @override
  String get openFailed => 'config.yaml を開けません';
  @override
  String get editor => 'config.yaml エディタ';
}

// Path: runtimesPage.install
class _Translations$runtimesPage$install$ja extends Translations$runtimesPage$install$en {
  _Translations$runtimesPage$install$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '${tool} をインストールしますか?';
  @override
  String get withHomebrew => 'kinhin は Homebrew でこれを実行します。数分かかる場合があり、インストーラによってはパスワードの入力が必要だったり、あとで初回起動が必要だったりします。';
  @override
  String get copyCommand => 'コマンドをコピー';
  @override
  String get copied => 'コピーしました';
  @override
  String get install => 'インストール';
}

// Path: runtimesPage.homebrew
class _Translations$runtimesPage$homebrew$ja extends Translations$runtimesPage$homebrew$en {
  _Translations$runtimesPage$homebrew$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Homebrew がインストールされていません';
  @override
  String message({required Object tool}) =>
      'kinhin は Homebrew で ${tool} をインストールします。先に Homebrew をインストールするか、${tool} を自分でダウンロードしてください。';
  @override
  String download({required Object tool}) => '${tool} をダウンロード';
  @override
  String get get => 'Homebrew を入手';
}

// Path: runtimesPage.linux
class _Translations$runtimesPage$linux$ja extends Translations$runtimesPage$linux$en {
  _Translations$runtimesPage$linux$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get open => 'Linux ジョブをセットアップ…';
  @override
  String get title => 'Linux ランタイムを選択';
  @override
  String get tart => 'Tart (Linux VM)';
  @override
  String get containerSummary => 'VM 並みの分離、デーモン不要、高密度、1 インスタンスあたり 8 GB — Debian/Ubuntu ベースのイメージのみ、amd64 非対応、ベータ版。';
  @override
  String get dockerSummary =>
      'すでに Docker プロバイダが動作している場合は最も高密度。amd64 はエミュレーションで、JIT/Go/Java/.NET に注意点があります。カーネルは共有されます。';
  @override
  String get tartSummary => '完全な制御: 任意のディストロ、カーネルモジュール、長時間の sudo。密度は最も低く、1 インスタンスあたり 50 GB で、ISO または公開イメージが必要です。';
  @override
  String get containerNeeds => 'Apple container CLI (brew install container)';
  @override
  String get dockerNeeds => 'Docker Desktop、OrbStack、または colima';
  @override
  String get tartNeeds => 'tart (macOS VM にも使用)';
  @override
  String get useIt => '使用';
}

// Path: settings.language
class _Translations$settings$language$ja extends Translations$settings$language$en {
  _Translations$settings$language$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '言語';
}

// Path: settings.launch
class _Translations$settings$launch$ja extends Translations$settings$launch$en {
  _Translations$settings$launch$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '起動';
  @override
  String get show => '起動時に表示';
  @override
  String get shows => 'kinhin が起動時に表示する内容';
  @override
  late final _Translations$settings$launch$modes$ja modes = _Translations$settings$launch$modes$ja._(_root);
  @override
  late final _Translations$settings$launch$effects$ja effects = _Translations$settings$launch$effects$ja._(_root);
  @override
  String get noMenuBar => 'このデスクトップにはメニューバー項目が表示されません。GNOME では AppIndicator 拡張機能で表示できます。';
  @override
  String get atLogin => 'ログイン時に kinhin を起動';
  @override
  String get notInstalled => 'インストール済みの kinhin.app に適用されます。';
  @override
  String get startFleet => 'ログイン時にフリートを開始';
  @override
  late final _Translations$settings$launch$loginFailed$ja loginFailed = _Translations$settings$launch$loginFailed$ja._(
    _root,
  );
}

// Path: settings.updates
class _Translations$settings$updates$ja extends Translations$settings$updates$en {
  _Translations$settings$updates$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'アップデート';
  @override
  String version({required Object current}) => 'kinhin ${current}';
  @override
  String lastChecked({required Object current, required Object when}) => 'kinhin ${current} — 最終確認 ${when}';
  @override
  String checking({required Object current}) => 'kinhin ${current} — 確認中…';
  @override
  String upToDate({required Object current}) => 'kinhin ${current} は最新です';
  @override
  String upToDateSince({required Object current, required Object when}) => 'kinhin ${current} は最新です — 最終確認 ${when}';
  @override
  String available({required Object version, required Object current}) =>
      'アップデートがあります — kinhin ${version} (現在のバージョン: ${current})。';
  @override
  String failed({required Object reason}) => 'アップデートの確認に失敗しました: ${reason}';
  @override
  String get check => 'アップデートを確認…';
  @override
  String get install => 'アップデートをインストール…';
}

// Path: settings.commandLine
class _Translations$settings$commandLine$ja extends Translations$settings$commandLine$en {
  _Translations$settings$commandLine$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'コマンドラインツール';
  @override
  String get subtitle => 'ターミナルで `kinhin` を使えるようにします。';
  @override
  String get installed => 'インストール済み';
  @override
  String get otherCopy => '別の kinhin を指しています';
  @override
  String get foreign => '別の kinhin がすでにインストールされています';
  @override
  String get notInstalled => '未インストール';
  @override
  String foreignFrom({required Object path, required Object source}) => '${path}（${source}）。kinhin は変更しません。';
  @override
  String foreignAt({required Object path}) => '${path}。kinhin は変更しません。';
  @override
  String linksInto({required Object folder}) => 'コマンドを ${folder} にリンクします。';
  @override
  String get noFolder => '書き込めるフォルダがありません：/opt/homebrew/bin、/usr/local/bin、~/.local/bin。';
  @override
  String get notBundled => 'インストール済みの kinhin.app で利用できます。';
  @override
  String get needsMove => '先に kinhin を「アプリケーション」フォルダに移動してください。';
  @override
  String get install => 'コマンドラインツールをインストール';
  @override
  String get useThisCopy => 'このコピーを使う';
  @override
  String get pathHint => 'ターミナルで kinhin が見つからない場合は、~/.local/bin を PATH に追加してください。';
}

// Path: settings.files
class _Translations$settings$files$ja extends Translations$settings$files$en {
  _Translations$settings$files$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ファイル';
  @override
  String get openConfig => '設定ファイルを開く';
  @override
  String get openLogs => 'ログフォルダを開く';
}

// Path: settings.telemetry
class _Translations$settings$telemetry$ja extends Translations$settings$telemetry$en {
  _Translations$settings$telemetry$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'テレメトリ';
  @override
  String get send => 'テレメトリを送信';
  @override
  String on({required Object signals}) => 'テレメトリはオンで、${signals} をエクスポートしています。';
  @override
  String get notRunning =>
      'テレメトリは config.yaml でオンになっていますが、動作していません。OTEL_SDK_DISABLED が設定されているか、エクスポーターを開始できなかった可能性があります。ログを確認してください。';
  @override
  String get waiting => 'テレメトリは config.yaml でオンになっており、フリートとともに開始します。';
  @override
  String get off => 'テレメトリはオフです。';
  @override
  String unreachable({required Object reason}) => 'daemon のテレメトリ状態を読み取れませんでした: ${reason}';
  @override
  String get exportedBy => 'daemon がエクスポートしています。';
  @override
  String get prometheusAddress => 'Prometheus のアドレス';
  @override
  String get noProblems => 'エクスポートの問題は報告されていません。';
  @override
  String recentProblem({required Object when, required Object count, required Object message}) =>
      'エクスポートの問題 ${when}(これまで ${count} 件): ${message}';
  @override
  String lastProblem({required Object when, required Object count, required Object message}) =>
      '直近のエクスポートの問題 ${when}(これまで ${count} 件): ${message}';
  @override
  String get turnedOn => 'config.yaml でテレメトリをオンにしました。';
  @override
  String get turnedOff => 'config.yaml でテレメトリをオフにしました。';
  @override
  String get addressSaved => 'Prometheus のアドレスを config.yaml に保存しました。';
  @override
  String get addressRemoved => 'Prometheus エンドポイントを config.yaml から削除しました。';
  @override
  String get hint =>
      'コレクターのアドレス、シグナルなどは config.yaml で設定します。コレクターの認証情報はファイルではなく、環境変数 OTEL_EXPORTER_OTLP_HEADERS に設定してください。';
}

// Path: settings.webhook
class _Translations$settings$webhook$ja extends Translations$settings$webhook$en {
  _Translations$settings$webhook$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '名前';
  @override
  String get defaultSeverity => 'デフォルト';
}

// Path: settings.daemon
class _Translations$settings$daemon$ja extends Translations$settings$daemon$en {
  _Translations$settings$daemon$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'デーモンモード';
  @override
  String get subtitleMac => 'フリートはバックグラウンドの LaunchAgent で動作し、kinhin を終了しても動き続けます。';
  @override
  String get installed => 'インストール済み';
  @override
  String get running => '実行中';
  @override
  String get serving => 'フリートを処理中';
  @override
  String get notServing => '処理していません';
  @override
  String get restart => 'デーモンを再起動';
  @override
  String get install => 'デーモンをインストール…';
  @override
  String get uninstall => 'デーモンをアンインストール…';
  @override
  String get restarting => 'デーモンを再起動しています…';
  @override
  String get installing => 'デーモンをインストール中…';
  @override
  String get uninstalling => 'デーモンをアンインストール中…';
  @override
  String get uninstallHint => 'アンインストールするとフリートは停止します。kinhin は次に開いたときにデーモンを再インストールします。';
  @override
  String get confirmTitle => 'デーモンをアンインストールしますか？';
  @override
  String get confirmMessage => 'フリートは停止し、VM は削除され、実行中のジョブはキャンセルされます。kinhin は次に開いたときにデーモンを再インストールします。';
  @override
  String get confirm => 'アンインストール';
  @override
  String get binaryMissing => 'デーモンの LaunchAgent はインストールされていますが、バイナリがありません — `kinhin daemon uninstall` を実行して削除してください';
  @override
  String mismatch({required Object daemon, required Object app}) => 'バックグラウンドデーモンは ${daemon} を実行中ですが、このアプリは ${app} です。';
  @override
  String olderBuild({required Object app}) => 'バックグラウンドデーモンはこのアプリ（${app}）より古いビルドを実行中です。';
  @override
  String get useThisCopy => 'このアプリのコピーを使う';
}

// Path: settings.sandbox
class _Translations$settings$sandbox$ja extends Translations$settings$sandbox$en {
  _Translations$settings$sandbox$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get users => 'サンドボックス用ユーザ';
  @override
  String get ready => 'インストール済み';
  @override
  String get notInstalled => '未インストール';
  @override
  String get needsAttention => '要確認';
  @override
  String get missing => 'サンドボックス用ユーザがインストールされていません。インストールするまで、strict のサンドボックスタスクは拒否されます。';
  @override
  String get broken => 'サンドボックス用ユーザの準備ができていません。strict のサンドボックスタスクは拒否される可能性があります。';
  @override
  String get installWith => 'ターミナルでサンドボックスユーザーとそのツールをインストールします (1 つのコマンド):';
  @override
  String get repairWith => 'ターミナルで修復します (1 つのコマンド):';
  @override
  String get copyCommand => 'コマンドをコピー';
}

// Path: settings.reset
class _Translations$settings$reset$ja extends Translations$settings$reset$en {
  _Translations$settings$reset$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'リセット';
  @override
  String get action => 'kinhin をリセット…';
  @override
  String get preparing => 'リセットを準備中…';
  @override
  String get scopeTitle => 'kinhin をリセット';
  @override
  String get scopeMessage => '消去する範囲を選択してください。次の画面で削除される内容を正確に確認できます — この操作は取り消せません。';
  @override
  String get next => '続ける';
  @override
  String planTitle({required Object scope}) => 'kinhin をリセット — ${scope}?';
  @override
  String get wordTitle => '確認のため reset と入力';
  @override
  String get wordMessage => 'kinhin は上記のすべてを完全に削除します。元に戻すことはできず、何も残りません。';
  @override
  String wordHint({required Object word}) => '${word} と入力';
  @override
  String get erase => '消去';
  @override
  late final _Translations$settings$reset$scopes$ja scopes = _Translations$settings$reset$scopes$ja._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$ja extends Translations$settings$feedback$en {
  _Translations$settings$feedback$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'フィードバック';
}

// Path: settings.support
class _Translations$settings$support$ja extends Translations$settings$support$en {
  _Translations$settings$support$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin を支援';
  @override
  String get open => 'kinhin を支援…';
  @override
  String get message => 'kinhin は無料で、1 人の開発者が作っています。寄付とスポンサーが開発を支えています。';
  @override
  String get wantLogo => 'ロゴを掲載しませんか?';
  @override
  String get becomeSponsor => 'スポンサーになる';
}

// Path: setup.steps
class _Translations$setup$steps$ja extends Translations$setup$steps$en {
  _Translations$setup$steps$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get connect => 'コードを接続';
  @override
  late final _Translations$setup$steps$machine$ja machine = _Translations$setup$steps$machine$ja._(_root);
  @override
  String get review => '確認して開始';
}

// Path: setup.buttons
class _Translations$setup$buttons$ja extends Translations$setup$buttons$en {
  _Translations$setup$buttons$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get skip => '今はスキップ';
  @override
  String get openConfig => 'config.yaml を開く';
  @override
  String get next => '続ける';
  @override
  String get start => 'フリートを開始';
}

// Path: setup.blockers
class _Translations$setup$blockers$ja extends Translations$setup$blockers$en {
  _Translations$setup$blockers$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String connect({required Object forges}) => '${forges} に接続し、リポジトリ、プロジェクト、またはグループを選択してください (ステップ 1)。';
  @override
  String get runtime => 'ジョブを実行する環境をセットアップしてください (ステップ 2): Linux ランタイム (Docker または Apple コンテナ)、または macOS ジョブ用の tart。';
  @override
  String label({required Object reasons}) => 'まだ続行できません: ${reasons}';
}

// Path: setup.mac
class _Translations$setup$mac$ja extends Translations$setup$mac$en {
  _Translations$setup$mac$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'macOS ジョブ (省略可)';
  @override
  String get subtitle => 'tart を使用した使い捨て仮想マシンで macOS ワークフローを実行します。Linux ジョブだけが必要な場合はスキップしてください。';
  @override
  String get tart => 'tart';
  @override
  String get baseImage => 'ベースイメージ';
  @override
  String get prepare => 'イメージを準備';
  @override
  String get rebuild => 'イメージを再構築…';
  @override
  String get needsTart => '先に tart が必要です';
  @override
  String imageReady({required Object image}) => '${image} 準備完了 ✓';
  @override
  String imageMissing({required Object image}) => '${image} は未準備です — 初回のみ時間がかかります';
  @override
  String get imageBuilding => 'ランナーイメージを準備中です — しばらくかかります…';
  @override
  String cost({required Object gb, required Object time}) =>
      'macOS イメージの準備では、約 ${gb} GB をダウンロードして保存し、1 回あたり${time}ほどかかります。実行中でもフリートを開始できます。処理はバックグラウンドで続行され、完了すると macOS ジョブが始まります。Linux ランタイムははるかに小さくなります。';
  @override
  String get imagesHint =>
      'Xcode ベースや Linux ベースなど、追加で準備するイメージです。それぞれ独自のベースを持ち、個別に再構築されます。名前に Linux を含むイメージでは、フリートの `macos` ラベルが自動的に外されます。';
  @override
  String get servesLinux =>
      'tart は Linux ジョブを処理中です — ベースイメージは下の「Linux ジョブ」で選択します。macOS ジョブの実行先を確保するため、「その他のイメージ」に macOS イメージを追加してください。';
  @override
  String get costTime => '20〜60 分';
  @override
  String get rebuildTitle => 'ランナーイメージを再構築しますか?';
  @override
  String get rebuildMessage =>
      '既存のイメージを、選択したベースイメージから新しくビルドしたものに置き換えます。時間がかかります。実行中の VM は動作を続け、新しい VM は再構築したイメージを使用します。';
  @override
  String get rebuildConfirm => '再構築';
}

// Path: setup.linux
class _Translations$setup$linux$ja extends Translations$setup$linux$en {
  _Translations$setup$linux$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Linux ジョブ (省略可)';
  @override
  late final _Translations$setup$linux$subtitle$ja subtitle = _Translations$setup$linux$subtitle$ja._(_root);
  @override
  String get setUp => 'Linux ジョブをセットアップ…';
  @override
  String get appleContainer => 'Apple コンテナ';
  @override
  String get docker => 'Docker';
  @override
  String get tart => 'Tart (Linux VM)';
  @override
  String get buildImage => 'イメージをビルド…';
  @override
  String get macosLabel =>
      'フリートのラベルに「macos」が含まれているため、macOS ジョブがこの Linux VM に送られます。config.yaml の labels から「macos」を削除してください (ジョブが要求する場合は「linux」を追加してください)。';
  @override
  String get tartImage => 'ベースイメージを保存しました。反映するにはイメージを再構築してください。';
  @override
  late final _Translations$setup$linux$switchedOn$ja switchedOn = _Translations$setup$linux$switchedOn$ja._(_root);
  @override
  String get chooseTitle => 'Linux ランタイムを選択';
  @override
  late final _Translations$setup$linux$summaries$ja summaries = _Translations$setup$linux$summaries$ja._(_root);
  @override
  late final _Translations$setup$linux$needs$ja needs = _Translations$setup$linux$needs$ja._(_root);
  @override
  String get use => '使用';
  @override
  String get installAndUse => 'インストールして使用';
  @override
  String get startAndUse => 'サービスを開始して使用';
  @override
  String get unavailable => '先に tart が必要です';
}

// Path: setup.tools
class _Translations$setup$tools$ja extends Translations$setup$tools$en {
  _Translations$setup$tools$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get installed => 'インストール済み ✓';
  @override
  String get missing => '未インストール';
  @override
  String get stopped => 'インストール済みですが、サービスが実行されていません';
  @override
  String unsupported({required Object reason}) => '非対応 — ${reason}';
  @override
  String get install => 'インストール…';
  @override
  String get startService => 'サービスを開始';
}

// Path: setup.install
class _Translations$setup$install$ja extends Translations$setup$install$en {
  _Translations$setup$install$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object tool}) => '${tool} をインストールしますか?';
  @override
  String get hint => 'kinhin は Homebrew でこれを実行します。数分かかる場合があり、インストーラによってはパスワードの入力が必要だったり、あとで初回起動が必要だったりします。';
  @override
  String get confirm => 'インストール';
  @override
  String get copy => 'コマンドをコピー';
  @override
  String get copied => 'コピーしました';
  @override
  String download({required Object tool}) => '${tool} をダウンロード';
  @override
  String get brewTitle => 'Homebrew がインストールされていません';
  @override
  String brewHint({required Object tool}) =>
      'kinhin は Homebrew で ${tool} をインストールします。先に Homebrew をインストールするか、${tool} を自分でダウンロードしてください。';
  @override
  String get getBrew => 'Homebrew を入手';
}

// Path: setup.review
class _Translations$setup$review$ja extends Translations$setup$review$en {
  _Translations$setup$review$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get serving => '処理中:';
  @override
  String get servingNothing => '処理中:  — まだ選択されていません';
  @override
  String account({required Object target, required Object forge, required Object name}) =>
      '•  ${target} — ${forge}、アカウント ${name}';
  @override
  String runsOn({required Object runtimes}) => '実行先:  ${runtimes}';
  @override
  String image({required Object gb}) => 'イメージ:  準備中です (約 ${gb} GB)。バックグラウンドで続行され、完了すると macOS ジョブが開始されます。';
  @override
  String capacity({required Object shares}) => 'キャパシティ:  ${shares}';
  @override
  String get needed => '必要なもの:';
  @override
  String get autostart => 'ログイン時にフリートを自動的に開始';
  @override
  late final _Translations$setup$review$labels$ja labels = _Translations$setup$review$labels$ja._(_root);
}

// Path: setup.runsOn
class _Translations$setup$runsOn$ja extends Translations$setup$runsOn$en {
  _Translations$setup$runsOn$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'macOS ジョブ (tart)';
  @override
  String both({required Object linux}) => 'macOS ジョブ (tart) と Linux ジョブ (${linux})';
  @override
  String linux({required Object linux}) => 'Linux ジョブのみ (${linux}) — macOS ジョブには、未セットアップの tart が必要です';
  @override
  String get nothing => 'まだありません';
}

// Path: setup.tune
class _Translations$setup$tune$ja extends Translations$setup$tune$en {
  _Translations$setup$tune$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '調整 (省略可)';
  @override
  late final _Translations$setup$tune$single$ja single = _Translations$setup$tune$single$ja._(_root);
  @override
  String get toolchains => 'ツールチェーン';
  @override
  String get intro =>
      'リポジトリごとに独自のツールチェーンが必要ですが、このアプリでは何も選択しません。リポジトリの .kinhin/config.yml (または旧 .kinhin.yml。config.yaml で projects: エントリに repo_file: true を指定すると有効) で宣言するか、config.yaml の projects[].toolchains に直接記載してください。';
  @override
  String get repoTitle => 'リポジトリ内: .kinhin/config.yml';
  @override
  String get repoNote => 'これを .kinhin/config.yml としてリポジトリにコミットし、2 番目のスニペットで config.yaml で有効にします。';
  @override
  String get honorTitle => 'config.yaml で: リポジトリのファイルを使用';
  @override
  late final _Translations$setup$tune$honorNote$ja honorNote = _Translations$setup$tune$honorNote$ja._(_root);
  @override
  String get directTitle => 'config.yaml で: ツールチェーンを直接記載';
  @override
  String get directNote => 'リポジトリのファイルは不要です。これらのバージョンは、一致するすべてのリポジトリに適用されます。';
  @override
  String get none => 'どちらもないリポジトリはプレーンなベースイメージを使用し、ツールチェーンはビルドされません。ジョブごとに `kinhin-toolchain install` を実行することもできます。';
  @override
  String get docs => 'ドキュメントを読む: プロジェクトごとのツールチェーン';
}

// Path: system.failure
class _Translations$system$failure$ja extends Translations$system$failure$en {
  _Translations$system$failure$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin で問題が発生しました';
  @override
  String message({required Object reason}) =>
      'kinhin が予期せず終了しました:\n\n${reason}\n\nログ: ~/Library/Application Support/Kinhin/logs/';
}

// Path: tasks.empty
class _Translations$tasks$empty$ja extends Translations$tasks$empty$en {
  _Translations$tasks$empty$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'タスクはまだありません';
  @override
  String get text => 'スクリプトやコマンドをスケジュールします。実行ごとに新しい VM か専用フォルダを持つサンドボックスが用意され、保持する成果物を除いて終了後に削除されます。';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$ja extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$tasks$gallery$fields$ja fields = _Translations$tasks$gallery$fields$ja._(_root);
}

// Path: tasks.tiles
class _Translations$tasks$tiles$ja extends Translations$tasks$tiles$en {
  _Translations$tasks$tiles$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get nextRun => '次回実行';
  @override
  String get lastDay => '過去 24 時間';
  @override
  String succeeded({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 件成功');
  @override
  String failedMissed({required Object failed, required Object missed}) => '${failed} 件失敗 · ${missed} 件未実行';
  @override
  String get runningNow => '現在実行中';
  @override
  String tasks({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} タスク');
  @override
  String places({required Object sandboxed, required Object vm, required Object unisolated}) =>
      'サンドボックス ${sandboxed} · VM ${vm} · 分離なし ${unisolated}';
  @override
  String docker({required Object n}) => 'Docker ${n}';
}

// Path: tasks.list
class _Translations$tasks$list$ja extends Translations$tasks$list$en {
  _Translations$tasks$list$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'すべてのタスク';
  @override
  String get subtitle => 'CI ジョブは Fleet に残ります。これは kinhin 自体が開始する実行です。';
  @override
  String get task => 'タスク';
  @override
  String get isolation => '分離';
  @override
  String get nextRun => '次回実行';
  @override
  String get on => 'オン';
  @override
  String schedule({required Object name}) => '${name} をスケジュール';
  @override
  String unisolated({required Object name}) => '${name} は分離されていません: サンドボックスなしであなたのユーザーとして実行されます。';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} は実行できません。Mac では isolation strict で Docker を使えません。config.yaml で runtime を tart、container、sandboxed のいずれかにするか、isolation を shared にしてください。';
}

// Path: tasks.places
class _Translations$tasks$places$ja extends Translations$tasks$places$en {
  _Translations$tasks$places$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get docker => 'Docker';
  @override
  String get sandboxed => 'サンドボックス';
  @override
  String get sandboxUser => '専用ユーザ';
  @override
  String get sandboxYou => 'サンドボックス(自分)';
  @override
  String get unisolated => '非分離';
  @override
  String get unavailable => '実行できません';
}

// Path: tasks.states
class _Translations$tasks$states$ja extends Translations$tasks$states$en {
  _Translations$tasks$states$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get neverRun => '未実行';
  @override
  String get running => '実行中';
  @override
  String get succeeded => '成功';
  @override
  String get failed => '失敗';
  @override
  String get timedOut => 'タイムアウト';
  @override
  String get cancelled => 'キャンセル';
  @override
  String get skipped => 'スキップ';
  @override
  String get missed => '逃した';
}

// Path: tasks.triggers
class _Translations$tasks$triggers$ja extends Translations$tasks$triggers$en {
  _Translations$tasks$triggers$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get schedule => 'スケジュール';
  @override
  String get manual => '手動';
  @override
  String get catchUp => '逃した → 1 回実行';
  @override
  String get check => 'チェック';
}

// Path: tasks.reasons
class _Translations$tasks$reasons$ja extends Translations$tasks$reasons$en {
  _Translations$tasks$reasons$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String exited({required Object code}) => '終了コード ${code} で終了しました';
  @override
  String timedOut({required Object limit}) => 'タイムアウト ${limit} を超えたため停止されました';
  @override
  String get interrupted => '中断: 実行していたプロセスが終了しました';
  @override
  String get overlapped => 'スキップ: 前の実行がまだ続いています (concurrency: forbid)';
  @override
  String get queueFull => 'スキップ: 待機中の実行キューがいっぱいです';
  @override
  String missed({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
        n,
        other: 'kinhin が実行されていない間に ${n} 以降の予約実行が ${time} 回逃されました',
      );
}

// Path: tasks.schedule
class _Translations$tasks$schedule$ja extends Translations$tasks$schedule$en {
  _Translations$tasks$schedule$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get byHand => '手動で実行';
  @override
  String every({required Object time}) => '${time} ごと';
}

// Path: tasks.overlap
class _Translations$tasks$overlap$ja extends Translations$tasks$overlap$en {
  _Translations$tasks$overlap$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get skip => '新しい実行をスキップ';
  @override
  String get queue => '新しい実行をキューに追加';
  @override
  String get both => '両方を実行';
}

// Path: tasks.whenMissed
class _Translations$tasks$whenMissed$ja extends Translations$tasks$whenMissed$en {
  _Translations$tasks$whenMissed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get skip => 'スキップ';
  @override
  String get runOnce => '復帰時に 1 回実行';
}

// Path: tasks.check
class _Translations$tasks$check$ja extends Translations$tasks$check$en {
  _Translations$tasks$check$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'チェック';
  @override
  String get subtitle => 'タスクをランナーで 1 回実行し、見つかったツールを一覧表示します。再試行なしの実際の実行です。';
  @override
  String get button => 'チェック';
  @override
  String get running => 'ランナーでチェック中…';
  @override
  String checked({required Object time}) => '${time} に確認済み';
  @override
  String get never => 'まだチェックしていません。チェックはタスクの VM、コンテナ、またはサンドボックスを 1 回起動し、コマンドを書かれたとおりに実行します。';
  @override
  String get found => '見つかりました';
  @override
  String get missing => '未保存';
  @override
  String get unknown => '不明';
  @override
  late final _Translations$tasks$check$summary$ja summary = _Translations$tasks$check$summary$ja._(_root);
}

// Path: tasks.history
class _Translations$tasks$history$ja extends Translations$tasks$history$en {
  _Translations$tasks$history$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '実行履歴';
  @override
  String get subtitle => '直近 50 回の実行と、そのログおよびアーティファクト。';
  @override
  String get none => '実行はまだありません。';
}

// Path: tasks.log
class _Translations$tasks$log$ja extends Translations$tasks$log$en {
  _Translations$tasks$log$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ログ';
  @override
  String get finished => '完了';
  @override
  String get none => '出力はありません。';
  @override
  String get newest => '出力には最新の 500 行が表示されます。';
}

// Path: tasks.artifacts
class _Translations$tasks$artifacts$ja extends Translations$tasks$artifacts$en {
  _Translations$tasks$artifacts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'アーティファクト';
  @override
  String get subtitle => '実行のフォルダーが削除される前にコピーされました。';
}

// Path: tasks.settings
class _Translations$tasks$settings$ja extends Translations$tasks$settings$en {
  _Translations$tasks$settings$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '設定';
  @override
  String get schedule => 'スケジュール';
  @override
  String get command => 'コマンド';
  @override
  String get isolation => '分離';
  @override
  String get overlap => '実行が重なった場合';
  @override
  String get missed => '実行を逃した場合';
  @override
  String get timeout => 'タイムアウト';
  @override
  String get network => 'ネットワーク';
  @override
  String get noNetwork => 'ネットワークなし';
  @override
  String get artifacts => 'アーティファクトを保持';
  @override
  String get environment => '環境変数';
  @override
  String get stored => '保存済み';
  @override
  String get missing => '未保存';
}

// Path: tasks.isolationDetail
class _Translations$tasks$isolationDetail$ja extends Translations$tasks$isolationDetail$en {
  _Translations$tasks$isolationDetail$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get vm => '実行ごとに新しい Tart VM を作り、終了後に削除します';
  @override
  String get container => '実行ごとに新しい Apple コンテナを作り、終了後に削除します';
  @override
  String get docker => '実行ごとに新しい Docker コンテナを作り、終了後に削除します · カーネルは共有されます';
  @override
  String sandboxUser({required Object profile}) => 'プロファイル: ${profile} · 専用のサンドボックスユーザとして実行';
  @override
  String sandboxYou({required Object profile}) => 'プロファイル: ${profile} · あなたとして実行されるため、他のプロセスを読み取れます';
}

// Path: tasks.form
class _Translations$tasks$form$ja extends Translations$tasks$form$en {
  _Translations$tasks$form$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => '新しいタスク';
  @override
  String get add => 'タスクを追加';
  @override
  late final _Translations$tasks$form$source$ja source = _Translations$tasks$form$source$ja._(_root);
  @override
  String get task => 'タスク';
  @override
  String get name => '名前';
  @override
  String get command => 'コマンドまたはスクリプト';
  @override
  String get schedule => 'スケジュール';
  @override
  String get cronExpression => 'Cron 式';
  @override
  String get byHand => '手動';
  @override
  String get timeZone => 'タイムゾーン';
  @override
  String get interval => '間隔 (例: 30m または 6h)';
  @override
  String next({required Object times}) => '次回: ${times}';
  @override
  String get overlap => '前回の実行がまだ続いている場合';
  @override
  String get overlapSkip => 'スキップ';
  @override
  String get overlapQueue => 'キュー';
  @override
  String get overlapAllow => '重複を許可';
  @override
  String get missedMac => 'その時点で Mac がスリープしていた場合';
  @override
  String get timeout => 'タイムアウト (分)';
  @override
  String get retries => '再試行';
  @override
  String get isolation => '分離';
  @override
  String get modeNone => 'なし';
  @override
  String get noneWarning => '「なし」はあなたのユーザーとしてフルアクセスで実行されます。キーチェーンやファイルが必要な場合を除き、VM かサンドボックスを選んでください。';
  @override
  String get consent => 'このタスクが分離されていないことを理解しています';
  @override
  String get runtime => 'ランタイム';
  @override
  String get tart => 'Tart VM';
  @override
  String get container => 'コンテナ';
  @override
  String get image => 'イメージ (任意)';
  @override
  String get vmHelp =>
      '実行ごとに新しい Tart VM または Apple コンテナを作成し、後で削除します。イメージは `kinhin image prepare` でビルドしたもので、チェックに記載されたツールがすでに含まれている必要があります。';
  @override
  String get dockerHelp =>
      '実行ごとに制限を強めた新しい Docker コンテナを作成し、後で削除します。ほかのコンテナと 1 つの Linux カーネルを共有するため、VM より保護は弱くなります。Docker が起動していて、イメージに bash とチェックに記載されたツールが含まれている必要があります。イメージを空欄にすると、Docker ランナーのイメージを使います。';
  @override
  String get profile => 'プロファイル';
  @override
  String get generic => '汎用';
  @override
  String get node => 'Node';
  @override
  String get xcode => 'Xcode';
  @override
  String get network => 'ネットワークホスト (任意)';
  @override
  String get inspect => 'HTTPS を検査';
  @override
  String get inspectHelp => 'サンドボックスはこれらのホストへの HTTPS を復号し、別のサイト宛てのリクエストを拒否します。証明書をピン留めするプログラムは動作しなくなります。';
  @override
  String get inspectNeedsHost => 'HTTPS の検査にはネットワークホストが必要です。';
  @override
  String get sandboxUserHelp =>
      'あなたではなく専用のサンドボックスユーザとして実行されるため、あなたのプロセスを読み取れません。iOS シミュレータとログインキーチェーンでの署名は使えず、config.yaml にホストを指定しない限りネットワークもありません。自分のユーザで実行するには、config.yaml で `isolation: shared` を指定してください。';
  @override
  String get environment => '環境変数';
  @override
  String get environmentHelp => '通常の変数です。値は config.yaml にテキストとして保存されます。';
  @override
  String get value => '値';
  @override
  String get addVariable => '変数を追加';
  @override
  String get removeVariable => '変数を削除';
  @override
  String get secrets => 'シークレット';
  @override
  String get item => 'キーチェーン項目';
  @override
  String get addSecret => 'シークレットを追加';
  @override
  String get removeSecret => 'シークレットを削除';
  @override
  String get secretEnvDocker => 'Docker タスクはシークレットをファイルとしてのみ受け取ります。Env を使うには、VM かサンドボックスを選んでください。';
  @override
  String get checkSubtitle => 'タスクをランナーで 1 回実行し、必要なツールごとにプローブします。';
  @override
  String get checkNever => 'まだチェックしていません。チェックは実際の実行なので、副作用がある場合があります。';
  @override
  late final _Translations$tasks$form$problems$ja problems = _Translations$tasks$form$problems$ja._(_root);
}

// Path: tasks.command
class _Translations$tasks$command$ja extends Translations$tasks$command$en {
  _Translations$tasks$command$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get command => 'コマンド';
  @override
  String get isolation => '分離';
  @override
  String get timeout => 'タイムアウト';
  @override
  String get run => '実行';
}

// Path: toolchains.guide
class _Translations$toolchains$guide$ja extends Translations$toolchains$guide$en {
  _Translations$toolchains$guide$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get intro =>
      'リポジトリごとに独自のツールチェーンが必要ですが、このアプリでは何も選択しません。リポジトリの .kinhin/config.yml (または旧 .kinhin.yml。config.yaml で projects: エントリに repo_file: true を指定すると有効) で宣言するか、config.yaml の projects[].toolchains に直接記載してください。';
  @override
  String get neither => 'どちらもないリポジトリはプレーンなベースイメージを使用し、ツールチェーンはビルドされません。ジョブごとに `kinhin-toolchain install` を実行することもできます。';
  @override
  String get docs => 'ドキュメントを読む: プロジェクトごとのツールチェーン';
  @override
  late final _Translations$toolchains$guide$repoFile$ja repoFile = _Translations$toolchains$guide$repoFile$ja._(_root);
  @override
  late final _Translations$toolchains$guide$honor$ja honor = _Translations$toolchains$guide$honor$ja._(_root);
  @override
  late final _Translations$toolchains$guide$direct$ja direct = _Translations$toolchains$guide$direct$ja._(_root);
}

// Path: toolchains.repos
class _Translations$toolchains$repos$ja extends Translations$toolchains$repos$en {
  _Translations$toolchains$repos$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'リポジトリ';
  @override
  String baseImage({required Object name}) => 'ベースイメージ: ${name}';
  @override
  late final _Translations$toolchains$repos$source$ja source = _Translations$toolchains$repos$source$ja._(_root);
  @override
  late final _Translations$toolchains$repos$detail$ja detail = _Translations$toolchains$repos$detail$ja._(_root);
}

// Path: toolchains.images
class _Translations$toolchains$images$ja extends Translations$toolchains$images$en {
  _Translations$toolchains$images$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String lastUsed({required Object when}) => '最終使用 ${when}';
  @override
  String get repoFileTitle => '次の .kinhin/config.yml ファイルのイメージ';
  @override
  String get repoFileSubtitle => '固定のツールチェーンリストに含まれない派生イメージです。バージョンはジョブ実行時にリポジトリのファイルから取得されました。';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$ja extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'イメージ';
}

// Path: toolchains.base
class _Translations$toolchains$base$ja extends Translations$toolchains$base$en {
  _Translations$toolchains$base$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ベースイメージ';
  @override
  String get subtitle => 'すべてのジョブが開始時に使用するイメージです。ツールチェーンを含むリポジトリごとのイメージは、これからクローンされます。';
  @override
  String get defaultImage => 'デフォルト';
  @override
  String get macos => 'macOS イメージ (tart)';
  @override
  String get appleContainer => 'Linux イメージ (Apple コンテナ)';
  @override
  String get docker => 'Linux イメージ (Docker)';
  @override
  String get rebuild => 'ベースイメージを再構築…';
  @override
  String confirmTitle({required Object image}) => '${image}を再構築しますか?';
  @override
  String get confirmMessage =>
      'ベースイメージを、ランナーエージェントのみを含む新しいものに置き換えます。10〜30 分かかる場合があり、大量のダウンロードが発生します。ツールチェーンを含むリポジトリごとのイメージは、ジョブで必要になったときに別途ビルドされます。';
  @override
  String get confirm => 'イメージを再構築';
  @override
  String running({required Object image}) => '${image}を再構築中… しばらくかかります。';
  @override
  String succeeded({required Object image}) => '${image}を再構築しました ✓';
  @override
  String get cancelled => 'キャンセルしました — 以前のイメージは変更されていません';
}

// Path: toolchains.catalog
class _Translations$toolchains$catalog$ja extends Translations$toolchains$catalog$en {
  _Translations$toolchains$catalog$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get examples => '例';
  @override
  String get stacksNote => '同梱レシピ: 複数のツールをまとめてインストールします。';
  @override
  String get examplesNote => 'リポジトリの .kinhin/config.yml (または config.yaml) にコピーします。';
  @override
  String get bothSystems => 'macOS · Linux';
  @override
  String get macosOnly => 'macOS のみ';
  @override
  String get linuxOnly => 'Linux のみ';
  @override
  String get latest => '最新';
  @override
  String get noVersion => '@version なし';
  @override
  String requires({required Object names}) => 'specs に ${names} が必要です (暗黙的にはインストールされません)';
  @override
  String get bakeTitle => 'イメージのビルド方法';
  @override
  String get bake =>
      '各プロジェクトのツールチェーンは、ベースイメージからクローンしたイメージに 1 回だけビルドされるため、同じ構成のリポジトリ間でイメージが共有されます。待機中のジョブは、ジョブのブランチまたはタグにあるリポジトリの .kinhin/config.yml (または .kinhin.yml) から構成を解決します (プロジェクトエントリに repo_file: true がある場合のみ)。なければ、プロジェクトエントリ自身の toolchains を使用します。どちらもないリポジトリはプレーンなベースイメージを使用し、ジョブごとに kinhin-toolchain install を実行できます。イメージがまだビルドされていない場合は、バックグラウンドでビルドが始まり、その間ジョブはベースイメージで実行されます。以降のジョブにはビルド済みイメージが使われます。フォークのプルリクエストでは、リポジトリ自身のファイルは使用されません。使われなくなった派生イメージや、イメージ数の上限を超えたものは削除されます。';
  @override
  String get platforms =>
      'macOS 専用のエントリ (react-native など) は Linux イメージではスキップされます。@version のないツール (php、dotnet、yamllint、composer) は、そのプラットフォームの現行リリースをインストールします。';
  @override
  late final _Translations$toolchains$catalog$goNode$ja goNode = _Translations$toolchains$catalog$goNode$ja._(_root);
  @override
  late final _Translations$toolchains$catalog$web$ja web = _Translations$toolchains$catalog$web$ja._(_root);
  @override
  late final _Translations$toolchains$catalog$flutter$ja flutter = _Translations$toolchains$catalog$flutter$ja._(_root);
  @override
  late final _Translations$toolchains$catalog$expo$ja expo = _Translations$toolchains$catalog$expo$ja._(_root);
  @override
  late final _Translations$toolchains$catalog$jvm$ja jvm = _Translations$toolchains$catalog$jvm$ja._(_root);
}

// Path: tools.workflow
class _Translations$tools$workflow$ja extends Translations$tools$workflow$en {
  _Translations$tools$workflow$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get choose => 'ワークフローファイルを選択…';
  @override
  String get job => 'ジョブ';
  @override
  String get jobLabel => 'ワークフローのジョブ';
  @override
  String get allJobs => 'すべてのジョブ';
  @override
  String get noJobs => '実行するジョブがありません';
  @override
  String get run => 'ワークフローを実行';
  @override
  String get runAgain => 'もう一度実行';
  @override
  String get done => '完了';
  @override
  String get running => '実行中';
  @override
  String partial({required Object n}) => '一部 — ${n} 件を未対応のためスキップ';
  @override
  String failedJobs({required Object n}) => '${n} 件失敗';
}

// Path: tools.video
class _Translations$tools$video$ja extends Translations$tools$video$en {
  _Translations$tools$video$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'リポジトリを選択…';
  @override
  String get changeRepository => 'リポジトリを変更…';
  @override
  String get repositoryHint => 'ビデオを保持する .kinhin/videos/ フォルダがあるリポジトリを選択します。';
  @override
  String get video => 'ビデオ';
  @override
  String get none => 'ここにビデオはまだありません。下で作成してください。';
  @override
  String get newName => '新しいビデオ名 (デフォルト: launch)';
  @override
  String get create => '新規ビデオ';
  @override
  String get fast => '高速プレビュー';
  @override
  String get build => 'ビルド';
  @override
  late final _Translations$tools$video$show$ja show = _Translations$tools$video$show$ja._(_root);
  @override
  String get imageNote => 'ビルドはコンテナ (Apple コンテナまたは Docker) 内で実行されます。初回ビルドではビデオ用イメージをダウンロードします。';
  @override
  String get searchHint => '無料の音楽を検索 (CC0 とパブリックドメイン)';
  @override
  String get search => '検索';
  @override
  String get addToVideo => 'ビデオに追加';
  @override
  String added({required Object title, required Object video}) => '「${title}」を ${video} に追加しました。';
  @override
  String saved({required Object title, required Object lines}) => '「${title}」を保存しました。次をビデオの設定に追加してください:\n${lines}';
  @override
  String get license => 'ライセンスは提供元の表記に従います。トラックの利用方法はご自身の責任となります。';
}

// Path: tray.label
class _Translations$tray$label$ja extends Translations$tray$label$en {
  _Translations$tray$label$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'kinhin、停止中';
  @override
  String get starting => 'kinhin、開始中';
  @override
  String get stopping => 'kinhin、停止処理中';
  @override
  String running({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: 'kinhin、ランナー ${n} 台');
  @override
  String paused({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: 'kinhin、ランナー ${n} 台、一時停止中');
  @override
  String get updatingQueue => 'kinhin、キューを更新中';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$ja extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'トークンはキーチェーンに保存されています ✓ — 置き換える場合のみ新しいものを貼り付けてください。';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$ja extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'キーチェーンエラー — ${reason}';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$ja extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      '1 つのリポジトリには owner/name を、組織内のすべてのリポジトリを処理する場合は組織名のみを使用します。トークンはファイルではなくキーチェーンに保存されます。GitHub はデフォルトで github.com にホストされています。エンタープライズホストは、GHES (https://github.example.com) または GHEC のデータレジデンシー (https://acme.ghe.com) の場合のみ追加してください。';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$ja extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => '1 つのリポジトリ (またはプロジェクト) にはパスを、配下すべてを処理する場合はグループ名または組織名を使用します。トークンはファイルではなくキーチェーンに保存されます。';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$ja extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get sandboxUsers => 'サンドボックス用ユーザ';
}

// Path: fleet.lane.isolation
class _Translations$fleet$lane$isolation$ja extends Translations$fleet$lane$isolation$en {
  _Translations$fleet$lane$isolation$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get vm => 'VM';
  @override
  String get container => 'コンテナ';
  @override
  String get none => '非分離';
}

// Path: isolation.levels.vm
class _Translations$isolation$levels$vm$ja extends Translations$isolation$levels$vm$en {
  _Translations$isolation$levels$vm$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '仮想マシン';
  @override
  String get badge => 'デフォルト';
  @override
  String get summary => '新しい Tart VM または Apple コンテナ。デフォルトは `isolation: strict` です。';
  @override
  String get ownKernel => '専用のカーネル、ディスク、プロセス';
  @override
  String get oneRunner => 'デフォルトでは VM ごとにランナー 1 つ';
  @override
  String get lan => 'Apple コンテナは LAN にアクセスできます';
  @override
  String get twoVms => 'macOS VM は同時に 2 台までです';
}

// Path: isolation.levels.sandboxed
class _Translations$isolation$levels$sandboxed$ja extends Translations$isolation$levels$sandboxed$en {
  _Translations$isolation$levels$sandboxed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'サンドボックス';
  @override
  String get badge => 'タスク';
  @override
  String get home => 'ホームフォルダやほかのボリュームは読み取れません';
}

// Path: isolation.levels.none
class _Translations$isolation$levels$none$ja extends Translations$isolation$levels$none$en {
  _Translations$isolation$levels$none$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'なし';
  @override
  String get badge => '非分離';
}

// Path: runtimesPage.poolSheet.problem
class _Translations$runtimesPage$poolSheet$problem$ja extends Translations$runtimesPage$poolSheet$problem$en {
  _Translations$runtimesPage$poolSheet$problem$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get noName => 'プール名を入力してください。';
  @override
  String get badName => 'プール名は小文字、数字、途中のハイフンのみで、32 文字以内です（ランナーのラベルの一部になります）。';
  @override
  String get badCpus => 'CPU は 1 以上の整数で指定してください。';
  @override
  String get badMemory => 'メモリは 1 以上の整数（GB）で指定してください。';
}

// Path: runtimesPage.addRoute.problem
class _Translations$runtimesPage$addRoute$problem$ja extends Translations$runtimesPage$addRoute$problem$en {
  _Translations$runtimesPage$addRoute$problem$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get empty => '先にリポジトリ (owner/repo) を入力してください。';
  @override
  String exists({required Object pattern}) => '「${pattern}」のルートはすでに存在します。';
  @override
  String get consentMac => 'ホストルートは、このリポジトリのコードをあなたの権限で Mac 上で直接実行します。確認するにはチェックを入れるか、別のランタイムを選択してください。';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$ja extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'ウインドウ + メニューバー';
  @override
  String get windowOnly => 'ウインドウのみ';
  @override
  String get menuBarOnly => 'メニューバーのみ';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$ja extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'フリートのウインドウを開き、メニューバーに ○ を残します。';
  @override
  String get windowOnly => '通常のアプリです。メニューバー項目はなく、ウインドウを閉じると kinhin が終了します。';
  @override
  String get menuBarOnly => '従来のトレイアプリ — メニューからいつでもウインドウを開けます。';
}

// Path: settings.launch.loginFailed
class _Translations$settings$launch$loginFailed$ja extends Translations$settings$launch$loginFailed$en {
  _Translations$settings$launch$loginFailed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ログイン時に起動';
  @override
  String get needsApproval => 'kinhin がログイン時に開くには、承認が必要です。システム設定 → 一般 → ログイン項目 で承認してください。';
  @override
  String notAdded({required Object reason}) => 'kinhin をログイン項目に追加できませんでした: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'kinhin をログイン項目から削除できませんでした: ${reason}';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ja extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'サンドボックス用ユーザ';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$ja extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'この Mac を準備';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$ja extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Linux ワークフローを実行するには、いずれかをオンにします。tart がなければ、これだけで十分です。';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$ja extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) => 'tart がインストールされていないため、Linux ジョブには ${runtime} が有効になっています。いつでも下で変更できます。';
}

// Path: setup.linux.summaries
class _Translations$setup$linux$summaries$ja extends Translations$setup$linux$summaries$en {
  _Translations$setup$linux$summaries$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'VM 並みの分離、デーモン不要、高密度、1 インスタンスあたり 8 GB — Debian/Ubuntu ベースのイメージのみ、amd64 非対応、ベータ版。';
  @override
  String get docker => 'すでに Docker プロバイダが動作している場合は最も高密度。amd64 はエミュレーションで、JIT/Go/Java/.NET に注意点があります。カーネルは共有されます。';
  @override
  String get tart => '完全な制御: 任意のディストロ、カーネルモジュール、長時間の sudo。密度は最も低く、1 インスタンスあたり 50 GB で、ISO または公開イメージが必要です。';
}

// Path: setup.linux.needs
class _Translations$setup$linux$needs$ja extends Translations$setup$linux$needs$en {
  _Translations$setup$linux$needs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get appleContainer => 'Apple container CLI (brew install container)';
  @override
  String get docker => 'Docker Desktop、OrbStack、または colima';
  @override
  String get tart => 'tart (macOS VM にも使用)';
}

// Path: setup.review.labels
class _Translations$setup$review$labels$ja extends Translations$setup$review$labels$en {
  _Translations$setup$review$labels$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get image => 'イメージ';
  @override
  String get capacity => 'キャパシティ';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$ja extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      '有効なランタイムが 1 つだけのため、分割するものがありません。この Mac のキャパシティを分けるには、前のステップで別のランタイム (Docker、Apple コンテナ、tart) を有効にしてください。';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$ja extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'デフォルトはオフ: この Mac にインストールする内容はリポジトリのファイルで指定します。';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$ja extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get host => 'ホスト';
}

// Path: tasks.check.summary
class _Translations$tasks$check$summary$ja extends Translations$tasks$check$summary$en {
  _Translations$tasks$check$summary$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String missing({required Object tools}) => '不足: ${tools}';
  @override
  String notProbed({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 個のツールが未確認');
  @override
  String get noTools => 'ツールは指定されていません';
  @override
  String get oneFound => '1 個のツールが見つかりました';
  @override
  String allFound({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 個すべてのツールが見つかりました');
  @override
  String get succeeded => '実行は成功しました';
  @override
  String failed({required Object code}) => '実行は失敗しました（終了コード ${code}）';
  @override
  String get timedOut => '実行がタイムアウトしました';
  @override
  String get cancelled => '実行はキャンセルされました';
  @override
  String get skipped => '実行はスキップされました';
  @override
  String get running => '実行はまだ進行中です';
  @override
  String get missed => '実行は逃されました';
}

// Path: tasks.form.source
class _Translations$tasks$form$source$ja extends Translations$tasks$form$source$en {
  _Translations$tasks$form$source$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ソースから';
  @override
  String get choose => 'ファイルまたはフォルダを選択…';
  @override
  String get help =>
      'kinhin はフォルダーのマニフェスト、またはスクリプトの shebang とコマンドを読み取り、タスクを埋めます。ランナーの VM はこの Mac のフォルダーを見えないため、スクリプトはタスクにコピーされます。';
  @override
  String get reading => 'ソースを読み取り中…';
  @override
  String get language => '言語';
  @override
  String get detected => '検出済み';
  @override
  String called({required Object command}) => 'スクリプトが ${command} を呼び出します';
  @override
  String get noTools => 'ツールは検出されませんでした。下のコマンドは出発点です。';
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$ja extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get envWithoutName => '各環境変数に名前が必要です。';
}

// Path: toolchains.guide.repoFile
class _Translations$toolchains$guide$repoFile$ja extends Translations$toolchains$guide$repoFile$en {
  _Translations$toolchains$guide$repoFile$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'リポジトリ内: .kinhin/config.yml';
  @override
  String get note => 'これを .kinhin/config.yml としてリポジトリにコミットし、2 番目のスニペットで config.yaml で有効にします。';
}

// Path: toolchains.guide.honor
class _Translations$toolchains$guide$honor$ja extends Translations$toolchains$guide$honor$en {
  _Translations$toolchains$guide$honor$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'config.yaml で: リポジトリのファイルを使用';
  @override
  String get note => 'デフォルトはオフ: この Mac にインストールする内容はリポジトリのファイルで指定します。';
}

// Path: toolchains.guide.direct
class _Translations$toolchains$guide$direct$ja extends Translations$toolchains$guide$direct$en {
  _Translations$toolchains$guide$direct$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'config.yaml で: ツールチェーンを直接記載';
  @override
  String get note => 'リポジトリのファイルは不要です。これらのバージョンは、一致するすべてのリポジトリに適用されます。';
}

// Path: toolchains.repos.source
class _Translations$toolchains$repos$source$ja extends Translations$toolchains$repos$source$en {
  _Translations$toolchains$repos$source$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repoFile => '.kinhin/config.yml を使用';
  @override
  String get project => 'プロジェクトのツールチェーン';
  @override
  String get none => 'ツールチェーンなし';
  @override
  String get others => 'ツールチェーン未ビルド';
}

// Path: toolchains.repos.detail
class _Translations$toolchains$repos$detail$ja extends Translations$toolchains$repos$detail$en {
  _Translations$toolchains$repos$detail$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repoFileWithFallback =>
      'バージョンは、各ジョブのブランチ/タグ時点のリポジトリにある .kinhin/config.yml (または旧 .kinhin.yml) から取得されます。リポジトリに使用可能なファイルがない場合は、下のプロジェクトのツールチェーンが使われます。';
  @override
  String get repoFile =>
      'バージョンは、各ジョブのブランチ/タグ時点のリポジトリにある .kinhin/config.yml (または旧 .kinhin.yml) から取得されます。使用可能なファイルがない場合、ジョブはベースイメージを使用します。';
  @override
  String get project => 'リポジトリの .kinhin/config.yml は無視されます (repo_file がオフ)。これらのバージョンが適用されます。';
  @override
  String get none => 'このプロジェクトエントリにツールチェーンがなく、repo_file もオフです: ジョブはベースイメージを使用します。';
  @override
  String get others => 'ツールチェーン未ビルド: ジョブはベースイメージを使用します (ジョブごとに `kinhin-toolchain install` を実行することもできます)。';
}

// Path: toolchains.catalog.goNode
class _Translations$toolchains$catalog$goNode$ja extends Translations$toolchains$catalog$goNode$en {
  _Translations$toolchains$catalog$goNode$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Go + Node';
  @override
  String get note => '固定された 2 つの言語。同じ構成に解決されるリポジトリは 1 つのイメージを共有します。';
}

// Path: toolchains.catalog.web
class _Translations$toolchains$catalog$web$ja extends Translations$toolchains$catalog$web$en {
  _Translations$toolchains$catalog$web$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'pnpm と Playwright を使う Web アプリ';
  @override
  String get note => 'pnpm と Playwright には Node が必要なため、node も記載されています。';
}

// Path: toolchains.catalog.flutter
class _Translations$toolchains$catalog$flutter$ja extends Translations$toolchains$catalog$flutter$en {
  _Translations$toolchains$catalog$flutter$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Flutter スタック';
  @override
  String get note => 'macOS と Linux。@ の後のバージョンは Flutter SDK のバージョンです。';
}

// Path: toolchains.catalog.expo
class _Translations$toolchains$catalog$expo$ja extends Translations$toolchains$catalog$expo$en {
  _Translations$toolchains$catalog$expo$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Expo (Node を使う React Native)';
  @override
  String get note => 'expo スタックには Node が必要なため、specs に node が含まれています。';
}

// Path: toolchains.catalog.jvm
class _Translations$toolchains$catalog$jvm$ja extends Translations$toolchains$catalog$jvm$en {
  _Translations$toolchains$catalog$jvm$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'Gradle を使う JVM';
  @override
  String get note => 'gradle には JDK が必要なため、java も記載されています。';
}

// Path: tools.video.show
class _Translations$tools$video$show$ja extends Translations$tools$video$show$en {
  _Translations$tools$video$show$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Finder で表示';
}
