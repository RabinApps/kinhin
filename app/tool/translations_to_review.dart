// Prints the translations that a native speaker still has to check: those that no string catalog of the SwiftUI app has,
// because a machine made them for this app.
//
//   dart run tool/translations_to_review.dart de      from app/; without a language, a count for each
//
// Who has checked some adds their keys to translations-reviewed.json, as {"de": ["tasks.form.consent", "tray"]}. The name
// of a group stands for all its texts.
import 'dart:convert';
import 'dart:io';

import 'import_translations.dart';

/// The languages of the app beside English.
const locales = ['ar', 'de', 'es', 'fr', 'he', 'it', 'ja'];

/// The texts of [group] by their full key, such as `form.consent`. Each plural form is a text of its own.
Map<String, String> textsOf(Json group, [String prefix = '']) => {
  for (final MapEntry(:key, :value) in group.entries)
    if (value is Json) ...textsOf(value, '$prefix$key.') else '$prefix$key': value! as String,
};

/// Every text of [locale] by its full key, which starts with the name of its area.
Map<String, String> readTexts(String locale) => {
  for (final area in _areas('en')) ...textsOf(_read(File('lib/i18n/$locale/$area.i18n.json')), '$area.'),
};

/// The texts of [translated] that [catalog] does not have like that, and that no key or group in [reviewed] covers.
Map<String, String> toReview({
  required Map<String, String> translated,
  required Map<String, String> catalog,
  required Iterable<String> reviewed,
}) => {
  for (final MapEntry(:key, :value) in translated.entries)
    if (catalog[key] != value && !reviewed.any((done) => key == done || key.startsWith('$done.'))) key: value,
};

/// What is left to review in [locale], from the files of the app.
Map<String, String> readToReview(String locale) {
  final catalog = _read(File('../Sources/kinhin-app/Resources/Localizable.xcstrings'));
  return toReview(
    translated: readTexts(locale),
    catalog: {
      for (final area in _areas('en'))
        ...textsOf(
          importTranslations(english: _read(File('lib/i18n/en/$area.i18n.json')), catalog: catalog, locale: locale),
          '$area.',
        ),
    },
    reviewed: readReviewed()[locale] ?? const [],
  );
}

/// The keys and groups that native speakers have checked, by language.
Map<String, List<String>> readReviewed() => {
  for (final MapEntry(:key, :value) in _read(File('translations-reviewed.json')).entries)
    key: (value! as List).cast<String>(),
};

/// A Markdown table of [texts] beside the English ones.
String table(Map<String, String> texts, Map<String, String> english) {
  String cell(String text) => text.replaceAll('|', r'\|').replaceAll('\n', '<br>');
  // A plural form that English lacks is a translation of its `other`.
  String source(String key) => english[key] ?? english[key.replaceFirst(RegExp(r'\w+$'), 'other')]!;
  return [
    '| Key | English | Translation |',
    '| --- | --- | --- |',
    for (final MapEntry(:key, :value) in texts.entries) '| `$key` | ${cell(source(key))} | ${cell(value)} |',
  ].join('\n');
}

List<String> _areas(String locale) =>
    [for (final file in Directory('lib/i18n/$locale').listSync()) file.uri.pathSegments.last.split('.').first]..sort();

Json _read(File file) => jsonDecode(file.readAsStringSync()) as Json;

void main(List<String> arguments) {
  if (arguments.isEmpty) {
    for (final locale in locales) {
      stdout.writeln('$locale: ${readToReview(locale).length} of ${readTexts(locale).length}');
    }
  } else {
    stdout.writeln(table(readToReview(arguments.first), readTexts('en')));
  }
}
