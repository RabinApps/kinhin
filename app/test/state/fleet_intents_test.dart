import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/not_in_daemon.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/fleet_intents.dart';
import 'package:kinhin_app/state/health_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/setup_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// Notes the commands on their way to a fleet in memory, which can also be slow or refuse one of them.
final class _Daemon implements KinhinClient {
  _Daemon(DemoFleet demo) : fleet = FakeKinhinClient(demo);

  final FakeKinhinClient fleet;
  final List<String> commands = [];

  /// Whether commands take effect before the next status.
  bool isPrompt = true;

  /// Commands wait for this.
  Completer<void>? gate;

  /// The command that fails.
  String? refused;

  Future<void> _command(String name, Future<void> Function() perform) async {
    commands.add(name);
    await gate?.future;
    if (name == refused) throw DaemonRefused('no $name');
    if (isPrompt) await perform();
  }

  @override
  Future<FleetStatus> status({required bool includeUsage}) => fleet.status(includeUsage: includeUsage);

  @override
  Future<void> start() => _command('start', fleet.start);

  @override
  Future<void> stop() => _command('stop', fleet.stop);

  @override
  Future<void> pause() => _command('pause', fleet.pause);

  @override
  Future<void> resume() => _command('resume', fleet.resume);

  @override
  Future<void> deleteVm(String id) => _command('delete $id', () => fleet.deleteVm(id));

  @override
  Future<void> pinQueuedJob(String id, {int? index}) => _command('pin $id', () => fleet.pinQueuedJob(id));

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Daemon daemon;
  late FleetController fleet;
  late HostController host;
  late SetupController setup;
  late ConfigController config;
  late FleetIntents intents;

  void serve(DemoFleet demo) {
    daemon = _Daemon(demo);
    final client = daemon.fleet;
    fleet = FleetController(daemon);
    host = HostController(client.host);
    setup = SetupController(client.accounts, host, fleet, AppPreferences(MemoryPreferencesStore()));
    config = ConfigController(client.config);
    final health = HealthController(client.diagnostics);
    intents = FleetIntents(fleet: fleet, setup: setup, config: config, health: health);
    for (final controller in [setup, fleet, host, config, health]) {
      addTearDown(controller.dispose);
    }
  }

  Matcher refuses(String command) =>
      throwsA(isA<DaemonRefused>().having((failure) => failure.message, 'message', 'no $command'));

  test('the status is asked for, also before the first poll, and the app sees it', () async {
    serve(DemoFleet.idle);
    expect(fleet.value, isNull);
    expect((await intents.status()).running, isTrue);
    expect(fleet.state, FleetState.running);
    await daemon.fleet.stop();
    expect((await intents.status()).running, isFalse, reason: 'not the last answer');
  });

  test('a failure reaches the caller', () async {
    serve(DemoFleet.unreachable);
    await expectLater(intents.status(), throwsA(isA<DaemonNotRunning>()));
    await expectLater(intents.setRunning(running: true), throwsA(isA<DaemonNotRunning>()));
    await expectLater(intents.setPaused(paused: true), throwsA(isA<DaemonNotRunning>()));
    await expectLater(intents.delete('vm-a1', pauseFirst: true), throwsA(isA<DaemonNotRunning>()));
    await expectLater(intents.setAutoResume(on: true), throwsA(isA<DaemonNotRunning>()));
    await expectLater(intents.doctor(), throwsA(isA<DaemonNotRunning>()));
    expect(daemon.commands, isEmpty);
  });

  group('setup', () {
    test('comes before everything but the checks of the machine', () async {
      serve(DemoFleet.setup);
      final refused = throwsA(IntentRefusal.notSetUp);
      await expectLater(intents.status(), refused);
      await expectLater(intents.setRunning(running: true), refused);
      await expectLater(intents.setPaused(paused: true), refused);
      await expectLater(intents.delete('vm-a1', pauseFirst: true), refused);
      await expectLater(intents.setAutoResume(on: true), refused);
      expect(daemon.commands, isEmpty);
      expect((await intents.doctor()).reply.ready, isFalse);
    });

    test('that ended counts at once', () async {
      serve(DemoFleet.setup);
      await expectLater(intents.status(), throwsA(IntentRefusal.notSetUp));
      setup.finished();
      expect((await intents.status()).running, isFalse);
    });

    test('is taken to be done when the daemon cannot say it', () async {
      serve(DemoFleet.idle);
      final old = HostController(const NotInDaemon());
      final oldSetup = SetupController(const NotInDaemon(), old, fleet, AppPreferences(MemoryPreferencesStore()));
      final oldConfig = ConfigController(const NotInDaemon());
      final oldHealth = HealthController(const NotInDaemon());
      for (final controller in [oldSetup, old, oldConfig, oldHealth]) {
        addTearDown(controller.dispose);
      }
      final intents = FleetIntents(fleet: fleet, setup: oldSetup, config: oldConfig, health: oldHealth);
      expect(await intents.setPaused(paused: true), PauseOutcome.done);
      await expectLater(intents.setAutoResume(on: true), throwsA(isA<DaemonTooOld>()));
      await expectLater(intents.doctor(), throwsA(isA<DaemonTooOld>()));
    });
  });

  group('pause and resume', () {
    test('act only when there is something to do', () async {
      serve(DemoFleet.idle);
      expect(await intents.setPaused(paused: false), PauseOutcome.alreadyThere);
      expect(await intents.setPaused(paused: true), PauseOutcome.done);
      expect(fleet.state, FleetState.paused);
      expect(await intents.setPaused(paused: true), PauseOutcome.alreadyThere);
      expect(await intents.setPaused(paused: false), PauseOutcome.done);
      expect(daemon.commands, ['pause', 'resume']);
    });

    test('leave a stopped fleet alone', () async {
      serve(DemoFleet.stopped);
      expect(await intents.setPaused(paused: true), PauseOutcome.notRunning);
      expect(await intents.setPaused(paused: false), PauseOutcome.notRunning);
      expect(daemon.commands, isEmpty);
    });
  });

  group('start and stop', () {
    test('act only when there is something to do', () async {
      serve(DemoFleet.stopped);
      expect(await intents.setRunning(running: true), StartStopOutcome.done);
      expect(await intents.setRunning(running: true), StartStopOutcome.alreadyThere);
      expect(await intents.setRunning(running: false), StartStopOutcome.done);
      expect(await intents.setRunning(running: false), StartStopOutcome.alreadyThere);
      expect(daemon.commands, ['start', 'stop']);
    });

    test('claim nothing that the status does not show yet', () async {
      serve(DemoFleet.stopped);
      daemon.isPrompt = false;
      expect(await intents.setRunning(running: true), StartStopOutcome.uncertain);
      expect(daemon.commands, ['start']);
    });

    test('a refusal reaches the caller, and the app can act again', () async {
      serve(DemoFleet.stopped);
      daemon.refused = 'start';
      await expectLater(intents.setRunning(running: true), refuses('start'));
      expect(fleet.pending, isNull);
    });
  });

  group('while something else is under way', () {
    test('a start or stop refuses every action instead of claiming success', () async {
      serve(DemoFleet.running);
      final gate = daemon.gate = Completer();
      final stopping = intents.setRunning(running: false);
      await pumpEventQueue();
      expect(fleet.state, FleetState.stopping, reason: 'the window, the menus and the tray show it');
      final refused = throwsA(IntentRefusal.busy);
      await expectLater(intents.setRunning(running: false), refused);
      await expectLater(intents.setPaused(paused: true), refused);
      await expectLater(intents.delete('vm-a1', pauseFirst: false), refused);
      expect(daemon.commands, ['stop']);
      gate.complete();
      expect(await stopping, StartStopOutcome.done);
    });

    test('nothing is there already while the opposite is under way', () async {
      serve(DemoFleet.running);
      final gate = daemon.gate = Completer();
      final stopping = intents.setRunning(running: false);
      await pumpEventQueue();
      await expectLater(intents.setRunning(running: true), throwsA(IntentRefusal.busy));
      gate.complete();
      await stopping;
    });

    test('a pause waits for the end of a resume', () async {
      serve(DemoFleet.paused);
      final gate = daemon.gate = Completer();
      final resuming = fleet.resume();
      final pausing = intents.setPaused(paused: true);
      await pumpEventQueue();
      gate.complete();
      await resuming;
      expect(await pausing, PauseOutcome.done);
      expect(daemon.commands, ['resume', 'pause']);
    });

    test('a short action is waited for, also by two at once', () async {
      serve(DemoFleet.running);
      final gate = daemon.gate = Completer();
      final pinning = fleet.pinJob('job-4');
      final pausing = intents.setPaused(paused: true);
      final deleting = intents.delete('vm-a1', pauseFirst: false);
      await pumpEventQueue();
      expect(daemon.commands, ['pin job-4']);
      gate.complete();
      await pinning;
      expect(await pausing, PauseOutcome.done);
      expect(await deleting, isA<Deleted>());
      expect(daemon.commands, unorderedEquals(['pin job-4', 'pause', 'delete vm-a1']), reason: 'none was ignored');
    });
  });

  group('delete', () {
    Matcher deleted({required bool pausedFirst}) => isA<Deleted>()
        .having((outcome) => outcome.pausedFirst, 'pausedFirst', pausedFirst)
        .having((outcome) => outcome.autoResume, 'autoResume', isTrue);

    test('runs once, and never pauses without being told', () async {
      serve(DemoFleet.running);
      expect(await intents.delete('vm-a1', pauseFirst: false), deleted(pausedFirst: false));
      expect(await intents.delete('vm-a1', pauseFirst: false), isA<DeleteNotFound>());
      expect(daemon.commands, ['delete vm-a1']);
    });

    test('pauses a running fleet first', () async {
      serve(DemoFleet.running);
      expect(await intents.delete('vm-a1', pauseFirst: true), deleted(pausedFirst: true));
      expect(daemon.commands, ['pause', 'delete vm-a1']);
    });

    test('does not pause a fleet that is paused', () async {
      serve(DemoFleet.paused);
      expect(await intents.delete('ctr-b2', pauseFirst: true), deleted(pausedFirst: false));
      expect(daemon.commands, ['delete ctr-b2']);
    });

    test('of an unknown one does nothing, and does not pause', () async {
      serve(DemoFleet.running);
      expect(await intents.delete('nope', pauseFirst: true), isA<DeleteNotFound>());
      expect(daemon.commands, isEmpty);
    });

    test('does not claim that one which is still listed is gone', () async {
      serve(DemoFleet.running);
      daemon.isPrompt = false;
      expect(await intents.delete('vm-a1', pauseFirst: false), isA<DeleteUncertain>());
      expect(
        await intents.delete('vm-a1', pauseFirst: true),
        isA<DeleteUncertain>().having((outcome) => outcome.pausedFirst, 'pausedFirst', isTrue),
      );
    });

    test('that fails says that the fleet stays paused', () async {
      serve(DemoFleet.running);
      daemon.refused = 'delete vm-a1';
      await expectLater(intents.delete('vm-a1', pauseFirst: true), throwsA(isA<DeleteFailedPaused>()));
      await expectLater(intents.delete('vm-a1', pauseFirst: false), refuses('delete vm-a1'));
    });

    test('is not tried when the pause fails', () async {
      serve(DemoFleet.running);
      daemon.refused = 'pause';
      await expectLater(intents.delete('vm-a1', pauseFirst: true), refuses('pause'));
      expect(daemon.commands, ['pause']);
    });
  });

  group('auto-resume', () {
    Object? inFile() => config.value!.config!.autoResume;

    test('changes the file only when it has to, both ways', () async {
      serve(DemoFleet.idle);
      expect(await intents.setAutoResume(on: true), isFalse);
      expect(await intents.setAutoResume(on: false), isTrue);
      expect(inFile(), false);
      final revision = config.value!.revision;
      expect(await intents.setAutoResume(on: false), isFalse);
      expect(config.value!.revision, revision);
      expect(await intents.setAutoResume(on: true), isTrue);
      expect(inFile(), true);
    });

    test('is off when the file does not name it', () async {
      serve(DemoFleet.idle);
      daemon.fleet.config.settings = {};
      expect(await intents.setAutoResume(on: false), isFalse);
      expect(await intents.setAutoResume(on: true), isTrue);
    });

    test('a file that does not load says why', () async {
      serve(DemoFleet.idle);
      daemon.fleet.config.problem = 'config.yaml: line 3';
      await expectLater(
        intents.setAutoResume(on: false),
        throwsA(isA<DaemonRefused>().having((failure) => failure.message, 'message', 'config.yaml: line 3')),
      );
    });

    test('a daemon that gives only the text of the file is too old', () async {
      serve(DemoFleet.idle);
      daemon.fleet.config.textOnly = true;
      await expectLater(intents.setAutoResume(on: false), throwsA(isA<DaemonTooOld>()));
    });

    test('a page that reads the file at the same time does no harm', () async {
      serve(DemoFleet.idle);
      final change = intents.setAutoResume(on: false);
      final poll = Timer.periodic(Duration.zero, (_) => unawaited(config.refresh()));
      addTearDown(poll.cancel);
      expect(await change, isTrue);
    });
  });
}
