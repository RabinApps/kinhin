import 'package:flutter_test/flutter_test.dart';

import '../../tool/coverage.dart';

void main() {
  const lcov = 'SF:lib/a.dart\nDA:1,3\nDA:2,0\nend_of_record\nSF:lib\\ui\\b.dart\nDA:7,0\nSF:lib/c.g.dart\nDA:1,0\n';

  test('names each line that never ran, on every system, and leaves out what is excluded', () {
    expect(coverageProblems(lcov: lcov, sources: {'lib/a.dart': '', 'lib/ui/b.dart': ''}), [
      'lib/a.dart:2 never ran',
      'lib/ui/b.dart:7 never ran',
    ]);
  });

  test('a constant constructor runs in the compiler, but another line does not', () {
    const source =
        'final class A {\n  const A();\n  const A.named({required this.b});\n  A.other() : b = const B();\n}\n';
    expect(coverageProblems(lcov: 'SF:lib/a.dart\nDA:2,0\nDA:3,0\nDA:4,0\n', sources: {'lib/a.dart': source}), [
      'lib/a.dart:4 never ran',
    ]);
  });

  test('refuses a file that switches coverage off, and an empty report', () {
    expect(coverageProblems(lcov: '', sources: {'lib/a.dart': '// coverage:ignore-line'}), hasLength(2));
    expect(coverageProblems(lcov: 'SF:lib/a.dart\nDA:1,1\n', sources: {'lib/a.dart': ''}), isEmpty);
  });

  test('a pattern matches names, not folders', () {
    expect(countedFiles(['lib/i18n/b.dart', 'lib/i18n/t_de.g.dart', 'lib/i18n/x/t.g.dart'], ['lib/i18n/t*.g.dart']), [
      'lib/i18n/b.dart',
      'lib/i18n/x/t.g.dart',
    ]);
  });

  test('the generated test loads each file', () {
    expect(everyFileTest(['lib/ui/a.dart']), contains("import 'package:kinhin_app/ui/a.dart' as file0;"));
  });
}
