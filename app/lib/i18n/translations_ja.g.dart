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
  late final _Translations$settings$ja settings = _Translations$settings$ja._(_root);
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
  String get startFleet => 'ログイン時にフリートを開始';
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

// Path: settings.reset.scopes
class _Translations$settings$reset$scopes$ja extends Translations$settings$reset$scopes$en {
  _Translations$settings$reset$scopes$ja._(TranslationsJa root) : this._root = root, super.internal(root);

  final TranslationsJa _root; // ignore: unused_field

  // Translations
  @override
  String get sandbox => 'サンドボックス用ユーザ';
}
