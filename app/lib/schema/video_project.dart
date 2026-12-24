/// The videos of one repository.
final class VideoProjects {
  /// Creates the list.
  const VideoProjects({required this.repository, required this.outputFolder, required this.videos});

  /// The repository's folder.
  final String repository;

  /// Where a finished video goes.
  final String outputFolder;

  /// The names of the videos in `.kinhin/videos/`.
  final List<String> videos;
}

/// A piece of music that a video may use.
final class MusicTrack {
  /// Creates the track.
  const MusicTrack({
    required this.id,
    required this.title,
    required this.license,
    this.source,
    this.creator,
    this.duration,
  });

  /// Its id, to add it with.
  final String id;

  /// Its title.
  final String title;

  /// Its license, such as `CC0`.
  final String license;

  /// Where it comes from; null when it is part of kinhin.
  final String? source;

  /// Who made it.
  final String? creator;

  /// How long it is.
  final Duration? duration;
}

/// What a search for music found.
final class MusicResults {
  /// Creates the answer.
  const MusicResults(this.tracks, {this.warning});

  /// The tracks, best first.
  final List<MusicTrack> tracks;

  /// What went wrong on the way, in the daemon's words: a source that did not answer.
  final String? warning;
}

/// What came of adding a track to a video.
final class AddedMusic {
  /// Creates the answer. [snippet] is null when the video's file was changed.
  const AddedMusic(this.title, {this.snippet});

  /// The track's title.
  final String title;

  /// The lines the user has to add to the video's file, which could not be changed.
  final String? snippet;
}
