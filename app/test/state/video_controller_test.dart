import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/state/job_places.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/video_controller.dart';

void main() {
  late FakeKinhinClient client;
  late JobsController jobs;
  late VideoController video;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    jobs = JobsController(client.jobs);
    video = VideoController(client.pipelines, jobs);
  });

  test('a repository lists its videos and selects the first', () async {
    await video.open('/web');
    expect((video.folder!.repository, video.selected, video.fast), ('/web', 'launch', true));
    client.pipelines.videoNames.clear();
    await video.open('/empty');
    expect(video.selected, isNull);
    video.dispose();
  });

  test('a new video is selected, and is called launch when it has no name', () async {
    client.pipelines.videoNames.clear();
    await video.open('/web');
    await video.create('  ');
    expect(video.selected, 'launch');
    await video.create(' demo ');
    expect(video.selected, 'demo');
    expect(video.folder!.videos, ['demo', 'launch']);
    await expectLater(video.create('demo'), throwsA(isA<DaemonRefused>()));
    video.dispose();
  });

  test('a build goes on without the sheet, which finds it again', () {
    fakeAsync((async) {
      video.open('/web').ignore();
      async.flushMicrotasks();
      video
        ..selected = 'social/vertical'
        ..fast = false;
      video.build().ignore();
      async.flushMicrotasks();
      expect(client.jobs.requests.single.arguments, {'repository': '/web', 'video': 'social/vertical', 'fast': false});
      video.dispose();
      final again = VideoController(client.pipelines, jobs)..resume().ignore();
      async.flushMicrotasks();
      expect((again.folder!.repository, again.selected, again.fast), ('/web', 'social/vertical', false));
      client.failure = const DaemonNotRunning();
      final offline = VideoController(client.pipelines, jobs)..resume().ignore();
      async.flushMicrotasks();
      expect(offline.folder, isNull);
      client.failure = null;
      async.elapse(const Duration(seconds: 5));
      expect(jobs[JobPlaces.video]!.state, JobState.succeeded);
      again.dispose();
      offline.dispose();
      jobs.dispose();
    });
  });

  test('shows a build from before the app was opened again, without its video', () async {
    await client.jobs.start(const JobRequest(JobKind.makeVideo));
    await video.resume();
    expect((jobs[JobPlaces.video]!.isRunning, video.folder), (true, null));
    final closed = VideoController(client.pipelines, jobs);
    final resumed = closed.resume();
    closed.dispose();
    await resumed;
    expect(closed.folder, isNull);
    video.dispose();
    jobs.dispose();
  });

  test('finds music and puts it into the selected video', () async {
    await video.open('/web');
    await video.search('  ');
    expect(video.tracks, isEmpty);
    expect(video.notice, isNull);
    final track = (await client.pipelines.searchMusic('lofi')).tracks.first;
    final searching = video.search('lofi');
    expect(video.busyWithMusic, isTrue);
    await video.addMusic(track);
    await searching;
    expect((video.tracks.length, video.notice, video.busyWithMusic), (2, null, false));
    await video.addMusic(video.tracks.last);
    expect(video.notice, isA<MusicAdded>().having((it) => (it.title, it.video), 'track', ('Lofi Loop', 'launch')));
    expect(video.currentMusic, 'Lofi Loop');
    final adding = video.addMusic(video.tracks.last);
    // The daemon goes away after it added the track.
    client.failure = const DaemonNotRunning();
    await adding;
    expect(video.notice, isA<MusicAdded>());
    client.failure = null;
    client.pipelines
      ..canEditVideo = false
      ..musicCredit = 'by holizna';
    await video.addMusic(video.tracks.last);
    expect(
      video.notice,
      isA<MusicSaved>()
          .having((it) => it.lines, 'lines', contains('track:'))
          .having((it) => it.credit, 'credit', 'by holizna'),
    );
    client.pipelines.musicWarning = 'Openverse is slow today';
    await video.search('lofi');
    expect(video.notice, isA<MusicWarning>().having((it) => it.text, 'text', 'Openverse is slow today'));
    client.connection.failOnce = const DaemonRefused('offline');
    await video.search('lofi');
    expect(video.tracks, isEmpty);
    expect(video.notice, isA<MusicFailed>());
    video.dispose();
  });
}
