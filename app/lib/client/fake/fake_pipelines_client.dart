import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/background_job.dart';
import '../../schema/pipeline.dart';
import '../../schema/queue_eta.dart';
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
    _jobs.workflowOf = _workflowAfter;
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
  List<WorkflowReadJob> workflowJobs = const [
    WorkflowReadJob(id: 'build', name: 'build', runsOn: 'ubuntu-latest', steps: 4),
    WorkflowReadJob(id: 'test', name: 'test', runsOn: 'ubuntu-latest', steps: 3),
    WorkflowReadJob(id: 'lint', name: 'lint', runsOn: 'ubuntu-latest', steps: 2),
  ];

  /// How a test of all jobs of a workflow ends.
  WorkflowTestStatus workflowResult = const WorkflowTestStatus(
    path: '',
    outcome: WorkflowTestOutcome.succeeded,
    jobs: [
      WorkflowTestJob(id: 'build', name: 'build', state: PipelineStepState.succeeded, durationSeconds: 42),
      WorkflowTestJob(id: 'test', name: 'test', state: PipelineStepState.succeeded, durationSeconds: 71),
      WorkflowTestJob(id: 'lint', name: 'lint', state: PipelineStepState.succeeded, durationSeconds: 9),
    ],
    notices: [],
    unsupportedSkips: [],
  );

  /// The videos of the repository.
  final List<String> videoNames = ['launch', 'social/vertical'];

  /// Whether the video's file can be edited; false for one in JSON.
  bool canEditVideo = true;

  /// What a search says beside its results.
  String? musicWarning;

  /// How a video has to name the track that is added next.
  String? musicCredit;

  /// The track of each video that has one.
  final Map<String, String> videoMusic = {};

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

  @override
  Future<WorkflowReadReply> workflow(String path) async {
    connection.check();
    if (!path.endsWith('.yml') && !path.endsWith('.yaml')) throw DaemonRefused('$path is not a workflow');
    return WorkflowReadReply(path: path, name: 'CI', folder: '/web', jobs: workflowJobs);
  }

  /// Each look finds one more job done, and the end of the output finds all of them done.
  WorkflowTestStatus _workflowAfter(JobRequest request, int looks) {
    final WorkflowTestStatus(:jobs, :outcome, :notices, :unsupportedSkips) = workflowResult;
    final asked = [
      for (final job in jobs)
        if (request.arguments['job'] == null || request.arguments['job'] == job.id) job,
    ];
    final hasEnded = looks >= _jobs.output[JobKind.testWorkflow]!.length;
    final done = hasEnded ? asked.length : looks - 1;
    return WorkflowTestStatus(
      path: request.arguments['path']! as String,
      outcome: hasEnded ? outcome : null,
      notices: hasEnded ? notices : const [],
      unsupportedSkips: hasEnded ? unsupportedSkips : const [],
      jobs: [
        for (final (index, job) in asked.indexed)
          index < done
              ? job
              : WorkflowTestJob(
                  id: job.id,
                  name: job.name,
                  state: index == done ? PipelineStepState.running : PipelineStepState.pending,
                ),
      ],
    );
  }

  @override
  Future<VideoProjectsReply> videos(String repository) async {
    connection.check();
    return VideoProjectsReply(
      repository: repository,
      videos: List.of(videoNames)..sort(),
      outputPath: '$repository/.kinhin/videos/out',
      music: [
        for (final MapEntry(key: video, value: track) in videoMusic.entries) VideoMusicUse(video: video, track: track),
      ],
      savedTracks: const [],
    );
  }

  @override
  Future<VideoProjectsReply> createVideo(String repository, String name) async {
    connection.check();
    if (videoNames.contains(name)) throw DaemonRefused('$name exists. kinhin will not overwrite it.');
    videoNames.add(name);
    return videos(repository);
  }

  @override
  Future<VideoMusicSearchReply> searchMusic(String query) async {
    connection.check();
    return VideoMusicSearchReply(
      warning: musicWarning,
      tracks: const [
        VideoMusicTrack(id: 'first-light', title: 'First Light', source: 'kinhin', license: 'CC0', builtIn: true),
        VideoMusicTrack(
          id: '2f5d351d',
          title: 'Lofi Loop',
          creator: 'holizna',
          source: 'freesound',
          license: 'CC0',
          builtIn: false,
          durationSeconds: 125,
        ),
      ],
    );
  }

  @override
  Future<VideoMusicAddReply> addMusic(String repository, String video, VideoMusicTrack track) async {
    connection.check();
    if (canEditVideo) videoMusic[video] = track.title;
    return VideoMusicAddReply(credit: musicCredit, lines: canEditVideo ? null : 'music:\n  track: "${track.id}"');
  }
}
