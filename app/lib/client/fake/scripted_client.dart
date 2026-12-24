import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/pipeline.dart';
import '../../schema/queue_eta.dart';
import '../../schema/video.dart';
import '../../schema/workflow_test.dart';
import '../accounts_client.dart';
import '../config_client.dart';
import '../diagnostics_client.dart';
import '../host_client.dart';
import '../isolation_client.dart';
import '../jobs_client.dart';
import '../kinhin_client.dart';
import '../pipelines_client.dart';
import '../runtimes_client.dart';
import '../settings_client.dart';
import '../tasks_client.dart';
import '../toolchains_client.dart';
import 'demo_script.dart';
import 'fake_kinhin_client.dart';

/// A fleet that replays a [DemoScript]. The other pages show the fleet in memory that a [FakeKinhinClient] has.
final class ScriptedClient implements KinhinClient {
  /// Creates the fleet of [_script]. It is idle until [origin], which is now unless it is given.
  ScriptedClient(this._script, {DateTime? origin, DateTime Function() now = DateTime.now})
    : _now = now,
      _origin = origin ?? now();

  final DemoScript _script;
  final DateTime Function() _now;
  final FakeKinhinClient _rest = FakeKinhinClient(DemoFleet.idle);
  DateTime _origin;
  bool _running = true;
  bool _paused = false;

  double get _elapsed => _now().difference(_origin).inMilliseconds / 1000;

  @override
  HostClient get host => _rest.host;

  @override
  ConfigClient get config => _rest.config;

  @override
  JobsClient get jobs => _rest.jobs;

  @override
  TasksClient get tasks => _rest.tasks;

  @override
  AccountsClient get accounts => _rest.accounts;

  @override
  ToolchainsClient get toolchains => _rest.toolchains;

  @override
  RuntimesClient get runtimes => _rest.runtimes;

  @override
  IsolationClient get isolation => _rest.isolation;

  @override
  DiagnosticsClient get diagnostics => _rest.diagnostics;

  @override
  SettingsClient get settings => _rest.settings;

  @override
  late final PipelinesClient pipelines = _ScriptedPipelines(this);

  @override
  Future<FleetStatus> status({required bool includeUsage}) async =>
      _script.status(_elapsed, now: _now(), running: _running, paused: _paused);

  /// Starts the script from the beginning.
  @override
  Future<void> start() async {
    _running = true;
    _origin = _now();
  }

  @override
  Future<void> stop() async => _running = false;

  @override
  Future<void> pause() async => _paused = true;

  @override
  Future<void> resume() async => _paused = false;

  /// The script goes on.
  @override
  Future<void> deleteVm(String id) async {}

  @override
  Future<void> pinQueuedJob(String id, {int? index}) async {}

  @override
  Future<void> unpinQueuedJob(String id) async {}
}

final class _ScriptedPipelines implements PipelinesClient {
  _ScriptedPipelines(this._client);

  final ScriptedClient _client;

  PipelinesClient get _rest => _client._rest.pipelines;

  @override
  Future<Pipeline?> pipeline(String instance) async =>
      switch (_client._script.pipeline(instance, _client._elapsed, now: _client._now())) {
        final detail? => Pipeline(detail),
        null => null,
      };

  @override
  Future<PipelineLog?> output(String instance, PipelineStage stage) async => PipelineLog(
    text: DemoScript.log(stage.step),
    scope: stage.step == null ? PipelineLogScope.job : PipelineLogScope.step,
    fetchedAt: ReferenceDate.fromDateTime(_client._now()),
    truncated: false,
  );

  @override
  Future<void> requeue(ForgeId forge) async {}

  @override
  Future<void> skip(ForgeId forge) async {}

  /// Not in the script, so the page leaves the card out.
  @override
  Future<QueueEta> eta() async => throw const DaemonTooOld();

  @override
  Future<WorkflowFile> workflow(String path) => _rest.workflow(path);

  @override
  Future<WorkflowReport> workflowReport(String path) => _rest.workflowReport(path);

  @override
  Future<VideoFolder> videos(String repository) => _rest.videos(repository);

  @override
  Future<VideoFolder> createVideo(String repository, String name) => _rest.createVideo(repository, name);

  @override
  Future<MusicSearch> searchMusic(String query) => _rest.searchMusic(query);

  @override
  Future<String?> addMusic(String repository, String video, MusicTrack track) =>
      _rest.addMusic(repository, video, track);
}
