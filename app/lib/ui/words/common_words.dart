import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../schema/settings.dart';
import '../../state/daemon_problem.dart';

/// The command that lists the images of Tart.
const tartList = 'tart list';

/// Words that several pages use. A page's own words are in a file beside the page.
extension CommonWords on Translations {
  /// Why the daemon gave no answer, as part of a sentence.
  String failureReason(RpcFailure failure) => switch (failure) {
    DaemonNotRunning() => failures.notRunning,
    SocketPathTooLong(:final path) => failures.pathTooLong(path: path),
    DaemonTimedOut(:final deadline) => failures.timedOut(seconds: deadline.inSeconds),
    DaemonRefused(:final message) => failures.refused(message: message),
    DaemonTooOld() => failures.tooOld,
    ConfigChanged() => failures.configChanged,
    UnreadableAnswer(:final detail) => failures.unreadable(detail: detail),
    CliMissing() => failures.cliMissing,
    CliTooOld() => failures.cliTooOld,
    CliStopped() => failures.stopped,
  };

  /// Why the app could not bring the daemon up.
  String daemonProblem(DaemonProblem problem) => switch (problem) {
    DaemonStillStarting() => daemonStart.stillStarting,
    DaemonNotStarted(failure: final failure?) => daemonStart.failed(reason: failureReason(failure)),
    DaemonNotStarted(:final lastError) => daemonStart.failed(reason: lastError ?? daemonStart.noAnswer),
    AutostartNotWritten(:final reason) => daemonStart.failed(reason: reason.withoutTicks),
  };

  /// That the daemon is another version than the app.
  String daemonMismatch(DaemonMismatch mismatch) => switch (mismatch.daemonVersion) {
    null => settings.daemon.olderBuild(app: mismatch.appVersion),
    final version => settings.daemon.mismatch(daemon: version, app: mismatch.appVersion),
  };

  /// A runtime's name. A runtime that this version does not know keeps the daemon's name for it.
  String runtimeName(RuntimeId runtime) => switch (runtime) {
    RuntimeId.tart => runtimes.tart,
    RuntimeId.appleContainer => runtimes.appleContainer,
    RuntimeId.docker => runtimes.docker,
    RuntimeId.host => runtimes.host,
    _ => runtime.raw,
  };

  /// A time in at most two units: 40s, 8m, 2h 5m, 3d 4h.
  String shortTime(Duration duration) => switch (duration) {
    Duration(inMinutes: 0) => time.seconds(n: duration.inSeconds),
    Duration(inHours: 0) => time.minutes(n: duration.inMinutes),
    Duration(inDays: 0) => time.hours(h: duration.inHours, m: duration.inMinutes % 60),
    _ => time.days(d: duration.inDays, h: duration.inHours % 24),
  };
}

/// Text shared with the SwiftUI app marks code with backticks, which it draws in another font.
extension PlainText on String {
  /// The text without those marks.
  String get withoutTicks => replaceAll('`', '');
}
