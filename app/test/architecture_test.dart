import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// What each layer may import from the app, besides itself. A new arrow needs a line here and in the table in
/// docs/plans/rust-flutter/flutter-architecture.md.
const _mayImport = <String, Set<String>>{
  'schema': {},
  'rpc': {},
  'client': {'desktop', 'rpc', 'schema'},
  'desktop': {},
  'models': {'schema'},
  'state': {'client', 'models', 'rpc', 'schema'},
  'i18n': {},
  'ui': {'desktop', 'i18n', 'models', 'rpc', 'schema', 'state'},
};

/// What each layer may import from packages, besides the Dart libraries and the generated schema types.
const _mayUse = <String, Set<String>>{
  'schema': {},
  'rpc': {'path'},
  'client': {'path'},
  'desktop': {
    'dbus',
    'ffi',
    'file_selector',
    'flutter/foundation.dart',
    'flutter/services.dart',
    'flutter/widgets.dart',
    'flutter_local_notifications',
    'nativeapi',
    'path',
    'url_launcher',
  },
  'models': {},
  'state': {'flutter/foundation.dart'},
  'ui': {'flutter/foundation.dart', 'flutter/services.dart', 'material_ui', 'provider'},
};

void main() {
  final files = [
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart')) file,
  ];

  /// The layer of a file in `lib/`; null for `main.dart` and `app.dart`, which put the layers together.
  String? layerOf(String path) => switch (p.split(p.relative(path, from: 'lib'))) {
    [final layer, _, ...] => layer,
    _ => null,
  };

  Iterable<String> importsOf(File file) =>
      RegExp("^(?:import|export) '([^']+)'", multiLine: true).allMatches(file.readAsStringSync()).map((it) => it[1]!);

  test('imports go one way between the layers', () {
    final wrong = <String>[];
    for (final file in files) {
      final layer = layerOf(file.path);
      if (layer == null) continue;
      expect(_mayImport, contains(layer), reason: '${file.path} is in a layer that has no rule');
      for (final target in importsOf(file).where((it) => !it.contains(':'))) {
        final other = layerOf(p.normalize(p.join(p.dirname(file.path), target)));
        if (other != layer && !_mayImport[layer]!.contains(other)) wrong.add('${file.path} imports $target');
      }
    }
    expect(wrong, isEmpty);
  });

  test('only the layers that need a package use it', () {
    final wrong = <String>[];
    for (final file in files) {
      final allowed = _mayUse[layerOf(file.path)];
      if (allowed == null) continue;
      for (final target in importsOf(file).where((it) => it.startsWith('package:'))) {
        final name = target.substring('package:'.length);
        final package = name.split('/').first;
        if (package != 'kinhin_schema' && !allowed.contains(package) && !allowed.contains(name)) {
          wrong.add('${file.path} imports $target');
        }
      }
    }
    expect(wrong, isEmpty);
  });
}
