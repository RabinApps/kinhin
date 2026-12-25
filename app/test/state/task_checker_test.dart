import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_tasks_client.dart';
import 'package:kinhin_app/client/tasks_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/task_checker.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A daemon that says the id of a check when the test does.
final class _SlowDaemon implements TasksClient {
  final Completer<String> id = Completer();
  final List<String> cancelled = [];

  @override
  Future<String> check(TaskCheckRequest request) => id.future;

  @override
  Future<void> cancel(String id) async => cancelled.add(id);

  @override
  Future<TaskCheckResult?> checkReport(String id) async => null;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final request = TaskCheckRequest(
    task: taskWith(name: 'new', run: 'pnpm test'),
  );
  late FakeTasksClient client;
  late TaskChecker checker;
  setUp(() {
    client = FakeTasksClient(FakeConnection())..holdChecks = true;
    checker = TaskChecker(client);
  });

  /// Runs [body] while a check is going.
  void whileChecking(void Function(FakeAsync async) body) => fakeAsync((async) {
    unawaited(checker.start(request));
    async.flushMicrotasks();
    expect(checker.isRunning, isTrue);
    body(async);
    async.elapse(const Duration(seconds: 2));
    expect(async.pendingTimers, isEmpty);
  });

  test('waits for the report, also while the daemon is away, and says that it is', () {
    whileChecking((async) {
      unawaited(
        checker.start(
          TaskCheckRequest(
            task: taskWith(name: 'second', run: 'true'),
          ),
        ),
      );
      async.elapse(const Duration(seconds: 3));
      expect((checker.isRunning, client.checked!.task.name), (true, 'new'), reason: 'a check is never started twice');
      expect(checker.silence, isNull);
      client.connection.failure = const DaemonNotRunning();
      async.elapse(const Duration(seconds: 3));
      expect((checker.isRunning, checker.failure), (true, null));
      expect(checker.silence, isA<DaemonNotRunning>());
      client.connection.failure = null;
      async.elapse(const Duration(seconds: 1));
      expect((checker.isRunning, checker.silence), (true, null));
      client.holdChecks = false;
      async.elapse(const Duration(seconds: 1));
      expect((checker.isRunning, checker.report!.passed, checker.report!.exitCode), (false, false, 127));
    });
  });

  test('ends with the reason when the daemon does not take the check, or has forgotten it', () {
    fakeAsync((async) {
      client.connection.failOnce = const DaemonRefused('no room');
      unawaited(checker.start(request));
      async.flushMicrotasks();
      expect(checker.isRunning, isFalse);
      expect('${checker.failure}', contains('no room'));
    });
    whileChecking((async) {
      expect(checker.failure, isNull);
      client.connection.failOnce = const DaemonRefused('unknown check');
      async.elapse(const Duration(seconds: 1));
      expect(checker.isRunning, isFalse);
      expect(checker.failure, isA<DaemonRefused>());
    });
  });

  test('stops the check, whose report says so', () {
    whileChecking((async) {
      unawaited(checker.stop());
      expect(checker.isStopping, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect((checker.isRunning, checker.isStopping), (false, false));
      expect(checker.report!.runStatus, TaskRunRecordStatus.cancelled);
      unawaited(checker.stop());
      expect(checker.isStopping, isFalse, reason: 'there is nothing to stop');
    });
  });

  test('stops a check that was started and has no id yet', () {
    fakeAsync((async) {
      final daemon = _SlowDaemon();
      final checker = TaskChecker(daemon);
      unawaited(checker.start(request));
      unawaited(checker.stop());
      unawaited(checker.stop());
      async.flushMicrotasks();
      expect(daemon.cancelled, isEmpty);
      // Also when nobody looks at it any more.
      checker.dispose();
      daemon.id.complete('c1');
      async.flushMicrotasks();
      expect(daemon.cancelled, ['c1']);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('one that ends while it is stopped has its own result', () {
    whileChecking((async) {
      client.connection.failOnce = const DaemonRefused("no run 'c1' is going in the daemon");
      client.holdChecks = false;
      unawaited(checker.stop());
      async.elapse(const Duration(seconds: 1));
      expect((checker.failure, checker.report!.exitCode), (null, 127));
    });
  });

  test('a daemon that is gone has nothing to stop', () {
    whileChecking((async) {
      client.connection.failure = const DaemonNotRunning();
      unawaited(checker.stop());
      async.elapse(const Duration(seconds: 1));
      expect((checker.isRunning, checker.report), (false, null));
      expect(checker.failure, isA<DaemonNotRunning>());
    });
  });

  test('one that did not hear it can be asked again', () {
    whileChecking((async) {
      client.connection.failOnce = const DaemonTimedOut(Duration(seconds: 5));
      unawaited(checker.stop());
      async.flushMicrotasks();
      expect((checker.isRunning, checker.isStopping), (true, false));
      expect(checker.silence, isA<DaemonTimedOut>());
      unawaited(checker.stop());
      async.elapse(const Duration(seconds: 1));
      expect(checker.report!.runStatus, TaskRunRecordStatus.cancelled);
    });
  });

  test('stops waiting when nobody looks any more', () {
    whileChecking((async) => checker.dispose());
  });
}
