import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/line_icon.dart';
import 'package:kinhin_app/ui/components/page_layout.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_page.dart';
import 'package:kinhin_app/ui/pages/setup/setup_wizard.dart';
import 'package:kinhin_app/ui/shell/navigation.dart';
import 'package:kinhin_app/ui/theme/colors.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

void main() {
  testWidgets('the sidebar goes to every section', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    for (final name in const [
      'Tasks', 'Runtimes', 'Accounts', 'Toolchains', 'Isolation', 'Diagnostics', 'Settings', //
    ]) {
      await tester.tap(find.descendant(of: find.byType(Navigation), matching: find.text(name)));
      await tester.pumpAndSettle();
      expect(shellOf(tester).section.name, name.toLowerCase());
      final title = find.descendant(of: find.byType(PageLayout), matching: find.text(name));
      expect(title, findsWidgets, reason: 'the page says where the user is');
    }
  });

  testWidgets('the way to support kinhin is under the sections, also in the drawer', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    for (final size in const [Size(1000, 680), Size(350, 500)]) {
      await resize(tester, size);
      if (size.width < 650) {
        await tester.tap(find.byTooltip('Open navigation'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Support kinhin'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSheet), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AppSheet), findsNothing);
    }
  });

  testWidgets('the app opens where the user left it', (tester) async {
    final store = MemoryPreferencesStore();
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), preferences: store);
    shellOf(tester)
      ..select(Section.isolation)
      ..toggleSidebar();
    await tester.pumpWidget(const SizedBox());
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), preferences: store);
    expect((shellOf(tester).section, shellOf(tester).sidebarFolded), (Section.isolation, true));
  });

  testWidgets('the rail names its icons for a pointer and for a screen reader', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), size: const Size(700, 600));
    expect(find.byWidgetPredicate((widget) => widget is Tooltip && widget.message == 'Tasks'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Tasks'));
    await tester.pumpAndSettle();
    expect(shellOf(tester).section, Section.tasks);
  });

  testWidgets('a page keeps its state when the navigation changes its shape', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    final page = tester.element(find.byType(FleetPage));
    for (final width in const [700.0, 350.0, 1240.0]) {
      await resize(tester, Size(width, 700));
      expect(tester.element(find.byType(FleetPage)), page, reason: '$width');
    }
  });

  testWidgets('the drawer opens, closes with a choice, and closes with Escape', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), size: const Size(350, 500));
    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Navigation)).width, 264);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(Navigation), findsNothing);
    expect(shellOf(tester).section, Section.settings);
    expect(find.text('Settings'), findsWidgets);

    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Navigation), findsNothing);
  });

  testWidgets('Ctrl and comma open the settings, except on macOS, where the menu does', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(shellOf(tester).section, defaultTargetPlatform == TargetPlatform.macOS ? Section.fleet : Section.settings);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.macOS}));

  testWidgets('the shortcut folds the sidebar, only where there is one', (tester) async {
    Future<void> press() async {
      final modifier = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
    }

    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    double width() => tester.getSize(find.byType(Navigation)).width;
    await press();
    expect(width(), 56);
    await resize(tester, const Size(700, 600));
    await press();
    await resize(tester, const Size(1000, 600));
    expect(width(), 56, reason: 'the rail of Compact has nothing to unfold');
    await press();
    expect(width(), 208);
    await resize(tester, const Size(350, 500));
    await press();
    expect(find.byType(Drawer), findsOneWidget, reason: 'in Narrow it opens the drawer');
    await press();
    expect(find.byType(Drawer), findsNothing);
    await resize(tester, const Size(1000, 600));
    expect(width(), 208);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.windows}));

  testWidgets('a button folds the sidebar, and says why it cannot', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle));
    double width() => tester.getSize(find.byType(Navigation)).width;
    await tester.tap(find.byTooltip('Hide sidebar'));
    await tester.pumpAndSettle();
    expect(width(), 56);
    // The same button took the place of the ring, and still has the focus.
    await tester.tap(find.byTooltip('Show sidebar'));
    await tester.pumpAndSettle();
    expect(width(), 208);
    await resize(tester, const Size(700, 600));
    await tester.tap(find.byTooltip('Widen the window to show the sidebar'));
    await tester.pumpAndSettle();
    await resize(tester, const Size(1000, 600));
    expect(width(), 208);
    await resize(tester, const Size(350, 500));
    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    expect(find.byType(SidebarToggle), findsNothing, reason: 'the drawer is closed, not folded');
  });

  testWidgets('the wizard is the whole window until setup is done', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.setup));
    expect(find.byType(SetupWizard), findsOneWidget);
    expect(find.byType(Navigation), findsNothing);
  });

  testWidgets('Tab goes through the navigation, and then through the page', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    final inNavigation = <bool>[];
    for (var press = 0; press < 16; press++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      inNavigation.add(focused.findAncestorWidgetOfExactType<Navigation>() != null);
    }
    final first = inNavigation.indexOf(false);
    expect(first, greaterThanOrEqualTo(8), reason: 'every section comes before the page');
    expect(inNavigation.skip(first), everyElement(isFalse));
  });

  testWidgets('polls slowly while the window is hidden', (tester) async {
    final client = FakeKinhinClient(DemoFleet.idle);
    await openApp(tester, client);
    void become(AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.hidden);
    await client.stop();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Running'), findsOneWidget);
    become(AppLifecycleState.inactive);
    become(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text('Stopped'), findsOneWidget);
  });

  test('every section has its own icon', () {
    expect(LineIcon.values.length, greaterThanOrEqualTo(Section.values.length));
    expect({for (final icon in LineIcon.values) icon.path}, hasLength(LineIcon.values.length));
    for (final icon in LineIcon.values) {
      final bounds = parsePath(icon.path).getBounds();
      expect(
        bounds.left >= 0 && bounds.top >= 0 && bounds.right <= 20 && bounds.bottom <= 20,
        isTrue,
        reason: icon.name,
      );
    }
  });

  test('the colours switch between light and dark without anything in between', () {
    expect(KinhinColors.light.lerp(KinhinColors.dark, 0.4), KinhinColors.light);
    expect(KinhinColors.light.lerp(KinhinColors.dark, 0.6), KinhinColors.dark);
    expect(KinhinColors.light.lerp(null, 1), KinhinColors.light);
    expect(KinhinColors.light.copyWith(), KinhinColors.light);
  });

  test('text has a contrast of at least 4.5 on the surfaces it stands on', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
      return x > y ? x / y : y / x;
    }

    for (final colors in const [KinhinColors.light, KinhinColors.dark]) {
      for (final surface in [colors.surface, colors.surfaceMuted, colors.background]) {
        for (final text in [
          colors.text, colors.textMuted, colors.accentText, colors.ok, colors.warn, colors.error, //
        ]) {
          expect(contrast(text, surface), greaterThanOrEqualTo(4.5), reason: '$text on $surface');
        }
      }
      expect(contrast(colors.onAccent, colors.accent), greaterThanOrEqualTo(4.5));
    }
  });
}
