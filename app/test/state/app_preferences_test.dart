import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/shell_model.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('kinhin-preferences'));
  tearDown(() => directory.deleteSync(recursive: true));

  File file() => File('${directory.path}/${FilePreferencesStore.fileName}');

  void expectDefaults(AppPreferences preferences) {
    expect(preferences.launchMode, LaunchMode.windowAndMenuBar);
    expect(preferences.launchAtLogin, isFalse);
    expect(preferences.updateChannel, UpdateChannel.stable);
    expect(preferences.language, isNull);
    expect(preferences.lastSection, Section.fleet);
    expect(preferences.sidebarFolded, isFalse);
  }

  test('starts with the defaults, and keeps every choice in the file', () {
    // The first write makes the folder.
    final store = FilePreferencesStore(Directory('${directory.path}/Kinhin'));
    final preferences = AppPreferences(store);
    expectDefaults(preferences);
    var told = 0;
    preferences
      ..addListener(() => told++)
      ..launchMode = LaunchMode.windowOnly
      ..launchAtLogin = true
      ..updateChannel = UpdateChannel.beta
      ..language = 'de'
      ..lastSection = Section.settings
      ..sidebarFolded = true
      ..sidebarFolded = true;
    expect(told, 6);
    final again = AppPreferences(store);
    expect((again.launchMode, again.launchAtLogin), (LaunchMode.windowOnly, true));
    expect((again.updateChannel, again.language), (UpdateChannel.beta, 'de'));
    expect((again.lastSection, again.sidebarFolded), (Section.settings, true));
    expect(Directory('${directory.path}/Kinhin').listSync(), hasLength(1), reason: 'no temporary file stays');
    again.language = null;
    expect(AppPreferences(store).language, isNull);
    again.reset();
    expectDefaults(AppPreferences(store));
  });

  test('a file that cannot be read means the defaults', () {
    final store = FilePreferencesStore(directory);
    for (final text in const [
      '{"launchMode": ',
      '[1]',
      '{"launchMode": "hologram", "language": 3, "lastSection": 1}',
    ]) {
      file().writeAsStringSync(text);
      expectDefaults(AppPreferences(store));
    }
    file().writeAsBytesSync(const [0xFF, 0xFE, 0x80]);
    expectDefaults(AppPreferences(store));
  });

  test('a value of a newer version survives a change of another one', () {
    file().writeAsStringSync('{"launchMode": "hologram"}');
    AppPreferences(FilePreferencesStore(directory)).language = 'fr';
    expect(file().readAsStringSync(), '{"launchMode":"hologram","language":"fr"}');
  });

  test('says when a choice could not be saved, and still holds it', () {
    // A file where the folder should be.
    File('${directory.path}/Kinhin').writeAsStringSync('');
    final preferences = AppPreferences(FilePreferencesStore(Directory('${directory.path}/Kinhin')))..language = 'it';
    expect(preferences.problem, isNotEmpty);
    expect(preferences.language, 'it');
    File('${directory.path}/Kinhin').deleteSync();
    preferences.language = 'es';
    expect(preferences.problem, isNull);
  });
}
