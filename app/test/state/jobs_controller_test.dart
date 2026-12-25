import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_jobs_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/state/jobs_controller.dart';

void main() {
  const request = JobRequest(JobKind.buildImage);
  late FakeJobsClient client;
  late JobsController jobs;
  setUp(() {
    client = FakeJobsClient(FakeConnection())..output[JobKind.buildImage] = ['one', 'two', 'three'];
    jobs = JobsController(client);
  });

  test('follows a job to its end, one per place', () {
    fakeAsync((async) {
      unawaited(jobs.start('tart', request));
      unawaited(jobs.start('tart', request));
      async.flushMicrotasks();
      expect(client.requests, hasLength(1));
      expect((jobs['tart']!.lines.join(' '), jobs['tart']!.isRunning), ('one', true));
      expect(jobs['docker'], isNull);
      jobs.dismiss('tart');
      expect(jobs['tart'], isNotNull, reason: 'a running job cannot be dismissed');
      async.elapse(const Duration(seconds: 2));
      expect((jobs['tart']!.lines.join(' '), jobs['tart']!.state), ('one two three', JobState.succeeded));
      expect(jobs['tart']!.request, request);
      unawaited(jobs.cancel('tart'));
      jobs.dismiss('tart');
      expect(jobs['tart'], isNull);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('says why a job failed, and stops one', () {
    fakeAsync((async) {
      client.errors[JobKind.buildImage] = 'no space';
      unawaited(jobs.start(#a, request));
      async.elapse(const Duration(seconds: 3));
      expect((jobs[#a]!.state, jobs[#a]!.error), (JobState.failed, 'no space'));
      unawaited(jobs.start(#b, request));
      async.flushMicrotasks();
      unawaited(jobs.cancel(#b));
      async.elapse(const Duration(seconds: 1));
      expect(jobs[#b]!.state, JobState.cancelled);
    });
  });

  test('keeps asking while the daemon is away, and forgets a job that never started', () {
    fakeAsync((async) {
      unawaited(jobs.start(#a, request));
      async.flushMicrotasks();
      client.connection.failure = const DaemonNotRunning();
      async.elapse(const Duration(seconds: 1));
      expect(jobs[#a]!.failure, isA<DaemonNotRunning>());
      expect(jobs[#a]!.isRunning, isTrue);
      client.connection.failure = null;
      async.elapse(const Duration(seconds: 1));
      expect(jobs[#a]!.failure, isNull);
      client.connection.failOnce = const DaemonRefused('busy');
      expect(jobs.start(#b, request), throwsA(isA<DaemonRefused>()));
      async.flushMicrotasks();
      expect(jobs[#b], isNull);
    });
  });

  test('a daemon that was started again does not know the job any more, and that ends it', () {
    fakeAsync((async) {
      unawaited(jobs.start(#a, request));
      async.flushMicrotasks();
      client.connection.failOnce = const DaemonRefused("no job matches '1'");
      async.elapse(const Duration(seconds: 1));
      expect((jobs[#a]!.state, jobs[#a]!.error), (JobState.failed, "no job matches '1'"));
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('finds work that nobody here follows, once', () {
    fakeAsync((async) {
      Object? found;
      void look() => unawaited(jobs.look((request) => request.kind).then((place) => found = place));
      look();
      async.flushMicrotasks();
      expect(found, isNull, reason: 'there is none');
      unawaited(client.start(request));
      look();
      async.flushMicrotasks();
      expect(found, JobKind.buildImage);
      expect(jobs[found!]!.lines, ['one']);
      look();
      async.flushMicrotasks();
      expect(found, JobKind.buildImage, reason: 'it is followed already, and goes on');
      async.elapse(const Duration(seconds: 2));
      expect((jobs[JobKind.buildImage]!.state, jobs[JobKind.buildImage]!.lines.length), (JobState.succeeded, 3));
      client.connection.failOnce = const DaemonTooOld();
      look();
      async.flushMicrotasks();
      expect(found, isNull);
    });
  });

  test('keeps the newest lines, and is quiet after it is disposed', () {
    fakeAsync((async) {
      client.output[JobKind.buildImage] = [for (var i = 0; i < 502; i++) '$i'];
      unawaited(jobs.start(#a, request));
      async.elapse(const Duration(seconds: 501));
      expect((jobs[#a]!.lines.length, jobs[#a]!.lines.first), (JobsController.keptLines, '2'));
      unawaited(jobs.start(#b, request));
      jobs.dispose();
      async.elapse(const Duration(seconds: 5));
      expect(async.pendingTimers, isEmpty);
    });
  });
}
