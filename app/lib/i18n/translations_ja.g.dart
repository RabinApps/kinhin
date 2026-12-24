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
