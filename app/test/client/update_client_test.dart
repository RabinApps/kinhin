import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/client/update_client.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/fake_cli.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/app_update.dart';

// The answers are those of `crates/kinhin-cli/tests/cli/update.rs` and of plan 11, "Linux and Windows".

void main() {
  late FakeCli cli;
  late CliUpdateClient client;
  setUp(() => client = CliUpdateClient(CliRunner(cli = FakeCli())));

  void answer(String output, {int exitCode = 0, String errors = ''}) =>
      cli.answer = (_) => CliResult(exitCode: exitCode, output: output, errors: errors);

  Matcher refused(String reason) =>
      throwsA(isA<DaemonRefused>().having((failure) => failure.message, 'message', reason));

  group('a check', () {
    test('finds what the package manager installs, with its command', () async {
      answer(
        '{"current":"0.9.2","latest":"0.9.3","available":true,"source":"deb","canApply":false,'
        '"command":"sudo apt install ./kinhin_0.9.3_amd64.deb"}\n',
        exitCode: 1,
      );
      final found = await client.check();
      expect(cli.runs, ['update --check --json']);
      expect((found.current, found.newer, found.canInstall), ('0.9.2', '0.9.3', false));
      expect(found.command, 'sudo apt install ./kinhin_0.9.3_amd64.deb');
      expect((found.needsDownload, found.isKnown), (true, true));
    });

    test('finds what kinhin installs itself, also with the line ends of Windows', () async {
      answer(
        '{\r\n  "current": "0.9.2",\r\n  "latest": "0.9.3",\r\n  "available": true,\r\n  "source": "msi",\r\n'
        '  "canApply": true,\r\n  "command": null\r\n}\r\n',
        exitCode: 1,
      );
      final found = await client.check();
      expect((found.newer, found.canInstall, found.command, found.needsDownload), ('0.9.3', true, null, false));
    });

    test('finds nothing newer, or that nobody knows how to update this copy', () async {
      answer('{"current":"0.9.2","latest":null,"available":false,"source":"managed","canApply":false,"command":null}');
      final found = await client.check();
      expect((found.newer, found.isKnown), (null, true));
      answer(
        '{"current":"0.9.2","latest":"0.9.3","available":true,"source":"unmanaged","canApply":false,"command":null}',
        exitCode: 1,
      );
      expect((await client.check()).isKnown, isFalse);
    });

    test('says why it failed, over several lines', () async {
      answer(
        '{\n  "code": 4,\n  "error": "this build has no update key, so it cannot verify a release; install a release build"\n}\n',
        exitCode: 4,
      );
      await expectLater(
        client.check(),
        refused('this build has no update key, so it cannot verify a release; install a release build'),
      );
    });

    test('of a CLI that says something else is a failure too', () async {
      answer('{"version":1}');
      await expectLater(client.check(), throwsA(isA<UnreadableAnswer>()));
      answer('kinhin is up to date');
      await expectLater(client.check(), throwsA(isA<UnreadableAnswer>()));
      answer('[]', exitCode: 3, errors: 'kinhin: no network\n');
      await expectLater(client.check(), refused('no network'));
      answer('', exitCode: 2, errors: "error: unrecognized subcommand 'update'\n");
      await expectLater(client.check(), throwsA(isA<CliTooOld>()));
    });

    test('needs the CLI beside the app', () async {
      expect(client.isThere, isTrue);
      cli.path = null;
      expect(client.isThere, isFalse);
      await expectLater(client.check(), throwsA(isA<CliMissing>()));
      expect(cli.runs, isEmpty);
    });
  });

  group('an installation', () {
    Future<UpdateOutcome> install([List<(UpdateStep, double?)>? steps]) =>
        client.install(onProgress: (progress) => steps?.add((progress.step, progress.fraction)));

    test('tells each step, and restarts the daemon', () async {
      cli.answer = (_) {
        for (final line in const [
          '{"step":"download","fraction":0.0}',
          '{"step":"download","fraction":1}',
          '{"step":"verify"}',
          '{"step":"polish"}',
          'not for us',
          '{"step":"install"}',
          '{"step":"restart"}',
        ]) {
          cli.say(line);
        }
        return const CliResult(output: '{"installed":"0.9.3","restartApp":true,"daemonRestarted":true}\n');
      };
      final steps = <(UpdateStep, double?)>[];
      final outcome = await install(steps);
      expect(cli.runs, ['update --yes --json --restart-daemon']);
      expect(steps, [
        (UpdateStep.download, 0.0),
        (UpdateStep.download, 1.0),
        (UpdateStep.verify, null),
        (UpdateStep.install, null),
        (UpdateStep.restart, null),
      ]);
      expect((outcome.installed, outcome.daemonProblem), ('0.9.3', null));
    });

    test('is one also when the daemon was not restarted', () async {
      answer(
        '{"step":"restart"}\n{"installed":"0.9.3","restartApp":true,"daemonRestarted":false,"daemonError":"2 task run(s) are still going"}',
        exitCode: 4,
      );
      final outcome = await install();
      expect((outcome.installed, outcome.daemonProblem), ('0.9.3', '2 task run(s) are still going'));
    });

    test('finds nothing to install any more', () async {
      answer('{"installed":null,"restartApp":false}');
      expect((await install()).installed, isNull);
    });

    test('says why nothing was installed', () async {
      answer(
        '{"step":"download","fraction":0.1}\n{\n  "code": 4,\n  "error": "the signature does not match"\n}\n',
        exitCode: 4,
      );
      await expectLater(install(), refused('the signature does not match'));
      answer('{"code":4}', exitCode: 4);
      await expectLater(install(), throwsA(isA<UnreadableAnswer>()));
    });

    test('is stopped by the user, whichever way it ends', () async {
      answer('{"code":130,"error":"cancelled; nothing was changed"}', exitCode: 130);
      await expectLater(install(), throwsA(isA<CliStopped>()));
      // Windows ends the program, which then says nothing.
      cli.answer = (_) => Future.delayed(const Duration(minutes: 1), CliResult.new);
      final running = install();
      client.cancel();
      expect(cli.cancelled, 1);
      await expectLater(running, throwsA(isA<CliStopped>()));
    });
  });
}
