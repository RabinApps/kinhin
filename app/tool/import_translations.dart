// Fills the slang files from the SwiftUI app's string catalog, so its finished translations carry over.
//
//   dart run tool/import_translations.dart      from app/, after adding strings to lib/i18n/en/; then `dart run slang`
//
// A string is found by its English text, whatever its placeholders are called. A translation that is already in a slang
// file stays, and what the catalog lacks stays missing (it shows in English).
import 'dart:convert';
import 'dart:io';

/// A decoded JSON object.
typedef Json = Map<String, Object?>;

/// A placeholder of the catalog: `%@`, `%lld`, `%2$lld`, or `%arg` inside a plural.
final _catalogHole = RegExp(r'%(?:(\d+)\$)?(?:@|lld|arg)');
final _slangHole = RegExp(r'\{(\w+)\}');
final _substitution = RegExp(r'%#@(\w+)@');

/// The translations of the English slang strings [english] into [locale], from the Xcode string catalog [catalog].
/// What [existing] already has is kept.
Json importTranslations({
  required Json english,
  required Json catalog,
  required String locale,
  Json existing = const {},
}) {
  final entries = {
    for (final MapEntry(:key, :value) in (catalog['strings']! as Json).entries)
      _shape(key, _catalogHole): value! as Json,
  };
  Json walk(Json node, Json kept) {
    final result = <String, Object?>{};
    for (final MapEntry(:key, :value) in node.entries) {
      final old = kept[key];
      final Object? translated = switch (value) {
        _ when old is String => old,
        {'other': final String other} => old ?? _plural(other, entries, locale),
        final Json child => walk(child, old as Json? ?? const {}),
        final String text => _single(text, entries, locale),
        _ => throw FormatException('$key: expected text or a group'),
      };
      if (translated != null && !(translated is Json && translated.isEmpty)) result[key] = translated;
    }
    return result;
  }

  return walk(english, existing);
}

String _shape(String text, RegExp hole) => text.replaceAll(hole, '\u0000');

List<String> _names(String english) => [for (final match in _slangHole.allMatches(english)) match[1]!];

Json? _translation(String english, Map<String, Json> entries, String locale) {
  final entry = entries[_shape(english, _slangHole)];
  return (entry?['localizations'] as Json?)?[locale] as Json?;
}

String? _single(String english, Map<String, Json> entries, String locale) {
  final value = _value(_translation(english, entries, locale));
  return value == null ? null : _named(value, _names(english));
}

Json? _plural(String english, Map<String, Json> entries, String locale) {
  final translation = _translation(english, entries, locale);
  final names = _names(english);
  // Either the whole string has plural forms, or a part of it does (`%#@part@`).
  final whole = _forms(translation);
  if (whole != null) return {for (final MapEntry(:key, :value) in whole.entries) key: _named(value, names)};
  final frame = _value(translation);
  final part = frame == null ? null : _substitution.firstMatch(frame);
  if (part == null) return null;
  final forms = _forms((translation!['substitutions']! as Json)[part[1]]! as Json)!;
  return {for (final MapEntry(:key, :value) in forms.entries) key: _named(frame!.replaceAll(part[0]!, value), names)};
}

String? _value(Json? node) => (node?['stringUnit'] as Json?)?['value'] as String?;

Map<String, String>? _forms(Json? node) {
  final forms = (node?['variations'] as Json?)?['plural'] as Json?;
  return forms?.map((form, unit) => MapEntry(form, _value(unit! as Json)!));
}

/// Gives the catalog's placeholders the names slang uses: by number where there is one, else in order.
String _named(String text, List<String> names) {
  var next = 0;
  return text.replaceAllMapped(_catalogHole, (match) {
    final index = match[1] == null ? next++ : int.parse(match[1]!) - 1;
    return '{${names[index]}}';
  });
}

Future<void> main() async {
  Json read(File file) => file.existsSync() ? jsonDecode(file.readAsStringSync()) as Json : const {};
  final catalog = read(File('../Sources/kinhin-app/Resources/Localizable.xcstrings'));
  final areas = [for (final file in Directory('lib/i18n/en').listSync().whereType<File>()) file];
  for (final locale in const ['ar', 'de', 'es', 'fr', 'he', 'it', 'ja']) {
    for (final area in areas) {
      final file = File('lib/i18n/$locale/${area.uri.pathSegments.last}');
      final result = importTranslations(english: read(area), catalog: catalog, locale: locale, existing: read(file));
      file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(result)}\n');
    }
    stdout.writeln('$locale: ${areas.length} files');
  }
}
