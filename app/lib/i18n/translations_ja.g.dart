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
  late final _Translations$time$ja time = _Translations$time$ja._(_root);
  @override
  late final _Translations$runtimes$ja runtimes = _Translations$runtimes$ja._(_root);
  @override
  late final _Translations$phases$ja phases = _Translations$phases$ja._(_root);
  @override
  late final _Translations$failures$ja failures = _Translations$failures$ja._(_root);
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
  String get diagnostics => '診断';
  @override
  String get settings => '設定';
}

// Path: shell
class _Translations$shell$ja extends Translations$shell$en {
  _Translations$shell$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get openNavigation => 'ナビゲーションを開く';
  @override
  String get showSidebar => 'サイドバーを表示';
  @override
  String get hideSidebar => 'サイドバーを隠す';
  @override
  String get sidebarNeedsRoom => 'ウインドウを広げるとサイドバーを表示できます';
  @override
  String get updateDaemon => 'このページにはより新しいデーモンが必要です。使用するにはデーモンをアップデートしてください。';
  @override
  String get connecting => '接続中…';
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
  String about({required Object action, required Object name}) => '${action}: ${name}';
  @override
  String get working => '処理中';
  @override
  String get openFailed => '開けませんでした';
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
  String less({required Object name}) => '${name}: 減らす';
  @override
  String more({required Object name}) => '${name}: 増やす';
  @override
  String get showValue => '値を表示';
  @override
  String get hideValue => '値を隠す';
}

// Path: time
class _Translations$time$ja extends Translations$time$en {
  _Translations$time$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String seconds({required Object n}) => '${n} 秒';
  @override
  String minutes({required Object n}) => '${n} 分';
  @override
  String hours({required Object h, required Object m}) => '${h} 時間 ${m} 分';
  @override
  String days({required Object d, required Object h}) => '${d} 日 ${h} 時間';
}

// Path: runtimes
class _Translations$runtimes$ja extends Translations$runtimes$en {
  _Translations$runtimes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get tart => 'macOS (Tart)';
  @override
  String get appleContainer => 'Linux (Apple コンテナ)';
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
  String get cloning => 'クローン中';
  @override
  String get booting => '起動中';
  @override
  String get registering => '登録中';
  @override
  String get warm => 'ウォーム';
  @override
  String get ready => '準備完了';
  @override
  String get busy => '使用中';
  @override
  String get deleting => '削除中';
  @override
  String get failed => '失敗';
}

// Path: failures
class _Translations$failures$ja extends Translations$failures$en {
  _Translations$failures$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notRunning => 'デーモンが実行されていません';
  @override
  String pathTooLong({required Object path}) => 'ソケットのパスが長すぎます: ${path}';
  @override
  String timedOut({required Object seconds}) => '${seconds} 秒以内に応答がありません';
  @override
  String refused({required Object message}) => '${message}';
  @override
  String unreadable({required Object detail}) => '応答を読み取れませんでした (${detail})';
  @override
  String get tooOld => 'デーモンがこのアプリより古いバージョンです — アップデートしてください';
  @override
  String get configChanged => 'その間に config.yaml が変更されました。読み込み直したので、内容を確認してもう一度お試しください';
  @override
  String get cliMissing => 'この kinhin のビルドにはコマンドラインツールが含まれていません';
  @override
  String get cliTooOld => 'このアプリのコマンドラインツールはまだこの操作に対応していません';
  @override
  String get stopped => 'キャンセルされました';
}

// Path: daemonStart
class _Translations$daemonStart$ja extends Translations$daemonStart$en {
  _Translations$daemonStart$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get start => 'デーモンを開始';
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
  String get running => '処理中…';
  @override
  String get succeeded => '完了しました。';
  @override
  String failed({required Object reason}) => '失敗しました: ${reason}';
  @override
  String byHand({required Object command}) => '\nTerminal でも実行できます: ${command}';
  @override
  String byHandMachine({required Object command}) => '\nターミナルでも実行できます: ${command}';
  @override
  String get cancelled => 'キャンセルしました。';
  @override
  String lost({required Object reason}) => '現在、状況を取得できません: ${reason}';
  @override
  String get cancelFailed => '停止できませんでした';
}

// Path: accounts
class _Translations$accounts$ja extends Translations$accounts$en {
  _Translations$accounts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$accounts$subtitle$ja subtitle = _Translations$accounts$subtitle$ja._(_root);
  @override
  String configProblem({required Object reason}) => 'config.yaml に問題があります — ${reason}。ランタイム →「YAML を編集」で修正してください。';
  @override
  String get openConfig => '設定を開く';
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
  String get subtitle => '状態、ログ、ベンチマーク、ツールを 1 か所にまとめています。';
  @override
  String get sections => '診断のセクション';
  @override
  String ago({required Object time}) => '${time}前';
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
  late final _Translations$fleet$reloadConfig$ja reloadConfig = _Translations$fleet$reloadConfig$ja._(_root);
  @override
  late final _Translations$fleet$stopFleet$ja stopFleet = _Translations$fleet$stopFleet$ja._(_root);
  @override
  late final _Translations$fleet$pauseFleet$ja pauseFleet = _Translations$fleet$pauseFleet$ja._(_root);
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
  @override
  late final _Translations$intents$failed$ja failed = _Translations$intents$failed$ja._(_root);
}

// Path: isolation
class _Translations$isolation$ja extends Translations$isolation$en {
  _Translations$isolation$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'ジョブとタスクを Mac から、また互いから分離する方法です。';
  @override
  String get subtitleMachine => 'ジョブとタスクをこのマシンから、また互いから分離する方法です。';
  @override
  String get openConfig => 'config.yaml を開く';
  @override
  String get saveFailed => '設定を保存できませんでした';
  @override
  String get unchecked => 'サンドボックス内のタスクをここで実行できるかどうかをデーモンが判断できないため、このリストの項目はどれも準備完了とはみなされません。';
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
  String heading({required Object forge, required Object title}) => '${forge} · ${title}';
  @override
  String jobHeading({required Object job, required Object repo}) => '${job} — ${repo}';
  @override
  String stepsHeading({required Object job}) => '${job} — ステップ';
  @override
  String minutes({required Object m, required Object s}) => '${m} 分 ${s} 秒';
  @override
  String timeLeft({required Object time}) => '残り ≈ ${time}';
  @override
  late final _Translations$pipeline$states$ja states = _Translations$pipeline$states$ja._(_root);
  @override
  String get waiting => '保留中';
  @override
  String runningFor({required Object time}) => '${time}実行中';
  @override
  String get finishedNow => 'たった今終了';
  @override
  String finishedAgo({required Object time}) => '${time}前に終了';
  @override
  String get thisVm => 'この VM';
  @override
  String get thisVmMachine => 'このインスタンス';
  @override
  String runner({required Object name}) => 'ランナー ${name}';
  @override
  String get loading => '読み込み中…';
  @override
  String get none => 'この VM ではジョブが実行されていません。';
  @override
  String get noneMachine => 'このインスタンスではジョブが実行されていません。';
  @override
  String get ended => 'このジョブは完了しました。最後に確認できた状態を表示しています。';
  @override
  String jobsOnly({required Object forge}) => '${forge} はステップ単位ではなく、ジョブ単位で報告します。';
  @override
  String noSteps({required Object forge}) => '${forge} はこのジョブのステップを公開していません。';
  @override
  String get stepsNote => 'ステップはフォージから読み込まれます。完全なログは「ブラウザで開く」でご覧ください。';
  @override
  String get wholeJob => 'ジョブ全体の出力';
  @override
  String get live => 'ライブ';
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
  String get steps => 'ステップ';
  @override
  String get openInBrowser => 'ブラウザで開く';
  @override
  String get openFailed => 'ブラウザを開けませんでした';
}

// Path: runtimesPage
class _Translations$runtimesPage$ja extends Translations$runtimesPage$en {
  _Translations$runtimesPage$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => 'ジョブの実行先、数、振り分け方です。';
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
  String get thisMachine => 'ホスト (このマシン)';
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
  late final _Translations$runtimesPage$host$ja host = _Translations$runtimesPage$host$ja._(_root);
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
  String unreadableConfig({required Object reason}) => 'config.yaml に問題があります — ${reason}。ランタイム →「YAML を編集」で修正してください。';
  @override
  String get stillSaving => '別の変更を保存中です — しばらくしてからもう一度お試しください。';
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
  late final _Translations$settings$alerts$ja alerts = _Translations$settings$alerts$ja._(_root);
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
  String badge({required Object n, required Object total}) => 'ステップ ${n}/${total}';
  @override
  late final _Translations$setup$steps$ja steps = _Translations$setup$steps$ja._(_root);
  @override
  late final _Translations$setup$subtitles$ja subtitles = _Translations$setup$subtitles$ja._(_root);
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
  String get buildFailed => 'ビルドを開始できませんでした';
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
  String taskFailed({required Object name}) => 'タスク ${name} が失敗しました';
  @override
  String taskMissed({required Object name}) => 'タスク ${name} が実行を逃しました';
  @override
  String get servingJobs => 'kinhin が CI ジョブを処理中です';
  @override
  late final _Translations$system$failure$ja failure = _Translations$system$failure$ja._(_root);
  @override
  String updateFound({required Object version}) => 'kinhin ${version} が利用できます';
  @override
  String get updateHint => '「設定」を開いてインストールしてください。';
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
  String get runCommand => 'コマンドを実行…';
  @override
  String get stopped => 'kinhin デーモンが実行されていないため、スケジュールされたタスクは開始されません。デーモンが戻ると、逃した実行は各タスクの実行を逃した場合の設定に従います。';
  @override
  String get openDaemonSettings => 'デーモン設定を開く';
  @override
  String get readOnly => 'デーモンが戻るまでタスクは読み取り専用です。';
  @override
  String get openConfig => 'config.yaml を開く';
  @override
  String get needsNewer => 'タスクはこのデーモンで実行できますが、アプリでの追加、変更、チェックにはより新しいデーモンが必要です。それまでは config.yaml にタスクを記述してください。';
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
  String get select => 'タスクを選択';
  @override
  String get back => '‹ すべてのタスク';
  @override
  String get runNow => '今すぐ実行';
  @override
  String runNamed({required Object name}) => '${name} を今すぐ実行';
  @override
  String get edit => '編集…';
  @override
  String get cancelRun => '実行をキャンセル';
  @override
  String nextRunAt({required Object schedule, required Object time}) => '${schedule} · 次回実行 ${time}';
  @override
  late final _Translations$tasks$running$ja running = _Translations$tasks$running$ja._(_root);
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
  late final _Translations$tasks$time$ja time = _Translations$tasks$time$ja._(_root);
  @override
  late final _Translations$tasks$bytes$ja bytes = _Translations$tasks$bytes$ja._(_root);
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
  late final _Translations$tasks$failures$ja failures = _Translations$tasks$failures$ja._(_root);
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
  String get subtitle => '各ランナーイメージにインストールされているものです。';
  @override
  String configProblem({required Object reason}) => 'config.yaml に問題があります — ${reason}。ランタイム →「YAML を編集」で修正してください。';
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
  String get needsSetup => 'セットアップが必要です — 「セットアップ」タブを開いてください';
  @override
  late final _Translations$tray$status$ja status = _Translations$tray$status$ja._(_root);
  @override
  String get instances => 'VM';
  @override
  String get instancesMachine => 'インスタンス';
  @override
  String get noInstances => '  (VM なし)';
  @override
  String get noInstancesMachine => '  (インスタンスなし)';
  @override
  String get deleteHint => '(VM をクリックすると削除できます — 先に確認します)';
  @override
  String get deleteHintMachine => '(インスタンスをクリックすると削除できます — 先に確認します)';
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
  String get open => 'Kinhin を開く';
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
  @override
  String taskWaiting({required Object name, required Object place}) => '  待機中: ${name} · ${place}';
  @override
  String restart({required Object version}) => 'kinhin を再起動して ${version} を使う…';
}

// Path: accounts.subtitle
class _Translations$accounts$subtitle$ja extends Translations$accounts$subtitle$en {
  _Translations$accounts$subtitle$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'kinhin がジョブを受け取る場所です。トークンはファイルではなくキーチェーンに保存されます。';
  @override
  String get computer => 'kinhin がジョブを受け取る場所です。トークンは config.yaml ではなく、このマシンの認証情報ストアに保存されます。';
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
  String needsScope({required Object field}) => '先に「${field}」を入力してください — kinhin はこの項目と合わせてのみトークンを確認できます。';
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
  String notInUse({required Object reason}) => 'トークンは保存されています ✓ が、フリートはまだ使用していません — ${reason}';
  @override
  String tokenNotSaved({required Object reason}) => 'トークンを保存できませんでした — ${reason}';
  @override
  String notSaved({required Object reason}) => '保存しませんでした — ${reason}';
  @override
  String notRemoved({required Object reason}) => '削除できませんでした — ${reason}';
  @override
  late final _Translations$accounts$status$probe$ja probe = _Translations$accounts$status$probe$ja._(_root);
}

// Path: accounts.card
class _Translations$accounts$card$ja extends Translations$accounts$card$en {
  _Translations$accounts$card$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get server => 'サーバアドレス';
  @override
  String serverOf({required Object forge}) => '${forge} サーバアドレス';
  @override
  String get token => 'アクセストークン';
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
  String get showRepositories => 'トークンで参照できるリポジトリを表示';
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
  String get gitea => 'https://gitea.example.com';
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
  String get hidden => 'config.yaml を読み込めるようになるまで、追加フォームは表示されません。';
  @override
  String get add => 'アカウントを追加';
  @override
  String get forge => 'フォージ';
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
  @override
  String nameTaken({required Object name}) => '「${name}」という名前のアカウントはすでに存在します';
}

// Path: accounts.needs
class _Translations$accounts$needs$ja extends Translations$accounts$needs$en {
  _Translations$accounts$needs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'トークンに必要な権限';
  @override
  String get create => 'トークンを作成…';
  @override
  String createFor({required Object kind}) => 'トークンを作成: ${kind}';
  @override
  late final _Translations$accounts$needs$kinds$ja kinds = _Translations$accounts$needs$kinds$ja._(_root);
  @override
  late final _Translations$accounts$needs$github$ja github = _Translations$accounts$needs$github$ja._(_root);
  @override
  late final _Translations$accounts$needs$gitea$ja gitea = _Translations$accounts$needs$gitea$ja._(_root);
  @override
  late final _Translations$accounts$needs$gitlab$ja gitlab = _Translations$accounts$needs$gitlab$ja._(_root);
  @override
  late final _Translations$accounts$needs$buildkite$ja buildkite = _Translations$accounts$needs$buildkite$ja._(_root);
  @override
  late final _Translations$accounts$needs$azuredevops$ja azuredevops = _Translations$accounts$needs$azuredevops$ja._(
    _root,
  );
  @override
  late final _Translations$accounts$needs$bitbucket$ja bitbucket = _Translations$accounts$needs$bitbucket$ja._(_root);
}

// Path: diagnostics.panes
class _Translations$diagnostics$panes$ja extends Translations$diagnostics$panes$en {
  _Translations$diagnostics$panes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get health => '状態';
  @override
  String get logs => 'ログ';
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
  String get title => '状態';
  @override
  String get posture => '分離の状態';
  @override
  String get recheck => '再確認';
  @override
  String get probingMac => 'この Mac を調査中…';
  @override
  String get probingMachine => 'このマシンを調査中…';
  @override
  String checked({required Object time}) => '${time} に確認済み';
  @override
  String get whenProbed => '診断を開くと調査を実行します';
  @override
  String get none => 'なし';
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
  String hostOther({required Object cores, required Object memory, required Object disk}) =>
      '${cores} コア · RAM ${memory} GB · 空き ${disk} GB';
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
  String containerImageMissing({required Object image}) => 'イメージ ${image} はまだビルドされていません';
  @override
  String dockerImageMissing({required Object image}) => 'イメージ ${image} はまだビルドされていません (kinhin image prepare --docker)';
  @override
  String dockerUnsupportedMac({required Object reason}) => 'この Mac では非対応 — ${reason}';
  @override
  String dockerUnsupportedMachine({required Object reason}) => 'このマシンでは非対応 — ${reason}';
  @override
  String get dockerNotEnabled => 'インストール済み — Linux ジョブ用に有効になっていません (ランタイムでオンにできます)';
  @override
  String get dockerNotInstalled => '未インストール — 任意。Linux ジョブを実行します (ランタイムからインストールできます)';
  @override
  String get images => 'イメージのディスク使用量';
  @override
  String get unusedImages => '未使用のイメージ';
  @override
  String unusedImagesDetail({required Object count, required Object size}) => '${count} 個、最大 ${size}';
  @override
  String get capacity => 'キャパシティ';
  @override
  String capacityDetail({required Object vms, required Object slots, required Object limit}) =>
      'VM ${vms} 台 · ジョブスロット ${slots} — ${limit}';
  @override
  String capacityDetailMachine({required Object vms, required Object slots, required Object limit}) =>
      'インスタンス ${vms} 個 · ジョブスロット ${slots} — ${limit}';
  @override
  String get diskPressure => 'ディスク逼迫';
  @override
  String diskPressureDetail({
    required Object free,
    required Object runtime,
    required Object disk,
    required Object reserve,
  }) => '空き ${free} GB。新しい ${runtime} インスタンスには ${disk} GB と予備 ${reserve} GB が必要です — フリートは新規起動を保留しています';
  @override
  String get isolation => '分離とトランスポート';
  @override
  String get isolationFine => '分離を弱めるものは見つかりませんでした';
  @override
  String isolationRefused({required Object names}) => 'ランナーが起動しないアカウント: ${names}';
  @override
  String get blockedTasks => '実行できないタスク';
  @override
  String blockedTask({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String storage({required Object key}) => 'ストレージ · ${key}';
  @override
  String storageOn({required Object path, required Object mount}) => '${path} · ${mount} 上 ✓';
  @override
  String storageOk({required Object path}) => '${path} ✓';
  @override
  String storageProblem({required Object path, required Object problem}) => '${path} — ${problem}';
  @override
  String storageUnusable({required Object path}) => '${path} — 使用できません';
  @override
  String get hubCache => 'Docker Hub のキャッシュ';
  @override
  String hubRunningAt({required Object address}) => '${address} で実行中 ✓';
  @override
  String get hubRunning => '実行中 ✓';
  @override
  String hubProblem({required Object reason}) => '停止中 — ${reason}';
  @override
  String get hubIdle => '停止中 — 最初の Docker ランナーとともに開始します';
  @override
  String hubCached({required Object folder, required Object size}) => '${folder} に ${size} キャッシュ済み';
  @override
  String hubEmpty({required Object folder}) => '${folder} にキャッシュはありません';
  @override
  String get hubTtlOff => 'TTL オフ — 期限切れになりません';
  @override
  String hubTtl({required Object time}) => 'TTL ${time}';
  @override
  String hubTtlNext({required Object time}) => 'config.yaml では ${time} です。キャッシュの次回起動時に適用されます';
  @override
  String hubBroken({required Object count}) =>
      '異常 — 破損したエントリ: ${count} 件。これらのプルは unexpected EOF で失敗します。次の Docker ランナーがエントリを削除し、取得し直せるようにします。';
  @override
  String hubExamples({required Object names}) => '例: ${names}';
  @override
  String get hubIntact => 'エントリは正常です ✓';
  @override
  String get notChecked => '未確認';
  @override
  String notCheckedDetail({required Object names}) => 'このデーモンが確認しない項目: ${names}';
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
  String get softnetOn => 'オン — ランナー VM は互いにも LAN にもアクセスできません';
  @override
  String get softnetStrict => 'strict の VM のみオン — ほかのランナー VM はネットワークを共有します';
  @override
  String get softnetOff => 'オフ — ランナー VM は互いにアクセスでき、LAN にもアクセスできます';
  @override
  String get notChecked => 'このデーモンでは確認していません';
  @override
  String get engine => 'サンドボックスエンジン';
  @override
  String get engineUnused => '未確認 — 設定にサンドボックスを使用するものはありません';
  @override
  String usersInstalled({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 人をインストール済み');
  @override
  String get usersBroken => 'インストール済み、問題あり';
  @override
  String get usersNeeded => '未インストール — タスクが必要としています';
  @override
  String get sharedGuests => '共有ゲスト';
  @override
  String sharedGuestsDetail({required Object names}) => 'ランナーは互いの認証情報を読み取れます: ${names}';
  @override
  String get unisolated => '分離されていないルートとタスク';
  @override
  String get sharedCache => '共有ツールチェーンキャッシュ';
  @override
  String get sharedCacheWritable => 'isolation: none のジョブが書き込めます';
  @override
  String get sharedCacheSafe => '共有キャッシュに直接書き込むジョブはありません';
  @override
  String get runnerSandbox => 'ランナーのサンドボックス';
  @override
  String get runnerSandboxOn => 'オン — strict でない Linux ゲストの各ランナーをサンドボックス化します';
  @override
  String get off => 'オフ';
  @override
  String get hostileSuite => '悪意のあるジョブによるテスト';
  @override
  String get hostileSuiteDetail => '実行済み — 自分のユーザーとしてサンドボックスで実行されるタスクは、ほかのプログラムの変数を読み取れます (docs/isolation.md)';
  @override
  String get hostileSuiteNotRun => 'Linux ではクラウドコンテナで耐えました。物理マシンではまだ試していません (docs/isolation.md)';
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
  String get failed => 'キーチェーンへのアクセスを復元できませんでした';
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
  late final _Translations$diagnostics$logs$find$ja find = _Translations$diagnostics$logs$find$ja._(_root);
  @override
  String get title => 'ログ';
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
  String matching({required Object total, required Object n}) => '一致する行: ${total} 行中 ${n} 行';
  @override
  String get empty => 'ログの行はまだありません。';
  @override
  String get noMatch => '一致する行がありません。';
  @override
  String get output => 'ログ出力';
  @override
  String get openFolder => 'ログフォルダを開く';
  @override
  String get openFailed => 'ログフォルダを開けませんでした';
  @override
  String notOpened({required Object path}) => '${path} を開いたアプリはありません';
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
  String get title => 'ベンチマークを実行';
  @override
  String get subtitleMac => 'この Mac で、ランタイムの起動、ワークロードの実行、ツールチェーンのインストールの速さを測定します。一時的な VM とコンテナは、終了後に削除されます。';
  @override
  String get subtitleMachine => 'このマシンで、ランタイムの起動、ワークロードの実行、ツールチェーンのインストールの速さを測定します。一時的なコンテナは、終了後に削除されます。';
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
  String confirmLiveMachine({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
    n,
    other: 'フリートには ${n} 個の稼働中のインスタンスがあります。ベンチマークの実行中は一時停止し、終了後に再開します。使用中のインスタンスは先にジョブを完了します。',
  );
  @override
  String get confirmIdle => 'ベンチマークは一時的な VM とコンテナを作成し、終了時に削除します。';
  @override
  String get confirmIdleMachine => 'ベンチマークは一時的なコンテナを作成し、終了時に削除します。';
  @override
  String get confirm => '実行';
  @override
  String get startFailed => 'ベンチマークを開始できませんでした';
  @override
  String get cancelFailed => 'ベンチマークを停止できませんでした';
  @override
  String get readFailed => 'そのレポートを読み取れませんでした';
  @override
  String get finished => 'ベンチマークが完了しました。';
  @override
  String get cancelled => 'ベンチマークをキャンセルしました。';
  @override
  String get running => '実行中';
  @override
  String get comparison => '起動の比較';
  @override
  String medianOf({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 回の実行の中央値');
  @override
  String get median => 'フェーズごとの中央値';
  @override
  String skipped({required Object reason}) => 'スキップしました — ${reason}';
  @override
  String failed({required Object reason}) => '失敗 — ${reason}';
  @override
  String get stepSkipped => 'スキップ';
  @override
  String throughput({required Object size}) => '${size}/秒';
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
  String get managed => 'kinhin が作成したため、削除のみ可能です。';
  @override
  String notInstalledMac({required Object tool}) =>
      '${tool} がこの Mac にインストールされていません。Docker Desktop、OrbStack、colima、または Apple の container CLI をインストールしてください。';
  @override
  String notInstalledMachine({required Object tool}) => '${tool} がこのマシンにインストールされていません。';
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
  String deleteTitle({required Object name}) => 'コンテナ「${name}」を削除しますか?';
  @override
  String deleteMessage({required Object name}) => '「${name}」は完全に削除されます。この操作は取り消せません。';
  @override
  String deleteRunning({required Object name}) => '「${name}」は完全に削除されます。実行中のため、先に停止されます。この操作は取り消せません。';
  @override
  String deleted({required Object name}) => 'コンテナ「${name}」を削除しました。';
  @override
  String deleteVolumeTitle({required Object name}) => 'ボリューム「${name}」を削除しますか?';
  @override
  String get deleteVolumeMessage => 'ボリュームとその中のすべてのデータは完全に削除されます。この操作は取り消せません。';
  @override
  String deletedVolume({required Object name}) => 'ボリューム「${name}」を削除しました。';
  @override
  String actionFailed({required Object name}) => '「${name}」でその操作を実行できませんでした';
}

// Path: diagnostics.tools
class _Translations$diagnostics$tools$ja extends Translations$diagnostics$tools$en {
  _Translations$diagnostics$tools$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get workflowTitle => 'ワークフローをテスト';
  @override
  String get workflowSubtitle => 'プッシュする前にワークフローファイルをローカルで実行します';
  @override
  String get chooseWorkflow => 'ワークフローファイルを選択…';
  @override
  String get videoTitle => 'ビデオを作成';
  @override
  String get videoSubtitle => 'コンテナ内でビルドするローンチビデオ';
  @override
  String get makeVideo => 'ビデオを作成…';
  @override
  String get videoHint => '初回ビルドではビデオ用イメージをダウンロードします。';
  @override
  String get notInDaemon => 'このデーモンはまだこれを実行できません。';
}

// Path: fleet.state
class _Translations$fleet$state$ja extends Translations$fleet$state$en {
  _Translations$fleet$state$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get checking => '確認中…';
  @override
  String get unreachable => '応答なし';
  @override
  String get stopped => '停止中';
  @override
  String get running => '実行中';
  @override
  String get paused => '一時停止中';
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
  @override
  String get stopTrying => '再試行をやめる';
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
  String get pause => 'フリートを一時停止';
  @override
  String get resume => 'フリートを再開';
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
  @override
  String get stopTrying => 'フリートの開始の再試行をやめる';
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
  String pinJob({required Object name}) => '${name} を固定できませんでした';
  @override
  String unpinJob({required Object name}) => '${name} の「次に実行」を解除できませんでした';
  @override
  String get requeue => '待機中のジョブを再キューできませんでした';
  @override
  String get skip => '待機中のジョブをスキップできませんでした';
  @override
  String get useConfig => '新しい設定を使えませんでした';
}

// Path: fleet.notes
class _Translations$fleet$notes$ja extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'フリートを確認中…';
  @override
  String get stopped => 'フリートは停止しています。待機中のジョブを受け取るには開始してください。';
  @override
  String get autoResume => '自動再開はオンです — キューが空になると、フリートは自動的に解放されます。';
  @override
  String autoResumeEvery({required Object seconds}) => '自動再開はオンです — エンジンが ${seconds} 秒ごとにキューを確認し、空になると再開します。';
  @override
  String get starting => 'フリートを開始中… (操作できません)';
  @override
  String get stopping => 'フリートを停止中… (操作できません)';
  @override
  String get startDaemon => 'この kinhin のビルドはバックグラウンドデーモンをインストールできません。ターミナルで `kinhin daemon` を実行して起動してください。';
  @override
  String get startDaemonMachine => 'この kinhin のビルドはバックグラウンドデーモンをインストールできません。ターミナルで `kinhin daemon` を実行して起動してください。';
  @override
  String configProblem({required Object reason}) => '設定の変更は保存されましたが、適用できませんでした: ${reason}。フリートは以前の設定を使用し続けています。';
  @override
  String get updateDaemon => 'このアプリのバージョンを使用するには、ターミナルで `kinhin daemon install` を実行してください。';
  @override
  String get updateDaemonMachine => 'このアプリのバージョンを使用するには、ターミナルで `kinhin daemon install` を実行してください。';
  @override
  String retry({required Object time}) => 'kinhin は ${time} に自動でもう一度開始を試みます。操作は必要ありません。';
  @override
  String get configChanged => 'config.yaml がアプリの外で変更されましたが、まだ使用されていません。フリートは以前の設定を使用し続けています。';
  @override
  String get useConfig => '新しい設定を使う';
}

// Path: fleet.reloadConfig
class _Translations$fleet$reloadConfig$ja extends Translations$fleet$reloadConfig$en {
  _Translations$fleet$reloadConfig$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '新しい設定を今すぐ使いますか？';
  @override
  String get message => 'フリートは実行中です。ジョブとインスタンスはそのまま続き、停止されるものはありません。';
  @override
  String get confirm => '今すぐ使う';
}

// Path: fleet.stopFleet
class _Translations$fleet$stopFleet$ja extends Translations$fleet$stopFleet$en {
  _Translations$fleet$stopFleet$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'フリートを停止しますか?';
  @override
  String get message => 'すべてのランナーを削除し、ランナー上で実行中のジョブをキャンセルします。実行中のジョブを完了させるには、代わりにフリートを一時停止してください。';
  @override
  String get confirm => 'フリートを停止';
}

// Path: fleet.pauseFleet
class _Translations$fleet$pauseFleet$ja extends Translations$fleet$pauseFleet$en {
  _Translations$fleet$pauseFleet$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'フリートを一時停止しますか?';
  @override
  String get message => '実行中のジョブは完了しますが、再開するまで新しいジョブは開始されません。';
  @override
  String get confirm => 'フリートを一時停止';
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
  @override
  String get messageMachine => 'インスタンスを停止して削除します。インスタンス上で実行中のジョブはキャンセルされます。';
}

// Path: fleet.summary
class _Translations$fleet$summary$ja extends Translations$fleet$summary$en {
  _Translations$fleet$summary$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object queue, required Object desired, required Object cap}) =>
      'キュー ${queue} · 希望 ${desired} · 上限 ${cap}';
  @override
  String jobSlots({required Object n}) => 'ジョブスロット ${n}';
  @override
  String queueAge({required Object age}) => 'キューの経過時間 ${age}';
  @override
  String checkingEvery({required Object seconds}) => '${seconds} 秒ごとに確認';
  @override
  String slowed({required Object seconds, required Object reason}) => '${seconds} 秒ごとに確認 (${reason})';
  @override
  String get budgetLow => 'API の残り回数が少なくなっています';
  @override
  String rateLimit({required Object time}) => 'フォージの API の残り回数が少なくなっています。${time} にリセットされるまで、確認の頻度を下げています。';
  @override
  String get host => 'ホスト';
  @override
  String queued({required Object repos}) => '待機中: ${repos}';
  @override
  String running({required Object repos}) => '実行中: ${repos}';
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
  String jobs({required Object n, required Object names}) => '${n} 件のジョブ: ${names}';
  @override
  String cpu({required Object percent}) => 'CPU ${percent}%';
  @override
  String memory({required Object used}) => 'RAM ${used} GB';
  @override
  String memoryOf({required Object used, required Object limit}) => 'RAM ${used}/${limit} GB';
  @override
  String unisolated({required Object summary}) => '${summary} · 非分離';
  @override
  late final _Translations$fleet$lane$isolation$ja isolation = _Translations$fleet$lane$isolation$ja._(_root);
  @override
  late final _Translations$fleet$lane$hostWarning$ja hostWarning = _Translations$fleet$lane$hostWarning$ja._(_root);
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
  @override
  String get unnamed => 'ジョブを実行中';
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
  String waiting({required Object time}) => '${time}待機中';
  @override
  String more({required Object n}) => 'ほか ${n} 件';
  @override
  String get noForges => 'フォージが接続されていません — キューは常に空になります。';
  @override
  String get none => '待機中のジョブはありません。';
  @override
  String get pinnedNote => '固定したジョブは、そのランタイムが受け入れられる場合に、次の空き VM 枠で優先されます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
  @override
  String get pinnedNoteMachine => '固定したジョブは、そのランタイムが受け入れられる場合に、次の空きインスタンス枠で優先されます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
  @override
  String get dragNote => '固定したジョブをドラッグして、次の空き VM 枠でどのランタイムを優先するかを決めます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
  @override
  String get dragNoteMachine => '固定したジョブをドラッグして、次の空きインスタンス枠でどのランタイムを優先するかを決めます。ランナーがどのジョブを取るかは、引き続きフォージが決めます。';
  @override
  String move({required Object name}) => '${name} を移動';
}

// Path: fleet.eta
class _Translations$fleet$eta$ja extends Translations$fleet$eta$en {
  _Translations$fleet$eta$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'キューの予想時間';
  @override
  String samples({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '完了したジョブ ${n} 件に基づく');
  @override
  String lookback({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '過去 ${n} 日間');
  @override
  String get building => 'サンプルを収集中';
  @override
  String get empty => 'データなし';
  @override
  String get off => 'オフ';
  @override
  String clear({required num n, required Object time}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '待機中のジョブ ${n} 件の完了まで ≈ ${time}');
  @override
  String get nothingToClear => 'キューは空です — 処理するものはありません';
  @override
  String get blocked => '予想できません — 待機中のジョブに実行先がありません';
  @override
  String typical({required Object mean, required Object median}) => '平均 ${mean} · 中央値 ${median}';
  @override
  String recorded({required Object needed, required Object n}) => '完了したジョブ ${needed} 件中 ${n} 件を記録済み';
  @override
  String buildingHint({required Object needed}) => '完了したジョブが ${needed} 件記録されると、予想時間が表示されます。';
  @override
  String get emptyHint => '完了したジョブの記録はまだありません。ジョブが終わると所要時間が表示されます。';
  @override
  String get offHint => '完了したジョブの所要時間を記録するには、config.yaml で eta.enabled: true を設定してください。';
  @override
  late final _Translations$fleet$eta$confidence$ja confidence = _Translations$fleet$eta$confidence$ja._(_root);
  @override
  late final _Translations$fleet$eta$help$ja help = _Translations$fleet$eta$help$ja._(_root);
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
  String autoResumeCadence({required Object seconds}) => '自動再開はオンです — ${seconds} 秒ごとにキューを確認し、空になると再開します。';
  @override
  String active({required Object capacity, required Object active}) => '${capacity} 台中 ${active} 台の VM がアクティブです。';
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
  @override
  String get stillPaused => 'フリートはまだ一時停止中です。新しいジョブを実行するときに再開してください。';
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
  String unknownPhase({required Object id, required Object phase}) => 'VM ${id}: ${phase}。';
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
  String get readyInPart => '確認した項目はすべて問題ありません。このデーモンが確認しない項目は、診断を開いてご覧ください。';
  @override
  String get notReady => 'kinhin の準備が完全には整っていません。詳細は診断で確認してください。';
  @override
  String problem({required Object title, required Object detail}) => '${title}: ${detail}';
  @override
  String problems({required Object title, required Object detail, required Object more}) =>
      '${title}: ${detail} (ほか ${more} 件)';
}

// Path: intents.failed
class _Translations$intents$failed$ja extends Translations$intents$failed$en {
  _Translations$intents$failed$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get notSetUp => 'kinhin はまだセットアップされていません。kinhin を開いてセットアップを完了してください。';
  @override
  String get busy => 'フリートはすでに開始または停止の処理中です。しばらくしてからもう一度お試しください。';
  @override
  String get tooOld => 'この操作にはより新しいデーモンが必要です。使用するにはデーモンをアップデートしてください。';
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
  @override
  String get linux =>
      'Linux では、サンドボックスはクラウドコンテナで悪意のあるタスクに耐えました。物理的な Linux マシンではまだ試していません。サンドボックス内のタスクはあなた自身のユーザーとして実行され、マシンのカーネルを共有するため、信頼できるコードだけを実行してください。';
}

// Path: isolation.reach
class _Translations$isolation$reach$ja extends Translations$isolation$reach$en {
  _Translations$isolation$reach$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'サンドボックス内のタスクがまだ届く範囲';
  @override
  String get details => '詳細';
  @override
  String get ownUser => '自分のユーザーとして（`isolation: shared`）';
  @override
  String get ownUserText => 'ほかのプログラムの変数と引数、および /Applications、/opt、/usr/local など、ホームフォルダの外にあるファイル。';
  @override
  String get ownUserTextLinux =>
      '/etc や /opt など、システムのそれ以外の部分のうち、あなたのユーザーが読み取れるもの。タスク専用のフォルダ、そのツール、`allow_read:` で指定したものを除き、ホームフォルダ、/tmp、/run、ほかのディスクは隠されます。';
  @override
  String get kernel => 'カーネル';
  @override
  String get kernelText => 'Docker タスクと同じようにマシンのカーネルを共有するため、カーネルの脆弱性を突かれると外に出られてしまいます。';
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
  String get closedTextLinux => 'タスクから見えるのは自身のプロセス、共有メモリ、ネットワークだけです。Docker のものを含め、Unix ソケットは開けません。';
  @override
  String get guide => '分離ガイドを読む';
}

// Path: isolation.levels
class _Translations$isolation$levels$ja extends Translations$isolation$levels$en {
  _Translations$isolation$levels$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '分離レベル';
  @override
  String get subtitle => 'ジョブやタスクが参照、操作できる範囲です。config.yaml で設定します。';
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
  String get title => 'CI ジョブ';
  @override
  String get fleet => 'フリート全体の `isolation:`';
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
  String get gvisor => 'strict コンテナ用の gVisor (runsc)';
  @override
  String get gvisorDetail => 'strict の各コンテナジョブを、ユーザー空間カーネルの gVisor 上で実行します。遅くなりますが、カーネルの攻撃対象領域は小さくなります。';
  @override
  String get gvisorMissing => '利用できません: この Mac に runsc ランタイムが見つかりませんでした。オンにするには gVisor をインストールしてください。';
  @override
  String get gvisorMissingMachine => '利用できません: このマシンに runsc ランタイムが見つかりませんでした。オンにするには gVisor をインストールしてください。';
  @override
  String get gvisorOff => 'runsc が見つかりました。config.yaml の `docker.runtime_sandbox: gvisor` でオンになります。';
  @override
  String get gvisorNotChecked =>
      '未確認: runsc ランタイムがあるかどうかをデーモンが示していません。config.yaml の `docker.runtime_sandbox: gvisor` でオンになります。';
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
  String unreachable({required Object host}) => '${host} はこのマシン上またはプライベートネットワーク上にあり、strict のランナーからはアクセスできないため、登録できません。';
  @override
  String get overridden => 'config.yaml のプロジェクトまたはルートが strict を指定しているため、このアカウントのレベルを変えても何も変わりません。';
  @override
  String get trust => '`shared` や `none` は、そのアカウントが実行するすべてを信頼することを意味します。';
}

// Path: isolation.runners
class _Translations$isolation$runners$ja extends Translations$isolation$runners$en {
  _Translations$isolation$runners$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'strict VM ごとのランナー数';
  @override
  String get subtitle => 'config.yaml の runners_per_vm。デフォルトはオフです。';
  @override
  String get label => 'VM ごとのランナー数';
  @override
  String get help =>
      '1〜8。1 の場合、各ジョブが VM を専有します。1 より大きい場合、ランナーは別々のゲストユーザーとして 1 つの Tart VM を共有します。それらのジョブ間に VM の境界はありません。';
  @override
  String get held => '1 に制限中';
  @override
  String get shared => 'ランナーは各 VM を共有します。それらのジョブは、ゲストのネットワーク、ディスク、メモリ、カーネルを共有します。';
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
  String get title => 'サンドボックスプロファイル';
  @override
  String get subtitle => 'タスクは `profile:` で 1 つを選び、`network:` でホストを、`allow_read:` でパスを追加します。';
  @override
  String get canWrite => '書き込み可能';
  @override
  String get cannotRead => '読み取り不可';
  @override
  String get otherRuns => 'ほかのタスクのフォルダ';
  @override
  String get stillReadable => '実行ごとのフォルダ、そのツール、`allow_read:` で指定したものは引き続き読み取れます。';
  @override
  String get sharedTemp => 'このプロファイルはアプリ共通の一時フォルダを開きます。信頼できるコードにだけ使ってください。';
  @override
  String get hosts => '許可するネットワークホスト';
  @override
  String get noNetwork => 'ネットワークなし。';
  @override
  String get noSimulator => 'iOS シミュレータと、ログインキーチェーンでのコード署名は使用できません。';
}

// Path: isolation.cache
class _Translations$isolation$cache$ja extends Translations$isolation$cache$en {
  _Translations$isolation$cache$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '共有ツールチェーンキャッシュ';
  @override
  String get text => '`share_cache` をオンにしたプロジェクトのみです。strict のインスタンスはマウントせず、shared のインスタンスは読み取り専用の元データから専用コピーを受け取ります。';
}

// Path: isolation.engine
class _Translations$isolation$engine$ja extends Translations$isolation$engine$en {
  _Translations$isolation$engine$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'サンドボックスエンジン';
  @override
  String get subtitle => 'kinhin は、サンドボックスの構築に Anthropic のオープンソースの sandbox-runtime (srt、ベータ版) を使用します。';
  @override
  String get missing => '以下のすべてをインストールするまで、サンドボックス内のタスクは開始できません。';
  @override
  String get notReady => '以下のすべての準備が整うまで、サンドボックス内のタスクは開始できません。';
  @override
  String get install => 'インストール';
  @override
  String get installFailed => 'インストールを開始できませんでした';
  @override
  String get copyCommand => 'コマンドをコピー';
  @override
  String minimum({required Object version}) => '${version} 以降が必要です';
  @override
  String get seatbelt => 'サンドボックスは Apple の Seatbelt を使用します。Apple はこれを非推奨としていますが、現在も提供しています。';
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
  @override
  String get waiting => '管理者を待っています: macOS が名前とパスワードを求めています。その間も kinhin を使い続けられます。';
  @override
  String get fixed => 'このデーモンはまだこの設定を変更できません。';
  @override
  String get failed => '設定は変更されませんでした';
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
  String get perTask => 'タスクごとの一時ユーザー';
  @override
  String get perTaskYes => 'Doctor: タスクごとに新しい macOS ユーザーが用意され、終了時に削除されます。';
  @override
  String get perTaskNo => 'Doctor: この Mac ではタスクごとのユーザーを作成できません。';
  @override
  String get perTaskUnknown => 'Doctor はまだこの項目を確認していません。確認するには kinhin doctor を実行してください。';
  @override
  String get available => '利用できます';
  @override
  String get notAvailable => '利用できません';
  @override
  String get notChecked => '未確認';
  @override
  String get removeHint => 'アプリはこれらをインストールも削除もしません。ホームディレクトリとともに削除するには、ターミナルで次のコマンドを実行します:';
  @override
  String get installHint => 'アプリはこれらをインストールしません。次のコマンドはご自身で実行してください。';
  @override
  String get ready => 'サンドボックス用ユーザはインストール済みです。';
  @override
  String get checking => 'サンドボックス用ユーザを確認中…';
  @override
  String get unknown => '未確認: サンドボックス用ユーザがインストールされているかどうかをデーモンが示していません。インストールされるまで、strict のサンドボックスタスクは拒否されます。';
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
  String get titleMachine => 'ホスト (このマシン)';
  @override
  String get subtitle => 'Mac 上で直接実行されるタスクとルートです。';
  @override
  String get subtitleMachine => 'このマシン上で直接実行されるタスクとルートです。';
  @override
  String get unisolated => '非分離';
  @override
  String refused({required Object route}) => 'kinhin はまだ CI ランナーをサンドボックス化できないため、ホストランナーは起動しません (${route} が分離を求めています)。';
  @override
  String refusedRoute({required Object pattern}) => 'ホストルート ${pattern}';
  @override
  String get warning => 'ホストルートは分離されずに実行されます。今後のリリースでサンドボックス化され、次のことがブロックされます:';
  @override
  String get blocksHooks => 'ジョブの作業ディレクトリへの git フックのインストールと、.gitconfig やシェル起動ファイルの書き込み';
  @override
  String get blocksKeys => '~/.ssh とログインキーチェーンの読み取り。そこに保存された ID によるコード署名もできなくなります';
  @override
  String get blocksKeysMachine => '~/.ssh とユーザーのその他の認証情報の読み取り';
  @override
  String get blocksDocker => 'Docker の使用';
  @override
  String get blocksSimulator => 'iOS シミュレータ';
  @override
  String get blocksWrites => 'ジョブ専用のディレクトリ外への書き込み';
  @override
  String get blocksNetwork => '許可リストにないホストへのネットワークアクセス';
  @override
  String get nothing => 'この Mac で分離せずに実行するように設定されているものはありません。';
  @override
  String get nothingMachine => 'このマシンで分離せずに実行するように設定されているものはありません。';
}

// Path: menu.app
class _Translations$menu$app$ja extends Translations$menu$app$en {
  _Translations$menu$app$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get about => 'Kinhin について';
  @override
  String get hide => 'Kinhin を隠す';
  @override
  String get hideOthers => 'ほかを隠す';
  @override
  String get showAll => 'すべてを表示';
  @override
  String get quit => 'Kinhin を終了';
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
  String get pending => '待機中';
  @override
  String get running => '実行中';
  @override
  String get succeeded => '成功';
  @override
  String get failed => '失敗';
  @override
  String get skipped => 'スキップ';
  @override
  String get cancelled => 'キャンセルしました';
}

// Path: runtimesPage.configProblem
class _Translations$runtimesPage$configProblem$ja extends Translations$runtimesPage$configProblem$en {
  _Translations$runtimesPage$configProblem$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get subtitle => '設定の問題';
  @override
  String banner({required Object reason}) => 'config.yaml に問題があります — ${reason}。YAML を編集… で修正してください。';
  @override
  String get readOnly => 'config.yaml を読み込めるようになるまで、キャパシティとルーティングは読み取り専用です。';
}

// Path: runtimesPage.capacity
class _Translations$runtimesPage$capacity$ja extends Translations$runtimesPage$capacity$en {
  _Translations$runtimesPage$capacity$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'フリートのキャパシティ';
  @override
  String get subtitle => 'すべてのランタイムに適用されます。変更は「適用」を押すまで保留されます。';
  @override
  String get maxRunners => '同時に実行する最大 VM 数';
  @override
  String get maxRunnersMachine => '同時に実行する最大インスタンス数';
  @override
  String get minRunners => '準備状態の最小数';
  @override
  String get runnersPerVm => 'VM あたりのジョブ数';
  @override
  String get runnersPerVmMachine => 'インスタンスあたりのジョブ数';
  @override
  String get pollInterval => 'ジョブを確認する間隔 (秒)';
  @override
  String get autoResume => 'キューが空になったら自動で再開';
  @override
  String get ephemeral => 'ジョブごとに新しい VM (推奨)';
  @override
  String get ephemeralMachine => 'ジョブごとに新しいインスタンス (推奨)';
  @override
  String get eachVm => '各 VM';
  @override
  String get eachVmMachine => '各インスタンス';
  @override
  String get cpuCores => 'CPU コア数';
  @override
  String get memory => 'メモリ (GB)';
  @override
  String get keepFreeMac => 'Mac 用に空けておく量';
  @override
  String get keepFreeOther => 'このマシン用に空けておく量';
  @override
  String get cpu => 'CPU';
  @override
  String get disk => 'ディスク (GB)';
  @override
  String get sharesMacOs =>
      'ジョブは sudo を使えない別々のゲストユーザーとして各 strict macOS VM を共有し、ジョブ間に VM の境界はありません。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
  @override
  String heldByAccounts({required Object names}) => '1 に制限中: ${names} は strict VM を共有できないため、各 VM とコンテナが受け持つジョブは 1 つです。';
  @override
  String heldByAccountsMachine({required Object names}) =>
      '1 に制限中: ${names} は strict インスタンスを共有できないため、各コンテナが受け持つジョブは 1 つです。';
  @override
  String get noMacOsVm => '1 に制限中: strict で共有されるのは macOS VM だけです。Linux VM とコンテナが受け持つジョブは 1 つずつです。';
  @override
  String get noMacOsVmMachine => '1 に制限中: strict では、各コンテナが受け持つジョブは 1 つです。';
  @override
  String get pollIntervalShort => '確認間隔 (秒)';
}

// Path: runtimesPage.idle
class _Translations$runtimesPage$idle$ja extends Translations$runtimesPage$idle$en {
  _Translations$runtimesPage$idle$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get keepIdle => '待機させる数';
  @override
  String get warmVms => 'ウォーム VM';
  @override
  String get warmHint => '起動済みで未登録。≤ 同時に実行する最大 VM 数';
  @override
  String get vmsKeptReady => '準備済みの VM 数';
  @override
  String macOsLimit({required Object n}) => 'macOS では、全イメージ合計で Mac 1 台につき ${n} 台の VM を実行できます';
  @override
  String get defaultPoolHint => '既定プールで使用中';
  @override
  String get withoutRestart => '再起動せずに適用されます';
  @override
  String exceedsMost({required Object n}) => '「同時実行の最大数」(${n}) を超えています';
  @override
  String exceedsFleet({required Object n}) => '「同時に実行する最大 VM 数」(${n}) を超えています';
  @override
  String exceedsFleetMachine({required Object n}) => '「同時に実行する最大インスタンス数」(${n}) を超えています';
  @override
  String totalExceedsFleet({required Object total, required Object n}) =>
      '「待機させる数」の合計は ${total} で、「同時に実行する最大 VM 数」(${n}) を超えています';
  @override
  String totalExceedsFleetMachine({required Object total, required Object n}) =>
      '「待機させる数」の合計は ${total} で、「同時に実行する最大インスタンス数」(${n}) を超えています';
  @override
  String about({required Object name, required Object problem}) => '${name}: ${problem}';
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
  String get none => '未適用の変更はありません';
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
  String get subtitle => '配分の合計は常に 100% です。ドラッグするか数値を入力します。プールをロックすると配分が維持されます。';
  @override
  String get single => '有効なランタイムが 1 つだけなので、分割するものはありません。キャパシティを分けるには、別のランタイムを有効にしてください。';
  @override
  String get afterApply => 'インスタンス数は「適用」を押すと更新されます';
  @override
  String get lock => 'ロック';
  @override
  String get unlock => 'ロックを解除';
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
  String cap({required Object n}) => '上限 ${n}';
  @override
  String get noCap => 'なし';
  @override
  String summary({required Object parts}) => 'キャパシティの配分: ${parts}';
  @override
  String cappedOne({required Object limit, required Object name}) => '上限 ${limit} — ${name} はロックされています。';
  @override
  String cappedMany({required Object limit, required Object names}) => '上限 ${limit} — ${names} はロックされています。';
  @override
  String starved({required num n, required Object name}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
        n,
        other: 'この分割では ${name} の上限が 0 です — ${n} 件のルートにはランナーが割り当てられません',
      );
}

// Path: runtimesPage.card
class _Translations$runtimesPage$card$ja extends Translations$runtimesPage$card$en {
  _Translations$runtimesPage$card$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get ready => '準備完了';
  @override
  String missing({required Object tool}) => '${tool} がありません';
  @override
  String get needsAttention => '要確認';
  @override
  String get kDefault => 'デフォルト';
  @override
  String get unisolated => '非分離';
  @override
  String enable({required Object name}) => 'プール ${name} を有効にする';
  @override
  String get staysOn => 'デフォルトのランタイム、またはルートが使用するランタイムはオンのままです。';
  @override
  String get installContainerFirst => 'オンにするには Apple コンテナをインストールしてください。';
  @override
  String get dockerOptional => 'Docker はインストールされていません — 任意です。';
  @override
  String get openDocker => 'Docker を開く';
  @override
  String get openDockerFailed => 'Docker を開けませんでした';
}

// Path: runtimesPage.tool
class _Translations$runtimesPage$tool$ja extends Translations$runtimesPage$tool$en {
  _Translations$runtimesPage$tool$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get containerService => 'コンテナサービス';
  @override
  String get installed => 'インストール済み ✓';
  @override
  String get serviceRunning => 'サービス実行中';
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
  @override
  String get startFailed => 'コンテナサービスを開始できませんでした';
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
  late final _Translations$runtimesPage$image$problem$ja problem = _Translations$runtimesPage$image$problem$ja._(_root);
  @override
  String get byHand => 'このシステムでは、アプリからまだイメージをビルドできません。次のコマンドはターミナルでイメージをビルドします。';
  @override
  String get missingByHand => 'ランナーイメージがまだないため、ジョブを開始できません。次のコマンドはターミナルでイメージをビルドします。完了するとアプリが検出します。';
  @override
  String get startFailed => 'イメージをビルドできませんでした';
  @override
  String get costTime => '20〜60 分';
  @override
  String get noTartImages =>
      'このバージョンの kinhin は Tart イメージを作成できません。この Mac にすでにあるイメージは使用できます。その名前を config.yaml に書いてください。次のコマンドで一覧を表示します。';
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
  @override
  String get linuxTitle => 'Linux イメージを再構築しますか?';
  @override
  String get linuxMessage => '時間がかかり、その間は新しい Linux ジョブが一時停止します。';
  @override
  String get linuxConfirm => 'Linux イメージを再構築';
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
  String exists({required Object name}) => '「${name}」という名前のイメージはすでに存在します。';
  @override
  String removed({required Object name}) => '「${name}」を設定から削除しました。準備済みの VM はディスクに残っています (tart delete ${name})。';
}

// Path: runtimesPage.tartLinux
class _Translations$runtimesPage$tartLinux$ja extends Translations$runtimesPage$tartLinux$en {
  _Translations$runtimesPage$tartLinux$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get toggle => 'tart (Linux VM) で Linux ジョブも処理する';
  @override
  String get hint => 'Tart Linux は、macos ラベルを除いた状態でジョブを処理します。';
  @override
  String get base => 'Linux のベースイメージ';
  @override
  String get chosenBelow =>
      'tart は Linux ジョブを処理中です — ベースイメージは下で選択します。macOS ジョブの実行先を確保するため、「その他のイメージ」に macOS イメージを追加してください。';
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
  @override
  String get nativeAmd64 => 'amd64 (ネイティブ)';
  @override
  String get emulatedArm64 => 'arm64 (エミュレーション)';
  @override
  String get platform => 'プラットフォーム';
  @override
  String get windows => 'Windows (amd64)';
  @override
  String get windowsNotice =>
      '各ジョブは、専用の小さな VM (Hyper-V 分離) 内の Windows コンテナで動作します。先に Docker Desktop を Windows コンテナに切り替えてください。Docker Desktop が実行できるのは Linux か Windows のどちらか一方です。kinhin にはまだ Windows コンテナ用のファイアウォールがないため、isolation: strict では拒否されます。shared に設定してください。Linux と Windows を切り替えると、イメージとそのベースイメージがリセットされます。';
  @override
  String get mostAtOnce => '同時実行の最大数';
  @override
  String get emulationNotice =>
      'linux/amd64 は Apple シリコン上でエミュレーションにより動作します (Docker Desktop で有効な場合は Rosetta、それ以外は QEMU)。ジョブは遅くなり (QEMU では数倍遅くなることがあります)、JIT、一部の Go/Java/.NET ビルド、非対応の CPU 命令を使うものなど、エミュレーションで失敗するソフトウェアもあります。x86_64 が必要なジョブ以外では linux/arm64 をおすすめします。エミュレーションは Docker プロバイダが提供するもので、kinhin は設定しません。';
  @override
  String emulationNoticeOther({required Object other, required Object native}) =>
      'linux/${other} はこのマシン上でエミュレーション (QEMU) により動作します。ジョブは数倍遅くなり、JIT、一部の Go/Java/.NET ビルド、非対応の CPU 命令を使うものなど、エミュレーションで失敗するソフトウェアもあります。${other} が必要なジョブ以外では linux/${native} をおすすめします。';
  @override
  String get rebuildAfter => 'アーキテクチャを変更したら、Docker イメージを再構築してください。';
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
  String get built => 'ビルド済み';
  @override
  String get notBuilt => '未ビルド';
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
      'まだビルドされていないため、ジョブは待機します。このバージョンの kinhin ではビルドできません。Mac 用の Swift 版ではビルドできます: kinhin image prepare --container --pool ${name}';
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
  String get labels => 'ラベル';
  @override
  String get labelsHint => '例: linux, big';
  @override
  String get cpus => 'CPU';
  @override
  String get most => '同時実行の最大数';
  @override
  String get idleFloor => '最小待機数';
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
  String get flags => '実行フラグ (1 行に 1 つ)';
  @override
  String get help =>
      '空欄のフィールドは container: セクションの値を使います。実行フラグは 1 行に 1 つの引数です。プールのランナーには kinhin-container-<name> ラベルも付きます。このバージョンの kinhin ではプールのイメージをビルドできません。Mac 用の Swift 版ではビルドできます: kinhin image prepare --container --pool <name>';
  @override
  late final _Translations$runtimesPage$poolSheet$problem$ja problem =
      _Translations$runtimesPage$poolSheet$problem$ja._(_root);
}

// Path: runtimesPage.host
class _Translations$runtimesPage$host$ja extends Translations$runtimesPage$host$en {
  _Translations$runtimesPage$host$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get detailMac => 'ジョブを Mac 上で直接、分離せずに実行します。追加したルートでのみ使用されます。';
  @override
  String get detailOther => 'ジョブをこのマシン上で直接、分離せずに実行します。追加したルートでのみ使用されます。';
  @override
  String get noSwitch => '有効にするスイッチはありません — 信頼するリポジトリへのルートを追加してください。ホストルートごとに明示的な同意が必要です。';
  @override
  String get rights => 'このようなジョブは kinhin のトークンを読み取れます。また、あなたのユーザーが Docker を使える場合は Docker も使えます。';
}

// Path: runtimesPage.routes
class _Translations$runtimesPage$routes$ja extends Translations$runtimesPage$routes$en {
  _Translations$runtimesPage$routes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ルート';
  @override
  String get subtitle => 'リポジトリ、または 1 つのワークフローをランタイムに送ります。';
  @override
  String get add => 'ルートを追加…';
  @override
  String get none => 'ルートなし — すべてのジョブは既定プールを使用します。';
  @override
  String removeNamed({required Object pattern}) => 'ルート ${pattern} を削除';
  @override
  String get workflow => '(ワークフロー)';
  @override
  String get defaultRuntime => 'ルートのないジョブの実行先';
  @override
  String get defaultHelp => '既定プールは、他のプールが残した割合も保持します。';
  @override
  String unmatched({required Object name}) => '一致しないジョブ → ${name}';
  @override
  String get fleetLabels => 'フリートの基本ラベル (すべてのランナー)';
  @override
  String get containerLabels => 'コンテナの追加ラベル';
  @override
  String get labelsHelp => 'ジョブは runs-on でこれらの一部を要求する必要があります。';
  @override
  String get yamlHelp => '操作項目のない設定はすべて config.yaml にあります。';
}

// Path: runtimesPage.addRoute
class _Translations$runtimesPage$addRoute$ja extends Translations$runtimesPage$addRoute$en {
  _Translations$runtimesPage$addRoute$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ルートを追加';
  @override
  String get subtitle => 'リポジトリ、または 1 つのワークフローをランタイムに送ります。owner/repo または owner/repo@Workflow Name を使用します。';
  @override
  String get pattern => 'リポジトリまたはワークフローのパターン';
  @override
  String get patternHint => 'acme/api  または  acme/api@Workflow Name';
  @override
  String get runtime => 'ランタイム';
  @override
  String get consentMac => 'ホストのみ: このリポジトリのコードを分離せずに Mac 上で直接実行する';
  @override
  String get consentOther =>
      'ホストのみ: このリポジトリのコードを分離せずにこのマシン上で直接実行する。このようなジョブは kinhin のトークンを読み取れます。また、あなたのユーザーが Docker を使える場合は Docker も使えます。';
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
  @override
  String get help => '読み込める場合のみ保存されます。必要に応じてフリートが再起動します。';
  @override
  String get changed => '保存されていません: 開いた後に config.yaml が変更されました。もう一度保存するとその変更をこのテキストで置き換えます。変更を確認するには、キャンセルして開き直してください。';
  @override
  String masked({required Object mask}) => '${mask} は非表示の値を表します。値を維持するにはそのままにし、変更するには新しい値を入力してください。';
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
  String byHand({required Object tool}) =>
      'このシステムでは、kinhin はまだアプリから ${tool} をインストールできません。ご自身でインストールしてください。インストールされるとアプリがすぐに検出します。';
  @override
  String get inTerminal => 'パスワードが必要なため、ターミナルでご自身で実行してください。';
  @override
  String get prepareImage => '続けてベースイメージをダウンロードする';
  @override
  String get prepareImageCost => '約 60 GB。20〜60 分かかります。';
  @override
  String get copyCommand => 'コマンドをコピー';
  @override
  String get copied => 'コピーしました';
  @override
  String get openGuide => 'ガイドを開く';
  @override
  String get install => 'インストール';
  @override
  String get startFailed => 'インストールを開始できませんでした';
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
  String get subtitle => 'この Mac で Linux ジョブを実行する方法を選択してください。あとで「ランタイム」で変更できます。';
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
  String get startInstall => 'インストールを開始';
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
  @override
  String get system => 'システムと同じ';
  @override
  String notKept({required Object reason}) => 'kinhin を終了するまで有効ですが、保存できませんでした: ${reason}';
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
  String get noMenuBarMachine => 'このデスクトップにはシステムトレイのアイコンが表示されません。GNOME では AppIndicator 拡張機能で表示できます。';
  @override
  String get atLogin => 'ログイン時に kinhin を起動';
  @override
  String get notInstalled => 'インストール済みの kinhin.app に適用されます。';
  @override
  String get notInstalledMachine => 'インストール済みのアプリに適用されます。';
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
  String get unversioned => '開発ビルド';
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
  String get elsewhere => 'このコピーは自動ではアップデートされません。インストールしたときと同じ方法でアップデートしてください。';
  @override
  String get check => 'アップデートを確認…';
  @override
  String get install => 'アップデートをインストール…';
  @override
  String get badge => 'アップデートがあります';
  @override
  String badgeHint({required Object version}) => 'アップデートがあります — kinhin ${version}';
  @override
  String get automatic => 'アップデートを自動で確認';
  @override
  String get byPackage => 'リリースページからパッケージをダウンロードし、ダウンロードしたフォルダでターミナルから次のコマンドを実行してください。';
  @override
  String get byCommand => 'インストールするには、ターミナルで次のコマンドを実行してください。';
  @override
  String get releasePage => 'リリースページ';
  @override
  String downloading({required Object version}) => 'kinhin ${version} をダウンロード中…';
  @override
  String installing({required Object version}) => 'kinhin ${version} をインストール中…';
  @override
  String get cannotStop => 'もう停止できません。システムが許可を求めることがあります。';
  @override
  String installed({required Object version}) => 'kinhin ${version} がインストールされました。使用するには kinhin を再起動してください。';
  @override
  String daemonOld({required Object reason}) => 'デーモンは再起動されなかったため、まだ古いバージョンです: ${reason}';
  @override
  String notInstalled({required Object reason}) => 'アップデートはインストールされませんでした: ${reason}';
  @override
  String get cancelled => 'アップデートはキャンセルされました。何も変更されていません。';
  @override
  String confirmTitle({required Object version}) => 'kinhin ${version} をインストールしますか？';
  @override
  String get confirmMessage => 'デーモンは新しいバージョンで再起動します。フリートのジョブは続行されます。';
  @override
  String waits({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(
    n,
    other: 'タスクの実行が ${n} 件進行中です。デーモンはその終了を待ってから再起動します。',
  );
  @override
  String get restart => 'kinhin を再起動';
  @override
  String get restartTitle => 'kinhin を再起動しますか？';
  @override
  String get restartMessage => 'ツールのインストールなど、アプリ自身が行う作業がまだ続いています。再起動すると停止します。';
  @override
  String get restartFailed => 'kinhin を再起動できませんでした';
  @override
  String restartByHand({required Object reason}) => 'kinhin を終了して、もう一度開いてください。${reason}';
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
  String get subtitleMachine => 'ターミナルで `kinhin` を使えるようにします。';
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
  String get noFolderMachine => '書き込めるフォルダがありません：/usr/local/bin、~/.local/bin。';
  @override
  String get notBundled => 'インストール済みの kinhin.app で利用できます。';
  @override
  String get notBundledMachine => 'インストール済みのアプリで利用できます。';
  @override
  String get needsMove => '先に kinhin を「アプリケーション」フォルダに移動してください。';
  @override
  String get install => 'コマンドラインツールをインストール';
  @override
  String get useThisCopy => 'このコピーを使う';
  @override
  String get pathHint => 'ターミナルで kinhin が見つからない場合は、~/.local/bin を PATH に追加してください。';
  @override
  String get pathHintMachine => 'お使いのターミナルで kinhin が見つからない場合は、~/.local/bin を PATH に追加してください。';
  @override
  String get failed => 'リンクを作成できませんでした';
}

// Path: settings.files
class _Translations$settings$files$ja extends Translations$settings$files$en {
  _Translations$settings$files$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ファイル';
  @override
  String get subtitle => 'ここの内容はすべて config.yaml に保存されます — 操作項目のない設定はファイルを開いて変更してください。';
  @override
  String get logs => 'ログ';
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
  String get subtitle => 'メトリクスとトレースをご自身のコレクターに送信します';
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
  String get prometheusUrl => 'Prometheus の URL';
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
  String ago({required Object time}) => '${time}前';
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

// Path: settings.alerts
class _Translations$settings$alerts$ja extends Translations$settings$alerts$en {
  _Translations$settings$alerts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'アラート';
  @override
  String get subtitle => '失敗と自己修復イベントの Webhook';
  @override
  String get send => 'アラートを送信';
  @override
  String get allEvents => 'すべてのイベント';
  @override
  String get test => 'テスト';
  @override
  String get none => 'Webhook はまだありません。アラートを受け取るには追加してください。';
  @override
  String get add => 'Webhook を追加…';
  @override
  String get turnedOn => 'config.yaml でアラートをオンにしました。';
  @override
  String get turnedOff => 'config.yaml でアラートをオフにしました。';
  @override
  String removed({required Object name}) => 'Webhook ${name} を削除しました。';
  @override
  String saved({required Object name}) => 'Webhook ${name} を保存しました。';
  @override
  String tested({required Object name}) => 'テストアラートを ${name} に送信しました。';
  @override
  String testFailed({required Object name, required Object reason}) => '${name} へのテストに失敗しました — ${reason}';
  @override
  String get hintMac => 'Webhook の URL は config.yaml に保存され、ここではパスを除いて表示されます。トークンはファイルではなくキーチェーンに保存されます。';
  @override
  String get hint => 'Webhook の URL は config.yaml に保存され、ここではパスを除いて表示されます。トークンはファイルではなくシステムの認証情報ストアに保存されます。';
}

// Path: settings.webhook
class _Translations$settings$webhook$ja extends Translations$settings$webhook$en {
  _Translations$settings$webhook$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get addTitle => 'Webhook を追加';
  @override
  String get editTitle => 'Webhook を編集';
  @override
  String get name => '名前';
  @override
  String get format => '形式';
  @override
  String get url => 'URL';
  @override
  String get urlHint => 'https://hooks.example.com/…';
  @override
  String get urlKept => '保存済みの URL を維持するには空欄にします';
  @override
  String get token => 'トークン';
  @override
  String get tokenHintMac => '省略可能な Bearer トークン。キーチェーンに保存されます';
  @override
  String get tokenHint => '省略可能な Bearer トークン。config.yaml の外に保存されます';
  @override
  String get minSeverity => '最低重大度';
  @override
  String get defaultSeverity => 'デフォルト';
  @override
  String get events => 'イベント';
  @override
  String get allEvents => 'すべてのイベントタイプ';
  @override
  String get noEvents => 'イベントタイプを 1 つ以上、またはすべて選択してください。';
  @override
  String tokenNotStored({required Object reason}) => 'Webhook は保存しましたが、トークンを保存できませんでした — ${reason}';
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
  String get subtitle => 'フリートはバックグラウンドサービスで動作し、kinhin を終了しても動き続けます。';
  @override
  String get installed => 'インストール済み';
  @override
  String get yes => 'はい';
  @override
  String get no => 'いいえ';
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
  String get restartFailed => 'デーモンを再起動できませんでした';
  @override
  String get installFailed => 'デーモンをインストールできませんでした';
  @override
  String get uninstallFailed => 'デーモンをアンインストールできませんでした';
  @override
  String get uninstallHint => 'アンインストールするとフリートは停止します。kinhin は次に開いたときにデーモンを再インストールします。';
  @override
  String get confirmTitle => 'デーモンをアンインストールしますか？';
  @override
  String get confirmMessage => 'フリートは停止し、VM は削除され、実行中のジョブはキャンセルされます。kinhin は次に開いたときにデーモンを再インストールします。';
  @override
  String get confirmMessageMachine => 'フリートは停止し、インスタンスは削除され、実行中のジョブはキャンセルされます。kinhin は次に開いたときにデーモンを再インストールします。';
  @override
  String get confirm => 'アンインストール';
  @override
  String get binaryMissing => 'デーモンの LaunchAgent はインストールされていますが、バイナリがありません — `kinhin daemon uninstall` を実行して削除してください';
  @override
  String get binaryMissingMachine => 'バックグラウンドデーモンはインストールされていますが、バイナリがありません — `kinhin daemon uninstall` を実行して削除してください';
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
  String get title => 'サンドボックス';
  @override
  String get users => 'サンドボックス用ユーザ';
  @override
  String get ready => 'インストール済み';
  @override
  String get notInstalled => '未インストール';
  @override
  String get needsAttention => '要確認';
  @override
  String get notChecked => '未確認';
  @override
  String get unknown => 'このバージョンではサンドボックス用ユーザを確認できないため、まだこの Mac に残っている可能性があります。';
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
  @override
  String get removal => 'サンドボックス用ユーザを削除するコマンド';
  @override
  String get removeWith =>
      'サンドボックス用ユーザ (_kinhinsb*) とそのホームディレクトリを削除するには、ターミナルで次のコマンドを実行します。管理者パスワードの入力が必要で、取り消せません。strict のサンドボックスタスクにはこれらのユーザが必要なため、`kinhin sandbox setup` をもう一度実行するまで動作しません。';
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
  String get detail => '認証情報、デーモン、またはすべてを消去します。確認は 3 回あります。';
  @override
  String get preparing => 'リセットを準備中…';
  @override
  String get failed => 'kinhin をリセットできませんでした';
  @override
  String get scopeTitle => 'kinhin をリセット';
  @override
  String get scopeMessage => '消去する範囲を選択してください。次の画面で削除される内容を正確に確認できます — この操作は取り消せません。';
  @override
  String get next => '続ける';
  @override
  String planTitle({required Object scope}) => 'kinhin をリセット — ${scope}?';
  @override
  String get planMessage => '以下が消去されます。この操作は取り消せません。';
  @override
  String get wordTitle => '確認のため reset と入力';
  @override
  String get wordMessage => 'kinhin は上記のすべてを完全に削除します。元に戻すことはできず、何も残りません。';
  @override
  String wordHint({required Object word}) => '${word} と入力';
  @override
  String get erase => '消去';
  @override
  late final _Translations$settings$reset$sandboxToo$ja sandboxToo = _Translations$settings$reset$sandboxToo$ja._(
    _root,
  );
  @override
  String get sandboxByHand => 'サンドボックス用ユーザを削除できるのは管理者だけです。残っている場合は、ターミナルで次のコマンドを実行してください:';
  @override
  late final _Translations$settings$reset$scopes$ja scopes = _Translations$settings$reset$scopes$ja._(_root);
  @override
  late final _Translations$settings$reset$summaries$ja summaries = _Translations$settings$reset$summaries$ja._(_root);
}

// Path: settings.feedback
class _Translations$settings$feedback$ja extends Translations$settings$feedback$en {
  _Translations$settings$feedback$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'フィードバック';
  @override
  String get report => '問題を報告';
  @override
  String get hint => 'ブラウザで GitHub の Issue を開きます。';
  @override
  String get withSupport => 'フィードバックと支援';
}

// Path: settings.support
class _Translations$settings$support$ja extends Translations$settings$support$en {
  _Translations$settings$support$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'kinhin を支援';
  @override
  String get subtitle => 'kinhin は無料で、1 人の開発者が作っています。';
  @override
  String get open => 'kinhin を支援…';
  @override
  String get hint => 'サイドバーの星と同じ画面を開きます。';
  @override
  String get message => 'kinhin は無料で、1 人の開発者が作っています。寄付とスポンサーが開発を支えています。';
  @override
  String get gitHub => '毎月または 1 回限りのスポンサー、プランあり';
  @override
  String get payPal => '1 回限りの寄付';
  @override
  String get coffee => '1 回限り、または月 1 ドル';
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

// Path: setup.subtitles
class _Translations$setup$subtitles$ja extends Translations$setup$subtitles$en {
  _Translations$setup$subtitles$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  late final _Translations$setup$subtitles$connect$ja connect = _Translations$setup$subtitles$connect$ja._(_root);
  @override
  String get machine => 'ジョブの実行に必要なものをインストールします。あとで「ランタイム」で追加できます。';
  @override
  String get review => '概要を確認してから開始してください。どの項目もあとで「アカウント」と「ランタイム」で変更できます。';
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
  String get runtimeDocker => 'ジョブを実行する環境をセットアップしてください (ステップ 2): Docker。';
  @override
  String label({required Object reasons}) => 'まだ続行できません: ${reasons}';
  @override
  String get none => '開始できます。';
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
  String get none => '有効な Linux ランタイムがありません。';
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
  String get chooseHint => 'この Mac で Linux ジョブを実行する方法を選択してください。あとで「ランタイム」で変更できます。';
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
  String missingBecause({required Object reason}) => '未インストール — ${reason}';
  @override
  String get stopped => 'インストール済みですが、サービスが実行されていません';
  @override
  String stoppedBecause({required Object reason}) => 'インストール済みですが、動作しません — ${reason}';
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
  String get failed => 'インストールを開始できませんでした';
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
  String get title => '確認';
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
  String item({required Object what}) => '•  ${what}';
  @override
  String get autostart => 'ログイン時にフリートを自動的に開始';
  @override
  late final _Translations$setup$review$labels$ja labels = _Translations$setup$review$labels$ja._(_root);
  @override
  String get nothingChosen => 'まだ選択されていません';
  @override
  String imageShort({required Object gb}) => '準備中です (約 ${gb} GB)';
  @override
  String accountShort({required Object target, required Object forge, required Object name}) =>
      '${target} — ${forge}、アカウント ${name}';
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
  String linuxHost({required Object linux}) => 'Linux ジョブ (${linux})';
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
  String get subtitle => 'キャパシティを分割し、ツールチェーンの仕組みを確認します。';
  @override
  late final _Translations$setup$tune$single$ja single = _Translations$setup$tune$single$ja._(_root);
  @override
  String shares({required Object runtime, required Object percent}) =>
      '配分の合計は常に 100% です。${runtime} には残りの ${percent}% が割り当てられます。';
  @override
  String share({required Object runtime}) => '${runtime}、配分 (%)';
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
  @override
  String get textMachine => 'スクリプトやコマンドをスケジュールします。実行ごとに新しいコンテナか専用フォルダを持つサンドボックスが用意され、保持する成果物を除いて終了後に削除されます。';
}

// Path: tasks.gallery
class _Translations$tasks$gallery$ja extends Translations$tasks$gallery$en {
  _Translations$tasks$gallery$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get button => 'ギャラリー…';
  @override
  String get back => '‹ タスク';
  @override
  String get title => 'タスクギャラリー';
  @override
  String get subtitle => 'すぐに使えるタスクです。カスタマイズしてから追加してください。同じタスクも、新しい名前でもう一度追加できます。';
  @override
  String get customize => 'カスタマイズ…';
  @override
  String from({required Object name}) => 'ギャラリーから · ${name}';
  @override
  late final _Translations$tasks$gallery$dependencyAudit$ja dependencyAudit =
      _Translations$tasks$gallery$dependencyAudit$ja._(_root);
  @override
  late final _Translations$tasks$gallery$staleBranches$ja staleBranches =
      _Translations$tasks$gallery$staleBranches$ja._(_root);
  @override
  late final _Translations$tasks$gallery$outdatedDependencies$ja outdatedDependencies =
      _Translations$tasks$gallery$outdatedDependencies$ja._(_root);
  @override
  late final _Translations$tasks$gallery$endpointUptime$ja endpointUptime =
      _Translations$tasks$gallery$endpointUptime$ja._(_root);
  @override
  late final _Translations$tasks$gallery$certificateExpiry$ja certificateExpiry =
      _Translations$tasks$gallery$certificateExpiry$ja._(_root);
  @override
  late final _Translations$tasks$gallery$apiReport$ja apiReport = _Translations$tasks$gallery$apiReport$ja._(_root);
  @override
  late final _Translations$tasks$gallery$repositoryMirror$ja repositoryMirror =
      _Translations$tasks$gallery$repositoryMirror$ja._(_root);
  @override
  late final _Translations$tasks$gallery$aiReview$ja aiReview = _Translations$tasks$gallery$aiReview$ja._(_root);
  @override
  late final _Translations$tasks$gallery$fields$ja fields = _Translations$tasks$gallery$fields$ja._(_root);
  @override
  late final _Translations$tasks$gallery$levels$ja levels = _Translations$tasks$gallery$levels$ja._(_root);
  @override
  late final _Translations$tasks$gallery$problems$ja problems = _Translations$tasks$gallery$problems$ja._(_root);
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
  String placesMachine({required Object sandboxed, required Object unisolated}) =>
      'サンドボックス ${sandboxed} · 分離なし ${unisolated}';
  @override
  String docker({required Object n}) => 'Docker ${n}';
  @override
  String waiting({required Object n}) => '${n} 件待機中';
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
  String get lastRun => '前回の実行';
  @override
  String get on => 'オン';
  @override
  String get disabled => '無効';
  @override
  String line({required Object place, required Object next, required Object last}) =>
      '${place} · 次回 ${next} · 前回 ${last}';
  @override
  String schedule({required Object name}) => '${name} をスケジュール';
  @override
  String unisolated({required Object name}) => '${name} は分離されていません: サンドボックスなしであなたのユーザーとして実行されます。';
  @override
  String cannotRunMac({required Object name}) =>
      '${name} は実行できません。Mac では isolation strict で Docker を使えません。config.yaml で runtime を tart、container、sandboxed のいずれかにするか、isolation を shared にしてください。';
  @override
  String cannotRun({required Object name}) => '${name} は、現在の分離とランタイムではこのマシンで実行できません。config.yaml で変更してください。';
}

// Path: tasks.running
class _Translations$tasks$running$ja extends Translations$tasks$running$en {
  _Translations$tasks$running$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String since({required Object time}) => '実行中 · ${time} に開始';
  @override
  String retries({required Object all, required Object used}) => '再試行 ${all} 回中 ${used} 回使用';
  @override
  String get note => '出力には最新の 500 行が表示されます。完全なログは実行の終了時に保存されます。';
  @override
  String waiting({required Object time}) => '空きスロットを待っています · ${time} から';
  @override
  String slot({required Object reason}) => 'スロットが空くと、実行は自動で始まります: ${reason}';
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
  @override
  String get waiting => '待機中';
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
        other: 'kinhin が実行されていない間に ${time} 以降の予約実行が ${n} 回逃されました',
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
  @override
  String inZone({required Object schedule, required Object zone}) => '${schedule} · ${zone}';
  @override
  String get hourly => '1 時間ごと';
  @override
  String daily({required Object time}) => '毎日 ${time}';
  @override
  String weekdays({required Object time}) => '平日 ${time}';
  @override
  String monthly({required Object time}) => '毎月 1 日 ${time}';
  @override
  late final _Translations$tasks$schedule$days$ja days = _Translations$tasks$schedule$days$ja._(_root);
}

// Path: tasks.time
class _Translations$tasks$time$ja extends Translations$tasks$time$en {
  _Translations$tasks$time$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get now => '今';
  @override
  String inMinutes({required Object n}) => '${n} 分後';
  @override
  String inHours({required Object n}) => '${n} 時間後';
  @override
  String inDays({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 日後');
  @override
  String today({required Object time}) => '今日 ${time}';
  @override
  String yesterday({required Object time}) => '昨日 ${time}';
  @override
  String dayAt({required Object day, required Object time}) => '${day} ${time}';
  @override
  String seconds({required Object s}) => '${s} 秒';
  @override
  String minutes({required Object m}) => '${m} 分';
  @override
  String minutesSeconds({required Object m, required Object s}) => '${m} 分 ${s} 秒';
  @override
  String hours({required Object h}) => '${h} 時間';
  @override
  String hoursMinutes({required Object h, required Object m}) => '${h} 時間 ${m} 分';
}

// Path: tasks.bytes
class _Translations$tasks$bytes$ja extends Translations$tasks$bytes$en {
  _Translations$tasks$bytes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String b({required Object n}) => '${n} B';
  @override
  String kb({required Object n}) => '${n} KB';
  @override
  String mb({required Object n}) => '${n} MB';
  @override
  String gb({required Object n}) => '${n} GB';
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
  String silent({required Object reason}) => 'デーモンからチェックの状況について応答がありません。まだ実行中の可能性があります: ${reason}';
  @override
  String get cancel => 'チェックをキャンセル';
  @override
  late final _Translations$tasks$check$close$ja close = _Translations$tasks$check$close$ja._(_root);
  @override
  String checked({required Object time}) => '${time} に確認済み';
  @override
  String get never => 'まだチェックしていません。チェックはタスクの VM、コンテナ、またはサンドボックスを 1 回起動し、コマンドを書かれたとおりに実行します。';
  @override
  String get neverMachine => 'まだチェックしていません。チェックはタスクのコンテナまたはサンドボックスを 1 回起動し、コマンドを書かれたとおりに実行します。';
  @override
  String get needsNewer => 'タスクのチェックにはより新しいデーモンが必要です。';
  @override
  String failed({required Object reason}) => 'チェックできませんでした: ${reason}';
  @override
  String get found => '見つかりました';
  @override
  String foundVersion({required Object version}) => '見つかりました · ${version}';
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
  @override
  String get started => '開始';
  @override
  String get trigger => 'トリガー';
  @override
  String get duration => '所要時間';
  @override
  String get exit => '終了';
  @override
  String get result => '結果';
  @override
  String line({required Object trigger, required Object duration, required Object exit}) =>
      '${trigger} · ${duration} · ${exit}';
  @override
  String exitCode({required Object code}) => '終了コード ${code}';
  @override
  String get timeout => 'タイムアウト';
}

// Path: tasks.log
class _Translations$tasks$log$ja extends Translations$tasks$log$en {
  _Translations$tasks$log$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ログ';
  @override
  String get live => 'ライブ';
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
  String get subtitle => '変更は次回の実行から適用されます。';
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
  String secret({required Object name}) => 'シークレット ${name}';
  @override
  String get alsoEnv => '環境変数にも設定';
  @override
  String get stored => '保存済み';
  @override
  String get missing => '未保存';
  @override
  String secretState({required Object env, required Object state}) => '${env} · ${state}';
  @override
  String get masked => '認証情報のように見えるものがあるため、デーモンが非表示にしています。';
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
  String sandboxYou({required Object profile}) => 'プロファイル: ${profile} · あなたとして実行されるため、あなたの他のプロセスを読み取れます';
}

// Path: tasks.failures
class _Translations$tasks$failures$ja extends Translations$tasks$failures$en {
  _Translations$tasks$failures$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String run({required Object name}) => '${name} を実行できませんでした';
  @override
  String get cancel => '実行をキャンセルできませんでした';
  @override
  String enabled({required Object name}) => '${name} を変更できませんでした';
  @override
  String get command => 'コマンドを実行できませんでした';
}

// Path: tasks.form
class _Translations$tasks$form$ja extends Translations$tasks$form$en {
  _Translations$tasks$form$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get newTitle => '新しいタスク';
  @override
  String editTitle({required Object name}) => '${name} を編集';
  @override
  String get add => 'タスクを追加';
  @override
  late final _Translations$tasks$form$source$ja source = _Translations$tasks$form$source$ja._(_root);
  @override
  String get task => 'タスク';
  @override
  String get masked => '認証情報のように見えるものは、ここでは [REDACTED] として隠されています。そのままにした項目の値は維持されます。';
  @override
  String cannotRunHere({required Object reason}) => '保存はできますが、このマシンでは実行できません: ${reason}';
  @override
  String get name => '名前';
  @override
  String get command => 'コマンドまたはスクリプト';
  @override
  String get schedule => 'スケジュール';
  @override
  String get everyInterval => '間隔を指定…';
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
  String get missed => 'その時点でこのマシンがスリープしていた場合';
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
  String get noneWarningOther => '「なし」はあなたのユーザーとしてフルアクセスで実行されます。タスクにご自身のファイルが必要な場合を除き、別の分離を選んでください。';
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
  String get dockerHelpMachine =>
      '実行ごとに制限を強めた新しい Docker コンテナを作成し、後で削除します。ほかのコンテナと 1 つの Linux カーネルを共有します。Docker が起動していて、イメージに bash とチェックに記載されたツールが含まれている必要があります。イメージを空欄にすると、Docker ランナーのイメージを使います。';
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
  String get sandboxYouHelp => 'サンドボックス内であなたとして実行されるため、あなたの他のプロセスを読み取れます。ここでホストを指定しない限り、ネットワークはありません。';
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
  String get secretsHelp => '値はファイルではなくキーチェーンに保存されます。';
  @override
  String get secretsHelpOther => 'デーモンは値を config.yaml ではなく、専用のシークレットファイルに保管します。';
  @override
  String get item => 'キーチェーン項目';
  @override
  String get itemOther => 'シークレット名';
  @override
  String get pasteValue => '値を貼り付け';
  @override
  String get addSecret => 'シークレットを追加';
  @override
  String get removeSecret => 'シークレットを削除';
  @override
  String get secretEnv => '環境変数としても設定する';
  @override
  String get secretEnvDocker => 'Docker タスクはシークレットをファイルとしてのみ受け取ります。Env を使うには、VM かサンドボックスを選んでください。';
  @override
  String get secretEnvNone => 'Env には、分離として VM かサンドボックス (isolation strict) が必要です。「なし」では、あなたのユーザーの別のジョブが環境変数を読み取れます。';
  @override
  String get secretEnvOther => 'シークレットを環境変数としても設定できるのは isolation strict だけです。それ以外では、あなたのユーザーの別のジョブに読み取られる可能性があります。';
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
  String get title => 'コマンドを実行';
  @override
  String get subtitle => 'サンドボックス内の空のフォルダで 1 回だけ実行します。ネットワークとあなたのファイルは使えません。スケジュールは登録されません。';
  @override
  String get command => 'コマンド';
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
  String get title => 'ツールチェーンの仕組み';
  @override
  String get subtitle => 'このアプリでは何も選択しません — 必要なものはリポジトリに記述します。';
  @override
  String get collapse => '折りたたむ';
  @override
  String get expand => '展開';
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
  String derived({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 件のリポジトリが派生イメージを使用');
  @override
  String get unreadable => 'config.yaml を読み取れませんでした。上のメッセージをご覧ください。';
  @override
  String get others => 'その他のリポジトリ';
  @override
  String tools({required Object names}) => 'ツール ${names}';
  @override
  String homebrew({required Object names}) => 'Homebrew ${names}';
  @override
  String stacks({required Object names}) => 'スタック ${names}';
  @override
  String baseImage({required Object name}) => 'ベースイメージ: ${name}';
  @override
  String derivedImage({required Object name}) => '派生イメージ: ${name}';
  @override
  late final _Translations$toolchains$repos$source$ja source = _Translations$toolchains$repos$source$ja._(_root);
  @override
  late final _Translations$toolchains$repos$detail$ja detail = _Translations$toolchains$repos$detail$ja._(_root);
  @override
  String get noProjectImages => 'ここでは Tart VM で実行されるジョブがないため、リポジトリごとのイメージは作成されません。ジョブはベースイメージを使用します。';
}

// Path: toolchains.images
class _Translations$toolchains$images$ja extends Translations$toolchains$images$en {
  _Translations$toolchains$images$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String size({required Object n}) => '${n} GB';
  @override
  String lastUsed({required Object when}) => '最終使用 ${when}';
  @override
  String get justNow => 'たった今';
  @override
  String minutesAgo({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 分前');
  @override
  String hoursAgo({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 時間前');
  @override
  String daysAgo({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 日前');
  @override
  String get repoFileTitle => '次の .kinhin/config.yml ファイルのイメージ';
  @override
  String get repoFileSubtitle => '固定のツールチェーンリストに含まれない派生イメージです。バージョンはジョブ実行時にリポジトリのファイルから取得されました。';
  @override
  String get building => 'ビルド中';
  @override
  String get missing => '必要とする最初のジョブの前に作成されます';
  @override
  String failed({required Object reason}) => 'ビルドできませんでした: ${reason}';
  @override
  String unclear({required Object reason}) => '不明: ${reason}';
}

// Path: toolchains.inspect
class _Translations$toolchains$inspect$ja extends Translations$toolchains$inspect$en {
  _Translations$toolchains$inspect$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'リポジトリを調査';
  @override
  String get subtitle => '各リポジトリに必要なものと、設定ですでに宣言されているかどうかを示します。';
  @override
  String get start => 'リポジトリを調査';
  @override
  String get again => 'もう一度調査';
  @override
  String get failed => 'リポジトリを調査できませんでした';
  @override
  String get never => 'まだ調査していません。';
  @override
  String get running => 'config.yaml が選択するリポジトリを読み取り中…';
  @override
  String get filter => 'リポジトリを絞り込む';
  @override
  String get noneSelected => 'config.yaml で選択されているリポジトリはありません。';
  @override
  String get noneMatch => '条件に一致するリポジトリはありません。';
  @override
  String repos({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '${n} 件のリポジトリ');
  @override
  String owners({required num n}) =>
      (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ja'))(n, other: '所有者 ${n} 件');
  @override
  String withRepoFile({required Object n}) => '.kinhin/config.yml あり ${n} 件';
  @override
  String withRecommendations({required Object n}) => '推奨あり ${n} 件';
  @override
  String coveredCount({required Object n}) => '対応済み ${n} 件';
  @override
  String missingCount({required Object n}) => '不足 ${n} 件';
  @override
  String notInspectedCount({required Object n}) => '未調査 ${n} 件';
  @override
  String get covered => '対応済み';
  @override
  String get missing => '不足';
  @override
  String get noRecommendations => '推奨なし';
  @override
  String get notInspected => '未調査';
  @override
  String get nothingFound => 'ツールチェーンのファイルなし · ベースイメージのみ';
  @override
  String allDeclared({required Object names}) => '推奨: ${names} · すべて宣言済み';
  @override
  String someMissing({required Object names, required Object missing}) => '推奨: ${names} · 不足: ${missing}';
  @override
  String get dependencies => '依存関係';
  @override
  String get dependenciesNote => 'リポジトリのファイルが必要とするものと、その記載元のファイルです。';
  @override
  String get noDependencies => 'このリポジトリに依存関係のファイルは見つかりませんでした。';
  @override
  String get recommended => '推奨';
  @override
  String get recommendedNote => 'kinhin がこのリポジトリに宣言するツールチェーンです。';
  @override
  String get nothingToRecommend => '推奨するものはありません。リポジトリのファイルに、kinhin がインストールできるツールチェーンの記載がありません。';
  @override
  String get declared => '宣言済み';
  @override
  String get declaredInRepo => 'リポジトリの .kinhin/config.yml で指定されているツールチェーンです。';
  @override
  String get declaredInConfig => 'config.yaml でこのリポジトリに指定されているツールチェーンです。';
  @override
  String get noneDeclared => '宣言はありません。';
  @override
  String addMissing({required Object names}) => '不足: ${names}。このリポジトリの projects: エントリに追加してください。';
  @override
  String get image => 'イメージ';
  @override
  String get imageNote => 'このリポジトリのジョブが使用する派生イメージです。';
  @override
  String get noImage => '派生イメージはまだありません。このリポジトリの最初のジョブがビルドします。';
  @override
  String unmatched({required Object names}) => 'kinhin が認識できないもの: ${names}';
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
  String get none => 'ランタイムはまだセットアップされていません。「ランタイム」でセットアップしてください。';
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
  String get failed => '再構築を開始できませんでした';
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
  String get title => 'カタログ';
  @override
  String get subtitle => '指定できるものの一覧です。行をコピーしてリポジトリの .kinhin/config.yml に貼り付けてください。';
  @override
  String get group => 'グループ';
  @override
  String get languages => '言語';
  @override
  String get javascript => 'JavaScript';
  @override
  String get build => 'ビルドツール';
  @override
  String get cloud => 'クラウド';
  @override
  String get stacks => 'スタック';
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
  String get title => 'ワークフローをテスト';
  @override
  String get subtitle => 'プッシュする前にワークフローファイルをローカルで実行します';
  @override
  String get choose => 'ワークフローファイルを選択…';
  @override
  String get name => 'ワークフロー';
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
  String get pending => '保留中';
  @override
  String get running => '実行中';
  @override
  String partial({required Object n}) => '一部 — ${n} 件を未対応のためスキップ';
  @override
  String failedJobs({required Object n}) => '${n} 件失敗';
  @override
  String reach({required Object folder}) =>
      'ジョブは ${folder} のコピーを含む Linux コンテナで実行されます。コピーには .git や .env などのファイルも含まれます。ステップはそのすべてを読み取り、インターネットに接続できるため、信頼できるファイルだけをテストしてください。';
}

// Path: tools.video
class _Translations$tools$video$ja extends Translations$tools$video$en {
  _Translations$tools$video$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'ビデオを作成';
  @override
  String get subtitle => 'コンテナ内でビルドするローンチビデオ';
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
  String get createFailed => 'ビデオを作成できませんでした';
  @override
  String get openFailed => 'ビデオを読み取れませんでした';
  @override
  String get buildFailed => 'ビルドを開始できませんでした';
  @override
  String get fast => '高速プレビュー';
  @override
  String get build => 'ビルド';
  @override
  late final _Translations$tools$video$showWhenDone$ja showWhenDone = _Translations$tools$video$showWhenDone$ja._(
    _root,
  );
  @override
  late final _Translations$tools$video$show$ja show = _Translations$tools$video$show$ja._(_root);
  @override
  String get showFailed => 'フォルダを開けませんでした';
  @override
  String get imageNote => 'ビルドはコンテナ (Apple コンテナまたは Docker) 内で実行されます。初回ビルドではビデオ用イメージをダウンロードします。';
  @override
  String reach({required Object folder}) =>
      'ビルドは ${folder} 全体 (.git や .env などのファイルを含む) が見えるコンテナで実行されます。プロジェクトのスクリプトを実行し、インターネットに接続できるため、信頼できるビデオだけをビルドしてください。';
  @override
  String get make => 'ビデオを作成';
  @override
  String get music => '音楽';
  @override
  String get searchHint => '無料の音楽を検索 (CC0 とパブリックドメイン)';
  @override
  String get searchNote => '検索語は Openverse に送信されます。';
  @override
  String get search => '検索';
  @override
  String get addToVideo => 'ビデオに追加';
  @override
  String get builtIn => '内蔵';
  @override
  String current({required Object track}) => 'このビデオの音楽: ${track}';
  @override
  String added({required Object title, required Object video}) => '「${title}」を ${video} に追加しました。';
  @override
  String saved({required Object title, required Object lines}) => '「${title}」を保存しました。次をビデオの設定に追加してください:\n${lines}';
  @override
  String credit({required Object credit}) => 'ビデオと一緒にこのトラックのクレジットを表示してください: ${credit}';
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

// Path: tray.status
class _Translations$tray$status$ja extends Translations$tray$status$en {
  _Translations$tray$status$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String counters({required Object state, required Object queue, required Object desired, required Object cap}) =>
      '${state} — キュー ${queue} · 希望 ${desired} · 上限 ${cap}';
  @override
  String get autoResume => '自動再開: キューが空になると解放します';
  @override
  String queueAge({required Object n}) => 'キューの経過時間: ${n} 秒';
  @override
  String queueAgeStale({required Object n}) => 'キューの経過時間: ${n} 秒 (古い情報です — フォージの確認に失敗したか、エンジンが停止しています)';
  @override
  String slowed({required Object seconds, required Object reason}) => '${seconds} 秒ごとに確認 (${reason})';
  @override
  String apiBudget({required Object time}) => 'フォージの API の残り回数が少なくなっています。${time} にリセットされるまで、確認の頻度を下げています';
  @override
  String retry({required Object time}) => '${time} に自動で再試行します';
}

// Path: accounts.status.stored
class _Translations$accounts$status$stored$ja extends Translations$accounts$status$stored$en {
  _Translations$accounts$status$stored$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'トークンはキーチェーンに保存されています ✓ — 置き換える場合のみ新しいものを貼り付けてください。';
  @override
  String get computer => 'トークンはこのマシンに保存されています ✓ — 置き換える場合のみ新しいものを貼り付けてください。';
}

// Path: accounts.status.locked
class _Translations$accounts$status$locked$ja extends Translations$accounts$status$locked$en {
  _Translations$accounts$status$locked$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object reason}) => 'キーチェーンエラー — ${reason}';
  @override
  String computer({required Object reason}) => '認証情報ストアのエラー — ${reason}';
}

// Path: accounts.status.probe
class _Translations$accounts$status$probe$ja extends Translations$accounts$status$probe$en {
  _Translations$accounts$status$probe$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String unreachable({required Object forge}) => 'このアドレスで ${forge} に接続できないため、トークンは確認されていません。サーバアドレスとこのマシンの接続を確認してください。';
  @override
  String tokenRefused({required Object forge}) => '${forge} は応答していますが、このトークンを拒否しました。新しいトークンを作成して貼り付けてください。';
  @override
  String missingPermission({required Object forge}) => '${forge} はこのトークンを認識していますが、権限が足りません。権限を追加するか、新しいトークンを作成してください。';
  @override
  String notFound({required Object forge}) => '${forge} には、この名前でトークンから見えるものがありません。名前、またはトークンのアクセス権を確認してください。';
  @override
  String rateLimited({required Object forge}) =>
      '${forge} は現在これ以上のリクエストを受け付けていません。しばらく待ってからもう一度お試しください。トークンに問題はないかもしれません。';
  @override
  String serverError({required Object forge}) => '現在 ${forge} 側で問題が発生しています。あとでもう一度お試しください。トークンに問題はないかもしれません。';
  @override
  String get insecureAddress => 'このアドレスは暗号化されていないため、トークンは送信されませんでした。https:// で始まるアドレスを使用してください。';
}

// Path: accounts.card.gitHubHint
class _Translations$accounts$card$gitHubHint$ja extends Translations$accounts$card$gitHubHint$en {
  _Translations$accounts$card$gitHubHint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      '1 つのリポジトリには owner/name を、組織内のすべてのリポジトリを処理する場合は組織名のみを使用します。トークンはファイルではなくキーチェーンに保存されます。GitHub はデフォルトで github.com にホストされています。エンタープライズホストは、GHES (https://github.example.com) または GHEC のデータレジデンシー (https://acme.ghe.com) の場合のみ追加してください。';
  @override
  String get computer =>
      '1 つのリポジトリには owner/name を、組織内のすべてのリポジトリを処理する場合は組織名のみを使用します。トークンは config.yaml ではなく、このマシンの認証情報ストアに保存されます。GitHub はデフォルトで github.com にホストされています。エンタープライズホストは、GHES (https://github.example.com) または GHEC のデータレジデンシー (https://acme.ghe.com) の場合のみ追加してください。';
}

// Path: accounts.card.hint
class _Translations$accounts$card$hint$ja extends Translations$accounts$card$hint$en {
  _Translations$accounts$card$hint$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => '1 つのリポジトリ (またはプロジェクト) にはパスを、配下すべてを処理する場合はグループ名または組織名を使用します。トークンはファイルではなくキーチェーンに保存されます。';
  @override
  String get computer =>
      '1 つのリポジトリ (またはプロジェクト) にはパスを、配下すべてを処理する場合はグループ名または組織名を使用します。トークンは config.yaml ではなく、このマシンの認証情報ストアに保存されます。';
}

// Path: accounts.needs.kinds
class _Translations$accounts$needs$kinds$ja extends Translations$accounts$needs$kinds$en {
  _Translations$accounts$needs$kinds$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get fineGrained => 'Fine-grained トークン';
  @override
  String get classic => 'Classic トークン';
  @override
  String oneRepository({required Object kind}) => '${kind}、1 つのリポジトリ';
  @override
  String organization({required Object kind}) => '${kind}、組織全体';
  @override
  String get access => 'アクセストークン';
  @override
  String get personal => '個人用アクセストークン';
  @override
  String get projectOrGroup => 'プロジェクトまたはグループのアクセストークン';
  @override
  String get api => 'API アクセストークン';
  @override
  String get repository => 'リポジトリのアクセストークン';
  @override
  String get workspace => 'ワークスペースのアクセストークン';
}

// Path: accounts.needs.github
class _Translations$accounts$needs$github$ja extends Translations$accounts$needs$github$en {
  _Translations$accounts$needs$github$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String onlyRepository({required Object scope}) => 'Repository access: 「${scope}」のみ';
  @override
  String get administration => 'Repository permissions → Administration: Read and write (ランナーの登録と削除)';
  @override
  String get actions => 'Repository permissions → Actions: Read-only (待機中と実行中のジョブの参照)';
  @override
  String get metadata => 'Repository permissions → Metadata: Read-only (自動的に追加されます)';
  @override
  String owner({required Object scope}) => 'Resource owner: 組織「${scope}」';
  @override
  String get allRepositories => 'Repository access: All repositories';
  @override
  String get runners =>
      'Organization permissions → Self-hosted runners: Read and write (ランナーの登録と削除。組織のエンドポイントが受け付ける唯一の Fine-grained 権限です)';
  @override
  String get orgActions =>
      'Repository permissions → Actions: Read-only (待機中と実行中のジョブの参照 — Fine-grained で実行を参照できる唯一の権限です。GitHub には、トークン用の組織単位の実行権限がありません)';
  @override
  String get classicRepository => 'スコープ: repo';
  @override
  String get classicOrganization => 'スコープ: admin:org、repo — repo は各リポジトリのランナーとジョブ、admin:org はランナーの管理に対応します';
  @override
  String get note =>
      'Fine-grained トークンと Classic トークンでは、組織全体の実行を一度に読み取れません (GitHub には組織単位の実行エンドポイントの記載がありません) — kinhin は各リポジトリの実行を個別に読み取ります。';
}

// Path: accounts.needs.gitea
class _Translations$accounts$needs$gitea$ja extends Translations$accounts$needs$gitea$en {
  _Translations$accounts$needs$gitea$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'スコープ: write:repository (ランナーの登録と削除、待機中のジョブの読み取り、リポジトリの一覧取得)';
  @override
  String get organization => 'スコープ: write:organization (組織のランナーの登録と削除)';
  @override
  String get read => 'スコープ: read:repository (リポジトリの一覧取得、待機中のジョブの読み取り)';
  @override
  String onlyOrganization({required Object scope}) => '組織の場合のみ — ${scope}';
  @override
  String get repositoryNote => 'トークンのユーザーはリポジトリの所有者 (または管理者) である必要があります。スコープだけでは不十分です。';
  @override
  String get organizationNote => 'トークンのユーザーは組織の所有者 (または管理者) である必要があります。スコープだけでは不十分です。';
}

// Path: accounts.needs.gitlab
class _Translations$accounts$needs$gitlab$ja extends Translations$accounts$needs$gitlab$en {
  _Translations$accounts$needs$gitlab$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get scopes => 'スコープ: create_runner、manage_runner、read_api (または api)';
  @override
  String get role => 'ロール: Maintainer (プロジェクト) または Owner (グループ)';
  @override
  String get note => 'ランナーの作成には、プロジェクトの Maintainer またはグループの Owner と、GitLab 16.0 以降が必要です。';
}

// Path: accounts.needs.buildkite
class _Translations$accounts$needs$buildkite$ja extends Translations$accounts$needs$buildkite$en {
  _Translations$accounts$needs$buildkite$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String organization({required Object name}) => 'Organization access: ${name}';
  @override
  String get anyOrganization => 'Organization access: 処理する組織';
  @override
  String scopes({required Object scopes}) => 'REST API scopes: ${scopes}';
  @override
  String get note => 'kinhin はエージェント用にクラスタのエージェントトークン (「kinhin: <account>」) を作成し、開始するたびに置き換えます。';
}

// Path: accounts.needs.azuredevops
class _Translations$accounts$needs$azuredevops$ja extends Translations$accounts$needs$azuredevops$en {
  _Translations$accounts$needs$azuredevops$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get scope => 'スコープ: Agent Pools (Read & manage) — それ以外は不要です';
  @override
  String get role => 'ロール: エージェントプールの Administrator';
  @override
  String get note => 'エージェントはこのトークンで登録されるため、トークンはすべてのランナーインスタンスにコピーされます。このスコープだけを持つ専用のトークンを使用してください。';
}

// Path: accounts.needs.bitbucket
class _Translations$accounts$needs$bitbucket$ja extends Translations$accounts$needs$bitbucket$en {
  _Translations$accounts$needs$bitbucket$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'スコープ: runner:write、runner:read、pipeline:read (リポジトリトークン)';
  @override
  String get workspace => 'スコープ: runner (または runner:write + runner:read)、pipeline (または pipeline:read)';
  @override
  String get note =>
      'アプリパスワードはランナーに対応していません — ワークスペースまたはリポジトリのアクセストークンを使用してください。kinhin はインスタンスごとに 1 つのランナーを作成し、作成時にその OAuth シークレットを取得します。';
}

// Path: diagnostics.checks.parts
class _Translations$diagnostics$checks$parts$ja extends Translations$diagnostics$checks$parts$en {
  _Translations$diagnostics$checks$parts$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get alerts => 'アラート';
  @override
  String get hostRuntime => 'マシン上で直接実行するジョブ';
  @override
  String get install => 'インストール';
  @override
  String get sandboxUsers => 'サンドボックス用ユーザ';
  @override
  String get storage => 'ストレージ';
}

// Path: diagnostics.logs.find
class _Translations$diagnostics$logs$find$ja extends Translations$diagnostics$logs$find$en {
  _Translations$diagnostics$logs$find$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get field => 'ログ内を検索';
  @override
  String count({required Object n, required Object total}) => '${n}/${total}';
  @override
  String get none => '一致なし';
  @override
  String get previous => '前の一致';
  @override
  String get next => '次の一致';
  @override
  String get close => '検索バーを閉じる';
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

// Path: fleet.lane.hostWarning
class _Translations$fleet$lane$hostWarning$ja extends Translations$fleet$lane$hostWarning$en {
  _Translations$fleet$lane$hostWarning$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'これらはこの Mac 上で分離されずに実行されます。詳細は「分離」を開いてください。';
  @override
  String get other => 'これらはこのマシン上で分離されずに実行されます。詳細は「分離」を開いてください。';
}

// Path: fleet.eta.confidence
class _Translations$fleet$eta$confidence$ja extends Translations$fleet$eta$confidence$en {
  _Translations$fleet$eta$confidence$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get low => '信頼度: 低';
  @override
  String get medium => '信頼度: 中';
  @override
  String get high => '信頼度: 高';
}

// Path: fleet.eta.help
class _Translations$fleet$eta$help$ja extends Translations$fleet$eta$help$en {
  _Translations$fleet$eta$help$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => '予想時間の仕組み';
  @override
  String get recording => 'kinhin は、完了したジョブとそのステップの所要時間を記録します。';
  @override
  String get mean => '予想時間には、対象期間内に成功したサンプルの平均を使用します。サンプルが十分にあればランタイムごとにまとめ、実行中のジョブがすでに使った時間を差し引きます。';
  @override
  String get slots => '待機中の各ジョブは、そのランタイムで次に空くジョブスロットに割り当てられます。実行中の各ジョブとステップには、通常の所要時間から求めた残り時間が表示されます。';
  @override
  String get steps => 'ステップの予想は、完了したステップを名前で照合し、そのジョブのランタイムのものを優先します。';
  @override
  String get excluded => '失敗、キャンセル、タイムアウト、スキップしたジョブはサンプルに含まれません。';
  @override
  String get confidence => '信頼度は、サンプルのばらつき、新しさ、ランタイムの網羅度を反映します。';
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
  String get softnet => 'Tart VM は Softnet の内側で起動します';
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
  String get summary => 'タスクはこの Mac 上で、専用のホームフォルダと一時フォルダを持つサンドボックス内で実行されます。';
  @override
  String get summaryMachine => 'タスクはこのマシン上で、専用のホームフォルダと一時フォルダを持つサンドボックス内で実行されます。';
  @override
  String get writes => '書き込みは指定したフォルダに限られます';
  @override
  String get home => 'ホームフォルダやほかのボリュームは読み取れません';
  @override
  String get network => 'ホストを指定しない限りネットワークはありません';
  @override
  String get kernel => 'Mac のカーネルを共有します: VM の境界ではありません';
  @override
  String get kernelMachine => 'マシンのカーネルを共有します: VM の境界ではありません';
  @override
  String get simulator => 'iOS シミュレータとログインキーチェーンでの署名は使えません';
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
  @override
  String get summary => 'あなたのユーザーとしてフルアクセスで実行されます。';
  @override
  String get xcode => 'Xcode、シミュレータ、キーチェーンはあなたが使うときと同じように動作します';
  @override
  String get files => '実行されるものはすべて、あなたのファイルを読み取れます';
}

// Path: runtimesPage.image.problem
class _Translations$runtimesPage$image$problem$ja extends Translations$runtimesPage$image$problem$en {
  _Translations$runtimesPage$image$problem$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get empty => 'ベースイメージを空にすることはできません。';
  @override
  String get leadingDash => 'ベースイメージの先頭に「-」は使えません。';
  @override
  String get containsSpace => 'ベースイメージに空白を含めることはできません。';
  @override
  String get badDigest => 'ベースイメージの末尾は、小文字の 16 進数 64 文字の sha256 ダイジェスト (sha256:<hex>) にしてください。';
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
  String takenName({required Object name}) => '「${name}」という名前のプールはすでに存在します。';
  @override
  String get badCpus => 'CPU は 1 以上の整数で指定してください。';
  @override
  String get badMemory => 'メモリは 1 以上の整数（GB）で指定してください。';
  @override
  String get badMax => '「同時実行の最大数」は 1 以上の整数で指定してください。';
  @override
  String get badIdle => '「最小待機数」は 0 以上の整数で指定してください。';
  @override
  String idleOverMax({required Object n}) => '「最小待機数」は「同時実行の最大数」(${n}) 以下にしてください。';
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
  @override
  String get consentOther => 'ホストルートは、このリポジトリのコードをあなたの権限でこのマシン上で直接実行します。確認するにはチェックを入れるか、別のランタイムを選択してください。';
}

// Path: settings.launch.modes
class _Translations$settings$launch$modes$ja extends Translations$settings$launch$modes$en {
  _Translations$settings$launch$modes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'ウインドウ + メニューバー';
  @override
  String get windowAndMenuBarMachine => 'ウインドウ + システムトレイ';
  @override
  String get windowOnly => 'ウインドウのみ';
  @override
  String get menuBarOnly => 'メニューバーのみ';
  @override
  String get menuBarOnlyMachine => 'システムトレイのみ';
}

// Path: settings.launch.effects
class _Translations$settings$launch$effects$ja extends Translations$settings$launch$effects$en {
  _Translations$settings$launch$effects$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get windowAndMenuBar => 'フリートのウインドウを開き、メニューバーに ○ を残します。';
  @override
  String get windowAndMenuBarMachine => 'フリートのウインドウを開き、システムトレイに ○ を残します。';
  @override
  String get windowOnly => '通常のアプリです。メニューバー項目はなく、ウインドウを閉じると kinhin が終了します。';
  @override
  String get windowOnlyMachine => '通常のアプリです。システムトレイのアイコンはなく、ウインドウを閉じると kinhin が終了します。';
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
  String notAddedMachine({required Object reason}) => 'kinhin をログイン時に開くように設定できませんでした: ${reason}';
  @override
  String notRemoved({required Object reason}) => 'kinhin をログイン項目から削除できませんでした: ${reason}';
  @override
  String notRemovedMachine({required Object reason}) => 'kinhin は引き続きログイン時に開きます: ${reason}';
}

// Path: settings.reset.sandboxToo
class _Translations$settings$reset$sandboxToo$ja extends Translations$settings$reset$sandboxToo$en {
  _Translations$settings$reset$sandboxToo$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'サンドボックス用ユーザも削除しますか?';
  @override
  String get message => '「すべて」を選ぶと、kinhin のサンドボックス用ユーザ (_kinhinsb*) とそのホームディレクトリも削除されます。この操作は取り消せません。';
  @override
  String get confirm => '削除する';
}

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ja extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get config => '設定と認証情報';
  @override
  String get daemon => 'デーモン';
  @override
  String get sandbox => 'サンドボックス用ユーザ';
  @override
  String get all => 'すべて';
}

// Path: settings.reset.summaries
class _Translations$settings$reset$summaries$ja extends Translations$settings$reset$summaries$en {
  _Translations$settings$reset$summaries$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get config => '設定ファイル、保存されているすべてのトークン、ログ、ローカルの状態を削除します。VM、イメージ、ツールチェーンのキャッシュ、デーモンは残ります。';
  @override
  String get configMachine => '設定ファイル、保存されているすべてのトークン、ログ、ローカルの状態を削除します。コンテナ、イメージ、ツールチェーンのキャッシュ、デーモンは残ります。';
  @override
  String get daemon => 'フリートを停止し、バックグラウンドデーモンを削除します。それ以外はすべて残ります。`kinhin daemon install` で再インストールできます。';
  @override
  String get sandbox =>
      'kinhin のサンドボックス用ユーザ (_kinhinsb*) と、/private/var/kinhin-sandbox にあるそのホームディレクトリを削除します。それ以外はすべて残ります。`kinhin sandbox setup` で再作成できます。';
  @override
  String get allMac => '初期状態へのリセット: 設定、トークン、ログ、状態、デーモン、すべての VM とイメージ、ツールチェーンのキャッシュ、kinhin のサンドボックス用ユーザを削除します。';
  @override
  String get all => '初期状態へのリセット: 設定、トークン、ログ、状態、デーモン、ツールチェーンのキャッシュを削除します。';
}

// Path: setup.steps.machine
class _Translations$setup$steps$machine$ja extends Translations$setup$steps$machine$en {
  _Translations$setup$steps$machine$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'この Mac を準備';
  @override
  String get computer => 'このマシンを準備';
}

// Path: setup.subtitles.connect
class _Translations$setup$subtitles$connect$ja extends Translations$setup$subtitles$connect$en {
  _Translations$setup$subtitles$connect$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'kinhin で処理するフォージをすべて選び、トークンを貼り付けてください。トークンはキーチェーンに保存されます。';
  @override
  String get computer => 'kinhin で処理するフォージをすべて選び、トークンを貼り付けてください。トークンはこのマシンの認証情報ストアに保存されます。';
}

// Path: setup.linux.subtitle
class _Translations$setup$linux$subtitle$ja extends Translations$setup$linux$subtitle$en {
  _Translations$setup$linux$subtitle$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Linux ワークフローを実行するには、いずれかをオンにします。tart がなければ、これだけで十分です。';
  @override
  String get computer => 'Linux ワークフローを実行するにはオンにします。';
}

// Path: setup.linux.switchedOn
class _Translations$setup$linux$switchedOn$ja extends Translations$setup$linux$switchedOn$en {
  _Translations$setup$linux$switchedOn$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String mac({required Object runtime}) => 'tart がインストールされていないため、Linux ジョブには ${runtime} が有効になっています。いつでも下で変更できます。';
  @override
  String computer({required Object runtime}) => '${runtime} がインストールされているため、Linux ジョブ用にオンになっています。いつでも変更できます。';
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
  String get serving => '処理対象';
  @override
  String get runsOn => '実行先';
  @override
  String get image => 'イメージ';
  @override
  String get capacity => 'キャパシティ';
  @override
  String get needed => 'まだ必要なもの';
}

// Path: setup.tune.single
class _Translations$setup$tune$single$ja extends Translations$setup$tune$single$en {
  _Translations$setup$tune$single$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac =>
      '有効なランタイムが 1 つだけのため、分割するものがありません。この Mac のキャパシティを分けるには、前のステップで別のランタイム (Docker、Apple コンテナ、tart) を有効にしてください。';
  @override
  String get computer => '有効なランタイムが 1 つだけなので、分割するものはありません。';
}

// Path: setup.tune.honorNote
class _Translations$setup$tune$honorNote$ja extends Translations$setup$tune$honorNote$en {
  _Translations$setup$tune$honorNote$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'デフォルトはオフ: この Mac にインストールする内容はリポジトリのファイルで指定します。';
  @override
  String get computer => 'デフォルトはオフ: このマシンにインストールする内容はリポジトリのファイルで指定します。';
}

// Path: tasks.gallery.dependencyAudit
class _Translations$tasks$gallery$dependencyAudit$ja extends Translations$tasks$gallery$dependencyAudit$en {
  _Translations$tasks$gallery$dependencyAudit$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '夜間の依存関係監査';
  @override
  String get purpose =>
      'リポジトリをクローンして npm audit を実行し、audit.json をアーティファクトとして保存します。指定したレベル以上の脆弱性情報が見つかると実行は失敗し、アラートが発生します。';
}

// Path: tasks.gallery.staleBranches
class _Translations$tasks$gallery$staleBranches$ja extends Translations$tasks$gallery$staleBranches$en {
  _Translations$tasks$gallery$staleBranches$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '古いブランチ';
  @override
  String get purpose => '指定した日数のあいだコミットのないブランチを stale-branches.txt に一覧にします。報告のみで、何も削除しません。';
}

// Path: tasks.gallery.outdatedDependencies
class _Translations$tasks$gallery$outdatedDependencies$ja extends Translations$tasks$gallery$outdatedDependencies$en {
  _Translations$tasks$gallery$outdatedDependencies$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '古い依存関係';
  @override
  String get purpose => 'リポジトリの npm 依存関係をインストールし、古いものを outdated.json として保存します。古いパッケージがあっても失敗せず、チェック自体が動作しない場合にのみ失敗します。';
}

// Path: tasks.gallery.endpointUptime
class _Translations$tasks$gallery$endpointUptime$ja extends Translations$tasks$gallery$endpointUptime$en {
  _Translations$tasks$gallery$endpointUptime$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'エンドポイントの稼働確認';
  @override
  String get purpose => '15 分ごとに URL にリクエストを送り、ステータスが期待と異なる場合やタイムアウトした場合は失敗し、アラートが発生します。';
}

// Path: tasks.gallery.certificateExpiry
class _Translations$tasks$gallery$certificateExpiry$ja extends Translations$tasks$gallery$certificateExpiry$en {
  _Translations$tasks$gallery$certificateExpiry$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => '証明書の有効期限';
  @override
  String get purpose => 'ホストの TLS 証明書の期限が切れる前に警告します。';
}

// Path: tasks.gallery.apiReport
class _Translations$tasks$gallery$apiReport$ja extends Translations$tasks$gallery$apiReport$en {
  _Translations$tasks$gallery$apiReport$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'API レポート';
  @override
  String get purpose => 'キーチェーンに保存したトークンを使って、API からレポートを取得します。';
  @override
  String get purposeOther => 'デーモンが保管するトークンを使って、API からレポートを取得します。';
}

// Path: tasks.gallery.repositoryMirror
class _Translations$tasks$gallery$repositoryMirror$ja extends Translations$tasks$gallery$repositoryMirror$en {
  _Translations$tasks$gallery$repositoryMirror$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'リポジトリのミラー';
  @override
  String get purpose => 'リポジトリの git バンドルを毎週作成し、アーティファクトとしてコピーします。';
}

// Path: tasks.gallery.aiReview
class _Translations$tasks$gallery$aiReview$ja extends Translations$tasks$gallery$aiReview$en {
  _Translations$tasks$gallery$aiReview$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get name => 'AI レビュー';
  @override
  String get purpose =>
      'リポジトリから ai-review プログラムをビルドし、別のリポジトリの最新コミットについてローカルの Ollama モデルに判定を求め (decision.json)、文章によるレビュー (review.md) を書き出します。手動で実行してください。';
}

// Path: tasks.gallery.fields
class _Translations$tasks$gallery$fields$ja extends Translations$tasks$gallery$fields$en {
  _Translations$tasks$gallery$fields$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'リポジトリ (HTTPS)';
  @override
  String get level => '失敗とするレベル';
  @override
  String get staleDays => '古いとみなす日数';
  @override
  String get url => 'URL (HTTPS)';
  @override
  String get status => '期待するステータス';
  @override
  String get host => 'ホスト';
  @override
  String get warnDays => '警告を始める残り日数';
  @override
  String get reportUrl => 'レポートの URL (HTTPS)';
  @override
  String get tokenItem => 'トークンのキーチェーン項目';
  @override
  String get tokenItemOther => 'トークンのシークレット名';
  @override
  String get program => 'プログラムのリポジトリ (HTTPS)';
  @override
  String get programRef => 'プログラムのブランチまたはタグ';
  @override
  String get ollama => 'Ollama のアドレス (ループバック)';
  @override
  String get decisionModel => '判定用モデル';
  @override
  String get reviewModel => 'レビュー用モデル';
}

// Path: tasks.gallery.levels
class _Translations$tasks$gallery$levels$ja extends Translations$tasks$gallery$levels$en {
  _Translations$tasks$gallery$levels$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get moderate => '中';
  @override
  String get high => '高';
  @override
  String get critical => '重大';
}

// Path: tasks.gallery.problems
class _Translations$tasks$gallery$problems$ja extends Translations$tasks$gallery$problems$en {
  _Translations$tasks$gallery$problems$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get repository => 'https:// で始まるリポジトリの URL を入力してください (例: https://github.com/acme/web.git)。';
  @override
  String get url => '空白やシェル構文を含まない https:// の URL を入力してください。';
  @override
  String days({required Object max}) => '日数を 1〜${max} の整数で入力してください。';
  @override
  String get status => 'HTTP ステータスコードを入力してください (例: 200)。';
  @override
  String get host => 'ホスト名を入力してください (例: example.com)。';
  @override
  String get item => '英字、数字、. _ + : - だけを使用してください。';
  @override
  String get ref => '空白を含まず、ハイフンで始まらない名前を入力してください。';
  @override
  String get ollama => '127.0.0.1 または localhost とポートを入力してください (例: 127.0.0.1:11434)。';
  @override
  String get model => '英字、数字、. _ + : - だけを使用してください。';
}

// Path: tasks.schedule.days
class _Translations$tasks$schedule$days$ja extends Translations$tasks$schedule$days$en {
  _Translations$tasks$schedule$days$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String sunday({required Object time}) => '毎週日曜日 ${time}';
  @override
  String monday({required Object time}) => '毎週月曜日 ${time}';
  @override
  String tuesday({required Object time}) => '毎週火曜日 ${time}';
  @override
  String wednesday({required Object time}) => '毎週水曜日 ${time}';
  @override
  String thursday({required Object time}) => '毎週木曜日 ${time}';
  @override
  String friday({required Object time}) => '毎週金曜日 ${time}';
  @override
  String saturday({required Object time}) => '毎週土曜日 ${time}';
}

// Path: tasks.check.close
class _Translations$tasks$check$close$ja extends Translations$tasks$check$close$en {
  _Translations$tasks$check$close$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'チェックを停止しますか？';
  @override
  String get message => 'フォームを閉じるとチェックは停止します。チェックは実際の実行なので、これまでに行われたことは元に戻りません。';
  @override
  String get confirm => '停止して閉じる';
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
  @override
  String both({required Object tools, required Object run}) => '${tools} · ${run}';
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
  String get file => 'ファイルを選択…';
  @override
  String get folder => 'フォルダを選択…';
  @override
  String get needsNewer => 'ファイルやフォルダの読み取りにはより新しいデーモンが必要です。タスクの内容をご自身で入力してください。';
  @override
  String get help =>
      'kinhin はフォルダーのマニフェスト、またはスクリプトの shebang とコマンドを読み取り、タスクを埋めます。ランナーの VM はこの Mac のフォルダーを見えないため、スクリプトはタスクにコピーされます。';
  @override
  String get helpOther =>
      'kinhin はフォルダのマニフェスト、またはスクリプトの shebang とコマンドを読み取り、タスクに入力します。ランナーからはこのマシンのフォルダが見えないため、スクリプトはタスクにコピーされます。';
  @override
  String get reading => 'ソースを読み取り中…';
  @override
  String get language => '言語';
  @override
  String get detected => '検出済み';
  @override
  String called({required Object command}) => 'スクリプトが ${command} を呼び出します';
  @override
  String origin({required Object spec, required Object source}) => '${spec} · ${source}';
  @override
  String get noTools => 'ツールは検出されませんでした。下のコマンドは出発点です。';
  @override
  String replaced({required Object fields}) => '設定していた内容がソースの内容に置き換わりました: ${fields}。';
  @override
  String get putBack => '元の内容に戻す';
  @override
  late final _Translations$tasks$form$source$warnings$ja warnings = _Translations$tasks$form$source$warnings$ja._(
    _root,
  );
}

// Path: tasks.form.problems
class _Translations$tasks$form$problems$ja extends Translations$tasks$form$problems$en {
  _Translations$tasks$form$problems$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get noName => '名前を入力してください。';
  @override
  String get noCommand => 'コマンドまたはスクリプトを入力してください。';
  @override
  String get noInterval => '数値と単位を入力してください (例: 30m、6h)。';
  @override
  String get envWithoutName => '各環境変数に名前が必要です。';
  @override
  String get secretWithoutName => '各シークレットに名前が必要です。';
  @override
  String get noConsent => 'このタスクが分離されていないことを確認してください。';
  @override
  String get changed => 'フォームを開いている間に、config.yaml でこのタスクが変更されました。もう一度保存するとここの内容で置き換わり、キャンセルすると変更後のタスクが残ります。';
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
  @override
  String get noteMachine => 'デフォルトはオフ: このマシンにインストールする内容はリポジトリのファイルで指定します。';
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

// Path: tools.video.showWhenDone
class _Translations$tools$video$showWhenDone$ja extends Translations$tools$video$showWhenDone$en {
  _Translations$tools$video$showWhenDone$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => '完了したら Finder で表示';
  @override
  String get other => '完了したらフォルダを開く';
}

// Path: tools.video.show
class _Translations$tools$video$show$ja extends Translations$tools$video$show$en {
  _Translations$tools$video$show$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get mac => 'Finder で表示';
  @override
  String get other => 'フォルダを開く';
}

// Path: tasks.form.source.warnings
class _Translations$tasks$form$source$warnings$ja extends Translations$tasks$form$source$warnings$en {
  _Translations$tasks$form$source$warnings$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get noCommand => 'フォルダにビルドまたはテストのコマンドが見つかりませんでした。タスクを追加する前にコマンドを編集してください。';
  @override
  String unknownTools({required Object names}) => 'カタログにないため、どのタスクもインストールできません: ${names}';
  @override
  String get noRemote =>
      'ランナーの VM からはこの Mac のフォルダが見えないため、このタスクは分離なしでここで実行されます。ランナーの VM で実行するには、フォルダに git リモートを設定してください。';
  @override
  String get noRemoteOther =>
      'Docker コンテナからはこのマシンのフォルダが見えないため、このタスクは分離なしでここで実行されます。Docker コンテナで実行するには、フォルダに git リモートを設定してください。';
  @override
  String get nothingDetected => 'ファイルに言語もツールも検出されませんでした。タスクを追加する前にコマンドを編集してください。';
  @override
  String notAShellScript({required Object language}) =>
      'このファイルは ${language} ですが、タスクはシェルが読み取ります。${language} のプログラムを呼び出すようにコマンドを編集してください。';
  @override
  String get configUnreadable => 'kinhin は config.yaml を読み取れなかったため、イメージに何が含まれているかわかりません。チェックで不足しているツールを確認できます。';
  @override
  String environmentVariables({required Object names}) =>
      'コマンドが環境変数を参照しています (${names})。ランナーの VM はこの Mac の環境を引き継ぎません。機密でない値は env: に、シークレットは secrets: に入れてください。シークレットは \$KINHIN_SECRETS_DIR/NAME、または env: true の場合は \$NAME として読み取れます。';
  @override
  String environmentVariablesOther({required Object names}) =>
      'コマンドが環境変数を参照しています (${names})。Docker コンテナはこのマシンの環境を引き継ぎません。機密でない値は env: に、シークレットは secrets: に入れてください。シークレットは \$KINHIN_SECRETS_DIR/NAME、または env: true の場合は \$NAME として読み取れます。';
  @override
  String xcodeImage({required Object image}) => '完全な Xcode が必要です。${image} など、Xcode を含むベースからイメージを準備してください。';
  @override
  String xcodeBaseImage({required Object image}) =>
      '完全な Xcode が必要ですが、ツールチェーンとしてはインストールできません。base_image: (または `image prepare --source`) に、${image} など Xcode を含むイメージを設定してください';
  @override
  String xcodeBaseImageVersion({required Object version, required Object image}) =>
      '完全な Xcode が必要ですが (Xcode ${version} に固定)、ツールチェーンとしてはインストールできません。base_image: (または `image prepare --source`) に、${image} など Xcode を含むイメージを設定してください';
  @override
  String get xcodeNeedsMac => 'Mac でしか動作しない Xcode が必要なため、このタスクはこのマシンでは動作しません。';
  @override
  String get hiddenCredential => 'スクリプトに認証情報と思われるものがあり、ここでは非表示になっています。タスクのシークレットとして保存し、コマンドには代わりにその名前を入れてください。';
}
