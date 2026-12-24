import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_system_services.dart';
import 'package:kinhin_app/desktop/fake_tray.dart';
import 'package:kinhin_app/desktop/fake_updater.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/desktop/tray.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/app_version.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/line_icon.dart';
import 'package:kinhin_app/ui/pages/settings/updates_card.dart';
import 'package:kinhin_app/ui/shell/navigation.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

const _check = 'Check for Updates…';
const _install = 'Install Update…';
const _hint = 'Update available — kinhin 0.9.3';

Finder _inCard(Finder finder) => find.descendant(of: find.byType(UpdatesCard), matching: finder);

Finder _button(String label) => _inCard(find.widgetWithText(AppButton, label));

void main() {
  late FakeKinhinClient client;
  late FakeUpdater updater;
  late FakeTray tray;
  late FakeAppWindow window;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    updater = FakeUpdater();
    tray = FakeTray();
    window = FakeAppWindow();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1000, 900),
    String version = '0.9.2',
    bool hasUpdater = true,
    AppLocale locale = AppLocale.en,
    Section section = Section.settings,
  }) async {
    await openApp(
      tester,
      client,
      size: size,
      locale: locale,
      version: AppVersion(version),
      services: SystemServices(window: window, tray: tray, updater: hasUpdater ? updater : null),
    );
    await goTo(tester, section);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> findRelease(WidgetTester tester) async {
    updater
      ..find('0.9.3')
      ..finish();
    await tester.pumpAndSettle();
  }

  group('the card', () {
    testWidgets('checks, and says what came of it', (tester) async {
      await open(tester);
      expect(_inCard(find.text('kinhin 0.9.2')), findsOneWidget);
      await tap(tester, _button(_check));
      expect(updater.checks, 1);
      expect(_inCard(find.text('kinhin 0.9.2 — checking…')), findsOneWidget);
      expect(tester.widget<AppButton>(_button(_check)).onPressed, isNull);
      updater
        ..findNothing()
        ..finish();
      await tester.pump();
      expect(_inCard(find.text('kinhin 0.9.2 is up to date')), findsOneWidget);
      updater
        ..lastChecked = DateTime(2026, 12, 24, 9, 10)
        ..finish();
      await tester.pump();
      expect(_inCard(find.text('kinhin 0.9.2 is up to date — last checked Dec 24, 2026, 9:10 AM')), findsOneWidget);
    });

    testWidgets('knows the last check of an earlier run', (tester) async {
      updater.lastChecked = DateTime(2026, 12, 24, 21, 5);
      await open(tester);
      expect(_inCard(find.text('kinhin 0.9.2 — last checked Dec 24, 2026, 9:05 PM')), findsOneWidget);
    });

    testWidgets('writes the time as the language does', (tester) async {
      updater.lastChecked = DateTime(2026, 12, 24, 21, 5);
      await open(tester, locale: AppLocale.de);
      expect(_inCard(find.textContaining('21:05')), findsOneWidget);
    });

    testWidgets('offers to install a release', (tester) async {
      await open(tester);
      await findRelease(tester);
      expect(_inCard(find.text('Update available — kinhin 0.9.3 (you have 0.9.2).')), findsOneWidget);
      await tap(tester, _button(_install));
      expect(updater.checks, 1);
    });

    testWidgets('says why a check failed, and tries again', (tester) async {
      await open(tester);
      updater.finish(failure: 'You are offline.');
      await tester.pump();
      expect(_inCard(find.text('Update check failed: You are offline.')), findsOneWidget);
      await tap(tester, _button(_check));
      expect(updater.checks, 1);
    });

    testWidgets('a check that cannot start does not look like one', (tester) async {
      updater.canCheck = false;
      await open(tester);
      await tap(tester, _button(_check));
      expect(_inCard(find.text('kinhin 0.9.2')), findsOneWidget);
      expect(tester.widget<AppButton>(_button(_check)).onPressed, isNotNull);
    });

    testWidgets('has no button that would do nothing', (tester) async {
      await open(tester, hasUpdater: false);
      expect(_inCard(find.byType(AppButton)), findsNothing);
      expect(_inCard(find.textContaining('This copy does not update itself.')), findsOneWidget);
    });

    testWidgets('a development build has no version and no key', (tester) async {
      updater = FakeUpdater(canUpdate: false);
      await open(tester, version: '');
      expect(_inCard(find.text('kinhin development build')), findsOneWidget);
      expect(_inCard(find.byType(AppButton)), findsNothing);
    });

    testWidgets('works without the daemon', (tester) async {
      client.failure = const DaemonNotRunning();
      await open(tester);
      await tap(tester, _button(_check));
      expect(updater.checks, 1);
    });

    testWidgets('puts the button where there is room', (tester) async {
      await open(tester);
      final text = _inCard(find.text('kinhin 0.9.2'));
      expect(tester.getTopLeft(_button(_check)).dx, greaterThan(tester.getTopRight(text).dx));
      await resize(tester, const Size(350, 900));
      expect(tester.getTopLeft(_button(_check)).dy, greaterThan(tester.getBottomLeft(text).dy));
    });
  });

  group('the navigation', () {
    testWidgets('says that a release waits, and leads to Settings', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, section: Section.fleet);
      expect(find.text('Update available'), findsNothing);
      await findRelease(tester);
      // `byTooltip` finds only one that a screen reader reads too; here the label says it.
      expect(find.byWidgetPredicate((widget) => widget is Tooltip && widget.message == _hint), findsOneWidget);
      expect(find.bySemanticsLabel(_hint), findsOneWidget);
      handle.dispose();
      await tap(tester, find.text('Update available'));
      expect(shellOf(tester).section, Section.settings);
      expect(updater.checks, 0, reason: 'the card asks');
      updater
        ..findNothing()
        ..finish();
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('has an icon where it is narrow', (tester) async {
      await open(tester, size: const Size(700, 700), section: Section.fleet);
      await findRelease(tester);
      expect(find.text('Update available'), findsNothing);
      await tap(tester, find.byWidgetPredicate((widget) => widget is LineIconView && widget.icon == LineIcon.update));
      expect(shellOf(tester).section, Section.settings);
    });

    testWidgets('closes the drawer', (tester) async {
      await open(tester, size: const Size(350, 700), section: Section.fleet);
      await findRelease(tester);
      await tap(tester, find.byTooltip(t.shell.openNavigation));
      await tap(tester, find.text('Update available'));
      expect(find.byType(Navigation), findsNothing);
      expect(shellOf(tester).section, Section.settings);
    });
  });

  group('the menu bar', () {
    List<String> end() => tray.texts.cast<String>().skipWhile((text) => text != 'Pause Fleet').skip(1).toList();
    bool isGrey(String text) =>
        tray.rows.whereType<TrayAction>().firstWhere((row) => row.text == text).onChosen == null;

    testWidgets('says that the app is up to date, or what waits', (tester) async {
      await open(tester);
      expect(end(), ['  kinhin 0.9.2 (up to date)', 'Open Logs', 'Support kinhin…', 'Quit']);
      await findRelease(tester);
      expect(end(), ['Update available — kinhin 0.9.3…', '  kinhin 0.9.2', 'Open Logs', 'Support kinhin…', 'Quit']);
      expect(isGrey('  kinhin 0.9.2'), isTrue);
      tray.choose('Update available — kinhin 0.9.3…');
      await tester.pumpAndSettle();
      expect((updater.checks, window.opened), (1, 0), reason: 'the updater has its own window');
    });

    testWidgets('does not say so when nothing checks', (tester) async {
      await open(tester, hasUpdater: false);
      expect(end().first, '  kinhin 0.9.2');
    });
  });

  testLayout(
    'Settings and the navigation with an update',
    () => client,
    services: () => SystemServices(window: window, tray: tray, updater: updater),
    open: (tester) async {
      await goTo(tester, Section.settings);
      await findRelease(tester);
    },
  );
}
