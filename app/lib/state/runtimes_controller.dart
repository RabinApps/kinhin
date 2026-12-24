import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/runtimes_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/runtimes_status.dart';
import 'jobs_controller.dart';
import 'live_controller.dart';

/// The tools of the runtimes, and the installs and image builds that change them.
final class RuntimesController extends LiveController<RuntimesStatus> {
  /// Creates the controller. It looks less often than others: a look asks every tool.
  RuntimesController(this._client, this._jobs)
    : super(watchedInterval: const Duration(seconds: 15), idleInterval: const Duration(seconds: 60)) {
    _jobs.addListener(_onJobs);
  }

  final RuntimesClient _client;
  final JobsController _jobs;
  final Set<Object> _running = {};

  /// The place of the install of [runtime]'s tool in the [JobsController].
  static Object installPlace(RuntimeId runtime) => ('install', runtime);

  /// The place of a build of [runtime]'s [image].
  static Object imagePlace(RuntimeId runtime, String image) => ('image', runtime, image);

  /// Whether the app can install tools here. Otherwise the user does it in a terminal.
  bool get canInstall => _jobs.canStart(JobKind.installTool);

  /// Whether the app can build images here.
  bool get canBuild => _jobs.canStart(JobKind.buildImage);

  /// Whether an install or a build runs. They run one at a time, because each keeps the machine busy.
  bool get busy => _running.isNotEmpty;

  @override
  Future<RuntimesStatus> fetch() => _client.runtimesStatus();

  /// Installs [runtime]'s tool with [option]. With [prepareImage] its base image follows.
  Future<void> install(RuntimeId runtime, InstallChoice option, {bool prepareImage = false}) => _start(
    installPlace(runtime),
    JobRequest(
      JobKind.installTool,
      arguments: {'runtime': runtime.raw, 'option': option.id, 'prepare_image': prepareImage},
    ),
  );

  /// Builds [image] for [runtime], or builds it again.
  Future<void> buildImage(RuntimeId runtime, String image) => _start(
    imagePlace(runtime, image),
    JobRequest(JobKind.buildImage, arguments: {'runtime': runtime.raw, 'image': image}),
  );

  /// Starts the service of Apple container.
  Future<void> startContainerService() => act(#startService, _client.startContainerService);

  /// Pins the Tart image [reference] to the version its registry serves now.
  Future<PinnedImage> pinImage(String reference) => _client.pinImage(reference);

  Future<void> _start(Object place, JobRequest request) async {
    if (busy) return;
    _running.add(place);
    notify();
    try {
      await _jobs.start(place, request);
    } on RpcFailure {
      _running.remove(place);
      notify();
      rethrow;
    }
  }

  void _onJobs() {
    final before = _running.length;
    _running.removeWhere((place) => !(_jobs[place]?.isRunning ?? true));
    if (_running.length < before) {
      // What the job installed or built shows at once, not with the next look.
      refresh().ignore();
      notify();
    }
  }

  @override
  void dispose() {
    _jobs.removeListener(_onJobs);
    super.dispose();
  }
}
