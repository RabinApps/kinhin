@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/posix.dart' as posix;
import 'package:kinhin_app/desktop/process_cli.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('kinhin-cli'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// A CLI that is the shell script [body].
  ProcessCli script(String body, {Duration grace = const Duration(seconds: 15)}) {
    final file = File('${folder.path}/kinhin')..writeAsStringSync('#!/bin/sh\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
    return ProcessCli(file.path, grace: grace);
  }

  const long = Duration(minutes: 1);

  test('is where the bundle of each system has it, and never on the PATH', () {
    String? find(String system, String executable, {Map<String, String> environment = const {}, bool debug = false}) =>
        bundledCliPath(system: system, executable: executable, environment: environment, allowOverride: debug);
    final macOS = Directory('${folder.path}/kinhin.app/Contents/MacOS')..createSync(recursive: true);
    final resources = Directory('${folder.path}/kinhin.app/Contents/Resources/bin')..createSync(recursive: true);
    expect(find('macos', '${macOS.path}/kinhin'), isNull);
    File('${resources.path}/kinhin').createSync();
    expect(find('macos', '${macOS.path}/kinhin'), '${resources.path}/kinhin');

    expect(find('linux', '${folder.path}/kinhin_app'), isNull);
    File('${folder.path}/kinhin').createSync();
    File('${folder.path}/kinhin.exe').createSync();
    expect(find('linux', '${folder.path}/kinhin_app'), '${folder.path}/kinhin');
    expect(find('windows', '${folder.path}/kinhin_app.exe'), '${folder.path}/kinhin.exe');
    expect(find('linux', '${folder.path}/kinhin'), isNull, reason: 'the app would start itself');
    expect(find('linux', '${folder.path}/kinhin_app', environment: {'APPDIR': folder.path}), isNull);
    expect(find('linux', '${folder.path}/kinhin_app', environment: {'APPDIR': '/elsewhere'}), isNotNull);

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
    final cli = script(r'printf "%s|" "$@"; read line || echo "no input"; echo "kinhin: no" >&2; exit 4');
    final result = await cli.run([r'a b; echo $HOME', '--x'], timeLimit: long).result;
    expect(result.output, 'a b; echo \$HOME|--x|no input\n');
    expect((result.errors, result.exitCode), ('kinhin: no\n', 4));
  });

  test('keeps the end of a long output', () async {
    final result = await script('head -c 700000 /dev/zero | tr "\\0" x; echo end').run([], timeLimit: long).result;
    expect(result.output, hasLength(256 * 1024));
    expect(result.output, endsWith('xend\n'));
  });

  test('says when it cannot be started', () {
    expect(
      ProcessCli('${folder.path}/none').run([], timeLimit: long).result,
      throwsA(isA<CliNotStarted>().having((it) => it.reason, 'reason', isNotEmpty)),
    );
  });

  test('is stopped when it takes too long, or when the user asks', () async {
    final slow = script('sleep 60 & wait');
    await expectLater(slow.run([], timeLimit: const Duration(milliseconds: 100)).result, throwsA(isA<CliTimedOut>()));
    final run = slow.run([], timeLimit: long)..cancel();
    await expectLater(run.result, throwsA(isA<CliCancelled>()));
    // Nothing is left to stop.
    run.cancel();
  });

  test('one that does not listen is killed, and one that finishes all the same is done', () async {
    final marker = File('${folder.path}/ready');
    Future<void> ready() async {
      while (!marker.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      marker.deleteSync();
    }

    final deaf = script(
      'trap "" TERM; touch "${marker.path}"; while :; do sleep 0.1; done',
      grace: const Duration(milliseconds: 100),
    ).run([], timeLimit: long);
    await ready();
    deaf.cancel();
    await expectLater(deaf.result, throwsA(isA<CliCancelled>()));

    final done = script('trap "echo done; exit 0" TERM; touch "${marker.path}"; while :; do sleep 0.1; done');
    final run = done.run([], timeLimit: long);
    await ready();
    run.cancel();
    expect((await run.result).output, 'done\n');
  });

  test('the system tells who the user is and where they may write', () {
    expect(posix.userId(), int.parse('${Process.runSync('id', ['-u']).stdout}'.trim()));
    expect(posix.canWrite(folder.path), isTrue);
    expect(posix.canWrite('${folder.path}/none'), isFalse);
  });
}
