import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/daemon_controller.dart';
import 'package:kinhin_app/state/daemon_problem.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/settings_controller.dart';

void main() {
  late FakeKinhinClient client;
  late FleetController fleet;
  late SettingsController settings;
  late DaemonController daemon;
  late AppLog log;
  late List<bool> prepared;
  DaemonProblem? obstacle;

  /// Makes the app's objects on [client]; they belong to the zone of the test.
  void make() {
    log = AppLog();
    prepared = [];
    obstacle = null;
    fleet = FleetController(client, log: log);
    settings = SettingsController(
      client.settings,
      JobsController(client.jobs),
      AppPreferences(MemoryPreferencesStore()),
      [fleet],
      log: log,
    );
    daemon = DaemonController(
      fleet,
      settings,
      prepare: ({required hasDaemon}) async {
        prepared.add(hasDaemon);
        return obstacle;
      },
      log: log,
    );
  }

  /// Runs [body] with a clock that only moves when it says so.
  void timed(void Function(FakeAsync time) body) => fakeAsync((time) {
    make();
    body(time);
    time.flushTimers();
  });

  setUp(() => client = FakeKinhinClient(DemoFleet.running));

  /// A machine without a daemon.
  void remove() {
    client
      ..failure = const DaemonNotRunning()
      ..settings.daemonInstalled = false;
  }

  group('a launch', () {
    test('attaches to the daemon that answers', () async {
      make();
      await daemon.launch(installs: true);
      expect((fleet.value != null, daemon.problem, daemon.step), (true, null, DaemonStep.none));
      expect(prepared, [true]);
      expect(settings.value, isNotNull);
    });

    test('installs the daemon where none is', () async {
      remove();
      make();
      final steps = <DaemonStep>{};
      daemon.addListener(() => steps.add(daemon.step));
      await daemon.launch(installs: true);
      expect(prepared, [false]);
      expect(steps, {DaemonStep.waiting, DaemonStep.installing, DaemonStep.none});
      expect((client.settings.daemonInstalled, fleet.failure, daemon.isBusy), (true, null, false));
    });

    test('of a debug build only looks', () async {
      remove();
      make();
      await daemon.launch(installs: false);
      expect((client.settings.daemonInstalled, daemon.problem, prepared.length), (false, null, 0));
      client
        ..failure = null
        ..settings.mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2', fix: MismatchFix.restart);
      await daemon.launch(installs: false);
      expect(client.settings.mismatch, isNotNull, reason: 'it is the daemon of an installed kinhin');
    });

    test('installs nothing without the CLI, or from a disk image', () async {
      remove();
      for (final cli in [AppCli.missing, AppCli.needsMove]) {
        client.settings.cli = cli;
        make();
        await daemon.launch(installs: true);
        expect((client.settings.daemonInstalled, daemon.canStart), (false, false));
      }
    });

    test('waits for a daemon that is starting, instead of replacing it', () {
      client
        ..failure = const DaemonNotRunning()
        ..settings.daemonStarting = true;
      timed((time) {
        unawaited(daemon.launch(installs: true));
        time.elapse(const Duration(seconds: 20));
        expect((daemon.step, daemon.canStart), (DaemonStep.waiting, false));
        client.failure = null;
        time.elapse(const Duration(seconds: 1));
        expect((daemon.step, daemon.problem, prepared.length), (DaemonStep.none, null, 0));
      });
    });

    test('gives up after a minute, and is glad when it answers later', () {
      client
        ..failure = const DaemonNotRunning()
        ..settings.daemonStarting = true;
      timed((time) {
        unawaited(daemon.launch(installs: true));
        time.elapse(const Duration(seconds: 61));
        expect(daemon.problem, isA<DaemonStillStarting>());
        unawaited(fleet.refresh());
        time.flushMicrotasks();
        expect(daemon.problem, isNotNull);
        client.failure = null;
        unawaited(fleet.refresh());
        time.flushMicrotasks();
        expect(daemon.problem, isNull);
      });
    });

    test('restarts the daemon of the version before, once the app was updated', () async {
      client.settings.mismatch = const DaemonMismatch(daemonVersion: '1', appVersion: '2', fix: MismatchFix.restart);
      make();
      await daemon.launch(installs: true);
      expect(client.settings.mismatch, isNull);
      expect(log.entries.map((it) => it.message), contains('daemon runs 1, kinhin is 2; restarting it'));
    });

    test('leaves the daemon of another copy, and one that cannot be restarted', () async {
      client.settings.mismatch = const DaemonMismatch(appVersion: '2', fix: MismatchFix.reinstall);
      make();
      await daemon.launch(installs: true);
      expect(client.settings.mismatch, isNotNull);
      client.settings.mismatch = const DaemonMismatch(appVersion: '2', fix: MismatchFix.restart);
      await settings.refresh();
      client.settings.cliTime = const Duration(milliseconds: 100);
      final launch = daemon.launch(installs: true);
      await pumpEventQueue();
      client.settings.cliProblem = 'it hangs';
      await launch;
      expect(daemon.problem, isNull, reason: 'the fleet works, and the banner has a button');
      expect(log.entries.last.level, 'error');
    });
  });

  group('an install', () {
    test('that fails says why, and can be tried again', () async {
      remove();
      make();
      await settings.refresh();
      client.settings.cliProblem = 'launchctl failed';
      await daemon.start();
      final problem = daemon.problem! as DaemonNotStarted;
      expect((problem.failure! as DaemonRefused).message, 'launchctl failed');
      client.settings.cliProblem = null;
      await daemon.start();
      expect(daemon.problem, isNull);
    });

    test('is not made when the fleet would start against the will of the user', () async {
      remove();
      make();
      obstacle = const AutostartNotWritten('read-only');
      await daemon.start();
      expect(daemon.problem, obstacle);
      expect(client.settings.daemonInstalled, isFalse);
    });

    test('of a daemon that ends at once gives its last error', () {
      client.settings.daemonError = '[daemon] token my-secret-word was refused';
      timed((time) {
        log.hide('my-secret-word');
        remove();
        // The CLI is content, and the daemon does not come.
        client.settings.endsAtOnce = true;
        unawaited(daemon.start());
        time.elapse(const Duration(seconds: 61));
        final problem = daemon.problem! as DaemonNotStarted;
        expect(problem.failure, isNull);
        expect(problem.lastError, allOf(startsWith('[daemon] token'), isNot(contains('my-secret-word'))));
        client.settings.daemonError = null;
        unawaited(daemon.start());
        time.elapse(const Duration(seconds: 61));
        expect((daemon.problem! as DaemonNotStarted).lastError, isNull);
      });
    });

    test('is stopped by the user, without a problem', () {
      remove();
      client.settings.cliTime = const Duration(seconds: 50);
      timed((time) {
        unawaited(daemon.start());
        time.elapse(const Duration(seconds: 3));
        expect((daemon.isBusy, settings.isChangingDaemon), (true, true));
        // A second one does nothing.
        unawaited(daemon.start());
        daemon.cancel();
        time.elapse(const Duration(seconds: 2));
        expect((daemon.isBusy, daemon.problem, client.settings.daemonInstalled), (false, null, false));
      });
    });

    test('ends with the app', () {
      remove();
      timed((time) {
        client.settings.endsAtOnce = true;
        unawaited(daemon.start());
        time.elapse(const Duration(seconds: 3));
        daemon.dispose();
        time.elapse(const Duration(seconds: 2));
        expect(time.periodicTimerCount + time.nonPeriodicTimerCount, 0);
      });
    });
  });

  test('the fleet starts with its daemon', () async {
    client = FakeKinhinClient(DemoFleet.stopped);
    make();
    await fleet.refresh();
    await settings.refresh();
    await daemon.startFleet();
    expect(fleet.isServing, isTrue);

    client = FakeKinhinClient(DemoFleet.stopped)..failure = const DaemonNotRunning();
    make();
    await fleet.refresh();
    await settings.refresh();
    await daemon.startFleet();
    expect((fleet.isServing, client.settings.daemonInstalled), (true, true));

    client.failure = const DaemonNotRunning();
    client.settings.cli = AppCli.missing;
    await fleet.refresh();
    await settings.refresh();
    await expectLater(daemon.startFleet(), throwsA(isA<DaemonNotRunning>()));
  });
}
