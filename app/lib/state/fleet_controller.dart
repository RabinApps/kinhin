import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/kinhin_client.dart';
import '../rpc/rpc_failure.dart';
import 'app_log.dart';
import 'live_controller.dart';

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

  /// Start the queued jobs of a forge again.
  requeue,

  /// Cancel the queued jobs of a forge.
  skip,
}

/// The fleet. The shell and the Fleet page read this object and act through it, so they cannot disagree.
final class FleetController extends LiveController<FleetStatus> {
  /// Creates the controller of the fleet behind [_client]. It looks at nothing until [startPolling] or [refresh]. The [_log]
  /// gets what the daemon does not do, and when it comes and goes.
  FleetController(this._client, {this._log}) {
    addListener(_noteConnection);
  }

  final KinhinClient _client;
  final AppLog? _log;
  bool? _isAttached;
  bool _diskPressureDismissed = false;
  bool _windowShown = true;
  bool _menuOpen = false;

  /// Whether a question about the fleet is on screen. There is never a second one.
  bool isConfirming = false;

  /// Whether the window is on screen. It counts as [watched] then, and also while the [menuOpen].
  bool get windowShown => _windowShown;
  set windowShown(bool shown) {
    _windowShown = shown;
    watched = _windowShown || _menuOpen;
  }

  /// Whether the menu in the menu bar or tray is open, which shows the fleet as well.
  bool get menuOpen => _menuOpen;
  set menuOpen(bool open) {
    _menuOpen = open;
    watched = _windowShown || _menuOpen;
  }

  void _noteConnection() {
    final isAttached = failure == null;
    if (isAttached == _isAttached || (isAttached && value == null)) return;
    _isAttached = isAttached;
    isAttached ? _log?.info('app', 'attached to the daemon') : _log?.warn('app', 'fleet poll failed: $failure');
  }

  @override
  Future<void> act(Object action, Future<void> Function() perform) async {
    try {
      await super.act(action, perform);
    } on RpcFailure catch (failure) {
      _log?.error('app', '${(action as FleetAction).name} failed: $failure');
      rethrow;
    }
  }

  /// The daemon also samples CPU and memory while someone watches.
  @override
  Future<FleetStatus> fetch() => _client.status(includeUsage: watched);

  @override
  void onAnswer(FleetStatus value) {
    if (value.diskPressureNotice == null) _diskPressureDismissed = false;
  }

  /// The disk warning, until the user dismisses it. A later shortage warns again.
  String? get diskPressureNotice => _diskPressureDismissed ? null : value?.diskPressureNotice;

  /// What the fleet is doing. A start or stop under way comes first, because the status is out of date until it ends.
  FleetState get state => switch ((pending, failure, value)) {
    (FleetAction.start, _, _) => FleetState.starting,
    (FleetAction.stop, _, _) => FleetState.stopping,
    (_, != null, _) => FleetState.unreachable,
    (_, _, null) => FleetState.checking,
    (_, _, FleetStatus(running: false)) => FleetState.stopped,
    (_, _, FleetStatus(paused: true)) => FleetState.paused,
    _ => FleetState.running,
  };

  /// Whether the fleet does not use `config.yaml` as somebody changed it outside the app. False for a daemon that does
  /// not tell.
  bool get hasNewConfig => failure == null && (value?.configChanged ?? false);

  /// Whether the last look found the fleet taking jobs. False while that is unknown. A start or stop under way does not
  /// count until it is done.
  bool get isServing => failure == null && (value?.running ?? false) && !value!.paused;

  /// Hides the disk warning for as long as this shortage lasts.
  void dismissDiskPressure() {
    _diskPressureDismissed = true;
    notify();
  }

  /// Starts the fleet. This and every other action throws an [RpcFailure] when the daemon does not do it, and does
  /// nothing while another action is under way.
  Future<void> start() => act(FleetAction.start, _client.start);

  /// Stops the fleet.
  Future<void> stop() => act(FleetAction.stop, _client.stop);

  /// Pauses the fleet.
  Future<void> pause() => act(FleetAction.pause, _client.pause);

  /// Ends a pause.
  Future<void> resume() => act(FleetAction.resume, _client.resume);

  /// Removes the instance [id] and any job on it.
  Future<void> deleteInstance(String id) => act(FleetAction.deleteInstance, () => _client.deleteVm(id));

  /// Runs the queued job [id] next, after the other pinned jobs, or at the place [index] among them.
  Future<void> pinJob(String id, {int? index}) => act(FleetAction.pinJob, () => _client.pinQueuedJob(id, index: index));

  /// Puts the queued job [id] back in its place.
  Future<void> unpinJob(String id) => act(FleetAction.unpinJob, () => _client.unpinQueuedJob(id));

  /// Starts the queued jobs of [account] again.
  Future<void> requeue(AttachedForge account) =>
      act(FleetAction.requeue, () => _forEachForge(account, _client.pipelines.requeue));

  /// Cancels the queued jobs of [account].
  Future<void> skip(AttachedForge account) =>
      act(FleetAction.skip, () => _forEachForge(account, _client.pipelines.skip));

  /// An account of a whole organization stands for every forge of the fleet.
  Future<void> _forEachForge(AttachedForge account, Future<void> Function(ForgeId) work) async {
    final forges = account.attributesByRepo ? {for (final it in value!.forges!) it.forge} : {account.forge};
    for (final forge in forges) {
      await work(forge);
    }
  }
}
