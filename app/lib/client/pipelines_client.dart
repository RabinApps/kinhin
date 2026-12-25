import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/pipeline.dart';
import '../schema/queue_eta.dart';

/// Pipelines with their jobs, steps and output, the queue's work on the forges and its ETA, and the two tools that run
/// beside the fleet: the test of a workflow and the video builder.
abstract interface class PipelinesClient {
  /// The pipeline of the job on [instance]; null when none runs there.
  Future<Pipeline?> pipeline(String instance);

  /// What [stage] of the pipeline on [instance] printed so far; null when the forge has no output for it.
  Future<PipelineLog?> output(String instance, PipelineStage stage);

  /// Starts the waiting jobs of [forge] again.
  Future<void> requeue(ForgeId forge);

  /// Cancels the waiting jobs of [forge].
  Future<void> skip(ForgeId forge);

  /// When the queue will be clear.
  Future<QueueEta> eta();

  /// Reads the workflow file at [path]. `JobKind.testWorkflow` tests it, with the arguments `path` and `job`.
  Future<WorkflowReadReply> workflow(String path);

  /// The videos in the folder [repository]. `JobKind.makeVideo` builds one, with the arguments `repository`, `video` and
  /// `fast`.
  Future<VideoProjectsReply> videos(String repository);

  /// Writes a first version of the video [name], and returns the videos with it.
  Future<VideoProjectsReply> createVideo(String repository, String name);

  /// Looks for free music in the video image and, over the internet, at Openverse.
  Future<VideoMusicSearchReply> searchMusic(String query);

  /// Puts [track] into [video]. The answer has the lines that the user must add to the video's file when the daemon cannot
  /// edit it.
  Future<VideoMusicAddReply> addMusic(String repository, String video, VideoMusicTrack track);
}
