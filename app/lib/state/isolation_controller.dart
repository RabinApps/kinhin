import '../client/isolation_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/sandbox_status.dart';
import 'job_places.dart';
import 'jobs_controller.dart';
import 'live_controller.dart';

/// Whether tasks can run in a sandbox, and as whom.
final class IsolationController extends LiveController<SandboxStatus> {
  /// Creates the controller. A look starts the programs it checks, so it looks less often than others do.
  IsolationController(this._client, this._jobs) : super(watchedInterval: const Duration(seconds: 15)) {
    _jobs.addListener(_onJobs);
  }

  final IsolationClient _client;
  final JobsController _jobs;
  bool _isInstalling = false;

  /// Whether the app can install what the sandbox is built with.
  bool get canInstallEngine => _jobs.canStart(JobKind.installSandbox);

  /// Whether that install runs.
  bool get isInstallingEngine => _isInstalling;

  @override
  Future<SandboxStatus> fetch() async {
    // An install can go on that the app started before it was opened again.
    await _jobs.look(JobPlaces.of);
    return _client.sandbox();
  }

  /// Installs what the sandbox is built with and is missing. It is a job.
  Future<void> installEngine() => _jobs.start(JobPlaces.sandboxEngine, const JobRequest(JobKind.installSandbox));

  void _onJobs() {
    final isInstalling = _jobs[JobPlaces.sandboxEngine]?.isRunning ?? false;
    if (isInstalling == _isInstalling) return;
    _isInstalling = isInstalling;
    notify();
    // What it installed shows at once, not with the next look.
    if (!isInstalling) refresh().ignore();
  }

  @override
  void dispose() {
    _jobs.removeListener(_onJobs);
    super.dispose();
  }

  /// Allows or refuses sandboxed tasks as the user themselves, after an administrator agreed. It is [pending] until they
  /// answer. Whoever says no knows it, so that is no failure.
  Future<void> allowOwnUser({required bool allowed}) async {
    try {
      await act(#allowOwnUser, () => _client.allowOwnUser(allowed: allowed));
    } on DaemonRefused catch (refusal) {
      // Its words in docs/rpc-protocol.md.
      if (!refusal.message.startsWith('cancelled: ')) rethrow;
    }
  }
}
