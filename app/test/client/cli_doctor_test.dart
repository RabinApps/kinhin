import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_doctor.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/fake_cli.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';

import '../support/recorded_daemon.dart';

void main() {
  late FakeCli cli;
  setUp(() => cli = FakeCli());

  test('reads what the Rust CLI prints, also when something needs attention', () async {
    final sent = RecordedDaemon('no_config').payload('doctor');
    cli.answer = (_) => CliResult(exitCode: 1, output: '${jsonEncode(sent)}\n');
    final report = await runDoctor(CliRunner(cli));
    expect(jsonDecode(jsonEncode(report.reply)), sent);
    expect(cli.runs, ['doctor --json']);
  });

  test('a failure is told in the words of the CLI', () {
    cli.answer = (_) => const CliResult(exitCode: 1, output: '{"code":1,"error":"the disk is gone"}');
    expect(
      runDoctor(CliRunner(cli)),
      throwsA(isA<DaemonRefused>().having((no) => no.message, 'message', 'the disk is gone')),
    );
  });

  test('another document, no document and no CLI are failures', () async {
    for (final output in ['{"checks": []}', '{"che', 'all is well']) {
      cli.answer = (_) => CliResult(output: output);
      await expectLater(runDoctor(CliRunner(cli)), throwsA(isA<UnreadableAnswer>()), reason: output);
    }
    cli.answer = (_) => const CliResult(exitCode: 2, errors: "error: unrecognized subcommand 'doctor'");
    await expectLater(runDoctor(CliRunner(cli)), throwsA(isA<CliTooOld>()));
    cli.path = null;
    await expectLater(runDoctor(CliRunner(cli)), throwsA(isA<CliMissing>()));
  });
}
