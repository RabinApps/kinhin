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
  late final _Translations$accounts$ja accounts = _Translations$accounts$ja._(_root);
  @override
  late final _Translations$fleet$ja fleet = _Translations$fleet$ja._(_root);
  @override
  late final _Translations$setup$ja setup = _Translations$setup$ja._(_root);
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
  String get pastePersonal => 'パーソナルアクセストークンを貼り付け';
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
