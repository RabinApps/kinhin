import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/desktop/tray.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/state/app_preferences.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/system/window_memory.dart';
import 'package:kinhin_app/ui/system/window_rules.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

void main() {
  late FakeAppWindow window;
  late FakeTray tray;
  late MemoryPreferencesStore store;
  setUp(() {
    window = FakeAppWindow();
    tray = FakeTray();
    store = MemoryPreferencesStore();
  });

  Future<void> open(
    WidgetTester tester, {
    LaunchMode mode = LaunchMode.windowAndMenuBar,
    Object? place,
    bool hasTray = true,
    DemoFleet demo = DemoFleet.running,
  }) async {
    store.values = {'launchMode': mode.name, 'window': ?place};
    await openApp(
      tester,
      FakeKinhinClient(demo),
      preferences: store,
      services: SystemServices(window: window, tray: hasTray ? tray : null),
    );
  }

  Future<void> close(WidgetTester tester) async {
    window.close();
    await tester.pump();
  }

  /// Lets the window come to rest.
  Future<void> rest(WidgetTester tester) => tester.pump(WindowMemory.pause);

  AppPreferences preferences(WidgetTester tester) => tester.element(find.byType(AppShell)).read<AppPreferences>();

  Map<String, Object?> place(double x, double y, double width, double height, {bool maximized = false}) => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'maximized': maximized,
  };

  test('each launch mode has its rules', () {
    bool opens(LaunchMode mode, bool canComeBack) => opensAtLaunch(mode, canComeBack: canComeBack);
    bool hides(LaunchMode mode, bool canComeBack) => hidesOnClose(mode, canComeBack: canComeBack);
    bool dock(LaunchMode mode, bool isOpen) => isInDock(mode, isOpen: isOpen);
    for (final (mode, atLaunch, onClose, inDock) in const [
      (LaunchMode.windowAndMenuBar, (true, true), (true, false), (true, true)),
      (LaunchMode.windowOnly, (true, true), (false, false), (true, true)),
      (LaunchMode.menuBarOnly, (false, true), (true, false), (true, false)),
    ]) {
      expect((opens(mode, true), opens(mode, false)), atLaunch, reason: '$mode at launch');
      expect((hides(mode, true), hides(mode, false)), onClose, reason: '$mode on close');
      expect((dock(mode, true), dock(mode, false)), inDock, reason: '$mode in the Dock');
    }
  });

  group('launch and close', () {
    testWidgets('closing hides the window while the menu bar can bring it back', (tester) async {
      await open(tester);
      expect((window.isOpen, window.dock), (true, true));
      await close(tester);
      expect((window.isHidden, window.hasQuit, window.dock), (true, false, true));
      tray.menu.onOpen();
      expect((window.isHidden, window.opened), (false, 1));
    });

    testWidgets('closing ends the app where nothing shows the item', (tester) async {
      tray.reachable = false;
      await open(tester);
      await close(tester);
      expect((window.isHidden, window.hasQuit), (false, true));
    });

    testWidgets('closing ends an app that has no menu bar item', (tester) async {
      await open(tester, hasTray: false);
      await close(tester);
      expect((window.isHidden, window.hasQuit), (false, true));
    });

    testWidgets('closing the only thing there is ends the app', (tester) async {
      await open(tester, mode: LaunchMode.windowOnly);
      expect(window.isOpen, isTrue);
      await close(tester);
      expect((window.isHidden, window.hasQuit), (false, true));
    });

    testWidgets('an app in the menu bar opens no window, and is in the Dock only with one', (tester) async {
      await open(tester, mode: LaunchMode.menuBarOnly);
      await tester.pump(const Duration(minutes: 1));
      expect((window.isOpen, window.dock), (false, false));
      final fleet = tester.element(find.byType(AppShell)).read<FleetController>();
      expect(fleet.watched, isFalse);
      tray.menu.onOpen();
      expect((window.isOpen, window.dock, window.placed), (true, true, 1));
      expect(fleet.watched, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(fleet.watched, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(fleet.watched, isFalse);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(fleet.watched, isTrue);
      await close(tester);
      expect(fleet.watched, isFalse);
      expect((window.isOpen, window.dock, window.hasQuit), (false, false, false));
    });

    testWidgets('an app that nobody could reach in the menu bar opens its window', (tester) async {
      tray.reachable = false;
      await open(tester, mode: LaunchMode.menuBarOnly);
      expect((window.isOpen, window.dock), (true, true));
      await close(tester);
      expect(window.hasQuit, isTrue);
    });

    testWidgets('unfinished setup opens the window once', (tester) async {
      await open(tester, mode: LaunchMode.menuBarOnly, demo: DemoFleet.setup);
      await tester.pump();
      expect((window.isOpen, window.opened), (true, 1));
      await close(tester);
      await tester.pump(const Duration(minutes: 2));
      expect((window.isOpen, window.opened), (false, 1));
    });

    testWidgets('a change of the mode counts at once', (tester) async {
      await open(tester);
      preferences(tester).launchMode = LaunchMode.menuBarOnly;
      expect((window.isOpen, window.dock), (true, true));
      await close(tester);
      expect((window.isOpen, window.dock), (false, false));
      preferences(tester).launchMode = LaunchMode.windowAndMenuBar;
      expect(window.dock, isTrue);
      tray.menu.onOpen();
      preferences(tester).launchMode = LaunchMode.windowOnly;
      await close(tester);
      expect(window.hasQuit, isTrue);
    });

    testWidgets('the app can end while it still starts', (tester) async {
      store.values = {'launchMode': LaunchMode.windowOnly.name};
      await openApp(
        tester,
        FakeKinhinClient(DemoFleet.running),
        preferences: store,
        services: SystemServices(window: window, tray: _SlowTray()),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect((window.isOpen, window.placed), (false, 0));
    });

    for (final (what, tray) in [
      ('breaks', _BrokenTray(() async => throw 'Unsupported transport')), // ignore: only_throw_errors
      ('never answers', _BrokenTray(() => Completer<bool>().future)),
    ]) {
      testWidgets('a desktop that $what gets a window, which can be closed', (tester) async {
        await openApp(
          tester,
          FakeKinhinClient(DemoFleet.running),
          services: SystemServices(window: window, tray: tray),
          preferences: MemoryPreferencesStore({'launchMode': LaunchMode.menuBarOnly.name}),
        );
        await tester.pump(const Duration(seconds: 3));
        expect(window.isOpen, isTrue);
        window.close();
        await tester.pump(const Duration(seconds: 3));
        expect(window.hasQuit, isTrue);
      });
    }

    testWidgets('a reset opens the hidden window for setup', (tester) async {
      await open(tester, mode: LaunchMode.menuBarOnly);
      expect(window.isOpen, isFalse);
      tester.element(find.byType(AppShell)).read<AppPreferences>().reset();
      await tester.pump();
      expect(window.isOpen, isTrue);
    });

    testWidgets('the user can be quicker than the start', (tester) async {
      await openApp(
        tester,
        FakeKinhinClient(DemoFleet.running),
        services: SystemServices(window: window, tray: _SlowTray()),
      );
      window.open();
      await tester.pump(const Duration(seconds: 1));
      expect((window.isOpen, window.opened, window.placed), (true, 1, 1));
    });

    testWidgets('a hidden app still changes its language', (tester) async {
      await open(tester, mode: LaunchMode.menuBarOnly);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.de));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 1));
      expect(tray.texts, contains('Beenden'));
    });
  });

  group('memory', () {
    testWidgets('the first window is in the middle', (tester) async {
      await open(tester);
      expect((window.position, window.size), (const Offset(460, 200), const Size(1000, 680)));
    });

    testWidgets('the window comes back where it was', (tester) async {
      await open(tester, place: place(200, 120, 820, 600));
      expect((window.position, window.size), (const Offset(200, 120), const Size(820, 600)));
    });

    testWidgets('nonsense counts as nothing', (tester) async {
      await open(tester, place: 'everywhere');
      expect((window.position, window.size), (const Offset(460, 200), const Size(1000, 680)));
    });

    testWidgets('a move is kept once the window rests', (tester) async {
      await open(tester);
      await rest(tester);
      window.move(to: const Offset(10, 20));
      await tester.pump(const Duration(milliseconds: 400));
      window.move(to: const Offset(30, 40), size: const Size(700, 600));
      await tester.pump(const Duration(milliseconds: 400));
      expect(store.values['window'], isNull);
      await rest(tester);
      expect(store.values['window'], place(30, 40, 700, 600));
    });

    testWidgets('where the system puts the window at the start is not the choice of the user', (tester) async {
      await open(tester);
      // The window manager moves it down by its title bar, and says so late.
      window.move(to: const Offset(460, 225));
      await rest(tester);
      window.move();
      await rest(tester);
      tray.choose('Quit');
      expect((window.hasQuit, store.values['window']), (true, null));
    });

    testWidgets('quitting and closing keep the place at once', (tester) async {
      await open(tester);
      await rest(tester);
      window.move(to: const Offset(10, 20));
      await close(tester);
      expect(store.values['window'], place(10, 20, 1000, 680));
      tray.menu.onOpen();
      await rest(tester);
      window.move(to: const Offset(30, 40));
      tray.choose('Quit');
      expect(store.values['window'], place(30, 40, 1000, 680));
    });

    testWidgets('the place is kept when the system ends the app', (tester) async {
      await open(tester);
      await rest(tester);
      window.move(to: const Offset(10, 20));
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      expect(store.values['window'], place(10, 20, 1000, 680));
    });

    testWidgets('a maximized window keeps the size that it goes back to', (tester) async {
      await open(tester, place: place(200, 120, 820, 600));
      await rest(tester);
      window.move(to: Offset.zero, size: const Size(1920, 1080), isMaximized: true);
      await rest(tester);
      expect(store.values['window'], place(200, 120, 820, 600, maximized: true));
      window.move(to: const Offset(200, 120), size: const Size(820, 600));
      await rest(tester);
      expect(store.values['window'], place(200, 120, 820, 600));
    });

    testWidgets('a window that was maximized starts maximized', (tester) async {
      await open(tester, place: place(200, 120, 820, 600, maximized: true));
      expect((window.size, window.state.name), (const Size(820, 600), 'maximized'));
    });

    testWidgets('a minimized window has no place', (tester) async {
      await open(tester);
      await rest(tester);
      window
        ..isMinimized = true
        ..move(to: const Offset(-32000, -32000));
      await rest(tester);
      expect(store.values['window'], isNull);
    });

    testWidgets('a system that does not tell the position still keeps the size', (tester) async {
      await open(tester);
      await rest(tester);
      window
        ..position = null
        ..move(size: const Size(700, 600));
      await rest(tester);
      expect(store.values['window'], {'width': 700.0, 'height': 600.0, 'maximized': false});
    });
  });
}

/// A tray that takes its time to say whether anybody sees it.
final class _SlowTray implements Tray {
  @override
  void show(TrayMenu menu) {}

  @override
  void listen(void Function({required bool isOpen}) onMenu) {}

  @override
  void remove() {}

  @override
  Future<bool> isReachable() => Future.delayed(const Duration(milliseconds: 500), () => true);
}

final class _BrokenTray implements Tray {
  _BrokenTray(this.answer);

  final Future<bool> Function() answer;

  @override
  void show(TrayMenu menu) {}

  @override
  void listen(void Function({required bool isOpen}) onMenu) {}

  @override
  void remove() {}

  @override
  Future<bool> isReachable() => answer();
}
