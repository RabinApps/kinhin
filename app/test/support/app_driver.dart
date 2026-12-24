import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the whole app on [client] in a window of [size], and closes it when the test ends.
Future<void> openApp(
  WidgetTester tester,
  KinhinClient client, {
  Size size = const Size(1000, 680),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  AppLocale locale = AppLocale.en,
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
  await tester.pumpWidget(KinhinApp(client: client));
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
