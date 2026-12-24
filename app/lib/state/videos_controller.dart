import 'package:flutter/foundation.dart';

import '../client/diagnostics_client.dart';
import '../schema/background_job.dart';
import '../schema/video_project.dart';

/// The repository whose video to make, and the search for music. Both stay when the sheet closes. Every call throws an
/// `RpcFailure` when the daemon does not do it.
final class VideosController extends ChangeNotifier {
  /// Creates the controller.
  VideosController(this._client);

  /// The name of a video that got none.
  static const defaultName = 'launch';

  final DiagnosticsClient _client;
  VideoProjects? _projects;
  String? _video;
  bool _fast = true;
  MusicResults? _music;
  AddedMusic? _added;
  bool _busy = false;
  bool _disposed = false;

  /// The repository and its videos; null until one is chosen.
  VideoProjects? get projects => _projects;

  /// The video to make.
  String? get video => _video;
  set video(String? video) {
    _video = video;
    _added = null;
    notifyListeners();
  }

  /// Whether to make a quick, rough version.
  bool get fast => _fast;
  set fast(bool fast) {
    _fast = fast;
    notifyListeners();
  }

  /// What the last search found.
  MusicResults? get music => _music;

  /// The track that was added last to the chosen [video].
  AddedMusic? get added => _added;

  /// Whether the daemon works on a call.
  bool get isBusy => _busy;

  Future<void> _work(Future<void> Function() work) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await work();
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _read(String repository, {String? select}) async {
    final projects = await _client.videos(repository);
    _projects = projects;
    _video = projects.videos.contains(select) ? select : projects.videos.firstOrNull;
  }

  /// Chooses the repository in the folder [path].
  Future<void> open(String path) => _work(() => _read(path));

  /// Writes a first version of the video [name], or of [defaultName], and chooses it.
  Future<void> create(String name) => _work(() async {
    final chosen = name.trim().isEmpty ? defaultName : name.trim();
    final repository = _projects!.repository;
    await _client.createVideo(repository, chosen);
    await _read(repository, select: chosen);
  });

  /// Looks for music. It does nothing without a [query].
  Future<void> searchMusic(String query) async {
    if (query.trim().isEmpty) return;
    await _work(() async {
      _added = null;
      _music = await _client.searchMusic(query.trim());
    });
  }

  /// Adds [track] to the chosen video.
  Future<void> addMusic(MusicTrack track) =>
      _work(() async => _added = await _client.addMusic(_projects!.repository, _video!, track.id));

  /// The work for `JobsController`.
  JobRequest get request =>
      JobRequest(JobKind.makeVideo, arguments: {'repository': _projects!.repository, 'video': _video!, 'fast': _fast});

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
