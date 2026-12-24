@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/command_line_link.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/settings.dart';

void main() {
  late Directory root;
  late String first;
  late String last;
  late String cli;
  late Set<String> readOnly;
  setUp(() {
    root = Directory(Directory.systemTemp.createTempSync('kinhin-link').resolveSymbolicLinksSync());
    first = '${root.path}/first';
    last = '${root.path}/home/.local/bin';
    cli = '${root.path}/app/kinhin';
    readOnly = {};
    Directory(first).createSync();
    for (final name in ['app/kinhin', 'app/kinhin_app', 'other/kinhin', 'other/kinhin_app', 'mine/kinhin']) {
      File('${root.path}/$name').createSync(recursive: true);
    }
  });
  tearDown(() => root.deleteSync(recursive: true));

  CommandLineLink link({bool bundled = true, bool goesAway = false}) => CommandLineLink(
    cli: bundled ? cli : null,
    app: '${root.path}/app/kinhin_app',
    home: '${root.path}/home',
    goesAway: () async => goesAway,
    canWrite: (folder) => !readOnly.contains(folder),
    folders: [first, last],
  );

  test('looks where Homebrew and the shells of a Mac do', () {
    final folders = CommandLineLink(
      cli: null,
      app: '',
      home: '/Users/me',
      goesAway: () async => false,
      canWrite: (_) => true,
    ).folders;
    expect(folders, ['/opt/homebrew/bin', '/usr/local/bin', '/Users/me/.local/bin']);
  });

  test('makes the link in the first folder that it can write, and keeps it', () async {
    expect((await link(bundled: false).look()).state, CommandLineState.notBundled);
    expect((await link(goesAway: true).look()).state, CommandLineState.needsMove);
    final before = await link().look();
    expect((before.state, before.path), (CommandLineState.notInstalled, first));
    await link().install();
    final after = await link().look();
    expect((after.state, after.path, after.needsPath), (CommandLineState.installed, '$first/kinhin', false));
    expect(Link('$first/kinhin').targetSync(), cli);
    await link().install();
    expect(Link('$first/kinhin').targetSync(), cli);
  });

  test('the folder of the user is made, and may not be on the PATH', () async {
    readOnly = {first};
    await link().install();
    final tool = await link().look();
    expect((tool.path, tool.needsPath), ('$last/kinhin', true));
    Link('$last/kinhin').deleteSync();
    readOnly = {first, last};
    expect((await link().look()).state, CommandLineState.noWritableFolder);
    await link().install();
    expect(Directory(last).listSync(), isEmpty);
  });

  test('points a link into another copy of the app at this one', () async {
    for (final target in ['${root.path}/other/kinhin', '/Volumes/old/kinhin.app/Contents/Resources/bin/kinhin']) {
      Link('$first/kinhin').createSync(target);
      expect((await link().look()).state, CommandLineState.otherCopy, reason: target);
      await link().install();
      expect(Link('$first/kinhin').targetSync(), cli);
      Link('$first/kinhin').deleteSync();
    }
  });

  test('never touches a kinhin that is not from an app', () async {
    final file = File('$first/kinhin')..writeAsStringSync('mine');
    expect((await link().look()).state, CommandLineState.foreign);
    await link().install();
    expect(file.readAsStringSync(), 'mine');
    file.deleteSync();
    for (final (target, source) in [
      ('mine/kinhin', null),
      ('Cellar/kinhin-cli/1.0/bin/kinhin', 'brew formula'),
      ('lib/node_modules/@kinhin/cli/bin/kinhin', 'npm'),
      ('node_modules/x/lib/node_modules/@kinhin/cli/bin/kinhin', null),
      ('.kinhin/kinhin/versions/1.2.0/kinhin', 'managed CLI'),
      ('gone/kinhin', null),
    ]) {
      final path = '${root.path}/$target';
      if (!target.startsWith('gone')) File(path).createSync(recursive: true);
      final other = Link('$first/kinhin')..createSync(path);
      final tool = await link().look();
      expect((tool.state, tool.source), (CommandLineState.foreign, source), reason: target);
      await link().install();
      expect(other.targetSync(), path);
      other.deleteSync();
    }
  });

  test('says why the system does not allow it', () async {
    Directory('${root.path}/home').createSync();
    File('${root.path}/home/.local').createSync();
    readOnly = {first};
    await expectLater(
      link().install(),
      throwsA(isA<DaemonRefused>().having((it) => it.message, 'message', isNotEmpty)),
    );
  });
}
