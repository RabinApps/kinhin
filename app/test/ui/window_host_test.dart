import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';

import '../support/app_driver.dart';

void main() {
  late FakeAppWindow window;
  setUp(() => window = FakeAppWindow());

  Future<void> close(WidgetTester tester, {FakeTray? tray}) async {
    await openApp(
      tester,
      FakeKinhinClient(DemoFleet.running),
      services: SystemServices(window: window, tray: tray),
    );
    window.close();
    await tester.pump();
  }

  testWidgets('closing hides the window while the menu bar can bring it back', (tester) async {
    final tray = FakeTray();
    await close(tester, tray: tray);
    expect((window.isHidden, window.hasQuit), (true, false));
    tray.menu.onOpen();
    expect((window.isHidden, window.opened), (false, 1));
  });

  testWidgets('closing ends the app where nothing shows the item', (tester) async {
    await close(tester, tray: FakeTray()..reachable = false);
    expect((window.isHidden, window.hasQuit), (false, true));
  });

  testWidgets('closing ends an app that is only a window', (tester) async {
    await close(tester);
    expect((window.isHidden, window.hasQuit), (false, true));
  });
}
