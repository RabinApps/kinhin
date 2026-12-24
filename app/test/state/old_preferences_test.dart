import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/channel_old_preferences.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/old_preferences.dart';
import 'package:kinhin_app/state/preferences_store.dart';

final class _FullDisk extends Fake implements PreferencesStore {
  @override
  Map<String, Object?> read() => {};

  @override
  void write(Map<String, Object?> values) => throw const FileSystemException('disk full');
}

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const old = ChannelOldPreferences();
  late MemoryPreferencesStore store;
  late AppLog log;
  late int asked;
  setUp(() {
    store = MemoryPreferencesStore();
    log = AppLog();
    asked = 0;
  });
  tearDown(() => messenger.setMockMethodCallHandler(ChannelOldPreferences.channel, null));

  void answer(Object? mode) => messenger.setMockMethodCallHandler(ChannelOldPreferences.channel, (call) async {
    asked++;
    return switch (call.method) {
      'read' => {'launchMode': mode},
      _ => throw MissingPluginException(),
    };
  });
  Future<void> take() => takeOldPreferences(store, old.launchMode, log: log);

  test('takes over each launch mode of the SwiftUI app', () async {
    final names = RegExp(r'^    case (\w+)$', multiLine: true)
        .allMatches(File('../Sources/kinhin-app/AppPreferences.swift').readAsStringSync().split('extension').first)
        .map((match) => match[1]!);
    expect(names, hasLength(LaunchMode.values.length));
    final taken = <LaunchMode>{};
    for (final name in names) {
      store = MemoryPreferencesStore();
      answer(name);
      await take();
      taken.add(LaunchMode.values.byName(store.values['launchMode']! as String));
    }
    expect(taken, LaunchMode.values.toSet());
    expect(AppPreferences(store).launchMode, taken.last);
    expect(log.entries, hasLength(3));
  });

  test('reads the switch that started the fleet', () async {
    answer(null);
    expect(await old.autostart(), (isOn: false, isMoved: false));
    messenger.setMockMethodCallHandler(
      ChannelOldPreferences.channel,
      (_) async => {'autoStartFleet': true, 'autoStartMigrated': false},
    );
    expect(await old.autostart(), (isOn: true, isMoved: false));
    messenger.setMockMethodCallHandler(ChannelOldPreferences.channel, (_) async => null);
    expect(await old.autostart(), (isOn: false, isMoved: false));
  });

  test('does it once, also after a reset', () async {
    answer('menuBarOnly');
    await take();
    AppPreferences(store).reset();
    await take();
    expect(asked, 1);
    expect(AppPreferences(store).launchMode, LaunchMode.windowAndMenuBar);
  });

  test('what the user chose in this app stays', () async {
    store.values = {'launchMode': 'windowOnly', 'sidebarFolded': true};
    answer('menuBarOnly');
    await take();
    expect(store.values, {'launchMode': 'windowOnly', 'sidebarFolded': true, 'oldPreferencesTaken': true});
  });

  test('a user without the old app, or with a mode that nobody knows, starts anew', () async {
    for (final mode in [null, 'nonsense']) {
      store = MemoryPreferencesStore();
      answer(mode);
      await take();
      expect(store.values, {'oldPreferencesTaken': true});
    }
  });

  test('tries again at the next start when it cannot read them', () async {
    await take();
    expect(store.values, isEmpty);
    expect(log.entries.single.message, startsWith('could not read the old preferences'));
    answer('menuBarOnly');
    await take();
    expect(store.values['launchMode'], 'menuBarOnly');
  });

  test('the app does not wait for ever', () {
    fakeAsync((async) {
      var isDone = false;
      unawaited(takeOldPreferences(store, () => Completer<String?>().future, log: log).then((_) => isDone = true));
      async.elapse(const Duration(seconds: 2));
      expect(isDone, isTrue);
    });
  });

  test('goes on when it cannot store them', () async {
    answer('menuBarOnly');
    await takeOldPreferences(_FullDisk(), old.launchMode, log: log);
    expect(log.entries.single.message, 'could not store the old preferences: disk full');
  });
}
