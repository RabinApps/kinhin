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
  late final _Translations$pipeline$ja pipeline = _Translations$pipeline$ja._(_root);
  @override
  late final _Translations$tools$ja tools = _Translations$tools$ja._(_root);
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
  @override
  String get daemonBadge => 'バックグラウンドデーモン';
  @override
  late final _Translations$fleet$eta$ja eta = _Translations$fleet$eta$ja._(_root);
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
  @override
  String daemonDiffers({required Object daemon, required Object app}) =>
      'バックグラウンドデーモンは ${daemon} を実行中ですが、このアプリは ${app} です。';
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
