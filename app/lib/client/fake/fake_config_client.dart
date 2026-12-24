import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/config_file.dart';
import '../config_client.dart';
import 'demo_config.dart';
import 'fake_connection.dart';

/// A `config.yaml` in memory that the edits really change. It shows as JSON, which is also YAML.
final class FakeConfigClient implements ConfigClient {
  /// Creates it on [connection], with the settings of the design's frames.
  FakeConfigClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  Map<String, Object?> _settings = demoConfig();
  int _revision = 1;

  /// While set, the file does not load, for this reason.
  String? problem;

  /// Whether it is a daemon that gives the text of the file and not the settings, and cannot change it.
  bool textOnly = false;

  /// Whether something in the text is hidden.
  bool masked = false;

  /// Every text that was sent to become the file, for tests.
  final List<String> replacements = [];

  /// Looks at a text or at edited settings as the daemon would: why they must not be saved, or null.
  String? Function(Map<String, Object?> settings) check = (_) => null;

  /// Changes the file behind the app's back, like an editor does.
  set settings(Map<String, Object?> settings) {
    _settings = settings;
    _revision++;
  }

  @override
  Future<ConfigFile> read() async {
    connection.check();
    return ConfigFile(
      path: '/Users/me/.kinhin/config.yaml',
      text: const JsonEncoder.withIndent('  ').convert(_settings),
      revision: '$_revision',
      config: problem == null && !textOnly ? Config.fromJson(_settings) : null,
      problem: problem,
      masked: masked,
      editable: !textOnly,
    );
  }

  @override
  Future<ConfigFile> edit(String revision, List<ConfigEdit> edits) async {
    connection.check();
    final settings = jsonDecode(jsonEncode(_settings)) as Map<String, Object?>;
    for (final edit in edits) {
      _apply(settings, edit);
    }
    return _save(revision, settings);
  }

  @override
  Future<ConfigValidation> validate(String text) async {
    connection.check();
    final problem = _problemOf(text);
    return ConfigValidation(
      accounts: const [],
      error: problem,
      labels: const [],
      path: '/Users/me/.kinhin/config.yaml',
      runtimeRoutes: 0,
      valid: problem == null,
    );
  }

  @override
  Future<ConfigFile> replace(String revision, String text) async {
    connection.check();
    replacements.add(text);
    if (_problemOf(text) case final problem?) throw DaemonRefused(problem);
    return _save(revision, jsonDecode(text) as Map<String, Object?>);
  }

  String? _problemOf(String text) {
    try {
      final settings = jsonDecode(text) as Map<String, Object?>;
      Config.fromJson(settings);
      return check(settings);
    } on FormatException catch (error) {
      return 'config.yaml: ${error.message}';
    }
  }

  Future<ConfigFile> _save(String revision, Map<String, Object?> settings) async {
    if (revision != '$_revision') throw const ConfigChanged();
    if (_problemOf(jsonEncode(settings)) case final problem?) throw DaemonRefused(problem);
    this.settings = settings;
    problem = null;
    return read();
  }

  static void _apply(Map<String, Object?> settings, ConfigEdit edit) {
    Object? parent = settings;
    for (final (index, step) in edit.path.take(edit.path.length - 1).indexed) {
      Object? child = _child(parent, step);
      if (child == null) {
        if (edit is RemoveValue) return;
        child = edit.path[index + 1] is int ? <Object?>[] : <String, Object?>{};
        _put(parent, step, child);
      }
      parent = child;
    }
    switch ((edit, parent)) {
      case (SetValue(:final value), _):
        _put(parent, edit.path.last, value);
      case (RemoveValue(), final Map<String, Object?> map):
        map.remove(edit.path.last);
      case (RemoveValue(), final List<Object?> list):
        if ((edit.path.last as int) < list.length) list.removeAt(edit.path.last as int);
      default:
        throw DaemonRefused('config.yaml: ${edit.path.join('.')} leads through a plain value');
    }
  }

  static Object? _child(Object? parent, Object step) => switch (parent) {
    final Map<String, Object?> map => map[step],
    final List<Object?> list => list.elementAtOrNull(step as int),
    _ => throw DaemonRefused('config.yaml: $step leads through a plain value'),
  };

  static void _put(Object? parent, Object step, Object value) {
    if (parent is List<Object?>) {
      final index = step as int;
      index == parent.length ? parent.add(value) : parent[index] = value;
    } else {
      (parent! as Map<String, Object?>)[step as String] = value;
    }
  }
}
