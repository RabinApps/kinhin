import 'dart:io';

import 'only_copy.dart';

/// Starts the app again, as it is on the disk by now.
abstract interface class AppRestart {
  /// Starts the next copy, which waits until this one has ended. Throws an [AppRestartFailure] when the system does not
  /// start it; then this copy must stay.
  Future<void> startNext();
}

/// The next copy did not start.
final class AppRestartFailure implements Exception {
  /// Creates the failure.
  const AppRestartFailure(this.reason);

  /// Why, in the system's words.
  final String reason;
}

/// Starts the program at [_executable] as one of its own, which goes on when this one ends.
final class ProcessAppRestart implements AppRestart {
  /// Creates it for the app at [_executable], which is the program [_pid] now. The path is that of the start: once an
  /// update has replaced the file, Linux gives another name for the one that runs.
  const ProcessAppRestart(this._executable, this._pid);

  final String _executable;
  final int _pid;

  @override
  Future<void> startNext() async {
    try {
      await Process.start(_executable, [OnlyCopy.afterFlag, '$_pid'], mode: ProcessStartMode.detached);
    } on ProcessException catch (error) {
      throw AppRestartFailure(error.message);
    }
  }
}
