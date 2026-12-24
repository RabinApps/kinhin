/// Replaces the installed app with a newer release. It brings its own windows for that: what is new, the progress, and
/// the restart. The app only starts it and shows where things stand.
abstract interface class Updater {
  /// Hears of every check, also of those the updater makes by itself. [onFound] and [onNone] are told what a check
  /// found, and then [onFinished] that it is over: with the reason if it failed, in the system's words, and with the time
  /// of the last check.
  void listen({
    required void Function(String version) onFound,
    required void Function() onNone,
    required void Function({String? failure, DateTime? lastChecked}) onFinished,
  });

  /// Starts the checks that it makes by itself, once a day. [listen] comes first.
  Future<UpdaterStart> start();

  /// Checks now, and offers to install what it finds. Answers no when a check cannot start at the moment: then nothing
  /// is told about it.
  Future<bool> check();
}

/// How an [Updater] started.
final class UpdaterStart {
  /// Creates the answer.
  const UpdaterStart({required this.canUpdate, this.lastChecked});

  /// Whether this copy of the app can update itself. A development build cannot: it has no key to verify a release with.
  final bool canUpdate;

  /// When it checked last, also in an earlier run; null when never.
  final DateTime? lastChecked;
}
