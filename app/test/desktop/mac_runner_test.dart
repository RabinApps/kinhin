import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The parts of the macOS runner that nothing on this system can build or run: their text must fit together.
void main() {
  final project = File('macos/Runner.xcodeproj/project.pbxproj').readAsStringSync();

  test('every Swift file is compiled into the app', () {
    final files = Directory('macos/Runner').listSync().whereType<File>().where((file) => file.path.endsWith('.swift'));
    expect(files, isNotEmpty);
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      expect('/* $name in Sources */,'.allMatches(project), hasLength(1), reason: name);
    }
  });

  test('the old preferences are looked for where the SwiftUI app keeps them', () {
    final channel = File('macos/Runner/OldPreferencesChannel.swift').readAsStringSync();
    final old = File('../Sources/kinhin-app/AppPreferences.swift').readAsStringSync();
    final key = RegExp('launchModeKey = ("[^"]+")').firstMatch(old)![1]!;
    expect(channel, contains('CFPreferencesCopyAppValue($key as CFString'));
    final id = RegExp('CFBundleIdentifier</key><string>([^<]+)<').firstMatch(
      File('../scripts/build-app.sh').readAsStringSync(),
    );
    expect(channel, contains('"${id![1]}"'));
  });
}
