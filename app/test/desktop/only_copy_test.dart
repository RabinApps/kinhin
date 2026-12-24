import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/only_copy.dart';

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
