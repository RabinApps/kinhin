import 'package:flutter_test/flutter_test.dart';

import '../../tool/translations_to_review.dart';

void main() {
  test('names every text by its full key, and each plural form', () {
    expect(
      textsOf({
        'title': 'Tasks',
        'days': {'one': '{n} day', 'other': '{n} days'},
      }, 'tasks.'),
      {'tasks.title': 'Tasks', 'tasks.days.one': '{n} day', 'tasks.days.other': '{n} days'},
    );
  });

  test('lists what the catalog lacks or has otherwise, until it is reviewed', () {
    Map<String, String> left(List<String> reviewed) => toReview(
      translated: {'a.same': 'Gleich', 'a.other': 'Neu', 'b.x': 'X', 'bb.x': 'Y'},
      catalog: {'a.same': 'Gleich', 'a.other': 'Alt'},
      reviewed: reviewed,
    );
    expect(left([]).keys, ['a.other', 'b.x', 'bb.x']);
    expect(left(['a.other', 'b']).keys, ['bb.x']);
  });

  test('writes a table with the English text beside each', () {
    expect(
      table({'a.many': 'viele\n|', 'a.title': 'Titel'}, {'a.other': 'lots', 'a.title': 'Title'}),
      '| Key | English | Translation |\n'
      '| --- | --- | --- |\n'
      '| `a.many` | lots | viele<br>\\| |\n'
      '| `a.title` | Title | Titel |',
    );
  });

  test('what is marked as reviewed exists', () {
    final reviewed = readReviewed();
    expect(locales, containsAll(reviewed.keys));
    for (final MapEntry(key: locale, value: keys) in reviewed.entries) {
      final texts = readTexts(locale).keys;
      expect([
        for (final key in keys)
          if (!texts.any((text) => text == key || text.startsWith('$key.'))) '$locale: $key',
      ], isEmpty);
    }
  });

  test('a language has texts left to review, none of them from the catalog', () {
    expect(readToReview('de'), contains('tasks.form.noneWarningOther'));
    expect(readToReview('de'), isNot(contains('tasks.form.consent')));
  });
}
