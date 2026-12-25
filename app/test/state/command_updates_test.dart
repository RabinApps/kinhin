import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_update_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/app_update.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/command_updates.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/update_controller.dart';

const _newer = UpdateCheck(current: '0.9.2', newer: '0.9.3', canInstall: true);

void main() {
  late FakeUpdateClient client;
  late AppPreferences preferences;
  late AppLog log;
  final start = DateTime(2026, 12, 24, 9, 10);
  setUp(() {
    client = FakeUpdateClient();
    preferences = AppPreferences(MemoryPreferencesStore());
    log = AppLog();
  });

  /// Runs [body] with the updates of an app that starts at [start], and lets time pass as it says.
  void run(void Function(CommandUpdates updates, FakeAsync time) body, {String version = '0.9.2'}) => fakeAsync((time) {
    final updates = CommandUpdates(client, preferences, version: version, log: log, now: () => start.add(time.elapsed));
    time.flushMicrotasks();
    body(updates, time);
    updates.dispose();
    time.elapse(const Duration(days: 2));
  });

  group('by itself', () {
    test('it checks at the start, and again after a day', () {
      run((updates, time) {
        expect(updates.state, isA<UpToDate>().having((state) => state.lastChecked, 'lastChecked', start));
        time.elapse(const Duration(hours: 23, minutes: 30));
        expect(client.checks, 1);
        time.elapse(const Duration(hours: 1));
        expect(client.checks, 2);
      });
    });

    test('it knows the check of an earlier run, and does not repeat it', () {
      final last = preferences.lastUpdateCheck = start.subtract(const Duration(hours: 3));
      run((updates, time) {
        expect(updates.state, isA<UpdateIdle>().having((state) => state.lastChecked, 'lastChecked', last));
        expect(client.checks, 0);
        time.elapse(const Duration(hours: 22));
        expect(client.checks, 1);
      });
    });

    test('a clock that was set back does not stop it', () {
      preferences.lastUpdateCheck = start.add(const Duration(days: 300));
      run((updates, _) => expect(client.checks, 1));
    });

    test('it does not when the user switched that off, and does once it is on again', () {
      preferences.checksForUpdates = false;
      run((updates, time) {
        time.elapse(const Duration(days: 3));
        expect([client.checks, updates.state], [0, isA<UpdateIdle>()]);
        var told = 0;
        updates
          ..addListener(() => told++)
          ..isAutomatic = true;
        time.flushMicrotasks();
        expect((updates.isAutomatic, preferences.checksForUpdates, client.checks), (true, true, 1));
        expect(told, greaterThan(0));
        updates.isAutomatic = false;
        time.elapse(const Duration(days: 3));
        expect(client.checks, 1);
      });
    });

    test('it tries again within the hour when it is offline, and says why it failed', () {
      client.failure = const DaemonRefused('no network');
      run((updates, time) {
        expect(
          updates.state,
          isA<UpdateFailed>().having((state) => '${state.failure}', 'failure', contains('no network')),
        );
        expect(log.entries.last.message, contains('no network'));
        expect(preferences.lastUpdateCheck, isNull);
        client.failure = null;
        time.elapse(const Duration(hours: 1));
        expect(updates.state, isA<UpToDate>());
      });
    });

    test('a failure does not hide what is known', () {
      client.found = _newer;
      run((updates, time) {
        client.failure = const DaemonRefused('no network');
        time.elapse(const Duration(hours: 25));
        expect([client.checks, updates.state], [greaterThan(1), isA<UpdateAvailable>()]);
      });
    });

    test('a release is told once, also over several runs, and not when the user found it', () {
      client.found = _newer;
      run((updates, time) {
        expect((updates.takeNews(), updates.takeNews()), ('0.9.3', null));
        time.elapse(const Duration(days: 2));
        expect(updates.takeNews(), isNull);
      });
      preferences.lastUpdateCheck = null;
      run((updates, _) => expect(updates.takeNews(), isNull));
      client.found = const UpdateCheck(current: '0.9.2', newer: '0.9.4', canInstall: true);
      run((updates, time) {
        updates.check().ignore();
        time.flushMicrotasks();
        expect((updates.pendingVersion, updates.takeNews()), ('0.9.4', null));
      });
    });
  });

  group('a check of the user', () {
    test('shows that it runs, and what came of it', () {
      preferences.lastUpdateCheck = start;
      run((updates, time) {
        client.found = _newer;
        updates.check().ignore();
        expect(updates.state, isA<UpdateChecking>());
        updates.check().ignore();
        time.flushMicrotasks();
        expect(client.checks, 1);
        expect(updates.state, isA<UpdateAvailable>().having((state) => state.canInstall, 'canInstall', isTrue));
        expect((updates.pendingVersion, updates.hasOwnWindows), ('0.9.3', false));
      });
    });

    test('that fails says so, and does not forget the release', () {
      client.found = _newer;
      run((updates, time) {
        client.failure = const DaemonRefused('no network');
        updates.check().ignore();
        time.flushMicrotasks();
        expect([updates.state, updates.pendingVersion], [isA<UpdateFailed>(), '0.9.3']);
      });
    });

    test('ends with the one that runs by itself', () {
      final holds = client.holds = Completer.sync();
      run((updates, time) {
        updates.check().ignore();
        expect([client.checks, updates.state], [1, isA<UpdateChecking>()]);
        holds.complete();
        time.flushMicrotasks();
        expect([client.checks, updates.state], [1, isA<UpToDate>()]);
      });
    });
  });

  test('without the CLI or a version, and in a copy of unknown origin, there is only the version', () {
    client.isThere = false;
    run((updates, time) {
      updates.check().ignore();
      expect((updates.canUpdate, client.checks), (false, 0));
    });
    client.isThere = true;
    run((updates, _) => expect((updates.canUpdate, client.checks), (false, 0)), version: '');
    client.found = const UpdateCheck(current: '0.9.2', newer: '0.9.3', isKnown: false);
    run((updates, time) {
      expect((updates.canUpdate, updates.pendingVersion), (false, null));
      expect(preferences.lastUpdateCheck, isNull, reason: 'the next start asks again');
      time.elapse(const Duration(days: 3));
      expect(client.checks, 1);
    });
  });

  test('a package manager can replace the files while the app runs', () {
    client.found = const UpdateCheck(current: '0.9.3');
    run((updates, time) {
      expect(updates.state, isA<UpdateInstalled>().having((state) => state.version, 'version', '0.9.3'));
      expect((updates.isReplacing, updates.pendingVersion), (true, null));
      time.elapse(const Duration(days: 3));
      expect(client.checks, 1, reason: 'only a restart helps now');
    });
  });

  group('an installation', () {
    setUp(() => client.found = _newer);

    UpdateInstalling installing(CommandUpdates updates) => updates.state as UpdateInstalling;

    test('goes through its steps, and waits for a restart by the user', () {
      run((updates, time) {
        updates
          ..install().ignore()
          ..install().ignore();
        expect((installing(updates).step, installing(updates).canStop), (UpdateStep.download, true));
        expect(updates.pendingVersion, '0.9.3');
        client.progress(const UpdateProgress(UpdateStep.download, 0.4));
        expect(installing(updates).fraction, 0.4);
        client.progress(const UpdateProgress(UpdateStep.verify));
        expect(installing(updates).canStop, isTrue);
        client.progress(const UpdateProgress(UpdateStep.install));
        expect(installing(updates).canStop, isFalse);
        updates
          ..cancel()
          ..check().ignore();
        time.elapse(const Duration(days: 2));
        expect((client.cancels, client.checks), (0, 1), reason: 'nothing disturbs it');
        client
          ..progress(const UpdateProgress(UpdateStep.restart))
          ..finish();
        time.flushMicrotasks();
        expect(updates.state, isA<UpdateInstalled>().having((state) => state.daemonProblem, 'problem', isNull));
        expect(updates.pendingVersion, isNull);
      });
    });

    test('is there also when the daemon is still the old one', () {
      run((updates, time) {
        updates.install().ignore();
        client.finish(const UpdateOutcome(installed: '0.9.3', daemonProblem: 'a task runs'));
        time.flushMicrotasks();
        expect((updates.state as UpdateInstalled).daemonProblem, 'a task runs');
      });
    });

    test('that fails says why and can be tried again', () {
      run((updates, time) {
        updates.install().ignore();
        client.fail(const DaemonRefused('the signature does not match'));
        time.flushMicrotasks();
        final state = updates.state as UpdateAvailable;
        expect([state.canInstall, '${state.problem}'], [true, contains('signature')]);
        updates.install().ignore();
        expect(client.isInstalling, isTrue);
        client.finish(const UpdateOutcome());
        time.flushMicrotasks();
        expect(updates.state, isA<UpToDate>(), reason: 'the release was taken back');
      });
    });

    test('is stopped once, while it changed nothing', () {
      run((updates, time) {
        updates
          ..install().ignore()
          ..cancel()
          ..cancel();
        expect((client.cancels, installing(updates).isStopping, installing(updates).canStop), (1, true, false));
        client.progress(const UpdateProgress(UpdateStep.verify));
        expect(installing(updates).isStopping, isTrue);
        client.progress(const UpdateProgress(UpdateStep.install));
        expect(installing(updates).isStopping, isFalse, reason: 'it was too late');
        client.fail(const CliStopped());
        time.flushMicrotasks();
        expect((updates.state as UpdateAvailable).problem, isA<CliStopped>());
      });
    });

    test('does nothing where a package manager does it, or when a check ends meanwhile', () {
      run((updates, time) {
        final holds = client.holds = Completer.sync();
        time.elapse(const Duration(hours: 25));
        updates.install().ignore();
        holds.complete();
        time.flushMicrotasks();
        expect(updates.state, isA<UpdateInstalling>());
        client.finish();
        time.flushMicrotasks();
      });
      preferences.lastUpdateCheck = null;
      client.holds = null;
      client.found = const UpdateCheck(current: '0.9.2', newer: '0.9.3', command: 'x', needsDownload: true);
      run((updates, _) {
        updates.install().ignore();
        expect(updates.state, isA<UpdateAvailable>().having((state) => state.needsDownload, 'needsDownload', isTrue));
      });
    });
  });
}
