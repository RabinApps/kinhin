import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/tasks_client.dart';
import '../models/task_draft.dart';
import '../models/task_template.dart';
import '../rpc/rpc_failure.dart';
import '../schema/tasks.dart';
import 'app_log.dart';
import 'task_checker.dart';

/// The form of a task: what is typed, what the daemon thinks of it, and the ways out of it.
final class TaskFormController extends ChangeNotifier {
  /// Creates the form of [draft]. It asks the daemon about it at once. A [template] fills it in.
  TaskFormController(this._client, this.draft, {this.template, this._log})
    : checker = TaskChecker(_client),
      _templateValues = template?.initialValues ?? {} {
    if (template case final template?) draft.fill(template.task(_templateValues, timeZone: draft.timeZone));
    checker.addListener(notifyListeners);
    unawaited(_look());
  }

  /// How long the user has to rest before the daemon is asked about the draft.
  static const pause = Duration(milliseconds: 400);

  final TasksClient _client;
  final AppLog? _log;

  /// What is typed. Change it with [change].
  final TaskDraft draft;

  /// The template of the gallery that the form was started from.
  final TaskTemplate? template;

  /// What the fields of the [template] hold.
  final Map<TemplateField, String> _templateValues;

  /// The check that was started in the form.
  final TaskChecker checker;

  Timer? _timer;
  int _version = 0;
  int? _checkedVersion;
  bool _saving = false;
  bool _tried = false;
  bool _analyzing = false;
  bool _disposed = false;
  TaskPreview? _preview;
  RpcFailure? _saveFailure;
  RpcFailure? _analysisFailure;
  TaskAnalysis? _analysis;
  String? _source;

  /// Whether the form is closed.
  bool get isDisposed => _disposed;

  /// What the daemon thinks of the draft; null while it has not said so.
  TaskPreview? get preview => _preview;

  /// Whether it is being saved.
  bool get isSaving => _saving;

  /// Why it was not saved. A change takes it away.
  RpcFailure? get saveFailure => _saveFailure;

  /// The file or folder that was chosen.
  String? get source => _source;

  /// Whether the daemon reads the [source].
  bool get isAnalyzing => _analyzing;

  /// What it read there.
  TaskAnalysis? get analysis => _analysis;

  /// Why it could not.
  RpcFailure? get analysisFailure => _analysisFailure;

  /// Whether the last check was of this draft. What it found says nothing about another one.
  bool get checkIsCurrent => _checkedVersion == _version;

  /// What is wrong with the draft and should be said. Nobody hears of an empty field before trying to go on.
  Set<DraftProblem> get problems => _tried ? draft.problems : const {};

  /// Why the daemon would not save the draft. It says nothing of a task that has no name or command yet.
  String? get refusal =>
      draft.problems.any((it) => it == DraftProblem.noName || it == DraftProblem.noCommand) ? null : _preview?.problem;

  /// What the [field] of the [template] holds.
  String templateValue(TemplateField field) => _templateValues[field]!;

  /// Whether the [field] of the [template] holds something that makes no task.
  bool isWrong(TemplateField field) => !field.accepts(templateValue(field));

  /// Puts [value] into the [field] of the [template], which fills the form in anew. The name stays.
  void changeTemplate(TemplateField field, String value) {
    _templateValues[field] = value;
    change((draft) => draft.fill(template!.task(_templateValues, timeZone: draft.timeZone)));
  }

  /// Whether nothing is under way, so that the draft can be saved or checked.
  bool get isFree => !_saving && !_analyzing && !checker.isRunning;

  /// Changes the draft.
  void change(void Function(TaskDraft draft) edit) {
    edit(draft);
    _version++;
    _saveFailure = null;
    _timer?.cancel();
    _timer = Timer(pause, () => unawaited(_look()));
    notifyListeners();
  }

  Future<void> _look() async {
    final version = _version;
    TaskPreview? preview;
    try {
      preview = await _client.preview(draft.task, replaces: draft.original?.name);
    } on RpcFailure {
      // Saving asks again, and then says what is wrong.
    }
    if (_disposed || version != _version) return;
    _preview = preview;
    notifyListeners();
  }

  /// Fills the form from the file or folder at [path].
  Future<void> analyze(String path) async {
    _source = path;
    _analyzing = true;
    _analysisFailure = null;
    notifyListeners();
    try {
      final analysis = await _client.analyze(path);
      if (_disposed) return;
      final earlier = _analysis;
      _analysis = analysis;
      change((draft) => draft.apply(analysis.task, earlier: earlier?.task));
    } on RpcFailure catch (failure) {
      _analysis = null;
      _analysisFailure = failure;
    }
    _analyzing = false;
    _notify();
  }

  /// Runs the draft once, without saving it.
  Future<void> check() async {
    if (!_ready()) return;
    _checkedVersion = _version;
    await checker.start(
      draft.task,
      secretValues: draft.secretValues,
      onAccepted: () {
        _forgetValues();
        unawaited(_look());
      },
    );
  }

  /// Saves the draft. True when the daemon took it.
  Future<bool> save() async {
    if (!_ready()) return false;
    _saving = true;
    notifyListeners();
    try {
      await _client.save(draft.task, replaces: draft.original?.name, secretValues: draft.secretValues);
      _forgetValues();
      return true;
    } on RpcFailure catch (failure) {
      _saveFailure = failure;
      return false;
    } finally {
      _saving = false;
      _notify();
    }
  }

  bool _ready() {
    if (!isFree) return false;
    _tried = true;
    _saveFailure = null;
    notifyListeners();
    // People put tokens in plain variables too.
    [...draft.secretValues.values, for (final row in draft.envRows) row.value].forEach(_log?.hide ?? (_) {});
    return draft.problems.isEmpty && !_templateValues.keys.any(isWrong);
  }

  /// The daemon has the values now, so the app has no more use for them.
  void _forgetValues() {
    for (final row in draft.secretRows) {
      row.value = '';
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    checker.dispose();
    super.dispose();
  }
}
