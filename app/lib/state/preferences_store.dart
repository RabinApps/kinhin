import 'dart:convert';
import 'dart:io';

/// Keeps the app's preferences between runs.
abstract interface class PreferencesStore {
  /// What was written last. Empty when there is nothing, or nothing that can be read.
  Map<String, Object?> read();

  /// Replaces it. Throws a [FileSystemException] when that fails, and then the old values are still there.
  void write(Map<String, Object?> values);
}

/// A JSON file in kinhin's support directory.
final class FilePreferencesStore implements PreferencesStore {
  /// Creates the store in [directory], which is made with the first write.
  FilePreferencesStore(Directory directory) : _file = File.fromUri(directory.absolute.uri.resolve(fileName));

  /// The file's name.
  static const fileName = 'app-preferences.json';

  final File _file;

  @override
  Map<String, Object?> read() {
    try {
      return jsonDecode(_file.readAsStringSync()) as Map<String, Object?>;
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    } on TypeError {
      // JSON, but not an object.
      return {};
    }
  }

  @override
  void write(Map<String, Object?> values) {
    _file.parent.createSync(recursive: true);
    // A crash in the middle leaves the old file as it was.
    File('${_file.path}.tmp')
      ..writeAsStringSync(jsonEncode(values), flush: true)
      ..renameSync(_file.path);
  }
}

/// Preferences that end with the program, for tests.
final class MemoryPreferencesStore implements PreferencesStore {
  /// Creates the store with [values].
  MemoryPreferencesStore([this.values = const {}]);

  /// What was written last.
  Map<String, Object?> values;

  @override
  Map<String, Object?> read() => {...values};

  @override
  void write(Map<String, Object?> values) => this.values = {...values};
}
