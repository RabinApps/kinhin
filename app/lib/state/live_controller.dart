import 'dart:async';

import 'package:flutter/foundation.dart';

import '../rpc/rpc_failure.dart';
import 'poller.dart';

/// The app's one copy of something the daemon knows: the last answer, whether the daemon answers, and the action under
/// way. A page looks at it, and acts through it, so nothing else needs to keep a copy.
///
/// A subclass says how to [fetch] and names its actions with [act].
abstract class LiveController<T extends Object> extends ChangeNotifier {
  /// Creates the controller. It asks nothing until [startPolling] or [refresh].
  LiveController({
    Duration watchedInterval = const Duration(seconds: 3),
    Duration idleInterval = const Duration(seconds: 12),
  }) {
    _poller = Poller(refresh, watchedInterval: watchedInterval, idleInterval: idleInterval);
  }

  late final Poller _poller;
  int _pollers = 0;
  int _lastLook = 0;
  bool _disposed = false;

  T? _value;
  RpcFailure? _failure;
  Object? _pending;

  /// Asks the daemon. Throws an [RpcFailure].
  @protected
  Future<T> fetch();

  /// Called with every answer that is kept, before the listeners hear of it.
  @protected
  void onAnswer(T value) {}

  /// The last answer. It stays while the daemon does not answer, so the page can keep showing it.
  T? get value => _value;

  /// Why the last look failed; null when it worked.
  RpcFailure? get failure => _failure;

  /// Whether the daemon answers, but is too old to say all that the pages need. The rest of the answer still counts.
  bool get answersInPart => false;

  /// The action under way, as the subclass named it.
  Object? get pending => _pending;

  /// Whether the actions can be used: the daemon answers and none is under way.
  bool get canAct => _pending == null && _failure == null && _value != null;

  /// Whether something on screen shows this. Then the poll is quick.
  bool get watched => _poller.watched;
  set watched(bool watched) => _poller.watched = watched;

  /// Whether anyone asked it to keep looking.
  bool get isPolling => _pollers > 0;

  /// Looks now, and then keeps looking until everyone who asked for it called [stopPolling]. Two pages can share a
  /// controller, and the next page starts before the one it replaces stops.
  void startPolling() {
    if (_pollers++ == 0) _poller.start();
  }

  /// Takes back one [startPolling]. A look under way still finishes.
  void stopPolling() {
    if (--_pollers == 0) _poller.stop();
  }

  /// Asks once. The latest question wins: an older answer that arrives after it is dropped.
  Future<void> refresh() async {
    try {
      await look();
    } on RpcFailure {
      // It is in [failure], unless a newer look came after it.
    }
  }

  /// Asks once, like [refresh], and gives the answer to who asked, also when a newer question made it too old to keep.
  /// Throws an [RpcFailure].
  Future<T> look() async {
    final look = ++_lastLook;
    final T fresh;
    try {
      fresh = await fetch();
    } on RpcFailure catch (failure) {
      if (!_disposed && look == _lastLook) {
        _failure = failure;
        notifyListeners();
      }
      rethrow;
    }
    if (!_disposed && look == _lastLook) {
      _failure = null;
      _value = fresh;
      onAnswer(fresh);
      notifyListeners();
    }
    return fresh;
  }

  /// Completes the next time the listeners are told something. To wait for the end of an action, look at [pending]
  /// again after each one: another action may have started.
  Future<void> nextChange() {
    final changed = Completer<void>();
    void onChange() {
      removeListener(onChange);
      changed.complete();
    }

    addListener(onChange);
    return changed.future;
  }

  /// Performs an action and then asks again. It throws an [RpcFailure] when the daemon does not do it. It does nothing
  /// while another action is under way, and nothing is ever repeated by itself.
  @protected
  Future<void> act(Object action, Future<void> Function() perform) async {
    if (_pending != null) return;
    _pending = action;
    notifyListeners();
    try {
      await perform();
    } finally {
      // Also after a failure, which may have changed something all the same.
      if (!_disposed) await refresh();
      _pending = null;
      notify();
    }
  }

  /// Tells the listeners, unless the controller has ended.
  @protected
  void notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poller.stop();
    super.dispose();
  }
}
