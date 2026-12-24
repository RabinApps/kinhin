import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/state/daemon_problem.dart';
import 'package:kinhin_app/ui/words/common_words.dart';

void main() {
  final t = AppLocale.en.buildSync();

  test('says why the app could not start the daemon', () {
    for (final (problem, words) in const [
      (DaemonStillStarting(), 'The background daemon is still starting. Reopen kinhin in a minute.'),
      (DaemonNotStarted(), "kinhin couldn't start its background daemon: it isn't answering"),
      (DaemonNotStarted(lastError: '[daemon] no'), "kinhin couldn't start its background daemon: [daemon] no"),
      (
        DaemonNotStarted(failure: CliMissing()),
        "kinhin couldn't start its background daemon: this build of kinhin has no command line tool in it",
      ),
      (AutostartNotWritten('read-only'), "kinhin couldn't start its background daemon: read-only"),
    ]) {
      expect(t.daemonProblem(problem), words);
    }
  });

  test('says what the command line tool could not do', () {
    expect(t.failureReason(const CliTooOld()), "the command line tool in this app can't do that yet");
    expect(t.failureReason(const CliStopped()), 'it was cancelled');
    expect(
      t.daemonMismatch(const DaemonMismatch(appVersion: '2')),
      'The background daemon runs an older build than this app (2).',
    );
  });
}
