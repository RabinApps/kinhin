import 'package:flutter/foundation.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/kinhin_client.dart';
import '../rpc/rpc_failure.dart';
import 'poller.dart';

/// What the fleet is doing, in one word.
enum FleetState {
  /// No answer yet.
  checking,

  /// The daemon does not answer.
  unreachable,

  /// Not serving jobs.
  stopped,

  /// Serving jobs.
  running,

  /// Finishing its jobs and taking no new ones.
  paused,

  /// A start is under way.
  starting,

  /// A stop is under way.
  stopping,
}

/// Something the user can make the fleet do.
enum FleetAction {
  /// Start serving jobs.
  start,

  /// Stop, with everything that runs.
  stop,

  /// Take no new jobs.
  pause,

  /// Take new jobs again.
  resume,

  /// Remove one instance.
  deleteInstance,

  /// Run one queued job next.
  pinJob,

  /// Give a pinned job its old place back.
  unpinJob,
}

/// The app's one copy of the fleet: the last status, whether the daemon answers, and the action under way. The shell
/// and the Fleet page read this object and act through it, so they cannot disagree.
final class FleetController extends ChangeNotifier {
  /// Creates the controller of the fleet behind [_client]. It looks at nothing until [startPolling] or [refresh].
  FleetController(this._client);

  final KinhinClient _client;
  late final Poller _poller = Poller(refresh);
  int _lastLook = 0;
  bool _disposed = false;
  bool _diskPressureDismissed = false;

  FleetStatus? _status;
  RpcFailure? _failure;
  FleetAction? _pending;

  /// The last status that arrived. It stays while the daemon does not answer, so the page can keep showing it.
  FleetStatus? get status => _status;

  /// Why the last look failed; null when it worked.
  RpcFailure? get failure => _failure;

  /// The action under way.
  FleetAction? get pending => _pending;

  /// Whether the actions can be used: the daemon answers and none is under way.
  bool get canAct => _pending == null && _failure == null && _status != null;

  /// The disk warning, until the user dismisses it. A later shortage warns again.
  String? get diskPressureNotice => _diskPressureDismissed ? null : _status?.diskPressureNotice;

  /// What the fleet is doing. A start or stop under way comes first, because the status is out of date until it ends.
  FleetState get state => switch ((_pending, _failure, _status)) {
    (FleetAction.start, _, _) => FleetState.starting,
    (FleetAction.stop, _, _) => FleetState.stopping,
    (_, != null, _) => FleetState.unreachable,
    (_, _, null) => FleetState.checking,
    (_, _, FleetStatus(running: false)) => FleetState.stopped,
    (_, _, FleetStatus(paused: true)) => FleetState.paused,
    _ => FleetState.running,
  };

  /// Looks at the fleet now and then until the controller is disposed.
  void startPolling() => _poller.start();

  /// Whether the window is on screen. Then the poll is quick and also samples CPU and memory.
  set windowVisible(bool visible) => _poller.watched = visible;

  /// Asks for the status once. The latest question wins: an older answer that arrives after it is dropped.
  Future<void> refresh() async {
    final look = ++_lastLook;
    FleetStatus? fresh;
    RpcFailure? failure;
    try {
      fresh = await _client.status(includeUsage: _poller.watched);
    } on RpcFailure catch (error) {
      failure = error;
    }
    if (_disposed || look != _lastLook) return;
    _failure = failure;
    if (fresh != null) {
      _status = fresh;
      if (fresh.diskPressureNotice == null) _diskPressureDismissed = false;
    }
    notifyListeners();
  }

  /// Hides the disk warning for as long as this shortage lasts.
  void dismissDiskPressure() {
    _diskPressureDismissed = true;
    notifyListeners();
  }

  /// Starts the fleet. This and every other action throws an [RpcFailure] when the daemon does not do it, and does
  /// nothing while another action is under way.
  Future<void> start() => _run(FleetAction.start, _client.start);

  /// Stops the fleet.
  Future<void> stop() => _run(FleetAction.stop, _client.stop);

  /// Pauses the fleet.
  Future<void> pause() => _run(FleetAction.pause, _client.pause);

  /// Ends a pause.
  Future<void> resume() => _run(FleetAction.resume, _client.resume);

  /// Removes the instance [id] and any job on it.
  Future<void> deleteInstance(String id) => _run(FleetAction.deleteInstance, () => _client.deleteVm(id));

  /// Runs the queued job [id] next.
  Future<void> pinJob(String id) => _run(FleetAction.pinJob, () => _client.pinQueuedJob(id));

  /// Puts the queued job [id] back in its place.
  Future<void> unpinJob(String id) => _run(FleetAction.unpinJob, () => _client.unpinQueuedJob(id));

  Future<void> _run(FleetAction action, Future<void> Function() perform) async {
    if (_pending != null) return;
    _pending = action;
    notifyListeners();
    try {
      await perform();
    } finally {
      // Also after a failure, which may have changed something all the same.
      if (!_disposed) await refresh();
      _pending = null;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poller.stop();
    super.dispose();
  }
}
