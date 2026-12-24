import 'dart:math';

import 'package:kinhin_schema/kinhin_schema.dart';

/// How the machine is split between the runtimes. The shares always total 1; the default runtime takes what the others
/// leave. A runtime with a share of zero is left out, because the file may not say 0.
final class Budget {
  /// Creates the split [written] in the file, in which jobs without a route go to [defaultRuntime]. [pools] are the
  /// runtimes that take jobs: one that the file gives nothing counts as 0, and the share of any other goes to the
  /// default, as in the daemon.
  Budget(Map<String, double> written, {required this.defaultRuntime, required this.pools})
    : shares = {for (final pool in pools) pool: written[pool.raw] ?? 0} {
    final others = _sum(shares.entries.where((entry) => entry.key != defaultRuntime).map((entry) => entry.value));
    shares[defaultRuntime] = _round(1 - others);
  }

  /// The runtime that takes the rest.
  final RuntimeId defaultRuntime;

  /// The runtimes that share the machine.
  final List<RuntimeId> pools;

  /// The share of each runtime, from 0 to 1.
  final Map<RuntimeId, double> shares;

  /// What to write in the file.
  Map<String, double> get written => {
    for (final MapEntry(:key, :value) in shares.entries)
      if (value > 0) key.raw: value,
  };

  /// The share of [runtime].
  double operator [](RuntimeId runtime) => shares[runtime] ?? 0;

  /// This split with [target] for [runtime]. The runtimes in [locked] keep their exact share; the others give or take
  /// in proportion to what they have, or evenly when they have nothing.
  Budget withShare(RuntimeId runtime, double target, {Set<RuntimeId> locked = const {}}) {
    final free = [
      for (final other in shares.keys)
        if (other != runtime && !locked.contains(other)) other,
    ];
    if (locked.contains(runtime) || free.isEmpty) return this;
    final freeTotal = _sum(free.map((other) => this[other]));
    final wanted = min(_round(target), maxShare(runtime, locked: locked));
    final left = max(0.0, this[runtime] + freeTotal - wanted);
    final result = {...shares, runtime: wanted};
    for (final other in free) {
      result[other] = _round(freeTotal > _hair ? this[other] * left / freeTotal : left / free.length);
    }
    // Rounding may leave a cent too much or too little. The default takes it, as it takes every rest; when it cannot,
    // the largest of the others does.
    double restFor(RuntimeId absorber) =>
        1 -
        _sum([
          for (final other in result.keys)
            if (other != absorber) result[other]!,
        ]);
    if (free.remove(defaultRuntime)) result[defaultRuntime] = _round(restFor(defaultRuntime));
    if (free.isNotEmpty) {
      final largest = free.reduce((a, b) => result[a]! >= result[b]! ? a : b);
      result[largest] = _round(restFor(largest));
    }
    return Budget(
      {for (final MapEntry(:key, :value) in result.entries) key.raw: value},
      defaultRuntime: defaultRuntime,
      pools: pools,
    );
  }

  /// The most that [runtime] can have: its own share and all that is not [locked].
  double maxShare(RuntimeId runtime, {Set<RuntimeId> locked = const {}}) {
    if (!canMove(runtime, locked: locked)) return this[runtime];
    final fixed = shares.keys.where((other) => other != runtime && locked.contains(other));
    return _round(1 - _sum(fixed.map((other) => this[other])));
  }

  /// Whether the share of [runtime] can change: it is not [locked], and neither is some other one.
  bool canMove(RuntimeId runtime, {Set<RuntimeId> locked = const {}}) =>
      !locked.contains(runtime) && shares.keys.any((other) => other != runtime && !locked.contains(other));

  /// The same split when jobs without a route go to [runtime].
  Budget withDefault(RuntimeId runtime) => Budget(written, defaultRuntime: runtime, pools: pools);

  static const _hair = 1e-7;

  static double _sum(Iterable<double> values) => values.fold(0, (sum, value) => sum + value);

  /// Two decimals, so that a slider leaves no noise in the file.
  static double _round(double share) => ((share * 100).round() / 100).clamp(0, 1).toDouble();
}

/// The percentage in what the user typed, such as `40` or `40 %`, as a share; null when it is none.
double? parseShare(String text) {
  final percent = double.tryParse(text.replaceAll('%', '').trim());
  if (percent == null || !percent.isFinite || percent < 0) return null;
  return min(percent, 100) / 100;
}
