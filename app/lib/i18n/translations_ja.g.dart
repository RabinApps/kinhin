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
  late final _Translations$tasks$ja tasks = _Translations$tasks$ja._(_root);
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
  late final _Translations$tasks$tiles$ja tiles = _Translations$tasks$tiles$ja._(_root);
  @override
  late final _Translations$tasks$list$ja list = _Translations$tasks$list$ja._(_root);
  @override
  String get back => '‹ すべてのタスク';
  @override
  String get runNow => '今すぐ実行';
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
