import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/local_daemon.dart';
import 'package:kinhin_app/desktop/desktop.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/app_version.dart';
import 'package:kinhin_app/state/preferences_store.dart';
import 'package:kinhin_app/state/setup_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_app/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Opens the whole app on [client] in a window of [size], and closes it when the test ends.
Future<void> openApp(
  WidgetTester tester,
  KinhinClient client, {
  Size size = const Size(1000, 680),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  AppLocale locale = AppLocale.en,
  Desktop? desktop,
  PreferencesStore? preferences,
  SystemServices services = const SystemServices(),
  AppVersion version = const AppVersion(''),
  LocalDaemon? local,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  // The other languages load like files do, so they need real time.
  await tester.runAsync(() => LocaleSettings.setLocale(locale));
  addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));
  await tester.pumpWidget(
    KinhinApp(
      client: client,
      desktop: desktop ?? FakeDesktop(),
      preferences: preferences,
      services: services,
      version: version,
      local: local,
    ),
  );
  // Without its state the app has no timers, which a test may not leave behind.
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await tester.pump();
  await tester.pump();
}

/// Changes the size of the window.
Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

/// Goes to [section], however the navigation looks at the moment.
Future<void> goTo(WidgetTester tester, Section section) async {
  shellOf(tester).select(section);
  await tester.pumpAndSettle();
}

/// The setup of the app under test.
SetupController setupOf(WidgetTester tester) => tester.element(find.byType(AppShell)).read<SetupController>();

/// Where the user is in the open app.
ShellModel shellOf(WidgetTester tester) => tester.element(find.byType(AppShell)).read<ShellModel>();

/// Shows [child] alone in the app's theme and language, in a window of [size].
Future<void> showWidget(WidgetTester tester, Widget child, {Size size = const Size(700, 600)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        theme: kinhinTheme(Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

/// Both sides of every breakpoint, the smallest window, the default one, and a large screen.
const layoutSizes = [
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

/// Tests that a page, sheet or dialog fits: at every size of [layoutSizes], in English, German and Arabic, light and
/// dark, and with text at 200%. Flutter fails a test when something overflows; this also looks for buttons that stick
/// out of the window or are too small to hit.
///
/// [open] goes from the open app to what is tested.
void testLayout(
  String what,
  KinhinClient Function() client, {
  Future<void> Function(WidgetTester tester)? open,
  SystemServices Function() services = SystemServices.new,
  Desktop Function() desktop = FakeDesktop.new,
  LocalDaemon Function()? local,
  AppVersion version = const AppVersion(''),
}) {
  for (final (locale, brightness, textScale) in const [
    (AppLocale.en, Brightness.light, 1.0),
    (AppLocale.de, Brightness.dark, 1.0),
    (AppLocale.ar, Brightness.light, 1.0),
    (AppLocale.de, Brightness.light, 2.0),
  ]) {
    testWidgets('$what fits: ${locale.languageCode}, ${brightness.name}, text at $textScale', (tester) async {
      await openApp(
        tester,
        client(),
        size: layoutSizes.first,
        locale: locale,
        brightness: brightness,
        textScale: textScale,
        services: services(),
        desktop: desktop(),
        local: local?.call(),
        version: version,
      );
      await open?.call(tester);
      for (final size in layoutSizes) {
        await resize(tester, size);
        for (final scroll in find.byType(SingleChildScrollView).hitTestable().evaluate().toList()) {
          if (!scroll.mounted) continue;
          await tester.drag(find.byWidget(scroll.widget), const Offset(0, -5000), warnIfMissed: false);
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: '$size');
        for (final button in tester.widgetList<TextButton>(find.byType(TextButton))) {
          final rect = tester.getRect(find.byWidget(button));
          expect(rect.left >= 0 && rect.right <= size.width, isTrue, reason: '$size: $rect sticks out');
          expect(rect.width >= 24 && rect.height >= 24, isTrue, reason: 'a click target needs 24 × 24: $rect');
        }
      }
    });
  }
}
