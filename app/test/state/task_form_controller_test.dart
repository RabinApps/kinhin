import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/client/tasks_client.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A daemon that answers when the test says so.
final class _SlowDaemon implements TasksClient {
  final List<(TaskPreviewRequest, Completer<TaskPreviewReply>)> previews = [];
  final Completer<void> saved = Completer();

  @override
  Future<TaskPreviewReply> preview(TaskPreviewRequest request) {
    final answer = Completer<TaskPreviewReply>();
    previews.add((request, answer));
    return answer.future;
  }

  @override
  Future<ConfigEditReplyOutcome> save(TaskSaveRequest request) =>
      saved.future.then((_) => ConfigEditReplyOutcome.saved);

  @override
  Future<Never> noSuchMethod(Invocation invocation) async => throw const DaemonTooOld();
}

TaskPreviewReply _says(String problem) =>
    TaskPreviewReply(nextRuns: const [], storedSecrets: const [], problem: problem);

void main() {
  late HostInfo host;
  late FakeTasksClient client;
  setUp(() async {
    final all = FakeKinhinClient(DemoFleet.running);
    host = await all.host.info();
    client = all.tasks;
  });

  TaskFormController newForm() => TaskFormController(client, TaskDraft(host: host, timeZone: 'UTC'));
  void fill(TaskDraft draft) => draft
    ..name = 'report'
    ..command = './report.sh';
  void addSecret(TaskDraft draft) => draft.secretRows.single
    ..name = 'TOKEN'
    ..value = 'hunter2';

  /// Runs [body] with a form that closes at the end.
  void withForm(void Function(FakeAsync async, TaskFormController form) body) => fakeAsync((async) {
    final form = newForm();
    async.flushMicrotasks();
    body(async, form);
    if (!form.isDisposed) form.dispose();
    async.elapse(const Duration(seconds: 2));
    expect(async.pendingTimers, isEmpty);
  });

  test('asks the daemon when the user rests, and says why it would refuse', () {
    withForm((async, form) {
      expect(form.preview!.nextRuns, hasLength(3));
      form
        ..change(fill)
        ..change((draft) => draft.name = 'db-vacuum');
      async.elapse(const Duration(milliseconds: 300));
      expect(form.refusal, isNull);
      async.elapse(const Duration(milliseconds: 200));
      expect(form.refusal, contains('already exists'));
      form.change((draft) => draft.command = '');
      expect(form.refusal, isNull, reason: 'an unfinished draft is not refused');
      client.connection.failure = const DaemonNotRunning();
      async.elapse(const Duration(seconds: 1));
      expect(form.preview, isNull);
    });
  });

  test('an answer about an older draft is dropped', () {
    fakeAsync((async) {
      final form = newForm()..change(fill);
      async.flushMicrotasks();
      expect(form.preview, isNull);
      form.dispose();
    });
  });

  test('an old answer never takes the place of a newer one', () {
    fakeAsync((async) {
      final daemon = _SlowDaemon();
      final form = TaskFormController(daemon, TaskDraft(host: host, timeZone: 'UTC'))..change(fill);
      async.elapse(TaskFormController.pause);
      form.change((draft) => draft.name = 'later');
      async.elapse(TaskFormController.pause);
      expect([for (final (asked, _) in daemon.previews) asked.task.name], ['not-named-yet', 'report', 'later']);
      daemon.previews[2].$2.complete(_says('new'));
      async.flushMicrotasks();
      expect(form.refusal, 'new');
      daemon.previews[1].$2.complete(_says('old'));
      daemon.previews[0].$2.completeError(const DaemonNotRunning());
      async.flushMicrotasks();
      expect(form.refusal, 'new');
      form.dispose();
    });
  });

  test('what is saved is not told that its name is in use now', () {
    fakeAsync((async) {
      final daemon = _SlowDaemon();
      final form = TaskFormController(daemon, TaskDraft(host: host, timeZone: 'UTC'))..change(fill);
      async.elapse(TaskFormController.pause);
      form.change((draft) => draft.retries = 1);
      unawaited(form.save());
      daemon.previews.last.$2.complete(_says('already exists'));
      async.elapse(TaskFormController.pause * 2);
      expect((form.refusal, daemon.previews.length), (null, 2));
      daemon.saved.complete();
      async.flushMicrotasks();
      expect((form.isSaving, form.refusal), (false, null));
      form.dispose();
    });
  });

  group('a task that someone else changes while its form is open', () {
    ConfiguredTask stored([String name = 'nightly-backup']) => client.saved.firstWhere((it) => it.name == name);

    /// Someone else saves the task [name] with [change].
    void meanwhile(Map<String, Object?> change, {String name = 'nightly-backup'}) => unawaited(
      client.save(
        TaskSaveRequest(
          task: ConfiguredTask.fromJson({...jsonDecode(jsonEncode(stored(name))) as Map<String, Object?>, ...change}),
          replaces: name,
        ),
      ),
    );

    /// A form that sets four retries.
    TaskFormController edit({String? revision}) => TaskFormController(
      client,
      TaskDraft.edit(stored(), host: host, timeZone: 'UTC'),
      revision: revision,
    )..change((draft) => draft.retries = 4);

    bool? save(FakeAsync async, TaskFormController form) {
      bool? result;
      unawaited(form.save().then((it) => result = it));
      async.flushMicrotasks();
      return result;
    }

    Future<String?> revision() async => (await client.detail('nightly-backup')).revision;

    for (final hasRevisions in [true, false]) {
      test('is saved only after the user knows, ${hasRevisions ? 'by' : 'without'} the revision', () async {
        client.hasRevisions = hasRevisions;
        final read = await revision();
        fakeAsync((async) {
          final form = edit(revision: read);
          final notify = stored().notify;
          meanwhile({'notify': !notify});
          expect((save(async, form), '${form.saveFailure}'), (false, 'ConfigChanged'));
          expect(stored().retries, isNot(4));
          expect(save(async, form), isTrue);
          expect((stored().retries, stored().notify), (4, !notify));
          form.dispose();
        });
      });
    }

    test('is saved at once when the change was about something else', () async {
      final read = await revision();
      fakeAsync((async) {
        final form = edit(revision: read);
        meanwhile({'retries': 9}, name: 'db-vacuum');
        expect((save(async, form), form.saveFailure), (true, null));
        expect((stored().retries, stored('db-vacuum').retries), (4, 9));
        form.dispose();
      });
    });

    test('and changes again is not saved either', () async {
      final read = await revision();
      fakeAsync((async) {
        final form = edit(revision: read);
        meanwhile({'timeoutSeconds': 60});
        expect(save(async, form), isFalse);
        meanwhile({'timeoutSeconds': 120});
        expect((save(async, form), '${form.saveFailure}'), (false, 'ConfigChanged'));
        expect(stored().retries, isNot(4));
        form.dispose();
      });
    });

    test('and removes is not saved, and says so', () async {
      final read = await revision();
      fakeAsync((async) {
        final form = edit(revision: read);
        client.clear();
        expect(save(async, form), isFalse);
        expect(form.saveFailure, isA<DaemonRefused>());
        form.dispose();
      });
    });
  });

  test('a form that is closed forgets the values', () {
    withForm((async, form) {
      form.change(addSecret);
      form.dispose();
      expect(form.draft.secretRows.single.value, isEmpty);
    });
  });

  test('says what is missing after the first try, then saves', () {
    withForm((async, form) {
      expect(form.problems, isEmpty);
      bool? saved;
      unawaited(form.save().then((it) => saved = it));
      async.flushMicrotasks();
      expect((saved, form.problems.length), (false, 2));
      form.change(fill);
      unawaited(form.save().then((it) => saved = it));
      expect((form.isSaving, form.isFree), (true, false));
      unawaited(form.save());
      async.flushMicrotasks();
      expect((saved, client.saved.where((task) => task.name == 'report').length), (true, 1));
    });
  });

  test('a typed secret goes to the daemon once and is forgotten', () {
    withForm((async, form) {
      form
        ..change(fill)
        ..change(addSecret);
      client.connection.failOnce = const DaemonRefused('config.yaml is read-only');
      unawaited(form.save());
      async.flushMicrotasks();
      expect('${form.saveFailure}', contains('read-only'));
      expect(form.draft.secretRows.single.value, 'hunter2', reason: 'the user can try again');
      expect(client.secrets.containsKey('report-TOKEN'), isFalse);
      unawaited(form.save());
      async.flushMicrotasks();
      expect((form.saveFailure, form.draft.secretRows.single.value), (null, ''));
      expect(client.secrets['report-TOKEN'], 'hunter2');
    });
  });

  test('the log of the app hides a typed secret', () async {
    final log = AppLog();
    final form = TaskFormController(
      client,
      TaskDraft(host: host, timeZone: 'UTC'),
      log: log,
    );
    addTearDown(form.dispose);
    form
      ..change(fill)
      ..change((draft) {
        addSecret(draft);
        draft.secretRows.single.value = 'correct horse';
        draft.envRows.add(EnvRow(name: 'URL', value: 'battery staple'));
      });
    await form.save();
    log.warn('tasks', 'refused: correct horse, battery staple');
    expect(log.entries.single.message, 'refused: [REDACTED], [REDACTED]');
  });

  test('a check runs the draft unsaved, and says nothing about a changed one', () {
    withForm((async, form) {
      unawaited(form.check());
      expect((form.checker.isRunning, form.problems.length), (false, 2));
      form
        ..change(fill)
        ..change(addSecret);
      client.holdChecks = true;
      unawaited(form.check());
      async.flushMicrotasks();
      expect(form.isFree, isFalse);
      expect(client.checked!.secretValues!.single.secret, 'hunter2');
      expect(client.secrets.containsKey('report-TOKEN'), isFalse, reason: 'a check stores nothing');
      expect(form.draft.secretRows.single.value, 'hunter2', reason: 'saving needs it still');
      client.holdChecks = false;
      async.elapse(const Duration(seconds: 1));
      expect((form.isFree, form.checkIsCurrent, form.checker.report!.exitCode), (true, true, 127));
      expect(client.saved.any((task) => task.name == 'report'), isFalse);
      form.change((draft) => draft.command = 'other');
      expect(form.checkIsCurrent, isFalse);
    });
  });

  test('closing the form stops its check', () {
    withForm((async, form) {
      client.holdChecks = true;
      form.change(fill);
      unawaited(form.check());
      async.flushMicrotasks();
      expect(client.checked!.secretValues, isNull);
      form.dispose();
      async.flushMicrotasks();
      // It is over: the daemon has nothing left to cancel.
      expect(client.cancel('check-1'), throwsA(isA<DaemonRefused>()));
      async.flushMicrotasks();
    });
  });

  test('a chosen source fills the draft in, and the next one replaces it', () {
    withForm((async, form) {
      unawaited(form.analyze('/web'));
      expect((form.isAnalyzing, form.source), (true, '/web'));
      async.flushMicrotasks();
      expect((form.isAnalyzing, form.draft.name, form.analysis!.tools.length), (false, 'web-app', 3));
      client.analysis = TaskAnalyzeReply(
        task: taskWith(name: 'api', run: 'go test'),
        languages: const [],
        tools: const [],
        warnings: const [],
      );
      unawaited(form.analyze('/api'));
      async.flushMicrotasks();
      expect(form.draft.name, 'api');
      client.connection.failOnce = const DaemonRefused('cannot read it');
      unawaited(form.analyze('/gone'));
      async.flushMicrotasks();
      expect(form.analysis, isNull);
      expect('${form.analysisFailure}', contains('cannot read it'));
      expect(form.draft.command, 'go test');
    });
  });

  test('a form that closes early hears of nothing', () {
    withForm((async, form) {
      form.change(fill);
      unawaited(form.save());
      unawaited(form.analyze('/web'));
      form.dispose();
      async.flushMicrotasks();
      expect((form.isDisposed, form.analysis), (true, null));
    });
  });
}
