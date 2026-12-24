import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What the system knows of the actions in [folder], by the type that declares it: its supertype, authentication,
/// titles, descriptions, parameters, phrases and symbols.
Map<String, List<String>> _declarations(String folder) {
  final files = Directory(folder).listSync().whereType<File>().where((file) => file.path.endsWith('.swift'));
  final types = RegExp(
    r'^struct (\w+): [^{]*(?:AppIntent|AppEntity|EntityQuery|AppShortcutsProvider) \{\n(.*?)^\}',
    multiLine: true,
    dotAll: true,
  );
  final facts = RegExp(
    r'authenticationPolicy: .*'
    r'|static let title: .*'
    r'|IntentDescription\(\s*"[^"]*"'
    r'|TypeDisplayRepresentation\(.*'
    r'|DisplayRepresentation\(.*'
    r'|@Parameter\(.*'
    r'|intent: .*|phrases: .*|shortTitle: .*',
  );
  return {
    for (final file in files)
      for (final type in types.allMatches(file.readAsStringSync()))
        type[1]!: [
          for (final fact in facts.allMatches(type[2]!)) fact[0]!.replaceAll(RegExp(r'\s+'), ' ').replaceAll('( ', '('),
        ],
  };
}

void main() {
  const folder = 'macos/Runner/Intents';
  final ours = _declarations(folder);

  // A saved shortcut finds its action by these names. The SwiftUI app's copy goes away with that app; ours must not
  // change then either.
  test('the actions are declared as in the SwiftUI app', () {
    expect(ours.keys, hasLength(13));
    expect(ours, _declarations('../Sources/kinhin-app/Intents'));
    expect(ours['KinhinShortcuts'], hasLength(30));
    expect(ours['DeleteVMIntent'], hasLength(5));
  });

  test('every title and description has the translations of the SwiftUI app', () {
    Map<String, Object?> strings(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>)['strings']! as Map<String, Object?>;
    final literals = RegExp(
      r'(?:Resource = |IntentDescription\(|@Parameter\(title: |Representation\(name: |shortTitle: )"([^"]+)"',
    );
    final used = {
      for (final fact in ours.values.expand((facts) => facts)) ...literals.allMatches(fact).map((match) => match[1]!),
    };
    final words = strings('$folder/Localizable.xcstrings');
    expect(words.keys, unorderedEquals(used));
    final swift = strings('../Sources/kinhin-app/Resources/Localizable.xcstrings');
    for (final MapEntry(:key, :value) in words.entries) {
      expect(value, swift[key], reason: key);
      final languages = ((value! as Map<String, Object?>)['localizations']! as Map<String, Object?>).keys;
      expect(languages, unorderedEquals(['ar', 'de', 'es', 'fr', 'he', 'it', 'ja']), reason: key);
    }
  });

  test('every file is in the Xcode project', () {
    final project = File('macos/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    for (final file in Directory(folder).listSync()) {
      final name = file.uri.pathSegments.last;
      final phase = name.endsWith('.swift') ? 'Sources' : 'Resources';
      expect('/* $name in $phase */,'.allMatches(project), hasLength(1), reason: name);
    }
  });
}
