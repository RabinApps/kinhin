import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/background_job.dart';
import '../../schema/pipeline.dart';
import '../../schema/queue_eta.dart';
import '../../schema/video.dart';
import '../../schema/workflow_test.dart';
import '../pipelines_client.dart';
import 'fake_connection.dart';
import 'fake_jobs_client.dart';

/// The pipelines, the queue's ETA, the workflow test and the videos, in memory. It works on the instances and the queue
/// of the fleet it belongs to.
final class FakePipelinesClient implements PipelinesClient {
  /// Creates it on [connection] for the fleet with [_records] and [_queue].
  FakePipelinesClient(this.connection, this._records, this._queue, this._jobs, {required DateTime Function() now})
    : _now = now,
      _started = now() {
    _jobs.output[JobKind.testWorkflow] = const [
      'build: pnpm build',
      'test: pnpm test',
      'lint: pnpm lint',
      'All jobs ran.',
    ];
    _jobs.output[JobKind.makeVideo] = const [
      '==> launch: docker, image ghcr.io/rabinapps/kinhin-video',
      '==> voice-over',
      '==> scenes',
      'wrote out/launch.mp4',
    ];
  }

  /// Tells it to fail.
  final FakeConnection connection;

  final List<VmRecord> _records;
  final List<FleetJobsReportEntry> _queue;
  final FakeJobsClient _jobs;
  final DateTime Function() _now;
  final DateTime _started;

  /// How far the estimate is; null for a daemon without `eta_status`.
  EtaState? etaState = EtaState.ready;

  /// The instances whose job has ended.
  final Set<String> ended = {};

  /// What every step and job printed; null when the forge has no output.
  PipelineLog? log = const PipelineLog(
    text:
        r'$ pnpm build'
        '\nvite v5 building for production…\n✓ 214 modules transformed',
    scope: PipelineLogScope.step,
    truncated: false,
    fetchedAt: ReferenceDate(0),
  );

  /// The jobs of every workflow file.
  Map<String, String> workflowJobs = const {'build': 'build', 'test': 'test', 'lint': 'lint'};

  /// How a test of a workflow ends.
  WorkflowReport workflowResult = const WorkflowReport(
    state: PipelineStepState.succeeded,
    jobs: {
      'build': WorkflowJobResult(PipelineStepState.succeeded, duration: Duration(seconds: 42)),
      'test': WorkflowJobResult(PipelineStepState.succeeded, duration: Duration(seconds: 71)),
      'lint': WorkflowJobResult(PipelineStepState.succeeded, duration: Duration(seconds: 9)),
    },
  );

  /// The videos of the repository.
  final List<String> videoNames = ['launch', 'social/vertical'];

  /// Whether the video's file can be edited; false for one in JSON.
  bool canEditVideo = true;

  /// What a search says beside its results.
  String? musicWarning;

  @override
  Future<Pipeline?> pipeline(String instance) async {
    connection.check();
    if (_records.every((record) => record.id != instance)) {
      throw DaemonRefused("'$instance' is not a VM managed by kinhin");
    }
    if (ended.contains(instance)) return null;
    return switch (instance) {
      'vm-a1' => _githubPipeline(),
      'ctr-a1' => _gitlabPipeline(),
      _ => null,
    };
  }

  ReferenceDate _ago(int seconds) => ReferenceDate.fromDateTime(_started.subtract(Duration(seconds: seconds)));

  Pipeline _githubPipeline() => Pipeline(
    PipelineDetail(
      fetchedAt: ReferenceDate.fromDateTime(_now()),
      forge: ForgeId.github,
      granularity: PipelineGranularity.step,
      title: 'CI',
      repository: 'acme/web',
      ref: 'main',
      sha: 'abcdef1234567',
      url: 'https://github.com/acme/web/actions/runs/1',
      state: PipelineStepState.running,
      startedAt: _ago(130),
      jobs: [
        PipelineJob(
          id: '1',
          name: 'build',
          isCurrent: true,
          state: PipelineStepState.running,
          startedAt: _ago(130),
          url: 'https://github.com/acme/web/actions/runs/1/job/1',
          steps: [
            PipelineStep(
              name: 'Set up job',
              state: PipelineStepState.succeeded,
              startedAt: _ago(130),
              finishedAt: _ago(126),
            ),
            PipelineStep(
              name: 'Checkout',
              state: PipelineStepState.succeeded,
              startedAt: _ago(124),
              finishedAt: _ago(118),
            ),
            PipelineStep(name: 'pnpm build', state: PipelineStepState.running, startedAt: _ago(112)),
            const PipelineStep(name: 'Test', state: PipelineStepState.pending),
          ],
        ),
        PipelineJob(
          id: '2',
          name: 'lint',
          isCurrent: false,
          state: PipelineStepState.failed,
          startedAt: _ago(130),
          finishedAt: _ago(100),
          steps: const [],
        ),
      ],
    ),
    typical: const {
      (job: '1', step: null): Duration(seconds: 178),
      (job: '1', step: 2): Duration(seconds: 124),
      (job: '1', step: 3): Duration(seconds: 36),
    },
  );

  Pipeline _gitlabPipeline() => Pipeline(
    PipelineDetail(
      fetchedAt: ReferenceDate.fromDateTime(_now()),
      forge: ForgeId.gitlab,
      granularity: PipelineGranularity.job,
      title: 'Pipeline #1482',
      repository: 'acme/api',
      state: PipelineStepState.running,
      jobs: [
        for (final name in const ['test', 'lint'])
          PipelineJob(
            id: name,
            name: name,
            isCurrent: true,
            state: PipelineStepState.running,
            startedAt: _ago(60),
            steps: const [],
          ),
      ],
    ),
  );

  @override
  Future<PipelineLog?> output(String instance, PipelineStage stage) async {
    connection.check();
    return log;
  }

  /// Only GitHub can do this, as in the daemon.
  void _checkForge(ForgeId forge) {
    connection.check();
    if (forge != ForgeId.github) throw DaemonRefused('${forge.raw} cannot change its queued jobs');
  }

  @override
  Future<void> requeue(ForgeId forge) async {
    _checkForge(forge);
    final now = ReferenceDate.fromDateTime(_now());
    for (final (index, job) in _queue.indexed) {
      if (job.forge == forge.raw) {
        _queue[index] = FleetJobsReportEntry.fromJson({...job.toJson(), 'enqueuedAt': now.seconds});
      }
    }
  }

  @override
  Future<void> skip(ForgeId forge) async {
    _checkForge(forge);
    _queue.removeWhere((job) => job.forge == forge.raw);
  }

  /// The seconds each job of the design's frames still needs, when the fleet was made.
  static const _queuedSeconds = {'job-1': 108, 'job-2': 156, 'job-3': 104, 'job-4': 78};
  static const _runningSeconds = {
    (instance: 'vm-a1', runner: 'vm-a1'): 48,
    (instance: 'ctr-a1', runner: 'ctr-a1-1'): 26,
    (instance: 'ctr-a1', runner: 'ctr-a1-2'): 31,
  };

  @override
  Future<QueueEta> eta() async {
    connection.check();
    final state = etaState;
    if (state == null) throw const DaemonTooOld();
    final passed = _now().difference(_started);
    final queued = {
      for (final job in _queue)
        if (_queuedSeconds[job.id] case final seconds?) job.id!: Duration(seconds: seconds),
    };
    return switch (state) {
      EtaState.off => const QueueEta(enabled: false),
      EtaState.empty => const QueueEta(enabled: true, minSamples: 20),
      EtaState.building => const QueueEta(enabled: true, samples: 12, minSamples: 20),
      EtaState.ready => QueueEta(
        enabled: true,
        samples: 24,
        minSamples: 20,
        lookbackDays: 30,
        queueDepth: _queue.length,
        jobSlots: 8,
        mean: const Duration(seconds: 78),
        median: const Duration(seconds: 72),
        clear: queued.values.fold<Duration?>(null, (last, it) => last == null || it > last ? it : last),
        confidence: EtaConfidence.medium,
        queued: queued,
        running: {
          for (final MapEntry(:key, value: seconds) in _runningSeconds.entries)
            if (_records.any((record) => record.id == key.instance))
              key: passed.inSeconds < seconds ? Duration(seconds: seconds) - passed : Duration.zero,
        },
      ),
    };
  }

  int _testLooks = 0;
  int _testsSeen = 0;

  @override
  Future<WorkflowFile> workflow(String path) async {
    connection.check();
    if (!path.endsWith('.yml') && !path.endsWith('.yaml')) throw DaemonRefused('$path is not a workflow');
    return WorkflowFile(path: path, name: 'CI', jobs: workflowJobs);
  }

  /// Each look finds one more job done, and the last job of the test ends it.
  @override
  Future<WorkflowReport> workflowReport(String path) async {
    connection.check();
    final tests = _jobs.requests.where((request) => request.kind == JobKind.testWorkflow).length;
    if (tests != _testsSeen) {
      _testsSeen = tests;
      _testLooks = 0;
    }
    final done = _testLooks++;
    if (done >= workflowResult.jobs.length) return workflowResult;
    return WorkflowReport(
      state: PipelineStepState.running,
      jobs: {
        for (final (index, MapEntry(:key, :value)) in workflowResult.jobs.entries.indexed)
          key: switch (index.compareTo(done)) {
            < 0 => value,
            0 => const WorkflowJobResult(PipelineStepState.running),
            _ => const WorkflowJobResult(PipelineStepState.pending),
          },
      },
    );
  }

  @override
  Future<VideoFolder> videos(String repository) async {
    connection.check();
    return VideoFolder(
      repository: repository,
      videos: List.of(videoNames)..sort(),
      outputPath: '$repository/.kinhin/videos/out',
    );
  }

  @override
  Future<VideoFolder> createVideo(String repository, String name) async {
    connection.check();
    if (videoNames.contains(name)) throw DaemonRefused('$name exists. kinhin will not overwrite it.');
    videoNames.add(name);
    return videos(repository);
  }

  @override
  Future<MusicSearch> searchMusic(String query) async {
    connection.check();
    return MusicSearch(
      warning: musicWarning,
      tracks: const [
        MusicTrack(id: 'first-light', title: 'First Light', source: 'kinhin', license: 'CC0', builtIn: true),
        MusicTrack(
          id: '2f5d351d',
          title: 'Lofi Loop',
          creator: 'holizna',
          source: 'freesound',
          license: 'CC0',
          duration: Duration(seconds: 125),
        ),
      ],
    );
  }

  @override
  Future<String?> addMusic(String repository, String video, MusicTrack track) async {
    connection.check();
    return canEditVideo ? null : 'music:\n  track: "${track.id}"';
  }
}
