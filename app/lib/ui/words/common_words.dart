import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';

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
