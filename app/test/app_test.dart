import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/fake/scripted_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/old_preferences.dart';
import 'package:kinhin_app/desktop/only_copy.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/main.dart' as program;
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/rpc/support_directory.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a demo needs its name and a debug build', () {
    Object client(String? demo, {bool allowDemo = true}) => chooseClient(
      os: HostOs.linux,
      environment: {'HOME': '/home/a', 'KINHIN_DEMO': ?demo},
      workingDirectory: '/',
      allowDemo: allowDemo,
    );
    expect(client('running'), isA<FakeKinhinClient>());
    expect(client('running', allowDemo: false), isA<RpcKinhinClient>());
    expect(client(null), isA<RpcKinhinClient>());
    expect(client(''), isA<RpcKinhinClient>());
    expect(client('launch'), isA<ScriptedClient>());
    expect(client('../video/adapters/kinhin/demos/example.json'), isA<ScriptedClient>());
  });

  test('a demo that does not work never leads to the real daemon, and says why', () async {
    final log = AppLog();
    KinhinClient client(String demo, {bool allowDemo = true}) => chooseClient(
      os: HostOs.linux,
      environment: {'KINHIN_DEMO': demo},
      workingDirectory: '/',
      allowDemo: allowDemo,
      log: log,
    );
    for (final (demo, reason) in [
      ('nonsense', 'unknown demo "nonsense" (built in: launch, running, idle, '),
      ('missing.json', 'missing.json'),
      ('pubspec.lock.json', 'pubspec.lock.json'),
    ]) {
      await expectLater(
        client(demo).status(includeUsage: false),
        throwsA(isA<DaemonRefused>().having((it) => it.message, 'message', contains(reason))),
      );
      expect(log.entries.last.level, 'error');
      expect(log.entries.last.message, startsWith('KINHIN_DEMO=$demo: '));
    }
    client('launch');
    expect(log.entries.last.message, 'demo mode (KINHIN_DEMO=launch)');
    client('launch', allowDemo: false);
    expect(log.entries.last.message, 'only a debug build has demos: KINHIN_DEMO is ignored');
  });

  test('a script starts when it is told to', () async {
    Future<int> records(int secondsAgo) async {
      final origin = DateTime.now().subtract(Duration(seconds: secondsAgo)).millisecondsSinceEpoch / 1000;
      final client = chooseClient(
        os: HostOs.linux,
        environment: {'KINHIN_DEMO': 'launch', 'KINHIN_DEMO_ORIGIN': '$origin'},
        workingDirectory: '/',
        allowDemo: true,
      );
      return (await client.status(includeUsage: false)).records.length;
    }

    expect((await records(-3600), await records(8)), (0, 4));
  });

  test('a second copy leaves at once', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final folder = Directory.systemTemp.createTempSync('kinhin-copy');
    addTearDown(() => folder.deleteSync(recursive: true));
    final first = OnlyCopy(folder);
    await first.claim(onOpen: () {});
    int? code;
    await program.main(
      const ['--after', '42'],
      makeServices: SystemServices.new,
      makeCopy: (_, {after}) {
        expect(after, 42);
        return OnlyCopy(folder, lock: (_) async => null);
      },
      leave: (it) => code = it,
    );
    expect(code, 0);
    await first.release();
  });

  testWidgets('the program opens the window, keeps a log, and tells how it ended last time', (tester) async {
    final folder = Directory.systemTemp.createTempSync('kinhin-app');
    File('${folder.path}/app-failure.txt').writeAsStringSync('the reason');
    final onError = FlutterError.onError;
    final onPlatformError = PlatformDispatcher.instance.onError;
    await tester.runAsync(() async {
      final copy = OnlyCopy(folder);
      addTearDown(() async {
        await copy.release();
        folder.deleteSync(recursive: true);
      });
      await program.main(
        const [],
        makeServices: () => SystemServices(window: FakeAppWindow(), oldPreferences: _OldPreferences()),
        makeCopy: (_, {after}) => copy,
        environment: {'KINHIN_SUPPORT_DIR': folder.path},
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    FlutterError.onError = onError;
    PlatformDispatcher.instance.onError = onPlatformError;
    await tester.pump();
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.textContaining('the reason'), findsOneWidget);
    expect(FilePreferencesStore(folder).read()['launchMode'], 'windowOnly');
    expect(File('${folder.path}/logs/kinhin-app.log').readAsStringSync(), contains('[info] [main] the app starts'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

final class _OldPreferences implements OldPreferences {
  @override
  Future<String?> launchMode() async => 'mainWindowOnly';

  @override
  Future<({bool isOn, bool isMoved})> autostart() async => (isOn: false, isMoved: false);
}
