import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/login_item.dart';
import 'package:kinhin_app/desktop/mac_login_item.dart';
import 'package:kinhin_app/desktop/xdg_login_item.dart';

void main() {
  group('on Linux', () {
    late Directory directory;
    setUp(() => directory = Directory.systemTemp.createTempSync('kinhin-login'));
    tearDown(() => directory.deleteSync(recursive: true));

    File file() => File('${directory.path}/autostart/${XdgLoginItem.fileName}');
    XdgLoginItem item(String program) =>
        XdgLoginItem(folder: '${directory.path}/autostart', program: program, isSupported: true);

    test('a file starts the app, and is gone when it is turned off', () async {
      final login = item('/opt/kinhin/kinhin_app');
      expect(await login.state(), LoginItemState.off);
      await login.turn(on: false);
      await login.turn(on: true);
      expect(await login.state(), LoginItemState.on);
      expect(file().readAsLinesSync(), [
        '[Desktop Entry]',
        'Type=Application',
        'Name=kinhin',
        'Exec="/opt/kinhin/kinhin_app"',
        'TryExec=/opt/kinhin/kinhin_app',
      ]);
      await login.turn(on: false);
      expect(await login.state(), LoginItemState.off);
      expect(file().existsSync(), isFalse);
    });

    test('a path with special characters is quoted and escaped', () async {
      await item(r'/opt/my "apps"/50% $x\y`z').turn(on: true);
      final lines = file().readAsLinesSync();
      expect(lines, contains(r'Exec="/opt/my \\"apps\\"/50%% \\$x\\\\y\\`z"'));
      expect(lines, contains(r'TryExec=/opt/my "apps"/50% $x\\y`z'));
    });

    test('a file that the desktop turned off is off, until the user turns it on here', () async {
      final login = item('/opt/kinhin_app');
      for (final mark in const ['Hidden=true', 'X-GNOME-Autostart-enabled=false']) {
        await login.turn(on: true);
        file().writeAsStringSync('$mark\n', mode: FileMode.append);
        expect(await login.state(), LoginItemState.off, reason: mark);
        await login.follow();
        expect(await login.state(), LoginItemState.off, reason: 'only the user turns it on');
        await login.turn(on: true);
        expect(await login.state(), LoginItemState.on);
      }
    });

    test('the file follows an app that moved, and not another copy', () async {
      final old = File('${directory.path}/${Platform.isWindows ? 'old' : r'a\b'}')..writeAsStringSync('');
      final moved = item('/new/kinhin_app');
      await moved.follow();
      expect(file().existsSync(), isFalse);
      await item(old.path).turn(on: true);
      await moved.follow();
      expect(file().readAsStringSync(), isNot(contains('/new/kinhin_app')));
      old.deleteSync();
      await moved.follow();
      expect(file().readAsStringSync(), contains('TryExec=/new/kinhin_app\n'));
    });

    test('a refusal says why', () async {
      // A file where the folder should be.
      File('${directory.path}/autostart').writeAsStringSync('');
      await expectLater(
        item('/a').turn(on: true),
        throwsA(isA<LoginItemRefused>().having((it) => it.reason, 'reason', isNotEmpty)),
      );
    });

    test('the file is in the folder of the user, and starts the image that the app is in', () {
      XdgLoginItem of(Map<String, String> environment, [String executable = '/opt/kinhin_app']) =>
          XdgLoginItem.of(environment, executable: executable, isSupported: false);
      final chosen = of({'HOME': '/home/me', 'XDG_CONFIG_HOME': '/etc/me'});
      expect((chosen.folder, chosen.program, chosen.isSupported), ('/etc/me/autostart', '/opt/kinhin_app', false));
      expect(of({'HOME': '/home/me'}).folder, '/home/me/.config/autostart');
      expect(of({'HOME': '/home/me', 'XDG_CONFIG_HOME': 'relative'}).folder, '/home/me/.config/autostart');
      expect(of({}).folder, '/.config/autostart');
      const image = {'APPIMAGE': '/home/me/kinhin.AppImage', 'APPDIR': '/tmp/.mount_1'};
      expect(of(image, '/tmp/.mount_1/usr/bin/kinhin_app').program, '/home/me/kinhin.AppImage');
      expect(of(image).program, '/opt/kinhin_app', reason: 'another program is the image');
    });
  });

  group('on macOS', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('kinhin/login_item');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const login = MacLoginItem(isSupported: true);
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('the system is asked, and told', () async {
      final calls = <(String, Object?)>[];
      Object? answer = 'on';
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add((call.method, call.arguments));
        return answer;
      });
      expect(await login.state(), LoginItemState.on);
      answer = 'needsApproval';
      expect(await login.state(), LoginItemState.needsApproval);
      answer = null;
      expect(await login.state(), LoginItemState.off);
      await login.turn(on: true);
      await login.turn(on: false);
      expect(calls, [('state', null), ('state', null), ('state', null), ('turn', true), ('turn', false)]);
    });

    test('a missing approval is not a refusal', () async {
      var error = PlatformException(code: 'needsApproval');
      messenger.setMockMethodCallHandler(channel, (_) async => throw error);
      await expectLater(login.turn(on: true), throwsA(isA<LoginItemNeedsApproval>()));
      Matcher refused(String reason) => throwsA(isA<LoginItemRefused>().having((it) => it.reason, 'reason', reason));
      error = PlatformException(code: 'refused', message: 'Operation not permitted');
      await expectLater(login.turn(on: true), refused('Operation not permitted'));
      error = PlatformException(code: 'refused');
      await expectLater(login.turn(on: true), refused('refused'));
    });
  });
}
