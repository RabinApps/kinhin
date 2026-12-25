import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/config_file.dart';
import '../config_client.dart';
import 'demo_config.dart';
import 'fake_config_edits.dart';
import 'fake_connection.dart';

/// A `config.yaml` in memory that the edits really change, by the rules of the daemon. It shows as JSON, which is also YAML.
final class FakeConfigClient implements ConfigClient {
  /// Creates it on [connection], with the settings of the design's frames.
  FakeConfigClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  static const _path = '/Users/me/.kinhin/config.yaml';

  Map<String, Object?> _settings = demoConfig();
  int _revision = 1;

  /// While set, the file does not load, for this reason.
  String? problem;

  /// Whether the settings can be read although the file has a [problem]. An edit is saved then, and the problem stays.
  bool isReadable = false;

  /// Whether there is no file yet. The first edit makes it.
  bool isMissing = false;

  /// Whether it is a daemon that gives the text of the file and not the settings, and cannot change it.
  bool textOnly = false;

  /// Whether something in the text is hidden.
  bool masked = false;

  /// While set, the fleet does not take a new file that is saved, for this reason.
  String? reloadProblem;

  String? _refused;

  /// Why the fleet does not run with the file as it is, which its status warns about; null when it does.
  String? get notInUse => problem ?? _refused;

  /// The fleet starts again, with the file as it is.
  void onFleetStarted() {
    _refused = null;
    isChanged = false;
  }

  /// Every edit that was sent, for tests.
  final List<ConfigEdit> edits = [];

  /// Every text that was sent to become the file, for tests.
  final List<String> replacements = [];

  /// Looks at a text or at edited settings as the daemon would: why they must not be saved, or null.
  String? Function(Map<String, Object?> settings) check = (_) => null;

  /// Changes the file behind the app's back, like an editor does.
  set settings(Map<String, Object?> settings) {
    _settings = settings;
    _revision++;
  }

  /// Whether the file was changed behind the app's back and the fleet does not use it yet.
  bool isChanged = false;

  @override
  Future<void> reload() async {
    connection.check();
    if (reloadProblem case final problem?) throw DaemonRefused('reload failed: $problem');
    isChanged = false;
    _refused = null;
  }

  @override
  Future<ConfigFile> read() async {
    connection.check();
    if (isMissing) {
      return const ConfigFile(path: _path, text: '', revision: 'none', problem: 'there is no config file yet');
    }
    return ConfigFile(
      path: _path,
      text: const JsonEncoder.withIndent('  ').convert(_settings),
      revision: '$_revision',
      config: (problem == null || isReadable) && !textOnly ? Config.fromJson(_settings) : null,
      problem: problem,
      masked: masked,
      editable: !textOnly,
    );
  }

  @override
  Future<SavedConfig> edit(String revision, List<ConfigEdit> edits) async {
    _checkCall(revision);
    this.edits.addAll(edits);
    final settings = jsonDecode(jsonEncode(isMissing ? demoSetupConfig() : _settings)) as Map<String, Object?>;
    applyEdits(settings, edits);
    return _save(settings);
  }

  @override
  Future<ConfigValidation> validate(String text) async {
    connection.check();
    final problem = _problemOf(text);
    return ConfigValidation(
      accounts: const [],
      error: problem,
      labels: const [],
      path: _path,
      runtimeRoutes: 0,
      valid: problem == null,
    );
  }

  @override
  Future<SavedConfig> replace(String revision, String text) async {
    _checkCall(revision);
    replacements.add(text);
    if (_problemOf(text) case final problem?) throw DaemonRefused(problem);
    return _save(jsonDecode(text) as Map<String, Object?>);
  }

  void _checkCall(String revision) {
    connection.check();
    if (textOnly) throw const DaemonTooOld();
    if (revision != (isMissing ? 'none' : '$_revision')) throw const ConfigChanged();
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

  Future<SavedConfig> _save(Map<String, Object?> settings) async {
    if (_problemOf(jsonEncode(settings)) case final problem?) throw DaemonRefused(problem);
    final isChanged = isMissing || problem != null || jsonEncode(settings) != jsonEncode(_settings);
    if (isChanged) {
      this.settings = settings;
      _refused = reloadProblem;
    }
    isMissing = false;
    if (!isReadable) problem = null;
    return SavedConfig(await read(), isChanged: isChanged, reloadProblem: isChanged ? reloadProblem : null);
  }
}
