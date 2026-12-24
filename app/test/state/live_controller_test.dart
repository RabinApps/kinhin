import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/live_controller.dart';

final class _Answers extends LiveController<String> {
  final List<Completer<String>> questions = [];

  @override
  Future<String> fetch() => (questions..add(Completer())).last.future;
}

void main() {
  late _Answers live;
  setUp(() => live = _Answers());

  test('who asked gets their answer, and only the newest is kept', () async {
    addTearDown(live.dispose);
    final old = live.look();
    final fresh = live.look();
    live.questions.last.complete('new');
    expect((await fresh, live.value), ('new', 'new'));
    live.questions.first.complete('old');
    expect((await old, live.value), ('old', 'new'));
  });

  test('a failure is thrown, and only the newest is kept', () async {
    addTearDown(live.dispose);
    final old = expectLater(live.look(), throwsA(isA<DaemonNotRunning>()));
    final fresh = expectLater(live.look(), throwsA(isA<DaemonTooOld>()));
    live.questions.last.completeError(const DaemonTooOld());
    await fresh;
    live.questions.first.completeError(const DaemonNotRunning());
    await old;
    expect(live.failure, isA<DaemonTooOld>());
  });

  test('an answer after the end is given and not kept', () async {
    final late = live.look();
    live.dispose();
    live.questions.single.complete('late');
    expect((await late, live.value), ('late', null));
  });

  test('the next change is told once', () async {
    addTearDown(live.dispose);
    var changes = 0;
    unawaited(live.nextChange().then((_) => changes++));
    for (var look = 0; look < 2; look++) {
      final asked = live.refresh();
      live.questions.last.complete('$look');
      await asked;
    }
    expect(changes, 1);
  });
}
