/// What a check found.
final class UpdateCheck {
  /// Creates the answer.
  const UpdateCheck({
    required this.current,
    this.newer,
    this.canInstall = false,
    this.command,
    this.needsDownload = false,
    this.isKnown = true,
  });

  /// The version that is installed. It is newer than the app that runs when somebody updated it meanwhile.
  final String current;

  /// The newer release; null when there is none.
  final String? newer;

  /// Whether kinhin can install it by itself.
  final bool canInstall;

  /// What the user types to install it where kinhin cannot; null when nobody knows.
  final String? command;

  /// Whether the user has to download the file that the [command] names first.
  final bool needsDownload;

  /// Whether it is known how kinhin was installed here, so that somebody can update it.
  final bool isKnown;
}

/// The steps of an installation, in their order.
enum UpdateStep {
  /// Gets the release.
  download,

  /// Checks that it is what the publisher made.
  verify,

  /// Replaces the files. From here on nothing can stop it.
  install,

  /// Restarts the daemon, when nothing is lost by that.
  restart,
}

/// How far an installation is.
final class UpdateProgress {
  /// Creates the progress.
  const UpdateProgress(this.step, [this.fraction]);

  /// What is being done.
  final UpdateStep step;

  /// How much of it is done, from 0 to 1; null when that is not known.
  final double? fraction;
}

/// What came of an installation.
final class UpdateOutcome {
  /// Creates the outcome.
  const UpdateOutcome({this.installed, this.daemonProblem});

  /// The version that is installed now; null when there was nothing newer.
  final String? installed;

  /// Why the daemon still is the old version; null when it is not, or when nobody had to restart it.
  final String? daemonProblem;
}
