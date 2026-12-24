import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/local_daemon.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/old_preferences.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:material_ui/material_ui.dart';

final class _OldPreferences implements OldPreferences {
  @override
  Future<String?> launchMode() async => null;

  @override
  Future<({bool isOn, bool isMoved})> autostart() async => (isOn: false, isMoved: false);
}

void main() {
  late FakeKinhinClient client;
  late File config;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running)
      ..failure = const DaemonNotRunning()
      ..settings.daemonInstalled = false;
    final folder = Directory.systemTemp.createTempSync('kinhin-launch');
    addTearDown(() => folder.deleteSync(recursive: true));
    config = File('${folder.path}/config.yaml')..writeAsStringSync('version: 1\n');
  });

  Future<void> launch(WidgetTester tester, {required bool installs, OldPreferences? old}) async {
    await tester.pumpWidget(
      KinhinApp(
        client: client,
        local: LocalDaemon(
          settings: client.settings,
          jobs: client.jobs,
          doctor: () async => client.diagnostics.report,
          installs: installs,
          config: config,
        ),
        desktop: FakeDesktop(),
        services: SystemServices(oldPreferences: old),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    // Files need real time.
    for (var turn = 0; turn < 20; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('opening the app brings the daemon up', (tester) async {
    await launch(tester, installs: true);
    expect(client.settings.daemonInstalled, isTrue);
    expect(find.text('vm-a1'), findsOneWidget);
    expect(config.readAsStringSync(), 'version: 1\n');
  });

  testWidgets('on a Mac with the settings of the app before, its fleet stays off', (tester) async {
    await launch(tester, installs: true, old: _OldPreferences());
    expect(config.readAsStringSync(), 'version: 1\nautostart: false\n');
    expect(client.settings.daemonInstalled, isTrue);
  });

  testWidgets('a file with an unusual form is said, and nothing is installed', (tester) async {
    config.writeAsStringSync('{version: 1}\n');
    await launch(tester, installs: true, old: _OldPreferences());
    expect(client.settings.daemonInstalled, isFalse);
    expect(find.textContaining('Add autostart: false to it.'), findsOneWidget);
  });

  testWidgets('a debug build leaves the machine alone', (tester) async {
    await launch(tester, installs: false);
    expect(client.settings.daemonInstalled, isFalse);
    expect(find.text('Start daemon'), findsOneWidget);
  });
}
