@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/daemon_service.dart';

void main() {
  late Directory home;
  late List<String> asked;
  late ProcessResult Function() answer;
  setUp(() {
    home = Directory.systemTemp.createTempSync('kinhin-home');
    asked = [];
    answer = () => ProcessResult(1, 0, '', '');
  });
  tearDown(() => home.deleteSync(recursive: true));

  DaemonService? service(String system, [Map<String, String> more = const {}]) => daemonService(
    system: system,
    environment: {'HOME': home.path, ...more},
    userId: () => 501,
    run: (program, arguments) async {
      asked.add('$program ${arguments.join(' ')}');
      return answer();
    },
  );

  File write(String path, String text) => File('${home.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  const plist = '''
<dict>
  <key>Label</key><string>com.kinhin.daemon</string>
  <key>ProgramArguments</key>
  <array>
    <string>/Applications/A &amp; B/&lt;kinhin&gt;</string>
    <string>daemon</string>
  </array>
</dict>''';

  test('nothing is installed, so nothing is asked', () async {
    for (final system in ['macos', 'linux']) {
      expect(await service(system)!.installed(), isNull);
      expect(await service(system)!.isRunning(), isFalse);
    }
    expect(asked, isEmpty);
    expect(service('windows'), isNull);
  });

  test('a LaunchAgent names its program, and launchctl says whether it runs', () async {
    write('Library/LaunchAgents/com.kinhin.daemon.plist', plist);
    final agent = service('macos')!;
    final installed = (await agent.installed())!;
    expect((installed.program, installed.isProgramMissing), ('/Applications/A & B/<kinhin>', true));
    answer = () =>
        ProcessResult(1, 0, 'gui/501/com.kinhin.daemon = {\n\tstate = running\n\tx = {\n\t\tstate = active\n', '');
    expect(await agent.isRunning(), isTrue);
    answer = () => ProcessResult(1, 0, '{\n\tstate = spawn scheduled\n\tx = {\n\t\tstate = running\n', '');
    expect(await agent.isRunning(), isFalse);
    answer = () => ProcessResult(1, 113, '', 'Could not find service');
    expect(await agent.isRunning(), isFalse);
    expect(asked.toSet(), {'/bin/launchctl print gui/501/com.kinhin.daemon'});
    final moved = service('macos', {'KINHIN_LAUNCH_AGENTS_DIR': '${home.path}/other'})!;
    expect(await moved.installed(), isNull);
  });

  test('a unit of systemd names its program, and systemctl says whether it runs', () async {
    final program = write('100% kinhin', '');
    write('.config/systemd/user/kinhin.service', '[Service]\nExecStart="${home.path}/100%% kinhin" daemon\n');
    final unit = service('linux', {'XDG_CONFIG_HOME': 'not/absolute'})!;
    final installed = (await unit.installed())!;
    expect((installed.program, installed.isProgramMissing), (program.path, false));
    expect(await unit.isRunning(), isTrue);
    answer = () => ProcessResult(1, 3, '', '');
    expect(await unit.isRunning(), isFalse);
    expect(asked.last, endsWith('systemctl --user is-active --quiet kinhin.service'));
    answer = () => throw const ProcessException('systemctl', [], 'not found');
    expect(await unit.isRunning(), isFalse, reason: 'a system without systemd');
    expect(await service('linux', {'XDG_CONFIG_HOME': '${home.path}/x'})!.installed(), isNull);
  });

  test('a file that says nothing, or cannot be read, is installed all the same', () async {
    final file = write('.config/systemd/user/kinhin.service', '[Service]\n');
    expect((await service('linux')!.installed())!.program, isNull);
    file.writeAsBytesSync([0xff, 0xfe, 0xff]);
    expect((await service('linux')!.installed())!.isProgramMissing, isFalse);
  });
}
