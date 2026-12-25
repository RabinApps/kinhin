import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/only_copy.dart';

import '../support/test_program.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('kinhin-copy'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// A copy that finds the lock taken. On Linux and macOS a process cannot hold the lock against itself.
  OnlyCopy second() => OnlyCopy(folder, lock: (_) async => null);

  test('a second copy opens the window of the first, and ends', () async {
    var opened = 0;
    final settings = Directory('${folder.path}/Kinhin');
    final first = OnlyCopy(settings);
    expect(await first.claim(onOpen: () => opened++), isTrue);
    for (var copies = 1; copies < 3; copies++) {
      expect(await OnlyCopy(settings, lock: (_) async => null).claim(onOpen: () => fail('not this one')), isFalse);
      await pumpEventQueue();
      expect(opened, copies);
    }
    await first.release();
  });

  test('the next copy is the first again, also after a crash', () async {
    File('${folder.path}/app.sock').writeAsStringSync('');
    for (var runs = 0; runs < 2; runs++) {
      final copy = OnlyCopy(folder);
      expect(await copy.claim(onOpen: () {}), isTrue);
      expect(await second().claim(onOpen: () {}), isFalse);
      await copy.release();
    }
  });

  test('the first one says which process it is, also when the caller is gone', () async {
    var opened = 0;
    final first = OnlyCopy(folder);
    await first.claim(onOpen: () => opened++);
    final address = InternetAddress('${folder.path}/app.sock', type: InternetAddressType.unix);
    expect(await utf8.decodeStream(await Socket.connect(address, 0)), '$pid');
    (await Socket.connect(address, 0)).destroy();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(opened, 2);
    await first.release();
  });

  test('a first one that hangs does not keep the next from starting', () async {
    // The system takes the call, and nobody answers.
    final silent = await ServerSocket.bind(
      InternetAddress('${folder.path}/app.sock', type: InternetAddressType.unix),
      0,
    );
    final calls = <Socket>[];
    silent.listen(calls.add);
    expect(await second().claim(onOpen: () {}), isTrue);
    for (final call in calls) {
      call.destroy();
    }
    await silent.close();
  });

  test('the command line names the copy whose place it takes', () {
    expect(OnlyCopy.afterIn(['--after', '42']), 42);
    expect(OnlyCopy.afterIn(['x', '--after', '7', 'y']), 7);
    for (final arguments in [
      <String>[],
      ['--after'],
      ['--after', 'x'],
      ['--after', '0'],
      ['--after', '-1'],
      ['--after', '$pid'],
      ['42'],
    ]) {
      expect(OnlyCopy.afterIn(arguments), isNull, reason: '$arguments');
    }
  });

  group('after an update', () {
    late TestProgram program;
    setUpAll(() => program = TestProgram.build(_holder));
    tearDownAll(() => program.delete());

    /// A copy of the app in a process of its own that holds the lock. It ends after [seconds].
    Future<Process> old({required int seconds}) async {
      final process = await Process.start(program.path, ['${folder.path}/app.lock', '$seconds']);
      await process.stdout.first;
      return process;
    }

    test('waits until the old copy has ended, and does not open its window', () async {
      final holder = await old(seconds: 1);
      final copy = OnlyCopy(folder, after: holder.pid, end: (_) => fail('it ends by itself'));
      expect(await copy.claim(onOpen: () {}), isTrue);
      expect(await holder.exitCode, 0);
      expect(FileSystemEntity.typeSync('${folder.path}/app.sock'), isNot(FileSystemEntityType.notFound));
      expect(await second().claim(onOpen: () {}), isFalse, reason: 'it is the first one now');
      await copy.release();
    });

    test('ends an old copy that hangs', () async {
      final holder = await old(seconds: 50);
      final copy = OnlyCopy(folder, after: holder.pid, patience: const Duration(milliseconds: 500));
      expect(await copy.claim(onOpen: () {}), isTrue);
      expect(await holder.exitCode, isNot(0));
      expect(FileSystemEntity.typeSync('${folder.path}/app.sock'), isNot(FileSystemEntityType.notFound));
      await copy.release();
    });

    test('starts all the same when the old copy cannot be ended', () async {
      final ended = <int>[];
      final copy = OnlyCopy(
        folder,
        lock: (_) async => null,
        after: 42,
        patience: const Duration(milliseconds: 150),
        end: ended.add,
      );
      expect(await copy.claim(onOpen: () {}), isTrue);
      expect(ended, [42]);
    });

    test('leaves a third copy alone, which the user opened meanwhile, and ends', () async {
      var opened = 0;
      final third = OnlyCopy(folder);
      await third.claim(onOpen: () => opened++);
      final copy = OnlyCopy(
        folder,
        lock: (_) async => null,
        after: 42,
        patience: const Duration(milliseconds: 150),
        end: (_) => fail('nothing hangs'),
      );
      expect(await copy.claim(onOpen: () {}), isFalse);
      expect(opened, 1);
      await third.release();
    });
  });

  test('a release build keeps the lock for as long as it runs', () async {
    // Only there does Dart close a file that nothing points at any more.
    final program = '${folder.path}/first_copy';
    final dart = '${Platform.environment['FLUTTER_ROOT']}/bin/dart';
    final built = await Process.run(dart, ['compile', 'exe', 'test/support/first_copy.dart', '-o', program]);
    expect(built.exitCode, 0, reason: '${built.stdout}${built.stderr}');
    final first = await Process.start(program, [folder.path]);
    final said = StreamIterator(first.stdout.transform(utf8.decoder).transform(const LineSplitter()));
    expect((await said.moveNext(), said.current), (true, 'ready'));

    expect(await OnlyCopy(folder).claim(onOpen: () => fail('not this one')), isFalse);
    expect((await said.moveNext(), said.current), (true, 'opened'));
    await first.stdin.close();
    expect(await first.exitCode, 0);
  }, testOn: '!windows');

  test('starts all the same when the first one does not answer', () async {
    expect(await second().claim(onOpen: () {}), isTrue);
  });

  test('starts all the same where nothing can be written', () async {
    final file = File('${folder.path}/file')..writeAsStringSync('');
    final copy = OnlyCopy(Directory('${file.path}/Kinhin'));
    expect(await copy.claim(onOpen: () {}), isTrue);
    await copy.release();
  });

  test('another process holds the lock', () async {
    // python3 is on GitHub's Linux and macOS machines, and flock is not on macOS.
    final lock = File('${folder.path}/app.lock')..writeAsStringSync('');
    final holder = await Process.start('python3', [
      '-c',
      'import fcntl,sys; f=open(sys.argv[1],"a"); fcntl.lockf(f,fcntl.LOCK_EX); print("held",flush=True); sys.stdin.read()',
      lock.path,
    ]);
    await holder.stdout.first;
    // It holds the lock and does not listen.
    expect(await OnlyCopy(folder).claim(onOpen: () {}), isTrue);
    expect(FileSystemEntity.typeSync('${folder.path}/app.sock'), FileSystemEntityType.notFound);
    await holder.stdin.close();
    await holder.exitCode;
  }, testOn: '!windows');

  test('another holder has the lock on Windows, where a process can hold it against itself', () async {
    final holder = await File('${folder.path}/app.lock').open(mode: FileMode.append);
    await holder.lock();
    expect(await OnlyCopy(folder).claim(onOpen: () {}), isTrue);
    expect(FileSystemEntity.typeSync('${folder.path}/app.sock'), FileSystemEntityType.notFound);
    await holder.close();
  }, testOn: 'windows');
}

const _holder = '''
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final file = File(arguments.first).openSync(mode: FileMode.append)..lockSync();
  stdout.write('held');
  await stdout.flush();
  await Future<void>.delayed(Duration(seconds: int.parse(arguments.last)));
  file.closeSync();
}
''';
