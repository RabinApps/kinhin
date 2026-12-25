import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/background_job.dart';

/// Where in the app each kind of long work shows, as the key of the job in the `JobsController`.
abstract final class JobPlaces {
  /// One command in a sandbox. It goes on when its sheet closes, and is there again when the sheet opens.
  static const Object command = #runCommand;

  /// The install of what the sandbox is built with.
  static const Object sandboxEngine = #sandboxEngine;

  /// The test of a workflow.
  static const Object workflow = #testWorkflow;

  /// The build of a video.
  static const Object video = #makeVideo;

  /// The install of [runtime]'s tool, or the start of its service.
  static Object install(RuntimeId runtime) => ('install', runtime);

  /// A build of [runtime]'s [image].
  static Object image(RuntimeId runtime, String image) => ('image', runtime, image);

  /// The place of [request], which the app may have started before it was opened again.
  static Object of(JobRequest request) {
    final runtime = RuntimeId('${request.arguments['runtime']}');
    return switch (request.kind) {
      JobKind.runCommand => command,
      JobKind.installSandbox => sandboxEngine,
      JobKind.testWorkflow => workflow,
      JobKind.makeVideo => video,
      JobKind.buildImage => image(runtime, '${request.arguments['image']}'),
      _ => install(runtime),
    };
  }
}
