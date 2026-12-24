import '../client/pipelines_client.dart';
import 'jobs_controller.dart';
import 'pipeline_controller.dart';
import 'video_controller.dart';
import 'workflow_test_controller.dart';

/// Makes the controllers of the sheets that open over the pages. Each sheet asks for its own and disposes of it.
final class SheetControllers {
  /// Creates the maker of controllers on [_client] and [_jobs].
  const SheetControllers(this._client, this._jobs);

  final PipelinesClient _client;
  final JobsController _jobs;

  /// For the pipeline on [instance].
  PipelineController pipeline(String instance) => PipelineController(_client, instance);

  /// For "Test a workflow".
  WorkflowTestController workflowTest() => WorkflowTestController(_client, _jobs);

  /// For "Make a video".
  VideoController video() => VideoController(_client, _jobs);
}
