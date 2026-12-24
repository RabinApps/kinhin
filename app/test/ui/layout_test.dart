import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake_kinhin_client.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_page.dart';
import 'package:kinhin_app/ui/shell/navigation.dart';
import 'package:kinhin_app/ui/theme/width_class.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

/// Both sides of every breakpoint, the smallest window, the default one, and a large screen.
const _sizes = [
  Size(350, 500),
  Size(649, 700),
  Size(650, 700),
  Size(859, 700),
  Size(860, 700),
  Size(1000, 680),
  Size(1239, 800),
  Size(1240, 800),
  Size(1727, 1000),
  Size(1728, 1000),
  Size(2560, 1400),
];

void main() {
  test('each class starts at its breakpoint', () {
    WidthClass at(double width) => WidthClass.of(width);
    expect(
      [at(0), at(649.9), at(650), at(859.9)],
      [WidthClass.narrow, WidthClass.narrow, WidthClass.compact, WidthClass.compact],
    );
    expect(
      [at(860), at(1239.9), at(1240), at(1727.9), at(1728)],
      [WidthClass.regular, WidthClass.regular, WidthClass.wide, WidthClass.wide, WidthClass.extraWide],
    );
  });

  // Flutter fails a test when something overflows, so opening the page and scrolling through it is the check.
  for (final (locale, brightness, textScale) in const [
    (AppLocale.en, Brightness.light, 1.0),
    (AppLocale.de, Brightness.dark, 1.0),
    (AppLocale.ar, Brightness.light, 1.0),
    (AppLocale.de, Brightness.light, 2.0),
  ]) {
    testWidgets('nothing overflows: ${locale.languageCode}, ${brightness.name}, text at $textScale', (tester) async {
      await openApp(
        tester,
        FakeKinhinClient(DemoFleet.running),
        size: _sizes.first,
        locale: locale,
        brightness: brightness,
        textScale: textScale,
      );
      for (final size in _sizes) {
        await resize(tester, size);
        final page = find.byKey(const PageStorageKey('page'));
        await tester.drag(page, const Offset(0, -5000));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$size');
        // Nothing is cut off at the side either.
        final window = Offset.zero & size;
        for (final button in tester.widgetList<TextButton>(find.byType(TextButton))) {
          final rect = tester.getRect(find.byWidget(button));
          expect(rect.left >= 0 && rect.right <= window.right, isTrue, reason: '$size: $rect');
          expect(rect.width >= 24 && rect.height >= 24, isTrue, reason: 'a click target needs 24 × 24: $rect');
        }
      }
    });
  }

  testWidgets('a window under the minimum keeps the smallest layout and clips it', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(200, 200));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Scaffold)), const Size(350, 500));
  });

  testWidgets('the navigation is a drawer, a rail, then a sidebar', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), size: const Size(649, 600));
    expect(find.byType(Navigation), findsNothing);
    await resize(tester, const Size(650, 600));
    expect(tester.getSize(find.byType(Navigation)).width, 56);
    await resize(tester, const Size(860, 600));
    expect(tester.getSize(find.byType(Navigation)).width, 208);
  });

  testWidgets('cards go into one, two, then three columns', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1239, 800));
    Set<double> columns() => {
      for (final title in const ['macOS (Tart)', 'Docker', 'Queued work'])
        tester.getTopLeft(find.ancestor(of: find.text(title).first, matching: find.byType(Opacity)).first).dx,
    };
    expect(columns(), hasLength(1));
    await resize(tester, const Size(1240, 800));
    expect(columns(), hasLength(2));
    await resize(tester, const Size(1728, 1000));
    expect(columns(), hasLength(3));
  });

  testWidgets('one column is at most 744 wide, and three at most 1680, centred', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1239, 800));
    double left(String title) =>
        tester.getTopLeft(find.descendant(of: find.byType(FleetPage), matching: find.text(title)).first).dx;
    expect(left('Fleet'), 208 + (1239 - 208 - 744) / 2);
    await resize(tester, const Size(2560, 1400));
    expect(left('Fleet'), 208 + (2560 - 208 - 1680) / 2);
  });

  testWidgets('a page that is shorter than the window starts at the top', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.idle), size: const Size(1440, 1400));
    expect(tester.getTopLeft(find.byKey(const PageStorageKey('page'))).dy, 0);
    await resize(tester, const Size(350, 1400));
    expect(tester.getTopLeft(find.byKey(const PageStorageKey('page'))).dy, 48);
  });

  testWidgets('a resize across the breakpoints keeps the page and the scroll position', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1000, 500));
    await tester.drag(find.byKey(const PageStorageKey('page')), const Offset(0, -200));
    await tester.pumpAndSettle();
    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const PageStorageKey('page')), matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    expect(offset(), 200);
    await resize(tester, const Size(700, 500));
    await resize(tester, const Size(400, 500));
    expect(offset(), 200);
    expect(Section.values, hasLength(8));
  });
}
