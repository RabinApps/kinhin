import 'package:kinhin_schema/kinhin_schema.dart';

import '../client/pipelines_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/pipeline.dart';
import 'live_controller.dart';

/// What one look at an instance's pipeline found.
final class PipelineLook {
  const PipelineLook._({this.pipeline, this.endedAt, this.output});

  /// The last pipeline the forge reported. It stays after the job has ended.
  final Pipeline? pipeline;

  /// When a look first found the job gone; null while it runs.
  final DateTime? endedAt;

  /// The output of the job or step that was open.
  final StageOutput? output;
}

/// The output of one job or step.
final class StageOutput {
  const StageOutput._(this.stage, {this.log, this.failure});

  /// Whose output it is.
  final PipelineStage stage;

  /// The newest text; null when the forge has none.
  final PipelineLog? log;

  /// Why the last look at it failed. [log] is then the text from before.
  final RpcFailure? failure;
}

/// The pipeline on one instance, and where the user is in it: at the list of jobs, at one job's steps, or at the output
/// of a step or of the whole job.
final class PipelineController extends LiveController<PipelineLook> {
  /// Creates the controller of the pipeline on [instance].
  PipelineController(this._client, this.instance, {this._now = DateTime.now})
    : super(watchedInterval: const Duration(seconds: 2));

  final PipelinesClient _client;

  /// The instance.
  final String instance;

  final DateTime Function() _now;
  String? _jobId;
  PipelineStage? _stage;

  @override
  Future<PipelineLook> fetch() async {
    final before = value;
    final stage = _stage;
    final fresh = await _unlessGone(_client.pipeline(instance));
    return PipelineLook._(
      pipeline: fresh ?? before?.pipeline,
      endedAt: fresh == null && before?.pipeline != null ? before!.endedAt ?? _now() : null,
      output: stage == null ? null : await _look(stage),
    );
  }

  /// What [look] finds; null once the instance is gone, which is how a job that this controller knows ends. The daemon
  /// then knows no such instance: "'vm-a1' is not a VM managed by kinhin".
  Future<T?> _unlessGone<T>(Future<T?> look) async {
    try {
      return await look;
    } on DaemonRefused catch (failure) {
      if (pipeline == null || !failure.message.endsWith('is not a VM managed by kinhin')) rethrow;
      return null;
    }
  }

  Future<StageOutput> _look(PipelineStage stage) async {
    final before = output?.log;
    try {
      return StageOutput._(stage, log: await _unlessGone(_client.output(instance, stage)) ?? before);
    } on RpcFailure catch (failure) {
      return StageOutput._(stage, log: before, failure: failure);
    }
  }

  /// The pipeline; null until one was found.
  Pipeline? get pipeline => value?.pipeline;

  /// The job that is open; null at the list of jobs.
  PipelineJob? get job => pipeline?.detail.jobs.where((job) => job.id == _jobId).firstOrNull;

  /// The step or whole job whose output is open.
  PipelineStage? get stage => _stage;

  /// The step whose output is open; null for a whole job.
  PipelineStep? get step => switch (_stage?.step) {
    final index? => job?.steps.elementAtOrNull(index),
    null => null,
  };

  /// The open output; null until its first look has answered.
  StageOutput? get output => value?.output?.stage == _stage ? value?.output : null;

  /// Opens the steps of the job [id].
  void openJob(String id) {
    _jobId = id;
    _stage = null;
    notify();
  }

  /// Opens the output of the step at [step] of the open job, or of the whole job.
  Future<void> openOutput({int? step}) {
    _stage = (job: _jobId!, step: step);
    notify();
    return refresh();
  }

  /// One level up: from the output to the steps, and from there to the jobs.
  void back() {
    if (_stage == null) _jobId = null;
    _stage = null;
    notify();
  }

  /// The time that counts for a job or step in [state]: it stands still for one that never finished when its pipeline
  /// ended.
  DateTime clockFor(PipelineStepState state, DateTime now) => switch (value?.endedAt) {
    final ended? when state == PipelineStepState.running || state == PipelineStepState.pending => ended,
    _ => now,
  };
}
