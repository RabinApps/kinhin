import 'package:flutter_test/flutter_test.dart';

import '../../tool/import_translations.dart';

Json _text(String value) => {
  'stringUnit': {'state': 'translated', 'value': value},
};

void main() {
  Json import(Json english, Json strings, {Json existing = const {}}) =>
      importTranslations(english: english, catalog: {'strings': strings}, locale: 'de', existing: existing);
  Json german(Json translation) => {
    'localizations': {'de': translation},
  };

  test('finds a string by its English text, whatever its placeholders are called', () {
    expect(
      import(
        {
          'a': {'delete': 'Delete {id}?', 'unknown': 'Not in the catalog'},
          'b': {'unknown': 'Neither'},
        },
        {'Delete %@?': german(_text('%@ löschen?')), 'Neither': <String, Object?>{}},
      ),
      {
        'a': {'delete': '{id} löschen?'},
      },
    );
  });

  test('follows the numbers of placeholders that change places', () {
    expect(import({'x': '{done} of {all}'}, {'%lld of %lld': german(_text(r'von %2$lld sind %1$lld fertig'))}), {
      'x': 'von {all} sind {done} fertig',
    });
  });

  test('tells placeholders without a number apart by their kind', () {
    expect(import({'x': '{n} runs since {time}'}, {'%lld runs since %@': german(_text('Seit %@ %lld Läufe'))}), {
      'x': 'Seit {time} {n} Läufe',
    });
  });

  test('takes a group with a text called other for a group', () {
    final group = {'mac': 'Show in Finder', 'other': 'Open Folder'};
    expect(import({'x': group}, {'Open Folder': german(_text('Ordner öffnen'))}), {
      'x': {'other': 'Ordner öffnen'},
    });
  });

  test('turns plural forms into plural forms', () {
    final strings = {
      '%lld instances': german({
        'variations': {
          'plural': {'one': _text('%lld Instanz'), 'other': _text('%lld Instanzen')},
        },
      }),
      '%lld instances · cap %lld': german({
        ..._text(r'%#@count@ · Limit %2$lld'),
        'substitutions': {
          'count': {
            'variations': {
              'plural': {'one': _text('%arg Instanz'), 'other': _text('%arg Instanzen')},
            },
          },
        },
      }),
      '%lld jobs': german(_text('%lld Jobs')),
    };
    Json plural(String text) => {
      'x': {'one': '1', 'other': text},
    };
    expect(import(plural('{n} instances'), strings), {
      'x': {'one': '{n} Instanz', 'other': '{n} Instanzen'},
    });
    expect(import(plural('{n} instances · cap {cap}'), strings), {
      'x': {'one': '{n} Instanz · Limit {cap}', 'other': '{n} Instanzen · Limit {cap}'},
    });
    // A translation without plural forms cannot fill them.
    expect(import(plural('{n} jobs'), strings), isEmpty);
    expect(import(plural('{n} apples'), strings), isEmpty);
  });

  test('keeps what a translator wrote', () {
    final result = import(
      {
        'a': 'Stop',
        'b': {'other': 'x'},
      },
      {'Stop': german(_text('Stoppen'))},
      existing: {
        'a': 'Anhalten',
        'b': {'other': 'y'},
      },
    );
    expect(result, {
      'a': 'Anhalten',
      'b': {'other': 'y'},
    });
  });

  test('refuses a file that holds something else', () {
    expect(() => import({'a': 1}, {}), throwsFormatException);
  });
}
