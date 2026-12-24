import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake_kinhin_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// Answers each status question only when the test says so.
final class _SlowClient implements KinhinClient {
  final List<Completer<FleetStatus>> questions = [];
  final Completer<void> stopping = Completer();
  int stops = 0;

  @override
  Future<FleetStatus> status({required bool includeUsage}) {
    questions.add(Completer());
    return questions.last.future;
  }

  @override
  Future<void> stop() {
    stops++;
    return stopping.future;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('starts by checking, then follows the fleet', () async {
    final client = FakeKinhinClient(DemoFleet.stopped);
    final fleet = FleetController(client);
    addTearDown(fleet.dispose);
    expect(fleet.state, FleetState.checking);
    expect(fleet.canAct, isFalse);
    await fleet.refresh();
    expect(fleet.state, FleetState.stopped);
    expect(fleet.canAct, isTrue);
    final starting = fleet.start();
    expect(fleet.state, FleetState.starting);
    expect(fleet.canAct, isFalse);
    await starting;
    expect(fleet.state, FleetState.running);
    await fleet.pause();
    expect(fleet.state, FleetState.paused);
    await fleet.resume();
    expect(fleet.state, FleetState.running);
    final stopping = fleet.stop();
    expect(fleet.state, FleetState.stopping);
    await stopping;
    expect(fleet.state, FleetState.stopped);
  });

  test('acts on one instance or job, and shows the result', () async {
    final fleet = FleetController(FakeKinhinClient(DemoFleet.running));
    addTearDown(fleet.dispose);
    await fleet.deleteInstance('vm-a1');
    expect(fleet.status!.records.map((record) => record.id), isNot(contains('vm-a1')));
    await fleet.pinJob('job-4');
    expect(fleet.status!.queuedJobs![1].id, 'job-4');
    await fleet.unpinJob('job-4');
    expect(fleet.status!.queuedJobs!.last.id, 'job-4');
  });

  test('keeps the last status while the daemon does not answer', () async {
    final client = FakeKinhinClient(DemoFleet.running);
    final fleet = FleetController(client);
    addTearDown(fleet.dispose);
    await fleet.refresh();
    client.failure = const DaemonNotRunning();
    await fleet.refresh();
    expect(fleet.state, FleetState.unreachable);
    expect(fleet.failure, isA<DaemonNotRunning>());
    expect(fleet.status, isNotNull);
    expect(fleet.canAct, isFalse);
    client.failure = null;
    await fleet.refresh();
    expect(fleet.state, FleetState.running);
  });

  test('a failed action throws, and is over', () async {
    final fleet = FleetController(FakeKinhinClient(DemoFleet.running));
    addTearDown(fleet.dispose);
    await expectLater(fleet.deleteInstance('nope'), throwsA(isA<DaemonRefused>()));
    expect(fleet.pending, isNull);
    expect(fleet.state, FleetState.running);
  });

  test('ignores an action while another is under way', () async {
    final client = _SlowClient();
    final fleet = FleetController(client);
    final first = fleet.stop();
    await fleet.stop();
    expect(client.stops, 1);
    expect(fleet.pending, FleetAction.stop);
    client.stopping.complete();
    await pumpEventQueue();
    client.questions.single.complete(await FakeKinhinClient(DemoFleet.stopped).status(includeUsage: false));
    await first;
    expect(fleet.pending, isNull);
    fleet.dispose();
  });

  test('drops an answer that is older than one already shown', () async {
    final client = _SlowClient();
    final fleet = FleetController(client);
    addTearDown(fleet.dispose);
    final first = fleet.refresh();
    final second = fleet.refresh();
    client.questions[1].complete(await FakeKinhinClient(DemoFleet.stopped).status(includeUsage: false));
    await second;
    client.questions[0].complete(await FakeKinhinClient(DemoFleet.running).status(includeUsage: false));
    await first;
    expect(fleet.state, FleetState.stopped);
  });

  test('says nothing after it is disposed', () async {
    final client = _SlowClient();
    final fleet = FleetController(client);
    final looking = fleet.refresh();
    final stopping = fleet.stop();
    fleet.dispose();
    client.questions.single.completeError(const DaemonNotRunning());
    client.stopping.complete();
    await looking;
    await stopping;
    expect(client.questions, hasLength(1));
  });

  test('a dismissed disk warning stays away until the next shortage', () async {
    final client = FakeKinhinClient(DemoFleet.running);
    final fleet = FleetController(client);
    addTearDown(fleet.dispose);
    await fleet.refresh();
    expect(fleet.diskPressureNotice, isNotNull);
    fleet.dismissDiskPressure();
    await fleet.refresh();
    expect(fleet.diskPressureNotice, isNull);
    client.diskPressureNotice = null;
    await fleet.refresh();
    client.diskPressureNotice = 'Again';
    await fleet.refresh();
    expect(fleet.diskPressureNotice, 'Again');
  });

  test('polls until it is disposed, slowly while the window is hidden', () {
    fakeAsync((async) {
      var changes = 0;
      final fleet = FleetController(FakeKinhinClient(DemoFleet.running))
        ..addListener(() => changes++)
        ..startPolling();
      async.elapse(const Duration(seconds: 3));
      expect(changes, 2);
      fleet.windowVisible = false;
      async.elapse(const Duration(seconds: 12));
      expect(changes, 3);
      fleet.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
