import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/pipelines_client.dart';
import '../rpc/rpc_failure.dart';
import '../schema/background_job.dart';
import '../schema/video.dart';
import 'jobs_controller.dart';

/// What the last search for music, or the last track that was added, has to say.
sealed class MusicNotice {
  const MusicNotice();
}

/// A search worked, with a warning in the daemon's words.
final class MusicWarning extends MusicNotice {
  /// Creates the notice.
  const MusicWarning(this.text);

  /// The warning.
  final String text;
}

/// A search or an addition failed.
final class MusicFailed extends MusicNotice {
  /// Creates the notice.
  const MusicFailed(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// A track is in a video now.
final class MusicAdded extends MusicNotice {
  /// Creates the notice.
  const MusicAdded(this.title, this.video);

  /// The track.
  final String title;

  /// The video.
  final String video;
}

/// A track is saved, and the user must add it to the video's file.
final class MusicSaved extends MusicNotice {
  /// Creates the notice.
  const MusicSaved(this.title, this.lines);

  /// The track.
  final String title;

  /// What to add to the file.
  final String lines;
}

/// The "Make a video" sheet: a repository with its videos, the build of one, and music for it.
final class VideoController extends ChangeNotifier {
  /// Creates the controller. When a build runs or ran before, it shows that one again.
  VideoController(this._client, this._jobs) {
    if (_jobs[place]?.request.arguments case {
      'repository': final String repository,
      'video': final String video,
      'fast': final bool fast,
    }) {
      _fast = fast;
      _selected = video;
      unawaited(open(repository).catchError((_) {}, test: (error) => error is RpcFailure));
    }
  }

  /// Where [JobsController] keeps the build.
  static const place = JobKind.makeVideo;

  final PipelinesClient _client;
  final JobsController _jobs;

  VideoFolder? _folder;
  String? _selected;
  bool _fast = true;
  bool _busyWithMusic = false;
  List<MusicTrack> _tracks = const [];
  MusicNotice? _notice;
  bool _disposed = false;

  /// The repository and its videos; null until one was chosen.
  VideoFolder? get folder => _folder;

  /// The video to build.
  String? get selected => _selected;
  set selected(String? video) {
    _selected = video;
    _notify();
  }

  /// Whether to build a quick preview and not the finished video.
  bool get fast => _fast;
  set fast(bool fast) {
    _fast = fast;
    _notify();
  }

  /// The music the last search found.
  List<MusicTrack> get tracks => _tracks;

  /// What the last search or addition has to say.
  MusicNotice? get notice => _notice;

  /// Whether a search or an addition is under way.
  bool get busyWithMusic => _busyWithMusic;

  /// Shows the videos of [repository]. Throws an [RpcFailure].
  Future<void> open(String repository) async => _take(await _client.videos(repository));

  /// Creates the video [name], or `launch` when it is empty, and selects it. Throws an [RpcFailure].
  Future<void> create(String name) async {
    final video = name.trim().isEmpty ? 'launch' : name.trim();
    final folder = await _client.createVideo(_folder!.repository, video);
    _selected = video;
    _take(folder);
  }

  void _take(VideoFolder folder) {
    _folder = folder;
    if (!folder.videos.contains(_selected)) _selected = folder.videos.firstOrNull;
    _notify();
  }

  /// Builds the selected video. Throws an [RpcFailure] when the build does not start.
  Future<void> build() => _jobs.start(
    place,
    JobRequest(place, arguments: {'repository': _folder!.repository, 'video': _selected!, 'fast': _fast}),
  );

  /// Looks for music. An empty [query] does nothing.
  Future<void> search(String query) async {
    if (query.trim().isEmpty) return;
    _tracks = const [];
    await _music(() async {
      final found = await _client.searchMusic(query.trim());
      _tracks = found.tracks;
      return found.warning == null ? null : MusicWarning(found.warning!);
    });
  }

  /// Puts [track] into the selected video.
  Future<void> addMusic(MusicTrack track) {
    final video = _selected!;
    return _music(() async {
      final lines = await _client.addMusic(_folder!.repository, video, track);
      return lines == null ? MusicAdded(track.title, video) : MusicSaved(track.title, lines);
    });
  }

  Future<void> _music(Future<MusicNotice?> Function() work) async {
    if (_busyWithMusic) return;
    _busyWithMusic = true;
    _notice = null;
    _notify();
    try {
      _notice = await work();
    } on RpcFailure catch (failure) {
      _notice = MusicFailed(failure);
    }
    _busyWithMusic = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
