import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/fake_updater.dart';
import 'package:kinhin_app/desktop/updater.dart';
import 'package:kinhin_app/state/update_controller.dart';
import 'package:kinhin_app/ui/system/native_updates.dart';

/// Answers only when the test says so.
final class _SlowUpdater implements Updater {
  final started = Completer<UpdaterStart>();
  final List<Completer<bool>> checks = [];
  late void Function({String? failure, DateTime? lastChecked}) finish;

  @override
  void listen({
    required void Function(String version) onFound,
    required void Function() onNone,
    required void Function({String? failure, DateTime? lastChecked}) onFinished,
  }) => finish = onFinished;

  @override
  Future<UpdaterStart> start() => started.future;

  @override
  Future<bool> check() {
    checks.add(Completer());
    return checks.last.future;
  }
}

void main() {
  final time = DateTime(2026, 12, 24, 9, 10);

  Future<UpdateController> begin(Updater? updater) async {
    final controller = NativeUpdates(updater);
    await pumpEventQueue();
    return controller;
  }

  test('without an updater there is nothing to check', () async {
    final updates = await begin(null);
    await updates.check();
    expect(updates.state, isA<NoUpdater>());
    expect(updates.canUpdate, isFalse);
  });

  test('a copy that cannot update itself never checks', () async {
    final updater = FakeUpdater(canUpdate: false);
    final updates = await begin(updater);
    await updates.check();
    expect((updates.canUpdate, updater.starts, updater.checks), (false, 1, 0));
  });

  test('starts the daily checks once, and knows the last one of an earlier run', () async {
    final updater = FakeUpdater(lastChecked: time);
    final updates = await begin(updater);
    expect(updates.state, isA<UpdateIdle>().having((state) => state.lastChecked, 'lastChecked', time));
    expect((updater.starts, updater.checks), (1, 0));
  });

  test('a check finds nothing newer', () async {
    final updater = FakeUpdater(lastChecked: time);
    final updates = await begin(updater);
    await updates.check();
    expect(updates.state, isA<UpdateChecking>());
    updater
      ..findNothing()
      ..finish();
    expect(updates.state, isA<UpToDate>().having((state) => state.lastChecked, 'lastChecked', time));
    expect(updates.pendingVersion, isNull);
  });

  test('a release waits until a check finds that it is installed', () async {
    final updater = FakeUpdater();
    final updates = await begin(updater);
    updater
      ..find('0.9.3')
      ..finish();
    expect(updates.state, isA<UpdateAvailable>().having((state) => state.version, 'version', '0.9.3'));
    expect(updates.pendingVersion, '0.9.3');
    updater
      ..findNothing()
      ..finish();
    expect(updates.state, isA<UpToDate>());
    expect(updates.pendingVersion, isNull);
  });

  test('a check that fails says why, and does not forget the release', () async {
    final updater = FakeUpdater();
    final updates = await begin(updater);
    updater
      ..find('0.9.3')
      ..finish()
      ..finish(failure: 'You are offline.');
    expect(
      updates.state,
      isA<UpdateFailed>().having((state) => '${state.failure}', 'failure', contains('You are offline.')),
    );
    expect(updates.pendingVersion, '0.9.3');
  });

  test('a check that cannot start leaves things as they were', () async {
    final updater = FakeUpdater();
    final updates = await begin(updater);
    updater
      ..find('0.9.3')
      ..finish()
      ..canCheck = false;
    await updates.check();
    expect(updates.state, isA<UpdateAvailable>());
    expect(updater.checks, 0);
  });

  test('so does one that breaks', () async {
    final updater = _SlowUpdater()..started.complete(const UpdaterStart(canUpdate: true));
    final updates = await begin(updater);
    final check = updates.check();
    updater.checks.single.completeError(StateError('the runner is gone'));
    await expectLater(check, throwsStateError);
    expect(updates.state, isA<UpdateIdle>());
  });

  test('a check may end before the answer that it began', () async {
    final updater = _SlowUpdater()..started.complete(const UpdaterStart(canUpdate: true));
    final updates = await begin(updater);
    final check = updates.check();
    unawaited(updates.check());
    expect(updater.checks, hasLength(1), reason: 'one question at a time');
    updater.finish();
    updater.checks.single.complete(false);
    await check;
    expect(updates.state, isA<UpToDate>());
  });

  test('the first daily check may end before the answer to the start', () async {
    final updater = _SlowUpdater();
    final updates = await begin(updater);
    updater.finish(failure: 'You are offline.');
    updater.started.complete(const UpdaterStart(canUpdate: true));
    await pumpEventQueue();
    expect(updates.state, isA<UpdateFailed>());
  });

  test('an app that ended does not mind', () async {
    final updater = _SlowUpdater();
    final updates = await begin(updater);
    updates.dispose();
    updater.started.complete(const UpdaterStart(canUpdate: true));
    await pumpEventQueue();
    expect(updates.canUpdate, isTrue);
  });
}
