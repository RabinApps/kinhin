import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/state/poller.dart';

void main() {
  late int looks;
  late Poller poller;

  void run(void Function(FakeAsync async) body) => fakeAsync((async) {
    looks = 0;
    poller = Poller(() async => looks++);
    body(async);
    poller.stop();
  });

  test('looks at once, then every 3 seconds', () {
    run((async) {
      poller.start();
      poller.start();
      async.flushMicrotasks();
      expect(looks, 1);
      async.elapse(const Duration(seconds: 6));
      expect(looks, 3);
    });
  });

  test('looks every 12 seconds while nobody watches, and at once when someone does', () {
    run((async) {
      poller.start();
      async.elapse(const Duration(seconds: 1));
      poller.watched = false;
      async.elapse(const Duration(seconds: 11));
      expect(looks, 1);
      async.elapse(const Duration(seconds: 1));
      expect(looks, 2);
      poller.watched = true;
      poller.watched = true;
      async.flushMicrotasks();
      expect(looks, 3);
      expect(poller.watched, isTrue);
    });
  });

  test('does not start by being watched, and stops for good', () {
    run((async) {
      poller
        ..watched = false
        ..watched = true;
      async.elapse(const Duration(minutes: 1));
      expect(looks, 0);
      poller.start();
      async.flushMicrotasks();
      poller.stop();
      async.elapse(const Duration(minutes: 1));
      expect(looks, 1);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('looks at once when the machine wakes, which it sees by the clock', () {
    fakeAsync((async) {
      looks = 0;
      var asleep = Duration.zero;
      final idle = Poller(() async => looks++, now: () => async.getClock(DateTime(2026)).now().add(asleep))
        ..watched = false
        ..start();
      async.elapse(const Duration(seconds: 2));
      expect(looks, 1);
      asleep = const Duration(seconds: 5); // No more than a busy machine.
      async.elapse(const Duration(seconds: 2));
      expect(looks, 1);
      asleep = const Duration(hours: 8);
      async.elapse(const Duration(seconds: 2));
      expect(looks, 2);
      async.elapse(const Duration(seconds: 11));
      expect(looks, 2);
      async.elapse(const Duration(seconds: 1));
      expect(looks, 3);
      idle.stop();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('never looks twice at once', () {
    fakeAsync((async) {
      var under = 0;
      var most = 0;
      looks = 0;
      final slow = Poller(() async {
        looks++;
        under++;
        most = under > most ? under : most;
        await Future<void>.delayed(const Duration(seconds: 10));
        under--;
      })..start();
      async.elapse(const Duration(seconds: 1));
      slow.watched = false; // Leaves the look under way alone.
      slow.watched = true; // Asks for another one, which waits its turn.
      async.elapse(const Duration(seconds: 1));
      expect(looks, 1);
      async.elapse(const Duration(seconds: 9));
      expect(looks, 2);
      expect(most, 1);
      slow.stop();
      async.elapse(const Duration(seconds: 30));
      expect(looks, 2);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
