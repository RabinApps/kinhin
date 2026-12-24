import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/task_form_controller.dart';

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
      expect((form.isFree, form.draft.secretRows.single.value), (false, ''));
      expect(form.preview!.storedSecrets, {'report-TOKEN'});
      client.holdChecks = false;
      async.elapse(const Duration(seconds: 1));
      expect((form.isFree, form.checkIsCurrent, form.checker.report!.exitCode), (true, true, 127));
      expect(client.saved.any((task) => task.name == 'report'), isFalse);
      form.change((draft) => draft.command = 'other');
      expect(form.checkIsCurrent, isFalse);
    });
  });

  test('a chosen source fills the draft in, and the next one replaces it', () {
    withForm((async, form) {
      unawaited(form.analyze('/web'));
      expect((form.isAnalyzing, form.source), (true, '/web'));
      async.flushMicrotasks();
      expect((form.isAnalyzing, form.draft.name, form.analysis!.tools.length), (false, 'web-app', 3));
      client.analysis = const TaskAnalysis(
        task: TaskDefinition(name: 'api', run: 'go test'),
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
