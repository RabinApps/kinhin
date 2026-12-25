import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/process_cli.dart';
import 'package:path/path.dart' as p;

import '../support/test_program.dart';

void main() {
  late Directory folder;
  late TestProgram program;
  setUpAll(() => program = TestProgram.build(_source));
  tearDownAll(() => program.delete());
  setUp(() => folder = Directory.systemTemp.createTempSync('kinhin-cli'));
  tearDown(() => deleteFolder(folder));

  const long = Duration(minutes: 1);

  test('is where the bundle of each system has it, and never on the PATH', () {
    String? find(String system, String executable, {Map<String, String> environment = const {}, bool debug = false}) =>
        bundledCliPath(system: system, executable: executable, environment: environment, allowOverride: debug);
    String at(String path) => p.joinAll([folder.path, ...path.split('/')]);
    final mac = at('kinhin.app/Contents/MacOS/kinhin');
    expect(find('macos', mac), isNull);
    final inMac = File(at('kinhin.app/Contents/Resources/bin/kinhin'))..createSync(recursive: true);
    expect(find('macos', mac), inMac.path);

    expect(find('linux', at('kinhin_app')), isNull);
    File(at('kinhin')).createSync();
    File(at('kinhin.exe')).createSync();
    expect(find('linux', at('kinhin_app')), at('kinhin'));
    expect(find('windows', at('kinhin_app.exe')), at('kinhin.exe'));
    expect(find('linux', at('kinhin')), isNull, reason: 'the app would start itself');
    expect(find('linux', at('kinhin_app'), environment: {'APPDIR': folder.path}), isNull);
    expect(find('linux', at('kinhin_app'), environment: {'APPDIR': '/elsewhere'}), isNotNull);

    final chosen = {'KINHIN_APP_CLI': '/chosen/kinhin'};
    expect(find('linux', '/no/app', environment: chosen, debug: true), '/chosen/kinhin');
    expect(find('linux', '/no/app', environment: chosen), isNull, reason: 'only a debug build may be told');
  });

  test('knows a disk image and a translocated app by their volume', () async {
    const mounts = '''
/dev/disk3s1s1 on / (apfs, sealed, local, read-only, journaled)
/dev/disk3s5 on /System/Volumes/Data (apfs, local, journaled, nobrowse)
/dev/disk5s1 on /Volumes/kinhin 1 (hfs, local, nodev, nosuid, read-only, noowners, quarantine)
/dev/disk6s1 on /Volumes/work (apfs, local, nodev)
/Applications/kinhin.app on /private/var/folders/x/T/AppTranslocation/A1 (nullfs, local, nodev, read-only, nobrowse)
''';
    bool goes(String path) => isOnReadOnlyVolume(path, mounts);
    expect(goes('/Volumes/kinhin 1/kinhin.app/Contents/Resources/bin/kinhin'), isTrue);
    expect(goes('/private/var/folders/x/T/AppTranslocation/A1/d/kinhin.app/Contents/MacOS/kinhin'), isTrue);
    expect(goes('/Applications/kinhin.app/Contents/MacOS/kinhin'), isFalse);
    expect(goes('/Volumes/work/kinhin.app/Contents/MacOS/kinhin'), isFalse);
    var asked = 0;
    final cli = ProcessCli(
      '/Volumes/kinhin 1/kinhin',
      mounts: () async {
        asked++;
        return mounts;
      },
    );
    expect((await cli.goesAway(), await cli.goesAway(), asked), (true, true, 1));
    expect(await ProcessCli(null, mounts: () async => mounts).goesAway(), isFalse);
    expect(await ProcessCli('/Volumes/kinhin 1/kinhin').goesAway(), isFalse);
  });

  test('gives the arguments as they are, and both outputs with the exit code', () async {
    final arguments = [r'a b; echo $HOME %PATH%', '--x', '', r'"quoted\" & C:\a b\', 'grün 日本'];
    final result = await ProcessCli(program.path).run(['echo', ...arguments], timeLimit: long).result;
    // UTF-8 on every system, and a line ends as the program ended it.
    expect(result.output, '${arguments.join('|')}\nno input\r\n');
    expect((result.errors, result.exitCode), ('kinhin: nö\n', 4));
  });

  test('keeps the end of a long output', () async {
    final result = await ProcessCli(program.path).run(['long'], timeLimit: long).result;
    expect(result.output, hasLength(256 * 1024));
    expect(result.output, endsWith('xend\n'));
  });

  test('says when it cannot be started', () async {
    await expectLater(
      ProcessCli(p.join(folder.path, 'none')).run([], timeLimit: long).result,
      throwsA(isA<CliNotStarted>().having((it) => it.reason, 'reason', isNotEmpty)),
    );
  });

  /// Waits until the program has written to [file].
  Future<void> written(File file) async {
    while (!file.existsSync() || file.lengthSync() == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('its lines are heard while it runs, whole and without their ends', () async {
    final lines = <String>[];
    var ended = false;
    final run = ProcessCli(program.path).run(
      ['lines'],
      timeLimit: long,
      onLine: (line) {
        expect(ended, isFalse);
        lines.add(line);
      },
    );
    final result = await run.result;
    ended = true;
    expect(lines, ['{"step":"download","fraction":0.5}', 'nö', 'last']);
    expect(result.output, endsWith('last'), reason: 'and the whole output is there too');
  });

  test('is stopped when it takes too long, or when the user asks', () async {
    final slow = ProcessCli(program.path);
    await expectLater(
      slow.run(['wait'], timeLimit: const Duration(milliseconds: 100)).result,
      throwsA(isA<CliTimedOut>()),
    );
    final run = slow.run(['wait'], timeLimit: long)..cancel();
    await expectLater(run.result, throwsA(isA<CliCancelled>()));
    // Nothing is left to stop.
    run.cancel();
  });

  test('a command of the system stops it with what it started', () async {
    final (beats, child) = (File(p.join(folder.path, 'beats')), File(p.join(folder.path, 'child')));
    // On Windows it is what the app runs there. Elsewhere this stands in for it.
    final cli = ProcessCli(
      program.path,
      stopWith: Platform.isWindows ? null : (pid) => ['kill', '-9', child.readAsStringSync(), '$pid'],
    );
    final run = cli.run(['parent', beats.path, child.path], timeLimit: long);
    await written(child);
    await written(beats);
    run.cancel();
    await expectLater(run.result, throwsA(isA<CliCancelled>()));
    var length = -1;
    for (var tries = 0; tries < 20 && length != beats.lengthSync(); tries++) {
      length = beats.lengthSync();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(beats.lengthSync(), length, reason: 'its child goes on');
  });

  test('is stopped also where that command is missing', () async {
    final started = File(p.join(folder.path, 'started'));
    final run = ProcessCli(
      program.path,
      stopWith: (_) => [p.join(folder.path, 'none')],
    ).run(['wait', started.path], timeLimit: long);
    await written(started);
    run.cancel();
    await expectLater(run.result, throwsA(isA<CliCancelled>()));
  });

  test('Windows ends a whole tree by the number of its first program', () {
    final [program, ...arguments] = taskkill(42);
    expect(program, endsWith(r'\System32\taskkill.exe'));
    expect(p.windows.isAbsolute(program), isTrue);
    expect(arguments, ['/T', '/F', '/PID', '42']);
  });

  test('one that does not listen is killed, and one that finishes all the same is done', () async {
    final started = File(p.join(folder.path, 'started'));
    final deaf = ProcessCli(
      program.path,
      grace: const Duration(milliseconds: 100),
    ).run(['deaf', started.path], timeLimit: long);
    await written(started);
    deaf.cancel();
    await expectLater(deaf.result, throwsA(isA<CliCancelled>()));

    started.deleteSync();
    final polite = ProcessCli(program.path).run(['polite', started.path], timeLimit: long);
    await written(started);
    polite.cancel();
    expect((await polite.result).output, 'done\n');
  }, testOn: '!windows'); // Windows has no signal that a program could listen to.
}

/// What the program does is its first argument. It writes to the file in the second one when it is ready to be stopped,
/// and never outlives a test for long.
const _source = r'''
import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final [what, ...rest] = arguments;
  Timer(const Duration(seconds: 50), () => exit(9));
  void ready() {
    if (rest.isNotEmpty) File(rest.first).writeAsStringSync('ready');
  }

  switch (what) {
    case 'echo':
      final input = stdin.readLineSync() ?? 'no input';
      stdout.add(utf8.encode('${rest.join('|')}\n$input\r\n'));
      stderr.add(utf8.encode('kinhin: nö\n'));
      await stdout.flush();
      await stderr.flush();
      exit(4);
    case 'long':
      stdout.write('${'x' * 700000}end\n');
      await stdout.flush();
      exit(0);
    case 'lines':
      stdout.write('{"step":"down');
      await stdout.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      stdout.write('load","fraction":0.5}\r\n');
      await stdout.flush();
      stdout.add(utf8.encode('nö\nlast'));
      await stdout.flush();
      exit(0);
    case 'wait':
      ready();
    case 'parent':
      final child = await Process.start(Platform.resolvedExecutable, ['beat', rest.first]);
      File(rest.last).writeAsStringSync('${child.pid}');
    case 'beat':
      final beats = File(rest.first);
      Timer.periodic(const Duration(milliseconds: 20), (_) => beats.writeAsStringSync('.', mode: FileMode.append));
    case 'deaf':
      ProcessSignal.sigterm.watch().listen((_) {});
      ready();
    case 'polite':
      ProcessSignal.sigterm.watch().listen((_) {
        stdout.write('done\n');
        exit(0);
      });
      ready();
  }
}
''';
