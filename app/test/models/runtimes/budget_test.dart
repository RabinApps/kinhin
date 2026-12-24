import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/runtimes/budget.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

const _tart = RuntimeId.tart;
const _docker = RuntimeId.docker;
const _container = RuntimeId.appleContainer;
const _three = {'tart': 0.5, 'docker': 0.3, 'appleContainer': 0.2};

Budget _budget(
  Map<String, double> written, {
  RuntimeId by = _tart,
  List<RuntimeId> pools = const [_tart, _docker, _container],
}) => Budget(written, defaultRuntime: by, pools: pools);

void main() {
  void expectShares(Budget budget, Map<RuntimeId, double> shares) {
    for (final MapEntry(key: runtime, value: share) in shares.entries) {
      expect(budget[runtime], closeTo(share, 0.0001), reason: runtime.raw);
    }
  }

  group('with locks', () {
    test('a locked pool keeps its share while the others absorb', () {
      expectShares(_budget(_three).withShare(_docker, 0.4, locked: {_tart}), {
        _tart: 0.5,
        _docker: 0.4,
        _container: 0.1,
      });
      expectShares(_budget(_three).withShare(_container, 0.4, locked: {_docker}), {
        _tart: 0.3,
        _docker: 0.3,
        _container: 0.4,
      });
    });

    test('a change is capped at what the unlocked pools can give', () {
      final budget = _budget(_three);
      expect(budget.maxShare(_docker, locked: {_tart}), closeTo(0.5, 0.0001));
      expect(budget.maxShare(_docker, locked: {_docker}), 0.3);
      final result = budget.withShare(_docker, 1, locked: {_tart});
      expect(result[_docker], closeTo(0.5, 0.0001));
      expect(result.written.containsKey('appleContainer'), isFalse, reason: 'the file may not say 0');
    });

    test('nothing moves when the pool or every other one is locked', () {
      final budget = _budget(_three);
      expect(budget.withShare(_docker, 0.9, locked: {_tart, _container}), same(budget));
      expect(budget.withShare(_docker, 0.1, locked: {_docker}), same(budget));
      expect(budget.canMove(_docker, locked: {_tart, _container}), isFalse);
      expect(budget.canMove(_tart, locked: {_tart}), isFalse);
      expect(budget.canMove(_docker, locked: {_tart}), isTrue);
    });

    test('free pools at zero share evenly', () {
      final budget = _budget({'docker': 1}, by: _docker);
      expectShares(budget.withShare(_docker, 0.4), {_docker: 0.4, _tart: 0.3, _container: 0.3});
    });

    test('every step totals 1, and no locked pool moves', () {
      for (final locked in <Set<RuntimeId>>[
        {},
        {_tart},
        {_docker},
        {_container},
        {_tart, _docker},
      ]) {
        for (final dragged in const [_tart, _docker, _container].where((pool) => !locked.contains(pool))) {
          for (final start in const [
            _three,
            {'tart': 0.01, 'docker': 0.5, 'appleContainer': 0.49},
          ]) {
            for (var step = 0; step <= 100; step++) {
              final before = _budget(start);
              final after = before.withShare(dragged, step / 100, locked: locked);
              final reason = '$locked $dragged $step';
              expect(after.written.values.fold(0.0, (a, b) => a + b), closeTo(1, 1e-9), reason: reason);
              for (final pool in locked) {
                expect(after[pool], closeTo(before[pool], 1e-9), reason: reason);
              }
            }
          }
        }
      }
    });
  });

  test('the others keep their proportions', () {
    final budget = Budget(
      const {'tart': 0.2, 'appleContainer': 0.5, 'docker': 0.3},
      defaultRuntime: RuntimeId.host,
      pools: const [_tart, _container, _docker, RuntimeId.host],
    );
    final result = budget.withShare(_container, 0.2);
    expect(result.written, {'tart': 0.32, 'appleContainer': 0.2, 'docker': 0.48});
  });

  test('the default takes what is left, whatever the file says it has', () {
    expectShares(_budget({'tart': 0.3, 'appleContainer': 0.4}), {_tart: 0.6, _container: 0.4, _docker: 0});
    expectShares(_budget({'appleContainer': 0.4}).withShare(_container, 0.3356721), {_container: 0.34, _tart: 0.66});
    expect(_budget({'tart': 1}).withShare(_container, 1).written, {'appleContainer': 1.0});
    expect(_budget({'tart': 0.6, 'appleContainer': 0.4}).withShare(_container, 0).written, {'tart': 1.0});
    expectShares(_budget({'tart': 0.6, 'appleContainer': 0.4}).withShare(_tart, 0.3), {_tart: 0.3, _container: 0.7});
  });

  test('the share of a runtime that takes no jobs goes to the default', () {
    expect(_budget(_three, pools: [_tart, _docker]).written, {'tart': 0.7, 'docker': 0.3});
  });

  test('a new default keeps every share', () {
    final budget = _budget(_three).withDefault(_docker);
    expect(budget.defaultRuntime, _docker);
    expectShares(budget, {_tart: 0.5, _docker: 0.3, _container: 0.2});
  });

  test('a typed share', () {
    expect([parseShare('40'), parseShare(' 40 % '), parseShare('12.5'), parseShare('150')], [0.4, 0.4, 0.125, 1.0]);
    expect([
      parseShare(''),
      parseShare('x'),
      parseShare('-1'),
      parseShare('NaN'),
      parseShare('Infinity'),
    ], everyElement(isNull));
  });
}
