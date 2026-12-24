import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/autostart_migration.dart';
import 'package:kinhin_app/state/daemon_problem.dart';
import 'package:kinhin_app/state/preferences_store.dart';

void main() {
  late Directory folder;
  late File config;
  late AppPreferences preferences;
  late AppLog log;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('kinhin-autostart');
    config = File('${folder.path}/config.yaml');
    preferences = AppPreferences(MemoryPreferencesStore());
    log = AppLog();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<DaemonProblem?> move({
    bool isOn = false,
    bool isMoved = false,
    bool hasDaemon = false,
    Future<({bool isOn, bool isMoved})> Function()? readOld,
  }) => moveAutostart(
    preferences,
    readOld ?? () async => (isOn: isOn, isMoved: isMoved),
    hasDaemon: hasDaemon,
    config: config,
    log: log,
  );

  test('a fleet that did not start by itself does not start with its daemon', () async {
    config.writeAsStringSync('version: 1\naccounts:\n  - name: a # autostart: x');
    expect(await move(), isNull);
    expect(config.readAsStringSync(), 'version: 1\naccounts:\n  - name: a # autostart: x\nautostart: false\n');
    expect(preferences.autostartMoved, isTrue);
    // It is the user's from now on.
    config.writeAsStringSync('version: 1\n');
    await move();
    expect(config.readAsStringSync(), 'version: 1\n');
    preferences.reset();
    expect(preferences.autostartMoved, isTrue, reason: 'a reset does not bring the old app back');
  });

  test('keeps the form of the file', () async {
    for (final (before, after) in [
      ('---\r\nversion: 1\r\n', '---\r\nversion: 1\r\nautostart: false\r\n'),
      ('# only a comment\n', '# only a comment\nautostart: false\n'),
      ('"version": 1\n', '"version": 1\nautostart: false\n'),
    ]) {
      preferences.autostartMoved = false;
      config.writeAsStringSync(before);
      expect(await move(), isNull);
      expect(config.readAsStringSync(), after);
    }
  });

  test('changes nothing where the choice is made already', () async {
    for (final call in [() => move(isOn: true), () => move(isMoved: true), () => move(hasDaemon: true)]) {
      preferences.autostartMoved = false;
      config.writeAsStringSync('version: 1\n');
      expect(await call(), isNull);
      expect((config.readAsStringSync(), preferences.autostartMoved), ('version: 1\n', true));
    }
    for (final text in ['autostart: true\n', 'version: 1\n"autostart" : no\n']) {
      preferences.autostartMoved = false;
      config.writeAsStringSync(text);
      expect(await move(), isNull);
      expect(config.readAsStringSync(), text);
    }
  });

  test('without settings the wizard comes first', () async {
    expect(await move(), isNull);
    expect((config.existsSync(), preferences.autostartMoved), (false, true));
  });

  test('a file that a line cannot be added to stops the install, and is asked about again', () async {
    for (final text in ['{version: 1}\n', ' version: 1\n', 'version: 1\n---\nversion: 2\n', 'version: 1\n...\n']) {
      config.writeAsStringSync(text);
      final problem = (await move())! as AutostartNotWritten;
      expect(problem.reason, contains('autostart: false'));
      expect((config.readAsStringSync(), preferences.autostartMoved), (text, false));
    }
    expect(log.entries.last.message, startsWith('could not write autostart to config.yaml: '));
  });

  test('a file that cannot be written stops the install; one that cannot be read does not', () async {
    config = _ReadOnly('version: 1\n');
    expect(((await move())! as AutostartNotWritten).reason, 'Permission denied');
    config = _ReadOnly(null);
    expect((await move(), preferences.autostartMoved), (null, false));
    expect(log.entries.last.message, 'could not read config.yaml: Cannot open file');
  });

  test('a switch that cannot be read counts as off', () async {
    config.writeAsStringSync('version: 1\n');
    await move(readOld: () async => throw const FormatException('no answer'));
    expect(config.readAsStringSync(), endsWith('autostart: false\n'));
    preferences.autostartMoved = false;
    fakeAsync((time) {
      unawaited(move(hasDaemon: false, readOld: () => Completer<Never>().future));
      time.elapse(const Duration(seconds: 2));
      expect(log.entries.last.message, contains('could not read the old autostart setting'));
    });
  });
}

/// A file that nobody may write, and without [_text] nobody may read.
final class _ReadOnly extends Fake implements File {
  _ReadOnly(this._text);

  final String? _text;

  @override
  Future<bool> exists() async => true;

  @override
  Future<String> readAsString({Object? encoding}) async =>
      _text ?? (throw const FileSystemException('Cannot open file'));

  @override
  Future<File> writeAsString(String contents, {FileMode mode = FileMode.write, Object? encoding, bool flush = false}) =>
      throw const FileSystemException('Cannot open file', 'config.yaml', OSError('Permission denied', 13));
}
