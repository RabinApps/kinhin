import '../schema/runtimes_status.dart';

/// Says whether each runtime is ready for work. Installs, starts and image builds are jobs of the `JobsClient`.
abstract interface class RuntimesClient {
  /// The tool, the service and the images of every runtime.
  Future<RuntimesStatus> runtimesStatus();

  /// Asks the registry which version of the Tart image [reference] it serves, and pins the reference to that.
  Future<PinnedImage> pinImage(String reference);
}
