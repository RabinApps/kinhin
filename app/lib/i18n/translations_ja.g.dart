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
  late final _Translations$isolation$ja isolation = _Translations$isolation$ja._(_root);
  @override
  late final _Translations$toolchains$ja toolchains = _Translations$toolchains$ja._(_root);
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
  String get copied => 'コピーしました';
  @override
  String copyNamed({required Object name}) => '${name} をコピー';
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
