import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/task_checker.dart';

void main() {
  const task = TaskDefinition(name: 'new', run: 'pnpm test');
  late FakeTasksClient client;
  late TaskChecker checker;
  setUp(() {
    client = FakeTasksClient(FakeConnection());
    checker = TaskChecker(client);
  });

  test('waits for the report, also while the daemon is away', () {
    fakeAsync((async) {
      client.holdChecks = true;
      var accepted = 0;
      unawaited(checker.start(task, onAccepted: () => accepted++));
      unawaited(checker.start(task, onAccepted: () => accepted++));
      async.elapse(const Duration(seconds: 3));
      expect((checker.isRunning, accepted), (true, 1), reason: 'a check is never started twice');
      client.connection.failure = const DaemonNotRunning();
      async.elapse(const Duration(seconds: 3));
      expect((checker.isRunning, checker.failure), (true, null));
      client
        ..connection.failure = null
        ..holdChecks = false;
      async.elapse(const Duration(seconds: 1));
      expect((checker.isRunning, checker.report!.succeeded, checker.report!.exitCode), (false, false, 127));
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('ends with the reason when the daemon does not take the check, or has forgotten it', () {
    fakeAsync((async) {
      client.connection.failOnce = const DaemonRefused('no room');
      var accepted = false;
      unawaited(checker.start(task, onAccepted: () => accepted = true));
      async.flushMicrotasks();
      expect((checker.isRunning, accepted), (false, false));
      expect('${checker.failure}', contains('no room'));

      client.holdChecks = true;
      unawaited(checker.start(task));
      async.flushMicrotasks();
      expect(checker.failure, isNull);
      client.connection.failOnce = const DaemonRefused('unknown check');
      async.elapse(const Duration(seconds: 1));
      expect(checker.isRunning, isFalse);
      expect(checker.failure, isA<DaemonRefused>());
    });
  });

  test('stops waiting when nobody looks any more', () {
    fakeAsync((async) {
      client.holdChecks = true;
      unawaited(checker.start(task));
      async.flushMicrotasks();
      checker.dispose();
      async.elapse(const Duration(seconds: 2));
      expect(async.pendingTimers, isEmpty);
    });
  });
}
