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
  late final _Translations$fleet$ja fleet = _Translations$fleet$ja._(_root);
  @override
  late final _Translations$runtimesPage$ja runtimesPage = _Translations$runtimesPage$ja._(_root);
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
  String defaultNamed({required Object name}) => 'デフォルトプール ${name}';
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
