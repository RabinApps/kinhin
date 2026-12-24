// The 100% line coverage gate for lib/, used by scripts/app-check.sh.
//
//   dart run tool/coverage.dart prepare     writes test/every_file_test.dart, so a file no test loads counts as uncovered
//   dart run tool/coverage.dart check       reads coverage/lcov.info and lists each line that never ran
import 'dart:convert';
import 'dart:io';

/// A test that loads every file in [files], which are paths under `lib/`.
String everyFileTest(Iterable<String> files) => [
  '// Written by tool/coverage.dart. Not checked in.',
  '// ignore_for_file: unused_import',
  "import 'package:flutter_test/flutter_test.dart';",
  for (final (index, file) in files.indexed)
    "import 'package:kinhin_app/${file.substring('lib/'.length)}' as file$index;",
  '',
  "void main() => test('loads every file', () {});",
  '',
].join('\n');

/// What stands between this run and full coverage: lines of [lcov] that never ran, and [sources] (path to content) that
/// switch coverage off for themselves. Empty when all is well.
///
/// A constructor that is only used as a constant runs in the compiler, and the report names it on some runs and not on
/// others, so a line that starts a `const` constructor does not count.
List<String> coverageProblems({required String lcov, required Map<String, String> sources}) {
  final problems = <String>[];
  String? file;
  var lines = 0;
  for (final line in const LineSplitter().convert(lcov)) {
    if (line.startsWith('SF:')) file = line.substring(3).replaceAll(r'\', '/');
    if (!line.startsWith('DA:') || !sources.containsKey(file)) continue;
    lines++;
    final [number, count, ...] = line.substring(3).split(',');
    final ran = count != '0' || _startsConstConstructor(sources[file]!, int.parse(number));
    if (!ran) problems.add('$file:$number never ran');
  }
  if (lines == 0) problems.add('no line of lib/ is in the coverage report');
  for (final MapEntry(:key, :value) in sources.entries) {
    if (value.contains('coverage:ignore')) {
      problems.add('$key switches coverage off; only generated files may, in coverage-exclusions.json');
    }
  }
  return problems;
}

bool _startsConstConstructor(String source, int number) {
  final line = const LineSplitter().convert(source).elementAtOrNull(number - 1);
  return line != null && RegExp(r'^ +const [A-Z_]\w*(\.\w+)?\(').hasMatch(line);
}

/// The files of [all] that no pattern in [exclusions] matches. A `*` stands for any part of a name.
List<String> countedFiles(Iterable<String> all, Iterable<String> exclusions) {
  final patterns = [
    for (final exclusion in exclusions) RegExp('^${exclusion.split('*').map(RegExp.escape).join('[^/]*')}\$'),
  ];
  return [
    for (final file in all)
      if (!patterns.any((pattern) => pattern.hasMatch(file))) file,
  ]..sort();
}

/// The patterns in [written], the content of coverage-exclusions.json, that count on [system], the name from
/// [Platform.operatingSystem]. Each has its reason as the value, or `{"windows": reason}` for a file that is for macOS
/// and Linux only. Nothing can be left out on those two alone, so every line runs on at least one system.
List<String> exclusionsOn(String system, Map<String, Object?> written) => [
  for (final MapEntry(:key, :value) in written.entries)
    if (switch (value) {
      final String reason when reason.isNotEmpty => true,
      {'windows': final String reason} when value.length == 1 && reason.isNotEmpty => system == 'windows',
      _ => throw FormatException('coverage-exclusions.json: $key needs a reason, or {"windows": reason}'),
    })
      key,
];

void main(List<String> arguments) {
  final written = jsonDecode(File('coverage-exclusions.json').readAsStringSync()) as Map<String, Object?>;
  final files = countedFiles([
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart')) file.path.replaceAll(r'\', '/'),
  ], exclusionsOn(Platform.operatingSystem, written));
  switch (arguments) {
    case ['prepare']:
      File('test/every_file_test.dart').writeAsStringSync(everyFileTest(files));
    case ['check']:
      final problems = coverageProblems(
        lcov: File('coverage/lcov.info').readAsStringSync(),
        sources: {for (final file in files) file: File(file).readAsStringSync()},
      );
      problems.forEach(stderr.writeln);
      if (problems.isNotEmpty) exit(1);
      stdout.writeln('every line of ${files.length} files ran');
    default:
      stderr.writeln('usage: dart run tool/coverage.dart prepare | check');
      exit(2);
  }
}
