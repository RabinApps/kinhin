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
  late final _Translations$jobs$ja jobs = _Translations$jobs$ja._(_root);
  @override
  late final _Translations$diagnostics$ja diagnostics = _Translations$diagnostics$ja._(_root);
  @override
  late final _Translations$fleet$ja fleet = _Translations$fleet$ja._(_root);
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

// Path: jobs
class _Translations$jobs$ja extends Translations$jobs$en {
  _Translations$jobs$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get succeeded => '完了しました。';
  @override
  String get cancelled => 'キャンセルしました。';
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
  @override
  late final _Translations$diagnostics$workflow$ja workflow = _Translations$diagnostics$workflow$ja._(_root);
  @override
  late final _Translations$diagnostics$video$ja video = _Translations$diagnostics$video$ja._(_root);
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

// Path: diagnostics.workflow
class _Translations$diagnostics$workflow$ja extends Translations$diagnostics$workflow$en {
  _Translations$diagnostics$workflow$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get job => 'ジョブ';
  @override
  String get allJobs => 'すべてのジョブ';
  @override
  String get run => 'ワークフローを実行';
  @override
  String get runAgain => 'もう一度実行';
  @override
  String get done => '完了';
}

// Path: diagnostics.video
class _Translations$diagnostics$video$ja extends Translations$diagnostics$video$en {
  _Translations$diagnostics$video$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get chooseRepository => 'リポジトリを選択…';
  @override
  String get changeRepository => 'リポジトリを変更…';
  @override
  String get pick => 'ビデオを保持する .kinhin/videos/ フォルダがあるリポジトリを選択します。';
  @override
  String get videos => 'ビデオ';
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
  String get showMac => 'Finder で表示';
  @override
  String get searchMusic => '無料の音楽を検索 (CC0 とパブリックドメイン)';
  @override
  String get search => '検索';
  @override
  String get add => 'ビデオに追加';
  @override
  String added({required Object title, required Object video}) => '「${title}」を ${video} に追加しました。';
  @override
  String saved({required Object title, required Object snippet}) => '「${title}」を保存しました。次をビデオの設定に追加してください:\n${snippet}';
  @override
  String get licenses => 'ライセンスは提供元の表記に従います。トラックの利用方法はご自身の責任となります。';
  @override
  String get hint => 'ビルドはコンテナ (Apple コンテナまたは Docker) 内で実行されます。初回ビルドではビデオ用イメージをダウンロードします。';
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
}

// Path: fleet.notes
class _Translations$fleet$notes$ja extends Translations$fleet$notes$en {
  _Translations$fleet$notes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get checking => 'フリートを確認中…';
  @override
  String unreachable({required Object reason}) => 'フリートが応答しません — ${reason}';
  @override
  String get autoResume => '自動再開はオンです — キューが空になると、フリートは自動的に解放されます。';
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
}
