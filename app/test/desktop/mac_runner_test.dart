import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';

/// The parts of the macOS runner that nothing on this system can build or run: their text must fit together.
void main() {
  final project = File('macos/Runner.xcodeproj/project.pbxproj').readAsStringSync();
  final script = File('../scripts/build-app.sh').readAsStringSync();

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
    for (final name in ['autoStartFleetKey', 'autoStartMigratedKey']) {
      final key = RegExp('$name = ("[^"]+")').firstMatch(old)![1]!;
      expect(channel, contains('CFPreferencesGetAppBooleanValue($key as CFString'));
    }
    expect(channel, contains('"${RegExp(':-(com[^}]+)}"').firstMatch(script)![1]}"'));
  });

  test('needs the macOS of the SwiftUI app', () {
    final minimum = RegExp(r'<key>LSMinimumSystemVersion</key>\s*<string>(.*?)</string>').firstMatch(script)![1];
    final targets = RegExp('MACOSX_DEPLOYMENT_TARGET = (.*?);').allMatches(project).map((match) => match[1]);
    expect(targets, [minimum, minimum, minimum]);
  });

  group('Info.plist', () {
    String? value(String text, String key) =>
        RegExp('<key>$key</key>\\s*(?:<!--.*?-->\\s*)?(<true/>|<string>[^<]*</string>)').firstMatch(text)?[1];
    final ours = File('macos/Runner/Info.plist').readAsStringSync();

    test('says the same as in the SwiftUI app', () {
      for (final key in ['NSLocalNetworkUsageDescription', 'NSHighResolutionCapable']) {
        expect(value(ours, key), isNotNull, reason: key);
        expect(value(ours, key), value(script, key), reason: key);
      }
    });

    test('shows the name with a capital, unlike the SwiftUI app', () {
      expect(value(ours, 'CFBundleName'), '<string>Kinhin</string>');
      // The system shows the translated name only if this is the name of the file, and the name of the file if not.
      expect(value(ours, 'CFBundleDisplayName'), r'<string>$(PRODUCT_NAME)</string>');
      expect(value(ours, 'LSHasLocalizedDisplayName'), '<true/>');
      expect('/* InfoPlist.xcstrings in Resources */,'.allMatches(project), hasLength(1));
      final names = (jsonDecode(File('macos/Runner/InfoPlist.xcstrings').readAsStringSync()) as Map)['strings'] as Map;
      for (final key in ['CFBundleDisplayName', 'CFBundleName']) {
        final words = (names[key] as Map)['localizations'] as Map;
        expect(words.keys, unorderedEquals(AppLocale.values.map((locale) => locale.languageCode)), reason: key);
        for (final word in words.values) {
          expect(((word as Map)['stringUnit'] as Map)['value'], 'Kinhin', reason: key);
        }
      }
    });

    test('names every language of the app', () {
      final list = RegExp(r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>', dotAll: true).firstMatch(ours)!;
      expect(
        RegExp('<string>(.*?)</string>').allMatches(list[1]!).map((match) => match[1]),
        unorderedEquals(AppLocale.values.map((locale) => locale.languageCode)),
      );
    });
  });
}
