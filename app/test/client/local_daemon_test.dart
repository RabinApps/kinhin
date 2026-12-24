@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/local_daemon.dart';
import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _NoDaemon implements RpcChannel {
  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async =>
      throw const DaemonNotRunning();
}

void main() {
  late Directory root;
  late List<String> asked;
  setUp(() {
    root = Directory.systemTemp.createTempSync('kinhin-machine');
    asked = [];
    for (final path in ['kinhin.app/Contents/Resources/bin/kinhin', 'app/kinhin', 'app/kinhin.exe']) {
      final file = File('${root.path}/$path')..createSync(recursive: true);
      file.writeAsStringSync('#!/bin/sh\necho "kinhin 2.0.0"\n');
      Process.runSync('chmod', ['+x', file.path]);
    }
  });
  tearDown(() => root.deleteSync(recursive: true));

  LocalDaemon make(String system, String app, {bool isDebug = false, String mounts = ''}) => LocalDaemon.onThisMachine(
    FakeKinhinClient(DemoFleet.idle),
    _NoDaemon(),
    system: system,
    environment: {'HOME': root.path},
    executable: '${root.path}/$app',
    isDebug: isDebug,
    supportDirectory: '${root.path}/support',
    version: '',
    run: (program, arguments) async {
      asked.add(program);
      return ProcessResult(1, 0, mounts, '');
    },
  );

  test('finds its CLI on each system', () async {
    for (final (system, app, hasLink) in [
      ('macos', 'kinhin.app/Contents/MacOS/kinhin', true),
      ('linux', 'app/kinhin_app', true),
      ('windows', 'app/kinhin_app.exe', false),
    ]) {
      final local = make(system, app);
      final it = await local.settings.installation();
      expect((it.cli, it.daemonInstalled, it.commandLine != null), (AppCli.ready, false, hasLink), reason: system);
      expect(local.installs, isTrue);
      await expectLater(local.doctor(), throwsA(isA<UnreadableAnswer>()), reason: 'it only knows its version');
      expect(local.config.path, '${root.path}/support/config.yaml');
    }
    expect(asked, ['/sbin/mount'], reason: 'only macOS runs apps from disk images');
  });

  test('a disk image is asked for on macOS', () async {
    final local = make(
      'macos',
      'kinhin.app/Contents/MacOS/kinhin',
      mounts: '/dev/disk5 on ${root.path} (hfs, local, read-only)\n',
    );
    expect((await local.settings.installation()).cli, AppCli.needsMove);
  });

  test('a debug build has no CLI and installs nothing by itself', () async {
    final local = make('linux', 'none/kinhin_app', isDebug: true);
    expect(local.installs, isFalse);
    expect((await local.settings.installation()).cli, AppCli.missing);
    await expectLater(local.doctor(), throwsA(isA<CliMissing>()));
    await expectLater(
      local.jobs.start(const JobRequest(JobKind.reset, arguments: {'scope': 'all'})),
      throwsA(isA<CliMissing>()),
    );
  });
}
