import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/app_restart.dart';
import 'package:path/path.dart' as p;

import '../support/test_program.dart';

void main() {
  late Directory folder;
  late TestProgram program;
  setUpAll(() => program = TestProgram.build(_source));
  tearDownAll(() => program.delete());
  setUp(() => folder = Directory.systemTemp.createTempSync('kinhin-restart'));
  tearDown(() => deleteFolder(folder));

  test('starts the program that is there now, and tells it whose place it takes', () async {
    // An update replaces the file after the app was started from it.
    final app = p.join(folder.path, 'kinhin app.exe');
    final restart = ProcessAppRestart(app, 42);
    File(program.path).copySync(app);
    await restart.startNext();
    final said = File('$app.txt');
    for (var tries = 0; tries < 100 && (!said.existsSync() || said.lengthSync() == 0); tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(said.readAsStringSync(), '--after 42');
  });

  test('says why it does not start', () async {
    final restart = ProcessAppRestart(p.join(folder.path, 'none'), 42);
    await expectLater(
      restart.startNext(),
      throwsA(isA<AppRestartFailure>().having((failure) => failure.reason, 'reason', isNotEmpty)),
    );
  });
}

const _source = r'''
import 'dart:io';

void main(List<String> arguments) =>
    File('${Platform.resolvedExecutable}.txt').writeAsStringSync(arguments.join(' '));
''';
