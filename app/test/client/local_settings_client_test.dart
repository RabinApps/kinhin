import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/cli_runner.dart';
import 'package:kinhin_app/client/command_line_link.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/local_settings_client.dart';
import 'package:kinhin_app/desktop/bundled_cli.dart';
import 'package:kinhin_app/desktop/daemon_service.dart';
import 'package:kinhin_app/desktop/fake_cli.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// What the Rust CLI prints for `reset --scope all`.
const _plan = '''
kinhin reset — Everything
  remove the daemon service (kinhin.service)
  empty /home/me/.local/share/kinhin
  this cannot be undone

Proceed? This cannot be undone [y/N]: cancelled — nothing was changed
''';

/// A daemon with a version, a fleet and tasks that end when they are waited for.
final class _Daemon implements RpcChannel {
  String? version = '1.9.0';
  bool isUp = true;
  bool knowsDrain = true;
  int tasks = 0;
  VmPhase phase = VmPhase.warm;
  Map<String, Object?> fleet = {};
  Object? odd;
  final List<RpcMethod> calls = [];

  /// Runs with each call.
  void Function(RpcMethod method)? onCall;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add(method);
    onCall?.call(method);
    if (!isUp) throw const DaemonNotRunning();
    switch (method) {
      case RpcMethod.ping:
        return odd ?? {'version': ?version, 'pong': true};
      case RpcMethod.status:
        final status = await FakeKinhinClient(DemoFleet.idle).status(includeUsage: false);
        final json = jsonDecode(jsonEncode(status)) as Map<String, Object?>;
        final record = VmRecord(
          id: 'a',
          runtime: 'docker',
          phase: phase,
          createdAt: const ReferenceDate(0),
          updatedAt: const ReferenceDate(0),
        );
        return odd ??
            {
              ...json,
              ...fleet,
              'runningTasks': tasks,
              'records': [jsonDecode(jsonEncode(record))],
            };
      case RpcMethod.drain when !knowsDrain:
        throw const DaemonTooOld();
      case _:
        return null;
    }
  }

  /// What changed something.
  List<RpcMethod> get acts => [
    for (final call in calls)
      if (call != RpcMethod.ping && call != RpcMethod.status) call,
  ];
}

void main() {
  late FakeKinhinClient behind;
  late _Daemon daemon;
  late FakeCli cli;
  late FakeDaemonService service;
  late Directory support;
  late LocalSettingsClient client;

  LocalSettingsClient make({DaemonService? service, CommandLineLink? link}) => LocalSettingsClient(
    behind.settings,
    daemon,
    cli: CliRunner(cli),
    service: service,
    link: link,
    supportDirectory: support.path,
    version: '2.0.0',
    pause: Duration.zero,
  );

  setUp(() {
    behind = FakeKinhinClient(DemoFleet.running);
    daemon = _Daemon();
    support = Directory.systemTemp.createTempSync('kinhin-local');
    cli = FakeCli(path: '${support.path}/kinhin')
      ..answer = (run) => CliResult(output: run == '--version' ? 'kinhin 2.0.0\n' : '');
    File(cli.path!).createSync();
    service = FakeDaemonService(InstalledService(program: cli.path));
    client = make(service: service);
  });
  tearDown(() => support.deleteSync(recursive: true));

  test('the daemon does what is its own', () async {
    expect((await client.telemetry()).enabled, isTrue);
    await client.testAlert('slack');
    await client.storeAlertToken('a', 'b');
    expect(behind.settings.tested, ['slack']);
    expect(behind.settings.tokenAccounts, {'a'});
    expect(cli.runs, isEmpty);
  });

  test('the CLI tells what a reset removes, and whether it knows the sandbox users', () async {
    cli.answer = (_) => const CliResult(output: _plan);
    for (final scope in ResetScope.values) {
      expect((await client.resetPlan(scope)).removes, [
        'remove the daemon service (kinhin.service)',
        'empty /home/me/.local/share/kinhin',
      ]);
    }
    expect(cli.runs, [for (final scope in ResetScope.values) 'reset --scope ${scope.name}']);
    expect(await client.canResetSandboxUsers(), isTrue);
    // The words of the Rust one.
    cli.answer = (_) => const CliResult(
      exitCode: 1,
      errors: 'kinhin: only a Mac has sandbox users, and this version cannot remove them: use `kinhin reset --scope sandbox`',
    );
    expect(await client.canResetSandboxUsers(), isFalse);
    cli.path = null;
    expect(await client.canResetSandboxUsers(), isFalse);
    await expectLater(client.resetPlan(ResetScope.config), throwsA(isA<CliMissing>()));
  });

  group('what is there', () {
    test('a daemon of the same version', () async {
      daemon.version = '2.0.0';
      final it = await client.installation();
      expect((it.cli, it.daemonInstalled, it.daemonBinaryMissing), (AppCli.ready, true, false));
      expect((it.mismatch, it.commandLine), (null, null));
      expect(it.logsFolder, '${support.path}${Platform.pathSeparator}logs');
      await client.installation();
      expect(cli.runs, ['--version'], reason: 'the CLI does not change while the app runs');
    });

    test('another version is restarted when it is this copy, and installed when it is another', () async {
      final it = (await client.installation()).mismatch!;
      expect((it.daemonVersion, it.appVersion, it.fix), ('1.9.0', '2.0.0', MismatchFix.restart));
      service.service = const InstalledService(program: '/elsewhere/kinhin', isProgramMissing: true);
      final other = await client.installation();
      expect((other.mismatch!.fix, other.daemonBinaryMissing), (MismatchFix.reinstall, true));
      service.service = null;
      expect((await client.installation()).mismatch!.fix, isNull, reason: 'somebody runs it by hand');
      cli.isOnDiskImage = true;
      service.service = const InstalledService(program: '/elsewhere/kinhin');
      final image = await client.installation();
      expect((image.cli, image.mismatch!.fix), (AppCli.needsMove, null));
    });

    test('without the CLI, the version is the one of the build', () async {
      cli.path = null;
      final it = await client.installation();
      expect((it.cli, it.mismatch!.appVersion, it.mismatch!.fix), (AppCli.missing, '2.0.0', null));
    });

    test('a daemon too old to say its version is an older one', () async {
      daemon.version = null;
      expect((await client.installation()).mismatch!.daemonVersion, isNull);
    });

    test('a daemon that gives no answer, or a CLI without a version, says nothing', () async {
      daemon.odd = {'version': 3};
      expect((await client.installation()).mismatch, isNull);
      daemon.isUp = false;
      expect((await client.installation()).mismatch, isNull);
      cli.answer = (_) => const CliResult();
      expect((await make().installation()).mismatch, isNull);
    });

    test('a system without a service or a link', () async {
      final it = await make().installation();
      expect((it.daemonInstalled, it.commandLine), (false, null));
      expect(await make().isDaemonStarting(), isFalse);
      await make().installCommandLineTool();
    });

    test('the command in the terminal', () async {
      final link = CommandLineLink(
        cli: null,
        app: '/app',
        home: '/none',
        goesAway: () async => false,
        canWrite: (_) => false,
      );
      expect((await make(link: link).installation()).commandLine!.state, CommandLineState.notBundled);
      await make(link: link).installCommandLineTool();
    });

    test('the last error in the log', () async {
      expect(await client.lastDaemonError(), isNull);
      final log = File('${support.path}/logs/kinhin.log')..createSync(recursive: true);
      expect(await client.lastDaemonError(), isNull);
      log.writeAsStringSync(
        '${'x' * 70000}\n1 [error] [daemon] first\n2 [error] [daemon] config.yaml not found\n3 [info] [daemon] bye\n',
      );
      expect(await client.lastDaemonError(), '[daemon] config.yaml not found');
      service.runs = true;
      expect(await client.isDaemonStarting(), isTrue);
    });
  });

  group('an install', () {
    test('of the first daemon only runs the CLI', () async {
      daemon.isUp = false;
      await client.installDaemon();
      expect(cli.runs, ['daemon install']);
      expect(cli.timeLimits, [const Duration(seconds: 90)]);
      expect(daemon.acts, isEmpty);
    });

    test('waits for the work that the old daemon would lose', () async {
      daemon
        ..tasks = 2
        ..phase = VmPhase.booting
        ..onCall = (method) {
          if (method != RpcMethod.drain) return;
          if (daemon.tasks > 0) {
            daemon.tasks--;
          } else {
            daemon.phase = VmPhase.busy;
          }
        };
      await client.installDaemon();
      expect(daemon.acts, List.filled(3, RpcMethod.drain));
      expect(cli.runs, ['daemon install']);
    });

    test('gives a task no end, but does not wait for ever for an instance', () async {
      daemon.phase = VmPhase.cloning;
      await client.installDaemon();
      expect(daemon.acts, hasLength(60));
      expect(cli.runs, ['daemon install']);
      daemon.tasks = 1;
      await expectLater(
        client.installDaemon(),
        throwsA(
          isA<DaemonRefused>().having((it) => it.message, 'message', startsWith('1 task run(s) are still going')),
        ),
      );
      expect(daemon.acts.last, RpcMethod.undrain);
      expect(cli.runs, ['daemon install']);
    });

    test('can be stopped while it waits', () async {
      daemon
        ..tasks = 1
        ..onCall = (method) {
          if (method == RpcMethod.drain) client.cancelDaemonWork();
        };
      await expectLater(client.installDaemon(), throwsA(isA<CliStopped>()));
      expect(daemon.acts, [RpcMethod.drain, RpcMethod.undrain]);
      expect(cli.runs, isEmpty);
    });

    test('keeps a pause or a stop of the user', () async {
      for (final (fleet, call) in <(Map<String, Object?>, RpcMethod?)>[
        ({'running': true, 'paused': true}, RpcMethod.pause),
        ({'running': false}, RpcMethod.stop),
        ({'running': true, 'paused': false}, null),
        (
          {
            'running': false,
            'alerts': [
              {'source': 'startup', 'message': 'no fleet yet'},
            ],
          },
          null,
        ),
      ]) {
        daemon
          ..calls.clear()
          ..fleet = fleet;
        await client.installDaemon();
        expect(daemon.acts, [RpcMethod.drain, ?call], reason: '$fleet');
      }
    });

    test('gives up on a new daemon that never answers', () async {
      daemon
        ..fleet = {'running': false}
        ..knowsDrain = false;
      cli.answer = (_) {
        daemon.isUp = false;
        return const CliResult();
      };
      await client.installDaemon();
      expect(daemon.acts, [RpcMethod.drain]);
      expect(daemon.calls.where((call) => call == RpcMethod.ping), hasLength(30));
    });

    test('that fails leaves the old daemon at work', () async {
      cli.answer = (_) => const CliResult(exitCode: 4, errors: 'kinhin: launchctl failed');
      await expectLater(client.installDaemon(), throwsA(isA<DaemonRefused>()));
      expect(daemon.acts, [RpcMethod.drain, RpcMethod.undrain]);
    });

    test('replaces a daemon that it cannot read', () async {
      daemon.odd = {'nothing': true};
      await client.installDaemon();
      expect(daemon.acts, isEmpty);
      expect(cli.runs, ['daemon install']);
    });
  });

  test('an uninstall stops the fleet first, and a restart leaves that to the CLI', () async {
    await client.uninstallDaemon();
    expect(daemon.acts, [RpcMethod.stop]);
    expect(cli.runs, ['daemon uninstall']);
    daemon.calls.clear();
    await client.restartDaemon();
    expect(daemon.acts, isEmpty);
    expect(cli.runs.last, 'daemon restart');
    cli.path = null;
    for (final call in [client.installDaemon, client.uninstallDaemon, client.restartDaemon]) {
      await expectLater(call(), throwsA(isA<CliMissing>()));
    }
    expect(daemon.acts, isEmpty, reason: 'the fleet goes on');
  });
}
