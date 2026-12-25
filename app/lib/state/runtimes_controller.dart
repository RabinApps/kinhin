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

  /// The image to build after the install of a place.
  final Map<Object, (RuntimeId, String)> _following = {};

  /// The place of the install of [runtime]'s tool in the [JobsController].
  static Object installPlace(RuntimeId runtime) => ('install', runtime);

  /// The place of a build of [runtime]'s [image].
  static Object imagePlace(RuntimeId runtime, String image) => ('image', runtime, image);

  /// Whether the app can install tools here. Otherwise the user does it in a terminal.
  bool get canInstall => _jobs.canStart(JobKind.installTool);

  /// Whether the app can start the service of [runtime]. Docker starts its own.
  bool canStartService(RuntimeId runtime) =>
      runtime == RuntimeId.appleContainer && _jobs.canStart(JobKind.startContainerService);

  /// Whether the app can build images here.
  bool get canBuild => _jobs.canStart(JobKind.buildImage);

  /// Whether an install or a build runs. They run one at a time, because each keeps the machine busy.
  bool get busy => _running.isNotEmpty;

  @override
  Future<RuntimesStatus> fetch() async {
    // Work can go on that the app started before it was opened again.
    final place = await _jobs.look(_placeOf);
    if (place != null) _running.add(place);
    return _client.runtimesStatus();
  }

  static Object _placeOf(JobRequest request) {
    final runtime = RuntimeId('${request.arguments['runtime']}');
    return request.kind == JobKind.buildImage
        ? imagePlace(runtime, '${request.arguments['image']}')
        : installPlace(runtime);
  }

  /// Installs [runtime]'s tool with [option]. The image called [thenImage] follows.
  Future<void> install(RuntimeId runtime, InstallChoice option, {String? thenImage}) async {
    if (busy) return;
    final place = installPlace(runtime);
    if (thenImage != null) _following[place] = (runtime, thenImage);
    await _start(place, JobRequest(JobKind.installTool, arguments: {'runtime': runtime.raw, 'method': option.method}));
  }

  /// Builds [image] for [runtime], or builds it again.
  Future<void> buildImage(RuntimeId runtime, String image) => _start(
    imagePlace(runtime, image),
    JobRequest(JobKind.buildImage, arguments: {'runtime': runtime.raw, 'image': image}),
  );

  /// Starts the service of Apple container.
  Future<void> startContainerService() => _start(
    installPlace(RuntimeId.appleContainer),
    JobRequest(JobKind.startContainerService, arguments: {'runtime': RuntimeId.appleContainer.raw}),
  );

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
      _following.remove(place);
      notify();
      rethrow;
    }
  }

  void _onJobs() {
    final ended = _running.where((place) => !(_jobs[place]?.isRunning ?? true)).toList();
    _running.removeAll(ended);
    if (ended.isNotEmpty) {
      for (final place in ended) {
        final next = _following.remove(place);
        if (next == null || _jobs[place]!.state != JobState.succeeded) continue;
        final (runtime, image) = next;
        // When it does not start, the page still offers it.
        buildImage(runtime, image).ignore();
      }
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
