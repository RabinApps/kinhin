import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/tasks_client.dart';
import '../models/task_draft.dart';
import '../models/task_template.dart';
import '../rpc/rpc_failure.dart';
import '../schema/tasks.dart';
import 'app_log.dart';
import 'task_checker.dart';

/// The form of a task: what is typed, what the daemon thinks of it, and the ways out of it.
final class TaskFormController extends ChangeNotifier {
  /// Creates the form of [draft]. It asks the daemon about it at once. A [template] fills it in. The [_revision] is that
  /// of the config that a changed task was read from.
  TaskFormController(this._client, this.draft, {this.template, this._revision, this._log})
    : checker = TaskChecker(_client),
      _templateValues = template?.initialValues ?? {} {
    if (template case final template?) draft.fill(template.task(_templateValues, timeZone: draft.timeZone));
    checker.addListener(_notify);
    unawaited(_look());
  }

  /// How long the user has to rest before the daemon is asked about the draft.
  static const pause = Duration(milliseconds: 400);

  final TasksClient _client;
  final AppLog? _log;
  String? _revision;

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
  int _lastLook = 0;
  int? _checkedVersion;
  bool _saving = false;
  bool _tried = false;
  bool _analyzing = false;
  bool _disposed = false;
  TaskPreviewReply? _preview;
  RpcFailure? _saveFailure;
  RpcFailure? _analysisFailure;
  TaskAnalyzeReply? _analysis;
  String? _source;

  /// Whether the form is closed.
  bool get isDisposed => _disposed;

  /// What the daemon thinks of the draft; null while it has not said so.
  TaskPreviewReply? get preview => _preview;

  /// Whether it is being saved.
  bool get isSaving => _saving;

  /// Why it was not saved. A change takes it away.
  RpcFailure? get saveFailure => _saveFailure;

  /// The file or folder that was chosen.
  String? get source => _source;

  /// Whether the daemon reads the [source].
  bool get isAnalyzing => _analyzing;

  /// What it read there.
  TaskAnalyzeReply? get analysis => _analysis;

  /// Why it could not.
  RpcFailure? get analysisFailure => _analysisFailure;

  /// Whether the last check was of this draft. What it found says nothing about another one.
  bool get checkIsCurrent => _checkedVersion == _version;

  /// What is wrong with the draft and should be said. Nobody hears of an empty field before trying to go on.
  Set<DraftProblem> get problems => _tried ? draft.problems : const {};

  /// Why the daemon would not save the draft. It is not said of a draft that the user has not finished.
  String? get refusal =>
      draft.problems.any(
        (it) => it == DraftProblem.noName || it == DraftProblem.noCommand || it == DraftProblem.noInterval,
      )
      ? null
      : _preview?.problem;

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
    _stopLooking();
    _timer = Timer(pause, () => unawaited(_look()));
    notifyListeners();
  }

  /// Asks no more, and drops the answer that may be under way.
  void _stopLooking() {
    _timer?.cancel();
    _lastLook++;
  }

  Future<void> _look() async {
    final look = ++_lastLook;
    TaskPreviewReply? preview;
    try {
      preview = await _client.preview(TaskPreviewRequest(task: draft.previewed, replaces: draft.original?.name));
    } on RpcFailure {
      // Saving asks again, and then says what is wrong.
    }
    if (_disposed || look != _lastLook) return;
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
      _analysis = analysis;
      change((draft) => draft.apply(analysis.task));
    } on RpcFailure catch (failure) {
      _analysis = null;
      _analysisFailure = failure;
    }
    _analyzing = false;
    _notify();
  }

  /// Runs the draft once, without saving it. The daemon gets the typed secrets for this run and does not store them, so
  /// they stay in the form until the task is saved.
  Future<void> check() async {
    if (!_ready()) return;
    _checkedVersion = _version;
    await checker.start(TaskCheckRequest(task: draft.task, replaces: draft.original?.name, secretValues: _typedValues));
  }

  /// Saves the draft. True when the daemon took it. A task that someone else changed since the form was opened is saved
  /// only the second time, after the user was told ([ConfigChanged]).
  Future<bool> save() async {
    if (!_ready()) return false;
    _saving = true;
    // Once it is saved, a new task would be told that its name is in use.
    _stopLooking();
    notifyListeners();
    try {
      // A daemon from before the revisions cannot tell.
      if (_revision == null && await _hasChanged()) throw const ConfigChanged();
      var outcome = await _send();
      // The whole file has one revision, so the change may be about something else.
      if (outcome == ConfigEditReplyOutcome.conflict && !await _hasChanged()) outcome = await _send();
      if (outcome == ConfigEditReplyOutcome.conflict) throw const ConfigChanged();
      _forgetValues();
      return true;
    } on RpcFailure catch (failure) {
      _saveFailure = failure;
      if (!_disposed) unawaited(_look());
      return false;
    } finally {
      _saving = false;
      _notify();
    }
  }

  Future<ConfigEditReplyOutcome> _send() => _client.save(
    TaskSaveRequest(task: draft.task, replaces: draft.original?.name, revision: _revision, secretValues: _typedValues),
  );

  List<TaskSecretValue>? get _typedValues => switch (draft.secretValues) {
    [] => null,
    final values => values,
  };

  /// Reads the changed task again: whether it is no longer the one that the form was filled in with. The draft then goes
  /// on from what it is now.
  Future<bool> _hasChanged() async {
    final original = draft.original;
    if (original == null) return false;
    final now = await _client.detail(original.name);
    _revision = now.revision;
    if (now.summary.task.isSameAs(original)) return false;
    draft.rebase(now.summary.task);
    return true;
  }

  bool _ready() {
    if (!isFree) return false;
    _tried = true;
    _saveFailure = null;
    notifyListeners();
    // People put tokens in plain variables too.
    [
      for (final it in draft.secretValues) it.secret,
      for (final row in draft.envRows) row.value,
    ].forEach(_log?.hide ?? (_) {});
    return draft.problems.isEmpty && !_templateValues.keys.any(isWrong);
  }

  /// The app has no more use for the values: the daemon has stored them, or the form is closed.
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
    _stopLooking();
    // Nobody could stop it later: a task that is not saved has no page.
    unawaited(checker.stop());
    _forgetValues();
    checker.dispose();
    super.dispose();
  }
}
