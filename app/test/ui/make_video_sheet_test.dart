import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/desktop.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/sheets/make_video_sheet.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

VoidCallback? _action(WidgetTester tester, String label) => tester.widget<AppButton>(_button(label)).onPressed;

Future<void> _show(WidgetTester tester) async {
  showMakeVideo(tester.element(find.byType(AppShell))).ignore();
  await tester.pumpAndSettle();
}

/// Lets a build end.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).last, 'lofi');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop()..choice = '/web';
  });

  Future<void> open(WidgetTester tester) async {
    await openApp(tester, client, desktop: desktop, size: const Size(1000, 1200));
    await _show(tester);
  }

  testWidgets('builds a video of a repository and shows it', (tester) async {
    await open(tester);
    expect(_action(tester, 'Make Video'), isNull);
    await _tap(tester, _button('Choose Repository…'));
    expect(find.text('/web'), findsOneWidget);
    expect(find.textContaining('sees all of /web, also .git and files such as .env'), findsOneWidget);
    await _tap(tester, find.text('launch'));
    await _tap(tester, find.text('social/vertical').last);
    await _tap(tester, find.text('Build'));
    await tester.tap(_button('Make Video'));
    await tester.pump();
    await tester.pump();
    expect(_action(tester, 'Make Video'), isNull);
    expect(_action(tester, 'Change Repository…'), isNull);
    await _wait(tester);
    expect(client.jobs.requests.single.arguments, {'repository': '/web', 'video': 'social/vertical', 'fast': false});
    expect(find.textContaining('wrote out/launch.mp4'), findsOneWidget);
    expect(desktop.opened, ['/web/.kinhin/videos/out']);
    desktop.canOpen = false;
    await _tap(tester, _button('Show in Finder'));
    expect(find.text("Couldn't open the folder"), findsOneWidget);
    await _tap(tester, _button('OK'));
    await _tap(tester, _button('Close'));
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('opens no folder unless asked, or after a failure', (tester) async {
    client.host.system = HostSystem.linux;
    await open(tester);
    await _tap(tester, _button('Choose Repository…'));
    client.jobs.errors[JobKind.makeVideo] = 'no container runtime';
    await tester.tap(_button('Make Video'));
    await _wait(tester);
    expect(find.textContaining('no container runtime'), findsOneWidget);
    expect(_button('Open Folder'), findsNothing);
    client.jobs.errors.clear();
    await _tap(tester, find.text('Open the folder when done'));
    await tester.tap(_button('Make Video'));
    await _wait(tester);
    expect(_button('Open Folder'), findsOneWidget);
    expect(desktop.opened, isEmpty);
  });

  testWidgets('creates a video', (tester) async {
    client.pipelines.videoNames.clear();
    await open(tester);
    await _tap(tester, _button('Choose Repository…'));
    expect(find.text('No videos here yet. Create one below.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'demo');
    await _tap(tester, _button('New Video'));
    expect(find.text('demo'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'demo');
    await _tap(tester, _button('New Video'));
    expect(find.text("Couldn't create the video"), findsOneWidget);
  });

  testWidgets('says why a repository cannot be read, and no choice changes nothing', (tester) async {
    await open(tester);
    desktop.choice = null;
    await _tap(tester, _button('Choose Repository…'));
    expect(_button('Choose Repository…'), findsOneWidget);
    desktop.choice = '/web';
    client.failure = const DaemonRefused('not a folder');
    await _tap(tester, _button('Choose Repository…'));
    expect(find.text("Couldn't read the videos"), findsOneWidget);
  });

  testWidgets('says why a build does not start', (tester) async {
    await open(tester);
    await _tap(tester, _button('Choose Repository…'));
    client.failure = const DaemonNotRunning();
    await _tap(tester, _button('Make Video'));
    expect(find.text("Couldn't start the build"), findsOneWidget);
  });

  testWidgets('finds music and adds it', (tester) async {
    await open(tester);
    await _tap(tester, _button('Choose Repository…'));
    client.pipelines.musicWarning = 'Openverse is slow today';
    await _search(tester);
    expect(find.text('Openverse is slow today'), findsOneWidget);
    expect(find.text('built in · CC0'), findsOneWidget);
    expect(find.text('holizna · 2m 05s · freesound · CC0'), findsOneWidget);
    await _tap(tester, _button('Add to video').last);
    expect(find.text('Added “Lofi Loop” to launch.'), findsOneWidget);
    expect(find.text('Music in this video: Lofi Loop'), findsOneWidget);
    client.pipelines
      ..canEditVideo = false
      ..musicCredit = 'First Light by kinhin';
    await _tap(tester, _button('Add to video').first);
    expect(find.textContaining('Saved “First Light”.'), findsOneWidget);
    expect(find.text('Name this track with the video: First Light by kinhin'), findsOneWidget);
    client.failure = const DaemonRefused('offline');
    await _tap(tester, _button('Search'));
    expect(find.text('offline'), findsWidgets);
    expect(_button('Add to video'), findsNothing);
  });

  testLayout(
    'Make a video',
    () => FakeKinhinClient(DemoFleet.running)
      ..pipelines.canEditVideo = false
      ..pipelines.musicCredit = 'First Light by kinhin',
    open: (tester) async {
      (tester.element(find.byType(AppShell)).read<Desktop>() as FakeDesktop).choice = '/web';
      await _show(tester);
      await _tap(
        tester,
        find.descendant(of: find.byType(SingleChildScrollView).last, matching: find.byType(AppButton)).first,
      );
      await tester.ensureVisible(find.byType(TextField).last);
      await _search(tester);
    },
  );
}
