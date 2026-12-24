import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../models/runtimes/budget.dart';
import '../models/runtimes/capacity.dart';
import '../models/runtimes/runtime_edits.dart';
import '../models/runtimes/runtime_settings.dart';
import '../rpc/rpc_failure.dart';
import 'config_controller.dart';
import 'host_controller.dart';

/// Why a typed share was held back.
final class ShareCapped {
  const ShareCapped._(this.limit, this.locked);

  /// The most it could have, from 0 to 1.
  final double limit;

  /// The runtimes whose shares are locked.
  final List<RuntimeId> locked;
}

/// The split of the machine between the runtimes, and the locks on it. A change shows at once and is written when the
/// user lets go.
final class SplitController extends ChangeNotifier {
  /// Creates the controller of the split in [_config] on the machine of [_host].
  SplitController(this._config, this._host) {
    _config.addListener(_onChange);
    _host.addListener(_onChange);
  }

  final ConfigController _config;
  final HostController _host;
  final Set<RuntimeId> _locked = {};
  bool _disposed = false;

  Budget? _draft;
  Budget? _dragStart;
  bool _saving = false;
  ShareCapped? _capped;
  RpcFailure? _failure;

  RuntimeSettings? get _settings => switch (_config.value?.config) {
    null => null,
    final config => RuntimeSettings(config),
  };

  Budget? get _written {
    final settings = _settings;
    final host = _host.value;
    if (settings == null || host == null) return null;
    return Budget(
      settings.budget,
      defaultRuntime: defaultRuntimeOf(settings, host.runtimes),
      pools: splitPools(settings, host.runtimes),
    );
  }

  /// The split on the page; null until the file and the machine are known.
  Budget? get budget => _draft ?? _written;

  /// The most instances of each runtime at this split; null while the file has no split.
  Map<RuntimeId, int>? get caps {
    final settings = _settings;
    final budget = this.budget;
    if (settings == null || budget == null || (settings.budget.isEmpty && _draft == null)) return null;
    return instanceCaps(settings, _host.value!, budget);
  }

  /// Whether the share of [runtime] stays when others change.
  bool isLocked(RuntimeId runtime) => _locked.contains(runtime);

  /// Whether the share of [runtime] can change now.
  bool canMove(RuntimeId runtime) => _config.failure == null && (budget?.canMove(runtime, locked: _locked) ?? false);

  /// Why the last typed share was held back.
  ShareCapped? get capped => _capped;

  /// Why the last change was not written.
  RpcFailure? get failure => _failure;

  /// Locks or unlocks the share of [runtime].
  void toggleLock(RuntimeId runtime) {
    if (!_locked.remove(runtime)) _locked.add(runtime);
    _capped = null;
    notifyListeners();
  }

  /// The user takes hold of a slider. Every step until [endDrag] counts from the split of this moment, so rounding
  /// never adds up.
  void startDrag() => _dragStart = budget;

  /// The slider of [runtime] moves to [share].
  void drag(RuntimeId runtime, double share) {
    // The start is gone when the runtimes changed under the user's hand; then the split of now is the new start.
    final start = _dragStart ??= budget;
    _show(start!.withShare(runtime, share, locked: _locked));
  }

  /// The user lets go.
  void endDrag() {
    _dragStart = null;
    _save();
  }

  /// Takes a typed share, such as `40`. What is no number changes nothing.
  void type(RuntimeId runtime, String text) {
    final share = parseShare(text);
    if (share == null || !canMove(runtime)) return;
    final budget = this.budget!;
    final limit = budget.maxShare(runtime, locked: _locked);
    _show(budget.withShare(runtime, share, locked: _locked));
    if (share > limit + 0.005) {
      _capped = ShareCapped._(limit, [
        for (final pool in budget.pools)
          if (_locked.contains(pool)) pool,
      ]);
    }
    _save();
  }

  void _show(Budget budget) {
    _draft = budget;
    _capped = null;
    _failure = null;
    notifyListeners();
  }

  /// Writes the split on the page. While something else is being written it waits, and then writes only the newest.
  void _save() {
    final draft = _draft;
    if (draft == null || _dragStart != null || _saving || !_config.canAct) return;
    if (mapEquals(draft.written, _settings?.budget)) {
      _draft = null;
      return;
    }
    _saving = true;
    _write(draft).ignore();
  }

  Future<void> _write(Budget draft) async {
    try {
      await _config.edit([budgetEdit(draft)]);
    } on RpcFailure catch (failure) {
      _failure = failure;
      _draft = null;
    }
    _saving = false;
    if (_disposed) return;
    if (identical(_draft, draft)) _draft = null;
    notifyListeners();
    _save();
  }

  void _onChange() {
    final written = _written;
    // A runtime that went away cannot stay locked, and a split between other runtimes says nothing any more.
    if (written != null) {
      _locked.removeWhere((runtime) => !written.pools.contains(runtime));
      final same = listEquals(_draft?.pools, written.pools) && _draft?.defaultRuntime == written.defaultRuntime;
      if (_draft != null && !same) _draft = _dragStart = null;
    }
    if (_disposed) return;
    notifyListeners();
    _save();
  }

  @override
  void dispose() {
    _disposed = true;
    _config.removeListener(_onChange);
    _host.removeListener(_onChange);
    super.dispose();
  }
}
