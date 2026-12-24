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
final _catalogHole = RegExp(r'%(?:(\d+)\$)?(@|lld|arg)');
final _slangHole = RegExp(r'\{(\w+)\}');
final _substitution = RegExp(r'%#@(\w+)@');

/// What makes a group the plural forms of one text. A group with other keys beside `other` holds texts of their own.
const _pluralForms = {'zero', 'one', 'two', 'few', 'many', 'other'};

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
      _shape(key, _catalogHole): (key: key, value: value! as Json),
  };
  Json walk(Json node, Json kept) {
    final result = <String, Object?>{};
    for (final MapEntry(:key, :value) in node.entries) {
      final old = kept[key];
      final Object? translated = switch (value) {
        _ when old is String => old,
        {'other': final String other} when value.keys.every(_pluralForms.contains) =>
          old ?? _plural(other, entries, locale),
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

/// An entry of the catalog with its key, the English text.
typedef _Entry = ({String key, Json value});

/// A placeholder of an English text: the name that slang uses, and the catalog's kind (`@` or `lld`).
typedef _Hole = ({String name, String kind});

String _shape(String text, RegExp hole) => text.replaceAll(hole, '\u0000');

/// The translation of [english], and the placeholders of the English text in order.
(Json?, List<_Hole>) _translation(String english, Map<String, _Entry> entries, String locale) {
  final entry = entries[_shape(english, _slangHole)];
  if (entry == null) return (null, const []);
  final kinds = [for (final match in _catalogHole.allMatches(entry.key)) match[2]!];
  final names = [for (final match in _slangHole.allMatches(english)) match[1]!];
  return (
    (entry.value['localizations'] as Json?)?[locale] as Json?,
    [for (final (index, name) in names.indexed) (name: name, kind: kinds[index])],
  );
}

String? _single(String english, Map<String, _Entry> entries, String locale) {
  final (translation, holes) = _translation(english, entries, locale);
  final value = _value(translation);
  return value == null ? null : _named(value, holes);
}

Json? _plural(String english, Map<String, _Entry> entries, String locale) {
  final (translation, holes) = _translation(english, entries, locale);
  // Either the whole string has plural forms, or a part of it does (`%#@part@`).
  final whole = _forms(translation);
  if (whole != null) return {for (final MapEntry(:key, :value) in whole.entries) key: _named(value, holes)};
  final frame = _value(translation);
  final part = frame == null ? null : _substitution.firstMatch(frame);
  if (part == null) return null;
  final forms = _forms((translation!['substitutions']! as Json)[part[1]]! as Json)!;
  return {for (final MapEntry(:key, :value) in forms.entries) key: _named(frame!.replaceAll(part[0]!, value), holes)};
}

String? _value(Json? node) => (node?['stringUnit'] as Json?)?['value'] as String?;

Map<String, String>? _forms(Json? node) {
  final forms = (node?['variations'] as Json?)?['plural'] as Json?;
  return forms?.map((form, unit) => MapEntry(form, _value(unit! as Json)!));
}

/// Gives the catalog's placeholders the names slang uses: by number where there is one, else the first one left of the
/// same kind, so a translation may change the order of a text and a number.
String _named(String text, List<_Hole> holes) {
  final left = [...holes];
  return text.replaceAllMapped(_catalogHole, (match) {
    if (match[1] case final number?) return '{${holes[int.parse(number) - 1].name}}';
    final kind = match[2] == 'arg' ? 'lld' : match[2];
    return '{${left.removeAt(left.indexWhere((hole) => hole.kind == kind)).name}}';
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
