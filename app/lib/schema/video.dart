/// The videos of a repository.
final class VideoFolder {
  /// Creates the answer.
  const VideoFolder({required this.repository, required this.videos, required this.outputPath});

  /// The repository's folder.
  final String repository;

  /// The names of the videos in `.kinhin/videos/`, sorted.
  final List<String> videos;

  /// The folder that builds write to.
  final String outputPath;
}

/// The answer of a search for music.
final class MusicSearch {
  /// Creates the answer.
  const MusicSearch({required this.tracks, this.warning});

  /// What was found.
  final List<MusicTrack> tracks;

  /// What went wrong on the way, in the daemon's words.
  final String? warning;
}

/// A piece of music that may be used in a video.
final class MusicTrack {
  /// Creates the track.
  const MusicTrack({
    required this.id,
    required this.title,
    required this.source,
    required this.license,
    this.builtIn = false,
    this.creator,
    this.duration,
  });

  /// Its id at the source, or its name in the video image.
  final String id;

  /// Its title.
  final String title;

  /// Where it is from, such as `freesound`.
  final String source;

  /// The licence as people write it, such as `CC0`.
  final String license;

  /// Whether the video image has it, so that nothing is downloaded.
  final bool builtIn;

  /// Who made it.
  final String? creator;

  /// How long it is.
  final Duration? duration;
}
