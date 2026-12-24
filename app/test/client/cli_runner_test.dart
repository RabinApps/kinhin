import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_reset.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/fake_cli.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/settings.dart';

void main() {
  late FakeCli cli;
  late CliRunner runner;
  setUp(() => runner = CliRunner(cli = FakeCli()));

  Future<CliResult> run([List<String> arguments = const ['daemon', 'install']]) =>
      runner.run(arguments, timeLimit: const Duration(seconds: 90));

  Matcher refused(String reason) =>
      throwsA(isA<DaemonRefused>().having((failure) => failure.message, 'message', reason));

  test('what it prints comes back when it went well', () async {
    expect((await run()).output, isEmpty);
    cli.answer = (_) => const CliResult(output: 'daemon installed');
    expect((await run()).output, 'daemon installed');
    expect(cli.runs.last, 'daemon install');
    expect(cli.timeLimits.last, const Duration(seconds: 90));
  });

  test('the reason is what follows its name, and not its log', () async {
    // The Rust CLI, on a system without a session of systemd.
    cli.answer = (_) => const CliResult(
      exitCode: 4,
      errors:
          '2026-12-24T09:00:00Z [info] [daemon] kinhin: not this\n'
          'kinhin: launchctl bootstrapped the daemon but it is not healthy: systemctl --user daemon-reload:\n'
          'Failed to connect to bus: No medium found\n',
    );
    await expectLater(
      run(),
      refused(
        'launchctl bootstrapped the daemon but it is not healthy: systemctl --user daemon-reload:\n'
        'Failed to connect to bus: No medium found',
      ),
    );
    cli.answer = (_) => const CliResult(exitCode: 1, errors: 'one\ntwo\n');
    await expectLater(run(), refused('two'));
    cli.answer = (_) => const CliResult(exitCode: 1);
    await expectLater(run(), refused('`kinhin daemon install` failed'));
    cli.answer = (_) => const CliResult(exitCode: 2, errors: 'kinhin: this is a debug build');
    await expectLater(run(), refused('this is a debug build'));
  });

  test('a command that it does not have is no reason to show', () async {
    for (final words in [
      "kinhin: unrecognized subcommand 'reset'\n\nUsage: kinhin <COMMAND>",
      'kinhin: unknown command: x',
    ]) {
      cli.answer = (_) => CliResult(exitCode: 2, errors: words);
      await expectLater(run(), throwsA(isA<CliTooOld>()));
    }
  });

  test('every other end has its failure', () async {
    for (final (end, failure) in <(CliFailure, Matcher)>[
      (const CliNotStarted('Permission denied'), refused('Permission denied')),
      (const CliTimedOut(), throwsA(isA<DaemonTimedOut>())),
      (const CliCancelled(), throwsA(isA<CliStopped>())),
    ]) {
      cli.answer = (_) => throw end;
      await expectLater(run(), failure);
    }
    cli.answer = (_) => const CliResult(exitCode: 130);
    await expectLater(run(), throwsA(isA<CliStopped>()));
    cli.path = null;
    await expectLater(run(), throwsA(isA<CliMissing>()));
    expect('${const CliMissing()} ${const CliTooOld()} ${const CliStopped()}', 'CliMissing CliTooOld CliStopped');
  });

  test('stops what runs, and nothing else', () async {
    runner.cancel();
    cli.answer = (_) => Future.delayed(const Duration(minutes: 1), CliResult.new);
    final result = run();
    runner.cancel();
    await expectLater(result, throwsA(isA<CliStopped>()));
    runner.cancel();
    expect(cli.cancelled, 1);
  });

  group('the plan of a reset', () {
    test('is what the CLI prints when nobody says yes', () async {
      cli.answer = (_) => const CliResult(
        output:
            'reset everything:\n  stop the fleet\n  delete /a/config.yaml\n  (VMs are kept)\n  note: sudo is asked\n'
            '  warning: tart is missing\n  this cannot be undone\n\nProceed? [y/N] aborted\n',
      );
      final plan = await planReset(runner, ResetScope.all);
      expect(cli.runs.single, 'reset --scope all');
      expect(plan.removes, ['stop the fleet', 'delete /a/config.yaml']);
      expect(plan.notes, ['VMs are kept', 'sudo is asked']);
      expect(plan.problems, ['tart is missing']);
    });

    test('of the daemon needs no command for it', () async {
      cli.answer = (_) => const CliResult(exitCode: 2, errors: "kinhin: unrecognized subcommand 'reset'");
      expect((await planReset(runner, ResetScope.daemon)).removes.last, 'remove the daemon');
      await expectLater(planReset(runner, ResetScope.all), throwsA(isA<CliTooOld>()));
    });
  });
}
